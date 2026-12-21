import 'package:material_ui/material_ui.dart';

import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/chat.dart';
import '../../state/app_scope.dart';
import '../chat/chat_screen.dart';

/// 자주 묻는 질문
///
/// - 챗봇이 읽는 정책 문서와 같은 내용 (AI 가 만든 답이 아니라 정해진 글)
/// - 분류 칩 + 검색으로 거르고, 질문을 누르면 답이 펼쳐짐
/// - [focusLabel]: 채팅 답의 "관련 안내"를 눌러 들어오면 그 질문을 펼쳐서 보여 줌
class FaqScreen extends StatefulWidget {
  const FaqScreen({super.key, this.items, this.category, this.focusLabel, this.autofocusSearch = false});

  final List<FaqItem>? items; // 고객센터에서 받아 둔 목록 (없으면 여기서 불러옴)
  final String? category; // 처음 고를 분류
  final String? focusLabel; // 처음 펼칠 질문 ("쿠폰 > 쿠폰이 적용되지 않아요")
  final bool autofocusSearch;

  @override
  State<FaqScreen> createState() => _FaqScreenState();
}

class _FaqScreenState extends State<FaqScreen> {
  List<FaqItem>? _items;
  String? _category; // null = 전체
  String _query = '';
  bool _started = false;

  @override
  void initState() {
    super.initState();
    _items = widget.items;
    _category = widget.category;
    // 관련 안내로 들어왔으면 그 질문의 분류를 골라 둠
    final focus = _focusItem();
    if (focus != null) _category = focus.category;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      if (_items == null || _items!.isEmpty) _load();
    }
  }

  Future<void> _load() async {
    final api = AppScope.of(context).api;
    try {
      final items = await api.getFaq();
      if (!mounted) return;
      setState(() {
        _items = items;
        final focus = _focusItem();
        if (focus != null) _category = focus.category;
      });
    } catch (_) {
      if (mounted) setState(() => _items = const []);
    }
  }

  FaqItem? _focusItem() {
    if (widget.focusLabel == null || _items == null) return null;
    for (final item in _items!) {
      if (item.label == widget.focusLabel) return item;
    }
    return null;
  }

  List<String> get _categories => {for (final item in _items ?? const <FaqItem>[]) item.category}.toList();

  // 분류 + 검색어로 거른 목록
  List<FaqItem> get _visible {
    final q = _query.trim();
    return [
      for (final item in _items ?? const <FaqItem>[])
        if ((_category == null || item.category == _category) &&
            (q.isEmpty || item.question.contains(q) || item.answer.contains(q)))
          item,
    ];
  }

  @override
  Widget build(BuildContext context) {
    final focus = _focusItem();
    return Scaffold(
      appBar: const SubAppBar(title: '자주 묻는 질문'),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: TextField(
              autofocus: widget.autofocusSearch,
              onChanged: (v) => setState(() => _query = v),
              style: AppText.body,
              decoration: InputDecoration(
                hintText: '궁금한 점을 검색해 보세요',
                hintStyle: AppText.body.copyWith(color: AppColors.textTertiary),
                prefixIcon: const Icon(Icons.search),
                filled: true,
                fillColor: AppColors.section,
                contentPadding: const EdgeInsets.symmetric(vertical: 10),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(20), borderSide: BorderSide.none),
              ),
            ),
          ),
          SizedBox(
            height: 44,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              children: [
                for (final c in <String?>[null, ..._categories])
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(c ?? '전체'),
                      selected: _category == c,
                      onSelected: (_) => setState(() => _category = c),
                      selectedColor: AppColors.primaryLight,
                      labelStyle: AppText.caption.copyWith(
                          color: _category == c ? AppColors.primary : AppColors.textPrimary),
                      side: const BorderSide(color: AppColors.border),
                      showCheckmark: false,
                    ),
                  ),
              ],
            ),
          ),
          const Divider(height: 1, color: AppColors.border),
          Expanded(
            child: _items == null
                ? const Center(child: CircularProgressIndicator(color: AppColors.primary))
                : _visible.isEmpty
                    ? const EmptyView(emoji: '🔍', message: '찾는 질문이 없어요.\n채팅 상담으로 물어봐 주세요.')
                    : ListView.separated(
                        itemCount: _visible.length,
                        separatorBuilder: (_, _) => const Divider(height: 1, color: AppColors.border),
                        itemBuilder: (_, i) {
                          final item = _visible[i];
                          return _FaqTile(item: item, initiallyExpanded: identical(item, focus));
                        },
                      ),
          ),
        ],
      ),
    );
  }
}

class _FaqTile extends StatelessWidget {
  const _FaqTile({required this.item, required this.initiallyExpanded});

  final FaqItem item;
  final bool initiallyExpanded;

  @override
  Widget build(BuildContext context) {
    return ExpansionTile(
      initiallyExpanded: initiallyExpanded,
      tilePadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
      childrenPadding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
      expandedCrossAxisAlignment: CrossAxisAlignment.start,
      shape: const Border(),
      title: Text('[${item.category}] ${item.question}', style: AppText.bodyBold),
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(color: AppColors.section, borderRadius: BorderRadius.circular(12)),
          child: Text(item.answer, style: AppText.body),
        ),
        const SizedBox(height: 8),
        TextButton(
          onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ChatScreen())),
          child: Text('해결되지 않았나요? 채팅 상담으로 물어보기', style: AppText.caption.copyWith(color: AppColors.primary)),
        ),
      ],
    );
  }
}
