import 'dart:async';

import 'package:flutter/foundation.dart' show debugPrint, kIsWeb;
import 'package:material_ui/material_ui.dart';
import 'package:speech_to_text/speech_recognition_error.dart';
import 'package:speech_to_text/speech_recognition_result.dart';
import 'package:speech_to_text/speech_to_text.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../core/voice_tts.dart';
import '../../core/widgets.dart';
import '../../data/api.dart';
import '../../data/models.dart';
import '../../data/voice_order.dart';
import '../../state/app_scope.dart';
import '../../state/cart_controller.dart';
import '../cart/cart_screen.dart';

/// 음성 주문 시트 (STT 주문 자동화 에이전트 '띠비' = 띱의 비서)
/// 말하기 → 글자로 바꿈(STT) → 말이 끝나면 바로 서버가 가게·메뉴·수량을 찾음 → 바로 장바구니에 담고 장바구니 화면으로
/// 애매하면 에이전트가 되물음. 결제는 자동으로 하지 않음 (사용자가 장바구니에서 확인하고 직접 주문)
/// [store]: 가게 화면에서 열었을 때 그 가게 (그 가게 메뉴 안에서만 찾음)
Future<void> showVoiceOrderSheet(BuildContext context, {Store? store}) {
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.background,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
    builder: (_) => _VoiceOrderSheet(store: store),
  );
}

enum _Phase { ready, listening, thinking, result }

class _VoiceOrderSheet extends StatefulWidget {
  const _VoiceOrderSheet({this.store});

  final Store? store;

  @override
  State<_VoiceOrderSheet> createState() => _VoiceOrderSheetState();
}

class _VoiceOrderSheetState extends State<_VoiceOrderSheet> {
  static const _maxLength = 200; // 서버 VoiceParseRequest @Size(max = 200)
  static const _silence = Duration(milliseconds: 1800); // 이만큼 새 말이 없으면 말이 끝난 걸로 봄

  final _speech = SpeechToText();
  final _text = TextEditingController();

  _Phase _phase = _Phase.ready;
  bool _speechReady = false; // 마이크·음성 인식을 쓸 수 있는지 (안 되면 글자로 입력)
  String? _notice; // 마이크 안내·에러 문구
  VoiceOrderDraft? _draft;
  bool _adding = false;
  Timer? _silenceTimer; // 브라우저는 최종 결과를 늦게 줄 때가 있어서 직접 말 끝을 잼

  /// 되물어본 질문에 답하는 중이면 처음 한 말 (답과 합쳐서 다시 보냄. 서버는 이전 대화를 기억하지 않음)
  String? _askedFrom;
  int? _askedStoreId;

  @override
  void initState() {
    super.initState();
    _initSpeech();
    // 띠비 첫인사 (마이크를 누르면 바로 멈춤)
    VoiceTts.speak(widget.store == null
        ? '안녕하세요, 띠비예요. 무엇을 주문할까요?'
        : '안녕하세요, 띠비예요. ${widget.store!.storeName}에서 무엇을 주문할까요?');
  }

  @override
  void dispose() {
    _silenceTimer?.cancel();
    _speech.cancel();
    _text.dispose();
    super.dispose();
  }

  Future<void> _initSpeech() async {
    try {
      _speechReady = await _speech.initialize(onStatus: _onStatus, onError: _onError);
    } catch (_) {
      _speechReady = false;
    }
    if (!mounted) return;
    debugPrint('[voice] initialize=$_speechReady');
    // 웹은 사용자가 버튼을 눌러야 마이크가 안정적으로 켜져서, 열자마자 듣지 않고 버튼을 누르게 함
    if (_speechReady) {
      setState(() {});
    } else {
      setState(() => _notice = '마이크를 쓸 수 없어요. 아래에 직접 적어 주세요.');
    }
  }

  void _onStatus(String status) {
    debugPrint('[voice] status=$status');
    if (!mounted) return;
    // 말이 끝나 듣기가 멈췄는데 최종 결과가 안 왔으면 준비 상태로
    if ((status == 'notListening' || status == 'done') && _phase == _Phase.listening) {
      if (_text.text.trim().isNotEmpty) {
        _submit(); // 듣기가 끝났고 말한 게 있으면 바로 찾기
      } else {
        setState(() => _phase = _Phase.ready);
      }
    }
  }

