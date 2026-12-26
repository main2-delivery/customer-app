import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/api.dart';
import '../../data/chat.dart';
import '../../state/app_scope.dart';
import '../support/faq_screen.dart';

/// 채팅 상담 (고객센터 → 채팅 상담, 또는 종료 예고 푸시를 눌러서)
///
/// - 대화는 서버(Redis)에 보관 → 뒤로 갔다 와도, 앱을 껐다 켜도 이어짐
/// - 화면은 서버가 준 상담 전체를 그대로 그림 (모든 버튼·질문이 상담 전체를 돌려받음)
/// - 화면에 있는 동안 30초마다 새로고침 → 서버가 붙인 종료 예고·종료 말풍선이 보임
/// - 시간 규칙은 서버가 정함: 8분 무응답 예고(+푸시), 10분 종료, 종료 30분 뒤 새 상담
class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key});

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  static const _orderButton = '주문 건에 대한 문의';
  static const _generalButton = '일반 문의';
  static const _orderQuestion = '진행 중인 내 주문 상태 알려줘'; // [주문 건에 대한 문의]를 누르면 챗봇에 보내는 질문

  final _input = TextEditingController();
  final _scroll = ScrollController();
  ChatSessionState? _state; // null = 처음 불러오는 중
  ChatMessage? _pending; // 답을 기다리는 동안 먼저 보여 줄 내 말
  bool _busy = false; // 서버 응답을 기다리는 중
  Timer? _refreshTimer;
  bool _opened = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_opened) {
      _opened = true;
      _run((api) => api.getChatSession());
      // 화면에 있는 동안 30초마다 새로고침 (기다리는 중이면 건너뜀)
      _refreshTimer = Timer.periodic(const Duration(seconds: 30), (_) {
        if (!_busy) _run((api) => api.getChatSession(), quiet: true);
      });
    }
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  // 서버 호출 하나 → 받은 상담 전체로 화면 갈아끼우기
  // quiet = true: 새로고침이라 실패해도 안내하지 않음
  Future<void> _run(Future<ChatSessionState> Function(DdipApi api) call, {bool quiet = false}) async {
    final api = AppScope.of(context).api; // await 전에 꺼내 둠
    if (!quiet) setState(() => _busy = true);
    try {
      final state = await call(api);
      if (!mounted) return;
      final grew = state.messages.length != (_state?.messages.length ?? 0);
      setState(() => _state = state);
      if (grew) _scrollToBottom();
    } on ApiException catch (e) {
      if (mounted && !quiet) showToast(context, e.message);
    } catch (_) {
      if (mounted && !quiet) showToast(context, '지금은 상담을 이용할 수 없어요. 잠시 후 다시 시도해 주세요.');
    } finally {
      if (mounted && !quiet) {
        setState(() {
          _busy = false;
          _pending = null;
        });
      }
    }
  }

  // shown = 말풍선에 보일 말, question = 챗봇에 보낼 질문 (버튼은 둘이 다름)
  Future<void> _send(String shown, {String? question}) async {
    final text = shown.trim();
    if (text.isEmpty || _busy || (_state?.ended ?? true)) return;
    _input.clear();
    // 답이 오기 전에 내 말풍선부터 보여 줌
    setState(() => _pending = ChatMessage(text: text, mine: true, sources: const [], time: DateTime.now()));
    _scrollToBottom();
    await _run((api) => api.askChat(text, question: question));
  }

  // 확인 버튼 누르기. 주문 취소는 되돌릴 수 없어서 한 번 더 물어봄
  Future<void> _press(int index, ChatAction action) async {
    if (_busy || action.done || (_state?.ended ?? true)) return;
    if (action.type == ChatAction.cancelOrder) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('주문을 취소할까요?'),
          // label = 서버가 만든 "가게 이름 메뉴 금액 주문 취소하기" → 어느 주문인지 한 번 더 보여 줌
          content: Text('${action.label.replaceAll(' 취소하기', '')}\n\n취소하면 되돌릴 수 없고, 결제하신 금액은 환불 절차가 진행돼요.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('아니요')),
            TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('주문 취소하기')),
          ],
        ),
      );
      if (ok != true || !mounted) return;
    }
    await _run((api) => api.pressChatAction(index));
  }

  // 새 말풍선이 그려진 다음 맨 아래로
  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.animateTo(_scroll.position.maxScrollExtent,
            duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = _state;
    final messages = [...?state?.messages, ?_pending];
    final ended = state?.ended ?? false;
    return Scaffold(
      appBar: const SubAppBar(title: '채팅 상담'),
      body: SafeArea(
        child: Column(
          children: [
            _Header(onEnd: state == null || ended || _busy ? null : () => _run((api) => api.endChat())),
            Expanded(
              child: state == null
                  ? const Center(child: CircularProgressIndicator(color: AppColors.primary))
                  : ListView(
                      controller: _scroll,
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                      children: [
                        for (var i = 0; i < messages.length; i++)
                          _Bubble(
                            message: messages[i],
                            // 상담센터 말이 연달아 나오면 이름은 첫 말풍선 위에만
                            showName: !messages[i].mine && (i == 0 || messages[i - 1].mine),
                            // i = 서버 말풍선 번호 (답 기다리는 내 말풍선은 맨 뒤라 번호가 안 겹침)
                            onAction: ended || _busy ? null : (action) => _press(i, action),
                          ),
                        if (!state.started && !ended && _pending == null) ...[
                          _ChoiceButton(
                              label: _orderButton, onTap: () => _send(_orderButton, question: _orderQuestion)),
                          _ChoiceButton(
                              label: _generalButton, onTap: () => _run((api) => api.startGeneralChat())),
                        ],
                        if (_pending != null) const _Typing(),
                      ],
                    ),
            ),
            if (ended)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: PrimaryButton(label: '새 상담 시작', onPressed: () => _run((api) => api.newChat())),
              )
            else
              _InputBar(controller: _input, enabled: state != null && !_busy, onSend: (text) => _send(text)),
          ],
        ),
      ),
    );
  }
}

