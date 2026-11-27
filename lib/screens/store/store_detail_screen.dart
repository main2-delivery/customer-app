import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/mock_data.dart';
import '../../data/models.dart';
import '../../state/app_scope.dart';
import '../cart/cart_screen.dart';
import 'menu_detail_sheet.dart';

/// USR-04_가게상세_메뉴 / 메뉴판_전체카테고리 / 가게상세_리뷰 / 가게상세_장바구니담김
class StoreDetailScreen extends StatefulWidget {
  const StoreDetailScreen({super.key, required this.store, this.initialTab = 0});

  final Store store;
  final int initialTab;

  @override
  State<StoreDetailScreen> createState() => _StoreDetailScreenState();
}

class _StoreDetailScreenState extends State<StoreDetailScreen> {
  late int _tab = widget.initialTab;
  Future<List<Menu>>? _menus;
  Future<List<Review>>? _reviews;
  final _categoryKeys = <String, GlobalKey>{};

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final api = AppScope.of(context).api;
    _menus ??= api.getMenus(widget.store.storeId);
    _reviews ??= api.getStoreReviews(widget.store.storeId);
  }

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    final cart = AppScope.of(context).cart;
    return Scaffold(
      appBar: SubAppBar(title: store.storeName),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          if (_tab == 0) ...[
            SizedBox(height: 180, child: FoodImage(emoji: store.emoji, radius: 0, grayscale: !store.isOpen)),
            Transform.translate(offset: const Offset(0, -20), child: _StoreHeader(store: store)),
          ],
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Row(
              children: [
                _TabLabel(label: '메뉴', selected: _tab == 0, onTap: () => setState(() => _tab = 0)),
                const SizedBox(width: 28),
                _TabLabel(label: '리뷰', selected: _tab == 1, onTap: () => setState(() => _tab = 1)),
              ],
            ),
          ),
          const SizedBox(height: 12),
          if (_tab == 0) _buildMenus() else _buildReviews(),
        ],
      ),
      // 이 가게 메뉴가 장바구니에 있으면 하단 바 표시
      bottomNavigationBar: ListenableBuilder(
        listenable: cart,
        builder: (context, _) {
          if (cart.isEmpty || cart.store?.storeId != store.storeId) return const SizedBox.shrink();
          return BottomCta(
            child: PrimaryButton(
              label: '${cart.totalCount}개 · ${won(cart.menuAmount)}  장바구니 보기',
              onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const CartScreen())),
            ),
          );
        },
      ),
    );
  }

  Widget _buildMenus() {
    return FutureBuilder<List<Menu>>(
      future: _menus,
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator()));
        }
        final menus = snapshot.data!;
        final groups = <String, List<Menu>>{};
        for (final m in menus) {
          groups.putIfAbsent(m.menuCategory, () => []).add(m);
        }
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // 카테고리 바로가기 (메뉴판 전체카테고리)
              Wrap(
                spacing: 4,
                children: [
                  for (final name in groups.keys)
                    TextButton(
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      onPressed: () {
                        final ctx = _categoryKeys[name]?.currentContext;
                        if (ctx != null) {
                          Scrollable.ensureVisible(ctx, duration: const Duration(milliseconds: 300));
                        }
                      },
                      child: Text(name, style: AppText.small),
                    ),
                ],
              ),
              for (final entry in groups.entries) ...[
                const SizedBox(height: 16),
                Text(
                  entry.key,
                  key: _categoryKeys.putIfAbsent(entry.key, () => GlobalKey()),
                  style: AppText.subtitle,
                ),
                const SizedBox(height: 12),
                for (final menu in entry.value) ...[
                  _MenuTile(store: widget.store, menu: menu),
                  const SizedBox(height: 12),
                ],
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _buildReviews() {
    final dist = MockData.ratingDistribution[widget.store.storeId] ?? const [0, 0, 0, 0, 0];
    final maxCount = dist.fold<int>(1, (m, v) => v > m ? v : m);
    return FutureBuilder<List<Review>>(
      future: _reviews,
      builder: (context, snapshot) {
        final reviews = snapshot.data ?? const <Review>[];
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 8),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 110,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('${widget.store.rating}', style: AppText.headline.copyWith(fontSize: 30)),
                        const SizedBox(height: 16),
                        StarRow(rating: widget.store.rating, size: 18),
                        const SizedBox(height: 6),
                        Text('리뷰 ${widget.store.reviewCount}개', style: AppText.small),
                      ],
                    ),
                  ),
                  Expanded(
                    child: Column(
                      children: [
                        for (var i = 0; i < 5; i++)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 4),
                            child: Row(
                              children: [
                                SizedBox(width: 24, child: Text('${5 - i}점', style: AppText.small.copyWith(fontSize: 10))),
                                Expanded(
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(4),
                                    child: LinearProgressIndicator(
                                      value: dist[i] / maxCount,
                                      minHeight: 5,
                                      backgroundColor: AppColors.section,
                                      color: AppColors.primary,
                                    ),
                                  ),
                                ),
                                SizedBox(
                                  width: 32,
                                  child: Text('${dist[i]}', textAlign: TextAlign.right,
                                      style: AppText.small.copyWith(fontSize: 10)),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 24),
              if (snapshot.hasData && reviews.isEmpty) const EmptyView(emoji: '📝', message: '아직 리뷰가 없어요.'),
              for (final r in reviews) ...[
                ReviewCard(review: r, showStore: false),
                const SizedBox(height: 14),
              ],
            ],
          ),
        );
      },
    );
  }
}