  void _onError(SpeechRecognitionError error) {
    debugPrint('[voice] error=${error.errorMsg} permanent=${error.permanent}');
    if (!mounted) return;
    setState(() {
      _phase = _Phase.ready;
      _notice = error.errorMsg.contains('no_match') || error.errorMsg.contains('no-speech')
          ? '잘 안 들렸어요. 다시 말해 주세요.'
          : '음성 인식이 멈췄어요. 다시 말하거나 직접 적어 주세요.';
    });
  }

  Future<void> _listen() async {
    if (!_speechReady || _phase == _Phase.thinking) return;
    await VoiceTts.stop(); // 앱이 읽는 소리를 마이크가 다시 듣지 않게
    if (!mounted) return;
    setState(() {
      _phase = _Phase.listening;
      _notice = null;
      _text.clear();
    });
    try {
      await _speech.listen(
        onResult: _onResult,
        listenOptions: SpeechListenOptions(
          localeId: kIsWeb ? 'ko-KR' : 'ko_KR',
          listenFor: const Duration(seconds: 20),
          pauseFor: const Duration(seconds: 3),
          partialResults: true,
          cancelOnError: true,
          listenMode: ListenMode.dictation,
        ),
      );
    } catch (_) {
      if (mounted) {
        setState(() {
          _phase = _Phase.ready;
          _notice = '음성 인식을 시작하지 못했어요. 직접 적어 주세요.';
        });
      }
    }
  }

  Future<void> _stopListening() async {
    await _speech.stop();
    if (mounted && _phase == _Phase.listening) setState(() => _phase = _Phase.ready);
  }

  void _onResult(SpeechRecognitionResult result) {
    debugPrint('[voice] result="${result.recognizedWords}" final=${result.finalResult}');
    if (!mounted) return;
    setState(() => _text.text = result.recognizedWords);
    _silenceTimer?.cancel();
    if (result.recognizedWords.trim().isEmpty) return;
    if (result.finalResult) {
      _submit(); // 말이 끝나면 바로 찾기
    } else {
      // 잠깐 조용하면 최종 결과를 기다리지 않고 찾기
      _silenceTimer = Timer(_silence, () {
        if (mounted && _phase == _Phase.listening) _submit();
      });
    }
  }

  /// 서버로 보내기. 되물은 질문의 답이면 처음 한 말과 합쳐서 보냄
  Future<void> _submit() async {
    final said = _text.text.trim();
    _silenceTimer?.cancel();
    if (said.isEmpty || _phase == _Phase.thinking) return;
    final api = AppScope.of(context).api; // await 전에 꺼내 둠
    if (_speech.isListening) await _speech.stop();
    if (!mounted) return;

    // 가게 버튼으로 되물었는데 말로 대답함: "아무 데나" / "첫 번째" / 가게 이름 → AI에 다시 묻지 않고 바로 그 가게로
    if (_askedFrom != null) {
      final picked = _pickChoice(said, _draft?.choices ?? const []);
      if (picked != null) {
        await _chooseStore(picked);
        return;
      }
    }

    // 서버는 이전 대화를 기억하지 않아서, 처음 한 말 + 대답을 구분해서 보냄 (AI가 같은 질문을 되풀이하지 않게)
    var text = _askedFrom == null ? said : '$_askedFrom (되물음에 대한 대답: $said)';
    if (text.length > _maxLength) text = text.substring(0, _maxLength);
    await _send(api, text, _askedStoreId ?? widget.store?.storeId);
  }

