import 'package:material_ui/material_ui.dart';

import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';
import '../../state/app_scope.dart';
import '../address/address_sheet.dart';
import '../main_shell.dart';
import '../store/store_card.dart';

/// USR-03_홈
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  String _sort = 'distance';
  late Future<List<Store>> _stores;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _load();
  }

  void _load() {
    _stores = AppScope.of(context).api.getStores(sort: _sort);
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context).app;
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          children: [
            // 주소 선택
            ListenableBuilder(
              listenable: app,
              builder: (context, _) {
                final address = app.defaultAddress;
                return InkWell(
                  onTap: () => showAddressSheet(context),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Row(
                      children: [
                        Flexible(
                          child: Text(
                            address == null ? '배달 주소를 설정해주세요' : '${address.label}  ·  ${_short(address.address)}',
                            style: AppText.subtitle,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const Icon(Icons.keyboard_arrow_down, size: 22),
                      ],
                    ),
                  ),
                );
              },
            ),
            const SizedBox(height: 12),
            // 검색창 → 검색 탭으로
            SectionBox(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              onTap: () => MainShell.switchTab(context, 1),
              child: Row(
                children: [
                  const Icon(Icons.search, size: 20, color: AppColors.textSecondary),
                  const SizedBox(width: 8),
                  Text('오늘은 어떤 메뉴가 당기세요?', style: AppText.body.copyWith(color: AppColors.textTertiary)),
                ],
              ),
            ),
            const SizedBox(height: 20),
            // 카테고리 4 x 2
            GridView.count(
              crossAxisCount: 4,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 12,
              childAspectRatio: 0.9,
              children: [
                for (final c in app.categories.take(8))
                  InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () => MainShell.switchTab(context, 1, categoryId: c.categoryId),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Container(
                          width: 52,
                          height: 52,
                          alignment: Alignment.center,
                          decoration: const BoxDecoration(color: AppColors.primaryLight, shape: BoxShape.circle),
                          child: Text(c.emoji, style: const TextStyle(fontSize: 26)),
                        ),
                        const SizedBox(height: 6),
                        Text(c.name, style: AppText.small.copyWith(color: AppColors.textPrimary)),
                      ],
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            const _Banner(),
            const SizedBox(height: 24),
            Row(
              children: [
                const Expanded(child: Text('우리 동네 맛집', style: AppText.title)),
                PopupMenuButton<String>(
                  initialValue: _sort,
                  onSelected: (v) => setState(() {
                    _sort = v;
                    _load();
                  }),
                  itemBuilder: (_) => const [
                    PopupMenuItem(value: 'distance', child: Text('거리순')),
                    PopupMenuItem(value: 'rating', child: Text('별점순')),
                  ],
                  child: Row(
                    children: [
                      Text(_sort == 'distance' ? '거리순' : '별점순', style: AppText.caption),
                      const Icon(Icons.keyboard_arrow_down, size: 18, color: AppColors.textSecondary),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            FutureBuilder<List<Store>>(
              future: _stores,
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  // 예: 기본 배달 주소가 없으면 서버가 가게 목록을 줄 수 없음
                  return Padding(
                    padding: const EdgeInsets.all(32),
                    child: Column(
                      children: [
                        Text('${snapshot.error}', style: AppText.caption, textAlign: TextAlign.center),
                        const SizedBox(height: 8),
                        TextButton(onPressed: () => setState(_load), child: const Text('다시 시도')),
                      ],
                    ),
                  );
                }
                if (!snapshot.hasData) {
                  return const Padding(
                    padding: EdgeInsets.all(40),
                    child: Center(child: CircularProgressIndicator()),
                  );
                }
                return Column(
                  children: [
                    for (final s in snapshot.data!) ...[
                      StoreCard(store: s, showFavorite: true),
                      const SizedBox(height: 16),
                    ],
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  /// "서울 마포구 월드컵북로 21" → "월드컵북로 21"
  String _short(String address) {
    final parts = address.split(' ');
    return parts.length > 2 ? parts.sublist(parts.length - 2).join(' ') : address;
  }
}

class _Banner extends StatelessWidget {
  const _Banner();

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 84,
      padding: const EdgeInsets.only(left: 18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        gradient: const LinearGradient(colors: [Color(0xFFFF6B35), Color(0xFFFF8F57)]),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('맛있는 첫 만남', style: AppText.small.copyWith(color: Colors.white)),
                const SizedBox(height: 2),
                Text('첫 주문 배달비 0원', style: AppText.title.copyWith(color: Colors.white)),
              ],
            ),
          ),
          const Padding(
            padding: EdgeInsets.all(8),
            child: FoodImage(emoji: '🍛', width: 80, height: 68, radius: 40),
          ),
        ],
      ),
    );
  }
}