class _StoreHeader extends StatelessWidget {
  const _StoreHeader({required this.store});

  final Store store;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
      decoration: const BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(store.storeName, style: AppText.headline),
          const SizedBox(height: 6),
          Row(
            children: [
              const Icon(Icons.star_rounded, size: 18, color: AppColors.star),
              const SizedBox(width: 2),
              Text('${store.rating}', style: AppText.caption.copyWith(color: AppColors.textPrimary)),
              Text('  (리뷰 ${store.reviewCount}개) ›', style: AppText.caption),
              const Spacer(),
              Text(store.statusLabel,
                  style: AppText.caption.copyWith(color: store.isOpen ? AppColors.success : AppColors.textSecondary)),
            ],
          ),
          const SizedBox(height: 18),
          CardBox(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('최소주문 ${won(store.minOrderAmount)}     배달비 ${won(store.deliveryFee)}',
                    style: AppText.caption.copyWith(color: AppColors.textPrimary)),
                const SizedBox(height: 10),
                Text('영업시간 ${store.openTime}~${store.closeTime}  ·  ${distance(store.distanceM)}', style: AppText.caption),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _TabLabel extends StatelessWidget {
  const _TabLabel({required this.label, required this.selected, required this.onTap});

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: selected ? AppColors.primary : Colors.transparent, width: 2)),
        ),
        child: Text(
          label,
          style: AppText.bodyBold.copyWith(color: selected ? AppColors.primary : AppColors.textSecondary),
        ),
      ),
    );
  }
}

class _MenuTile extends StatelessWidget {
  const _MenuTile({required this.store, required this.menu});

  final Store store;
  final Menu menu;

  @override
  Widget build(BuildContext context) {
    final disabled = !menu.canOrder;
    final textColor = disabled ? AppColors.textTertiary : AppColors.textPrimary;
    return CardBox(
      onTap: disabled ? null : () => showMenuDetailSheet(context, store: store, menu: menu),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(menu.menuName, style: AppText.subtitle.copyWith(color: textColor)),
                if (menu.description != null) ...[
                  const SizedBox(height: 6),
                  Text(
                    menu.description!.replaceAll('\n', ' '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.small.copyWith(color: disabled ? AppColors.textTertiary : AppColors.textSecondary),
                  ),
                ],
                const SizedBox(height: 14),
                Text(menu.price == null ? '가격 문의' : won(menu.price!), style: AppText.price.copyWith(color: textColor)),
              ],
            ),
          ),
          const SizedBox(width: 12),
          if (disabled)
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(menu.isSoldOut ? '품절' : '준비 중', style: AppText.small.copyWith(color: AppColors.danger)),
                const SizedBox(height: 24),
                Text('담기 불가', style: AppText.small),
              ],
            )
          else
            FoodImage(emoji: menu.emoji, width: 76, height: 76),
        ],
      ),
    );
  }
}

/// 리뷰 카드 (가게 상세 리뷰 탭 · 내가 쓴 리뷰 공통)
class ReviewCard extends StatelessWidget {
  const ReviewCard({super.key, required this.review, this.showStore = true});

  final Review review;
  final bool showStore;

  @override
  Widget build(BuildContext context) {
    return SectionBox(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text(showStore ? review.storeName : review.nickname, style: AppText.bodyBold)),
              Text(dateDot(review.createdAt), style: AppText.small),
            ],
          ),
          const SizedBox(height: 10),
          StarRow(rating: review.rating, size: 18),
          const SizedBox(height: 10),
          Text('주문 메뉴 · ${review.menuSummary}', style: AppText.small),
          const SizedBox(height: 12),
          Text(review.body, style: AppText.body),
          if (review.reply != null) ...[
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: AppColors.background, borderRadius: BorderRadius.circular(12)),
              child: Text('사장님 답글  ${review.reply}', style: AppText.caption),
            ),
          ],
        ],
      ),
    );
  }
}