  /// 말로 한 대답에서 가게 후보 하나 고르기. 못 고르면 null (AI가 판단)
  static VoiceStoreChoice? _pickChoice(String said, List<VoiceStoreChoice> choices) {
    if (choices.isEmpty) return null;
    String norm(String v) => v.replaceAll(RegExp(r'\s'), '').toLowerCase();
    final s = norm(said);
    if (s.isEmpty) return null;
    // 1) 가게 이름 (띄어쓰기 무시, 앞 세 글자만 맞아도)
    for (final c in choices) {
      final name = norm(c.storeName);
      if (name.isEmpty) continue;
      final head = name.length > 3 ? name.substring(0, 3) : name;
      if (s.contains(name) || (s.length >= 2 && name.contains(s)) || s.contains(head)) return c;
    }
    // 2) 몇 번째
    const ordinals = {
      0: ['첫', '1번', '일번', '하나'],
      1: ['두번째', '둘째', '2번'],
      2: ['세번째', '셋째', '3번'],
    };
    for (final e in ordinals.entries) {
      if (e.key < choices.length && e.value.any(s.contains)) return choices[e.key];
    }
    // 3) 맡기기 → 가장 가까운 곳 (후보는 가까운 순)
    const anyWords = ['아무', '가까운', '알아서', '네가', '니가', '추천', '상관없', '맘대로', '마음대로', '빠른', '아무데'];
    if (anyWords.any(s.contains)) return choices.first;
    return null;
  }

  /// 되묻기에서 가게 버튼을 누름 → 처음 한 말을 그 가게 화면에서 말한 것처럼 다시 보냄
  Future<void> _chooseStore(VoiceStoreChoice choice) async {
    final text = _askedFrom;
    if (text == null || _phase == _Phase.thinking) return;
    _text.text = '${choice.storeName}에서 주문할게요';
    await _send(AppScope.of(context).api, text, choice.storeId);
  }

