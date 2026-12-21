import 'package:material_ui/material_ui.dart';

import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/chat.dart';
import '../../state/app_scope.dart';
import '../chat/chat_screen.dart';
import 'faq_screen.dart';

/// 고객센터 (마이 → 고객센터)
///
/// - 위: 검색창 + 자주 묻는 질문 분류 칩 (누르면 FAQ 화면)
/// - 아래: 채팅 상담(일부 AI 안내) · 전화 상담
/// - FAQ 는 서버에서 한 번 받아 FAQ 화면에 그대로 넘김
class SupportScreen extends StatefulWidget {
  const SupportScreen({super.key});

  @override
  State<SupportScreen> createState() => _SupportScreenState();
}

class _SupportScreenState extends State<SupportScreen> {
  List<FaqItem>? _faq; // null = 아직 불러오는 중
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      _load();
    }
  }

  Future<void> _load() async {
    final api = AppScope.of(context).api;
    try {
      final items = await api.getFaq();
      if (mounted) setState(() => _faq = items);
    } catch (_) {
      if (mounted) setState(() => _faq = const []);
    }
  }

  // 문서 순서 그대로 분류 이름만 (중복 없이)
  List<String> get _categories => {for (final item in _faq ?? const <FaqItem>[]) item.category}.toList();

  void _openFaq({String? category, bool search = false}) {
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => FaqScreen(items: _faq, category: category, autofocusSearch: search),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final nickname = AppScope.of(context).app.user?.nickname ?? '고객';
    return Scaffold(
      appBar: const SubAppBar(title: '고객센터'),
      body: ListView(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
            child: Text('$nickname님\n무엇을 도와드릴까요?', style: AppText.title),
          ),
          // 검색창 (누르면 FAQ 화면에서 바로 입력)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
            child: InkWell(
              borderRadius: BorderRadius.circular(24),
              onTap: () => _openFaq(search: true),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
                decoration: BoxDecoration(
                  border: Border.all(color: AppColors.textPrimary, width: 1.2),
                  borderRadius: BorderRadius.circular(24),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text('궁금한 점을 검색해 보세요',
                          style: AppText.body.copyWith(color: AppColors.textTertiary)),
                    ),
                    const Icon(Icons.search, color: AppColors.textPrimary),
                  ],
                ),
              ),
            ),
          ),
          ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 20),
            title: Text('자주 묻는 질문', style: AppText.subtitle),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => _openFaq(),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            child: _faq == null
                ? const Center(child: CircularProgressIndicator(color: AppColors.primary))
                : _faq!.isEmpty
                    ? Text('자주 묻는 질문을 불러오지 못했어요.', style: AppText.caption)
                    : Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final c in _categories)
                            ActionChip(
                              label: Text(c, style: AppText.caption.copyWith(color: AppColors.textPrimary)),
                              backgroundColor: AppColors.section,
                              side: const BorderSide(color: AppColors.border),
                              shape: const StadiumBorder(),
                              onPressed: () => _openFaq(category: c),
                            ),
                        ],
                      ),
          ),
          Container(height: 10, color: AppColors.section),
          ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
            title: Row(
              children: [
                Text('채팅 상담', style: AppText.subtitle),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(color: AppColors.primaryLight, borderRadius: BorderRadius.circular(6)),
                  child: Text('AI 안내', style: AppText.small.copyWith(color: AppColors.primary)),
                ),
              ],
            ),
            subtitle: Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text('주문 상태·취소·환불·쿠폰 문의는 바로 안내해 드려요', style: AppText.caption),
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ChatScreen())),
          ),
          const Divider(height: 1, color: AppColors.border),
          ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
            title: Text('전화 상담', style: AppText.subtitle),
            subtitle: Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text('1588-0000 · 평일 09:00~18:00', style: AppText.caption),
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => showToast(context, '고객센터 1588-0000 (평일 09:00~18:00)'),
          ),
        ],
      ),
    );
  }
}