// 위쪽 "띱 상담센터" 줄 + [상담종료]
class _Header extends StatelessWidget {
  const _Header({required this.onEnd});

  final VoidCallback? onEnd; // null = 이미 종료됨 (버튼 숨김)

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
      decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: AppColors.border))),
      child: Row(
        children: [
          Container(
            width: 32,
            height: 32,
            alignment: Alignment.center,
            decoration: const BoxDecoration(color: AppColors.primary, shape: BoxShape.circle),
            child: Text('띱', style: AppText.caption.copyWith(color: Colors.white, fontWeight: FontWeight.w700)),
          ),
          const SizedBox(width: 10),
          Expanded(child: Text('띱 상담센터', style: AppText.bodyBold)),
          if (onEnd != null)
            TextButton.icon(
              onPressed: onEnd,
              icon: const Icon(Icons.headset_mic_outlined, size: 18, color: AppColors.textPrimary),
              label: Text('상담종료', style: AppText.caption.copyWith(color: AppColors.textPrimary)),
            ),
        ],
      ),
    );
  }
}

// "오후 4:38" 모양
String _timeText(DateTime t) {
  final ampm = t.hour < 12 ? '오전' : '오후';
  final hour = t.hour % 12 == 0 ? 12 : t.hour % 12;
  return '$ampm $hour:${t.minute.toString().padLeft(2, '0')}';
}

class _Bubble extends StatelessWidget {
  const _Bubble({required this.message, required this.showName, this.onAction});

  final ChatMessage message;
  final bool showName;
  final ValueChanged<ChatAction>? onAction; // null = 지금은 못 누름 (기다리는 중·상담 종료)