  Future<void> _send(DdipApi api, String text, int? storeId) async {
    setState(() {
      _phase = _Phase.thinking;
      _notice = null;
    });
    try {
      final result = await api.parseVoiceOrder(text, storeId: storeId);
      if (!mounted) return;
      // 대화 중(되묻기에 대답하는 중)에 못 알아들었으면 처음부터 다시 하지 않고,
      // 서버 안내를 질문처럼 보여 주고 같은 맥락(처음 한 말·정한 가게)으로 이어서 대답을 받음
      final keepTalking = !result.isProposal && !result.needsAnswer && _askedFrom != null;
      final draft = keepTalking
          ? VoiceOrderDraft(
              status: 'NEED_ANSWER',
              items: const [],
              menuAmount: 0,
              unmatched: result.unmatched,
              storeId: result.storeId ?? storeId,
              storeName: result.storeName,
              question: result.question ?? '조금 더 자세히 말해 주세요. 메뉴 이름을 말하면 바로 담아 드릴게요.',
            )
          : result;
      setState(() {
        _draft = draft;
        _phase = _Phase.result;
        if (draft.needsAnswer) {
          // 다음에 말하는 건 이 질문의 답 (못 알아들어서 이어 가는 거면 처음 한 말을 그대로 유지)
          if (!keepTalking) _askedFrom = text;
          _askedStoreId = draft.storeId ?? storeId;
        } else {
          _askedFrom = null;
          _askedStoreId = null;
        }
      });
      // 담을 메뉴를 찾았으면 확인 없이 바로 장바구니에 담음 (결제 전 장바구니에서 확인·수정 가능)
      if (draft.isProposal) {
        await _addToCart(draft);
      } else if (draft.needsAnswer) {
        // 질문을 다 읽고 나면 바로 마이크를 켜서 대화처럼 이어지게 (가게 버튼을 눌러도 됨)
        await VoiceTts.speak(draft.question ?? '조금 더 자세히 말해 주세요.');
        if (mounted && _phase == _Phase.result && _draft == draft) _answer();
      } else {
        VoiceTts.speak(draft.question ?? '주문을 알아듣지 못했어요. 가게 이름과 메뉴, 개수를 같이 말해 주세요.');
      }
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _phase = _Phase.ready;
        _notice = e.message;
      });
      VoiceTts.speak(e.message);
    }
  }

  /// 처음부터 다시 말하기
  void _restart() {
    setState(() {
      _draft = null;
      _askedFrom = null;
      _askedStoreId = null;
      _phase = _Phase.ready;
      _text.clear();
    });
    if (_speechReady) _listen();
  }

  /// 질문에 답하기 (마이크로 답하거나 칸에 적음)
  void _answer() {
    setState(() {
      _phase = _Phase.ready;
      _text.clear();
    });
    if (_speechReady) _listen();
  }

  /// 확인한 메뉴를 기존 장바구니 API로 하나씩 담음 (다른 가게 장바구니면 비울지 물어봄)
  Future<void> _addToCart(VoiceOrderDraft draft) async {
    final storeId = draft.storeId;
    if (storeId == null || _adding) return;
    final scope = AppScope.of(context);
    final cart = scope.cart;
    setState(() => _adding = true);

    try {
      final store = widget.store?.storeId == storeId ? widget.store! : await scope.api.getStore(storeId);
      final menus = {for (final m in await scope.api.getMenus(storeId)) m.menuId: m};
      if (!mounted) return;

      var added = 0;
      var clearExisting = false;
      for (final item in draft.items) {
        final menu = menus[item.menuId];
        if (menu == null) continue;
        var result = await cart.add(store, menu, item.quantity, clearExisting: clearExisting);
        if (!mounted) return;
        if (result == AddToCartResult.storeMismatch) {
          if (await _confirmClear(cart) != true || !mounted) return;
          clearExisting = true;
          result = await cart.add(store, menu, item.quantity, clearExisting: true);
          if (!mounted) return;
        }
        clearExisting = false; // 비우는 건 첫 메뉴 담을 때 한 번만
        if (result == AddToCartResult.added) {
          added++;
        } else {
          showToast(context, '${item.menuName}: ${_failMessage(result, cart)}');
        }
      }

      if (!mounted) return;
      if (added == 0) return;
      final from = draft.storeName == null ? '' : '${draft.storeName}에서 ';
      VoiceTts.speak('${from}메뉴 $added개를 장바구니에 담았어요. 확인하고 주문해 주세요.');
      // 시트를 닫고 바로 장바구니 화면으로
      final navigator = Navigator.of(context);
      final messenger = ScaffoldMessenger.of(context);
      navigator.pop();
      navigator.push(MaterialPageRoute(builder: (_) => const CartScreen()));
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(
          content: Text('말한 메뉴 $added개를 담았어요. 확인하고 주문해 주세요',
              style: AppText.caption.copyWith(color: Colors.white)),
        ));
    } on ApiException catch (e) {
      if (mounted) showToast(context, e.message);
    } finally {
      if (mounted) setState(() => _adding = false);
    }
  }

  Future<bool?> _confirmClear(CartController cart) => showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('장바구니를 비울까요?', style: AppText.subtitle),
          content: Text(
            '장바구니에는 같은 가게 메뉴만 담을 수 있어요.\n'
            '${cart.store?.storeName ?? '다른 가게'} 메뉴를 비우고 담을까요?',
            style: AppText.caption,
          ),
          actions: [
            TextButton(onPressed: () => Navigator.of(dialogContext).pop(false), child: const Text('취소')),
            TextButton(onPressed: () => Navigator.of(dialogContext).pop(true), child: const Text('비우고 담기')),
          ],
        ),
      );

  String _failMessage(AddToCartResult result, CartController cart) => switch (result) {
        AddToCartResult.quantityExceeded => '메뉴당 최대 ${CartController.maxQuantity}개까지 담을 수 있어요',
        AddToCartResult.unavailable => '지금은 담을 수 없는 메뉴예요',
        _ => cart.lastError ?? '담지 못했어요',
      };

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: SafeArea(
        top: false,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.85),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(widget.store == null ? '띠비에게 말로 주문하기' : '띠비에게 ${widget.store!.storeName} 주문하기',
                    style: AppText.title),
                const SizedBox(height: 4),
                Text(
                  widget.store == null
                      ? '예) "교촌치킨에서 허니콤보 하나랑 콜라 두 개"'
                      : '예) "대표 메뉴 두 개랑 콜라 하나"',
                  style: AppText.caption,
                ),
                const SizedBox(height: 20),
                if (_phase == _Phase.result && _draft != null) _buildResult(_draft!) else _buildInput(),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// 듣기·입력 화면
  Widget _buildInput() {
    final listening = _phase == _Phase.listening;
    final thinking = _phase == _Phase.thinking;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_askedFrom != null && _draft?.question != null) ...[
          _QuestionBubble(question: _draft!.question!),
          const SizedBox(height: 16),
        ],
        Center(
          child: _MicButton(
            listening: listening,
            enabled: _speechReady && !thinking,
            onTap: listening ? _stopListening : _listen,
          ),
        ),
        const SizedBox(height: 10),
        Text(
          thinking
              ? '주문을 찾고 있어요…'
              : listening
                  ? '듣고 있어요. 말이 끝나면 바로 찾아요'
                  : _speechReady
                      ? '마이크를 누르고 말해 주세요'
                      : '마이크 대신 아래에 적어 주세요',
          textAlign: TextAlign.center,
          style: AppText.caption,
        ),
        if (thinking) ...[
          const SizedBox(height: 12),
          const Center(
            child: SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2.5, color: AppColors.primary)),
          ),
        ],
        if (_notice != null) ...[
          const SizedBox(height: 12),
          Text(_notice!, textAlign: TextAlign.center, style: AppText.caption.copyWith(color: AppColors.danger)),
        ],
        const SizedBox(height: 18),
        TextField(
          controller: _text,
          enabled: !thinking,
          maxLength: _maxLength,
          minLines: 1,
          maxLines: 3,
          textInputAction: TextInputAction.search,
          onSubmitted: (_) => _submit(),
          style: AppText.body,
          decoration: InputDecoration(
            hintText: _askedFrom == null ? '말한 내용이 여기에 나와요 (고칠 수 있어요)' : '답을 말하거나 적어 주세요',
            hintStyle: AppText.body.copyWith(color: AppColors.textTertiary),
            counterText: '',
            filled: true,
            fillColor: AppColors.section,
            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
          ),
        ),
        const SizedBox(height: 14),
        ListenableBuilder(
          listenable: _text,
          builder: (context, _) => PrimaryButton(
            label: '이대로 찾기',
            loading: thinking,
            loadingLabel: '찾는 중',
            onPressed: _text.text.trim().isEmpty ? null : _submit,
          ),
        ),
      ],
    );
  }

  /// 서버 결과 화면
  Widget _buildResult(VoiceOrderDraft draft) {
    if (draft.needsAnswer) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _SaidText(text: _askedFrom ?? ''),
          const SizedBox(height: 12),
          _QuestionBubble(question: draft.question ?? '조금 더 자세히 말해 주세요.'),
          if (draft.choices.isNotEmpty) ...[
            const SizedBox(height: 14),
            // 가게 후보 (예: 근처 bhc 여러 지점) → 누르면 그 가게로 바로 다시 찾기
            for (final choice in draft.choices)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: _ChoiceButton(choice: choice, onTap: () => _chooseStore(choice)),
              ),
          ],
          const SizedBox(height: 12),
          PrimaryButton(label: draft.choices.isEmpty ? '대답하기' : '말로 대답하기', onPressed: _answer, secondary: draft.choices.isNotEmpty),
          const SizedBox(height: 8),
          PrimaryButton(label: '처음부터 다시 말하기', secondary: true, onPressed: _restart),
        ],
      );
    }

    if (!draft.isProposal) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _SaidText(text: _text.text),
          const SizedBox(height: 16),
          const Text('주문을 알아듣지 못했어요', style: AppText.subtitle, textAlign: TextAlign.center),
          const SizedBox(height: 4),
          const Text('가게 이름과 메뉴, 개수를 같이 말해 주세요.', style: AppText.caption, textAlign: TextAlign.center),
          const SizedBox(height: 20),
          PrimaryButton(label: '다시 말하기', onPressed: _restart),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _SaidText(text: _text.text),
        const SizedBox(height: 14),
        SectionBox(
          color: AppColors.section,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Icon(Icons.storefront_outlined, size: 20, color: AppColors.primary),
                  const SizedBox(width: 6),
                  Expanded(child: Text(draft.storeName ?? '', style: AppText.subtitle, overflow: TextOverflow.ellipsis)),
                ],
              ),
              const SizedBox(height: 10),
              for (final item in draft.items)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(
                    children: [
                      Expanded(child: Text(item.menuName, style: AppText.body)),
                      Text('× ${item.quantity}', style: AppText.caption),
                      const SizedBox(width: 12),
                      Text(won(item.amount), style: AppText.bodyBold),
                    ],
                  ),
                ),
              const Divider(height: 20, color: AppColors.border),
              Row(
                children: [
                  const Expanded(child: Text('메뉴 합계', style: AppText.bodyBold)),
                  Text(won(draft.menuAmount), style: AppText.price.copyWith(color: AppColors.primary)),
                ],
              ),
              const SizedBox(height: 2),
              const Text('배달팁·할인은 장바구니에서 계산돼요', style: AppText.small),
            ],
          ),
        ),
        if (draft.unmatched.isNotEmpty) ...[
          const SizedBox(height: 10),
          Text('못 찾은 말: ${draft.unmatched.join(', ')}', style: AppText.small.copyWith(color: AppColors.danger)),
        ],
        const SizedBox(height: 20),
        PrimaryButton(
          label: '장바구니에 담기',
          loading: _adding,
          loadingLabel: '담는 중',
          onPressed: () => _addToCart(draft),
        ),
        const SizedBox(height: 8),
        PrimaryButton(label: '다시 말하기', secondary: true, onPressed: _adding ? null : _restart),
      ],
    );
  }
}