  @override
  Widget build(BuildContext context) {
    final mine = message.mine;
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.78),
        child: Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Column(
            crossAxisAlignment: mine ? CrossAxisAlignment.end : CrossAxisAlignment.start,
            children: [
              if (showName)
                Padding(
                  padding: const EdgeInsets.only(left: 4, bottom: 4),
                  child: Text('상담센터', style: AppText.small),
                ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: mine ? AppColors.textPrimary : AppColors.section,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Text(message.text,
                    style: AppText.body.copyWith(color: mine ? Colors.white : AppColors.textPrimary)),
              ),
              // 확인 버튼 (AI 는 제안만, 눌러야 실행). 처리된 버튼은 회색 "처리 완료"
              if (message.action case final action?)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: action.done
                      ? OutlinedButton.icon(
                          onPressed: null,
                          icon: const Icon(Icons.check, size: 16),
                          label: Text('${action.label} · 처리 완료', style: AppText.caption),
                        )
                      : FilledButton(
                          onPressed: onAction == null ? null : () => onAction!(action),
                          style: FilledButton.styleFrom(
                            backgroundColor: AppColors.primary,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                          ),
                          // 취소 버튼은 짧게 (가게·메뉴·금액은 답변과 확인 창에 나옴)
                          child: Text(action.type == ChatAction.cancelOrder ? '주문 취소하기' : action.label,
                              style: AppText.bodyBold.copyWith(color: Colors.white)),
                        ),
                ),
              // 관련 안내: 누르면 자주 묻는 질문의 그 항목이 펼쳐짐 ("내 주문 정보"는 FAQ 가 아니라 글자만)
              if (message.sources.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 4, left: 4),
                  child: Wrap(
                    spacing: 6,
                    runSpacing: 2,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text('관련 안내', style: AppText.small),
                      for (final s in message.sources)
                        s.contains(' > ')
                            ? InkWell(
                                onTap: () => Navigator.of(context).push(
                                    MaterialPageRoute(builder: (_) => FaqScreen(focusLabel: s))),
                                child: Text(s.split(' > ').last,
                                    style: AppText.small.copyWith(
                                        color: AppColors.primary, decoration: TextDecoration.underline)),
                              )
                            : Text(s, style: AppText.small),
                    ],
                  ),
                ),
              Padding(
                padding: const EdgeInsets.only(top: 2, left: 4, right: 4),
                child: Text(_timeText(message.time), style: AppText.small.copyWith(color: AppColors.textTertiary)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// 처음에만 보이는 선택 버튼 (오른쪽 정렬, 테두리)
class _ChoiceButton extends StatelessWidget {
  const _ChoiceButton({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.centerRight,
      child: Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: OutlinedButton(
          onPressed: onTap,
          style: OutlinedButton.styleFrom(
            foregroundColor: AppColors.textPrimary,
            side: const BorderSide(color: AppColors.textPrimary),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          ),
          child: Text(label, style: AppText.body),
        ),
      ),
    );
  }
}

// 답을 기다리는 동안 보여 주는 말풍선
class _Typing extends StatelessWidget {
  const _Typing();

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(color: AppColors.section, borderRadius: BorderRadius.circular(16)),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(
                width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.primary)),
            const SizedBox(width: 8),
            Text('답변을 준비하고 있어요…', style: AppText.caption),
          ],
        ),
      ),
    );
  }
}

class _InputBar extends StatelessWidget {
  const _InputBar({required this.controller, required this.enabled, required this.onSend});

  final TextEditingController controller;
  final bool enabled;
  final ValueChanged<String> onSend;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
      decoration: const BoxDecoration(border: Border(top: BorderSide(color: AppColors.border))),
      child: Row(
        children: [
          Expanded(
            child: TextField(
              controller: controller,
              enabled: enabled,
              maxLength: 300,
              minLines: 1,
              maxLines: 4,
              textInputAction: TextInputAction.send,
              onSubmitted: onSend,
              style: AppText.body,
              decoration: InputDecoration(
                hintText: '문의하실 내용을 입력해 주세요',
                hintStyle: AppText.body.copyWith(color: AppColors.textTertiary),
                counterText: '',
                filled: true,
                fillColor: AppColors.section,
                contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(20), borderSide: BorderSide.none),
              ),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.arrow_upward_rounded),
            color: AppColors.primary,
            onPressed: enabled ? () => onSend(controller.text) : null,
          ),
        ],
      ),
    );
  }
}