/// 큰 마이크 버튼 (듣는 중이면 주황 테두리가 퍼짐)
class _MicButton extends StatelessWidget {
  const _MicButton({required this.listening, required this.enabled, required this.onTap});

  final bool listening;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 250),
      padding: EdgeInsets.all(listening ? 10 : 0),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: listening ? AppColors.primaryLight : Colors.transparent,
      ),
      child: Material(
        color: enabled ? AppColors.primary : AppColors.border,
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: enabled ? onTap : null,
          child: SizedBox(
            width: 76,
            height: 76,
            child: Icon(listening ? Icons.stop_rounded : Icons.mic, size: 36, color: Colors.white),
          ),
        ),
      ),
    );
  }
}

/// 되묻기 때 가게 후보 버튼 ("bhc 오이도점 · 350m")
class _ChoiceButton extends StatelessWidget {
  const _ChoiceButton({required this.choice, required this.onTap});

  final VoiceStoreChoice choice;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final distance = choice.distanceText;
    return Material(
      color: AppColors.primaryLight,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(
            children: [
              const Icon(Icons.storefront_outlined, size: 20, color: AppColors.primary),
              const SizedBox(width: 10),
              Expanded(child: Text(choice.storeName, style: AppText.bodyBold, overflow: TextOverflow.ellipsis)),
              if (distance != null) Text(distance, style: AppText.caption),
              const SizedBox(width: 4),
              const Icon(Icons.chevron_right, size: 20, color: AppColors.textTertiary),
            ],
          ),
        ),
      ),
    );
  }
}

/// 내가 한 말
class _SaidText extends StatelessWidget {
  const _SaidText({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    if (text.trim().isEmpty) return const SizedBox.shrink();
    return Align(
      alignment: Alignment.centerRight,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(color: AppColors.primaryLight, borderRadius: BorderRadius.circular(14)),
        child: Text('"$text"', style: AppText.body),
      ),
    );
  }
}

/// 에이전트가 되물어본 말
class _QuestionBubble extends StatelessWidget {
  const _QuestionBubble({required this.question});

  final String question;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const CircleAvatar(
          radius: 16,
          backgroundColor: AppColors.primary,
          child: Icon(Icons.support_agent, size: 18, color: Colors.white),
        ),
        const SizedBox(width: 8),
        Flexible(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('띠비', style: AppText.small.copyWith(color: AppColors.primary, fontWeight: FontWeight.w700)),
              const SizedBox(height: 4),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(color: AppColors.section, borderRadius: BorderRadius.circular(14)),
                child: Text(question, style: AppText.body),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
