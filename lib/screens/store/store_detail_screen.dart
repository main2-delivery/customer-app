import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';
import '../../state/app_scope.dart';
import '../cart/cart_screen.dart';
import '../voice/voice_order_sheet.dart';
import 'menu_detail_sheet.dart';

/// USR-04_가게상세_메뉴 / 가게상세_리뷰 / 가게상세_장바구니담김
class StoreDetailScreen extends StatefulWidget {
  const StoreDetailScreen({super.key, required this.store, this.initialTab = 0, this.timeDeal});

  final Store store;
  final int initialTab;
  final TimeDeal? timeDeal; // 타임딜 화면으로 들어왔을 때만 (DUDU-113)

  @override
  State<StoreDetailScreen> createState() => _StoreDetailScreenState();
}

class _StoreDetailScreenState extends State<StoreDetailScreen> {
  late int _tab = widget.initialTab;
  late Store _store = widget.store;
  Future<List<Menu>>? _menus;
  Future<List<Review>>? _reviews;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    final api = AppScope.of(context).api;
    _menus = api.getMenus(widget.store.storeId);
    _reviews = api.getStoreReviews(widget.store.storeId);
    _loadStore();
  }

  // 가게 상세 API로 영업시간·평점 최신값을 받아옴 (목록에서 넘어온 값에는 영업시간이 없음)
  Future<void> _loadStore() async {
    final api = AppScope.of(context).api;
    try {
      final store = await api.getStore(widget.store.storeId);
      if (mounted) setState(() => _store = store);
    } catch (_) {
      // 실패하면 목록에서 받은 값을 그대로 보여줌
    }
  }

  void _reloadMenus() {
    setState(() {
      _menus = AppScope.of(context).api.getMenus(widget.store.storeId); // 블록으로: 화살표면 Future를 돌려줘서 에러
    });
  }

  @override
  Widget build(BuildContext context) {
    final store = _store;
    final cart = AppScope.of(context).cart;
    return Scaffold(
      backgroundColor: AppColors.warmBackground,
      appBar: SubAppBar(
        title: store.storeName,
        actions: [
          // 이 가게 메뉴를 말로 담기 (음성 주문)
          IconButton(
            tooltip: '띠비에게 말로 주문하기',
            icon: const Icon(Icons.mic_none, color: AppColors.textSecondary),
            onPressed: () => showVoiceOrderSheet(context, store: store),
          ),
          // 찜 하트 (DUDU-76, 서버 저장)
          ListenableBuilder(
            listenable: AppScope.of(context).app,
            builder: (context, _) {
              final app = AppScope.of(context).app;
              final liked = app.isFavorite(store.storeId);
              return IconButton(
                tooltip: liked ? '찜 해제' : '찜하기',
                icon: Icon(liked ? Icons.favorite : Icons.favorite_border,
                    color: liked ? AppColors.primary : AppColors.textSecondary),
                onPressed: () => app.toggleFavorite(store),
              );
            },
          ),
        ],
      ),
      body: CustomScrollView(
        slivers: [
          if (_tab == 0) ...[
            // 사진 + 가게 카드를 한 덩어리로 (따로 두면 스크롤 목록이 사진을 카드 위에 그려서 가게 이름이 가려짐)
            SliverToBoxAdapter(
              child: Column(
                children: [
                  SizedBox(height: 220, child: FoodImage(emoji: store.emoji, imageUrl: store.imageUrl, radius: 0, grayscale: !store.isOpen)),
                  Transform.translate(offset: const Offset(0, -40), child: _StoreHeader(store: store)),
                ],
              ),
            ),
          ],
          if (_tab == 1) const SliverToBoxAdapter(child: SizedBox(height: 16)),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(color: AppColors.border.withValues(alpha: 0.6), borderRadius: BorderRadius.circular(14)),
                child: Row(
                  children: [
                    _TabLabel(label: '메뉴', selected: _tab == 0, onTap: () => setState(() => _tab = 0)),
                    _TabLabel(label: '리뷰 ${store.reviewCount}', selected: _tab == 1, onTap: () => setState(() => _tab = 1)),
                  ],
                ),
              ),
            ),
          ),
          const SliverToBoxAdapter(child: SizedBox(height: 8)),
          if (_tab == 0) ...[
            if (!store.isOpen) SliverToBoxAdapter(child: _ClosedNotice(store: store)),
            _buildMenus(store),
          ] else
            SliverToBoxAdapter(child: _buildReviews(store)),
          const SliverToBoxAdapter(child: SizedBox(height: 24)),
        ],
      ),
      // 이 가게 메뉴가 장바구니에 있으면 하단 바 표시
      bottomNavigationBar: ListenableBuilder(
        listenable: cart,
        builder: (context, _) {
          if (cart.isEmpty || cart.store?.storeId != store.storeId) return const SizedBox.shrink();
          return BottomCta(
            child: PrimaryButton(
              label: '${cart.totalCount}개 · ${won(cart.menuAmountAfterTimeDeal)}  장바구니 보기',
              onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const CartScreen())),
            ),
          );
        },
      ),
    );
  }

  // 메뉴판: 화면에 보이는 줄만 그리는 리스트 (메뉴 100개 이상 대비)
  Widget _buildMenus(Store store) {
    return FutureBuilder<List<Menu>>(
      future: _menus,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return SliverToBoxAdapter(
            child: _MessageView(message: '메뉴를 불러오지 못했어요.', onRetry: _reloadMenus),
          );
        }
        if (!snapshot.hasData) {
          return const SliverToBoxAdapter(
            child: Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator())),
          );
        }
        final menus = snapshot.data!;
        if (menus.isEmpty) {
          return const SliverToBoxAdapter(child: EmptyView(emoji: '🍽️', message: '등록된 메뉴가 없어요.'));
        }

        // 대표 메뉴 → 나머지 순서로, 제목(String)과 메뉴(Menu)를 한 줄씩 펼침
        final rows = <Object>[];
        final reps = menus.where((m) => m.isRepresentative).toList();
        final others = menus.where((m) => !m.isRepresentative).toList();
        if (reps.isNotEmpty) {
          rows.add('대표 메뉴');
          rows.addAll(reps);
        }
        if (others.isNotEmpty) {
          rows.add('메뉴');
          rows.addAll(others);
        }

        return SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          sliver: SliverList.builder(
            itemCount: rows.length,
            itemBuilder: (context, index) {
              final row = rows[index];
              if (row is String) {
                return Padding(
                  padding: const EdgeInsets.only(top: 16, bottom: 12),
                  child: Text(row, style: AppText.title.copyWith(fontSize: 19)),
                );
              }
              return Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: _MenuTile(store: store, menu: row as Menu, timeDeal: widget.timeDeal),
              );
            },
          ),
        );
      },
    );
  }

  // 리뷰 탭: 평균·개수는 가게 상세 값, 별점 분포는 받은 리뷰로 계산 (리뷰 API는 DUDU-28)
  Widget _buildReviews(Store store) {
    return FutureBuilder<List<Review>>(
      future: _reviews,
      builder: (context, snapshot) {
        final reviews = snapshot.data ?? const <Review>[];
        final dist = List<int>.filled(5, 0);
        for (final r in reviews) {
          if (r.rating <= 0) continue; // 별점 없는 수집 리뷰는 분포에서 뺌
          var star = r.rating.round();
          if (star < 1) star = 1;
          if (star > 5) star = 5;
          dist[5 - star]++;
        }
        final maxCount = dist.fold<int>(1, (m, v) => v > m ? v : m);

        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: AppColors.background,
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: cardShadow,
                ),
                child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  SizedBox(
                    width: 110,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('${store.rating}', style: AppText.headline.copyWith(fontSize: 34, fontWeight: FontWeight.w800)),
                        const SizedBox(height: 8),
                        StarRow(rating: store.rating, size: 18),
                        const SizedBox(height: 6),
                        Text('리뷰 ${store.reviewCount}개', style: AppText.caption),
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
                                SizedBox(width: 30, child: Text('${5 - i}점', style: AppText.small)),
                                Expanded(
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(4),
                                    child: LinearProgressIndicator(
                                      value: dist[i] / maxCount,
                                      minHeight: 7,
                                      backgroundColor: AppColors.section,
                                      color: AppColors.primary,
                                    ),
                                  ),
                                ),
                                SizedBox(
                                  width: 32,
                                  child: Text('${dist[i]}', textAlign: TextAlign.right, style: AppText.small),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
              ),
              const SizedBox(height: 20),
              if (snapshot.hasError) const EmptyView(emoji: '⚠️', message: '리뷰를 불러오지 못했어요.'),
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
    final hours = store.openTime.isEmpty ? '정보 없음' : '${store.openTime}~${store.closeTime}';
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 20),
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 18),
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(22),
        boxShadow: cardShadowStrong,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: Text(store.storeName, style: AppText.headline.copyWith(fontSize: 22, fontWeight: FontWeight.w800))),
              const SizedBox(width: 8),
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: store.isOpen ? StatusBadge.success(store.statusLabel) : StatusBadge.neutral(store.statusLabel),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              const Icon(Icons.star_rounded, size: 18, color: AppColors.star),
              const SizedBox(width: 2),
              Text('${store.rating}', style: AppText.bodyBold),
              Text('  리뷰 ${store.reviewCount}개', style: AppText.caption),
              if (store.distanceM > 0) Text('  ·  ${distance(store.distanceM)}', style: AppText.caption),
            ],
          ),
          const SizedBox(height: 16),
          // 정보 4칸 (2 x 2)
          Row(
            children: [
              Expanded(child: _InfoCell(label: '최소주문', value: won(store.minOrderAmount))),
              const SizedBox(width: 8),
              Expanded(
                child: _InfoCell(
                  label: '배달비',
                  value: won(store.deliveryFee),
                  badge: store.surgeLevel != 'NORMAL' ? DeliveryFeeBadge(level: store.surgeLevel) : null,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(child: _InfoCell(label: '영업시간', value: hours)),
              const SizedBox(width: 8),
              const Expanded(child: _InfoCell(label: '배달', value: '로봇 배달')),
            ],
          ),
          if (store.firstOrderFree) ...[
            const SizedBox(height: 12),
            const StatusBadge.primary('첫 주문 배달비 무료'),
          ],
        ],
      ),
    );
  }
}

/// 가게 정보 한 칸 (회색 바탕, 위 작은 글자 / 아래 값)
class _InfoCell extends StatelessWidget {
  const _InfoCell({required this.label, required this.value, this.badge});

  final String label;
  final String value;
  final Widget? badge;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(color: AppColors.section, borderRadius: BorderRadius.circular(12)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: AppText.small),
          const SizedBox(height: 2),
          Row(
            children: [
              Flexible(child: Text(value, style: AppText.bodyBold, overflow: TextOverflow.ellipsis)),
              if (badge != null) ...[const SizedBox(width: 4), badge!],
            ],
          ),
        ],
      ),
    );
  }
}

// 영업 중이 아닐 때 메뉴판 위에 띄우는 안내
class _ClosedNotice extends StatelessWidget {
  const _ClosedNotice({required this.store});

  final Store store;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(20, 0, 20, 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: AppColors.background, borderRadius: BorderRadius.circular(14), border: Border.all(color: AppColors.border)),
      child: Text('현재 ${store.statusLabel} · 지금은 메뉴를 담을 수 없어요', style: AppText.caption),
    );
  }
}

// 오류 문구 + 다시 시도 버튼
class _MessageView extends StatelessWidget {
  const _MessageView({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(40),
      child: Column(
        children: [
          Text(message, style: AppText.caption),
          const SizedBox(height: 8),
          TextButton(onPressed: onRetry, child: const Text('다시 시도')),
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
    return Expanded(
      child: Material(
        color: selected ? AppColors.background : Colors.transparent,
        borderRadius: BorderRadius.circular(11),
        child: InkWell(
          borderRadius: BorderRadius.circular(11),
          onTap: onTap,
          child: Container(
            height: 42,
            alignment: Alignment.center,
            child: Text(
              label,
              style: AppText.bodyBold.copyWith(
                color: selected ? AppColors.textPrimary : AppColors.textSecondary,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _MenuTile extends StatelessWidget {
  const _MenuTile({required this.store, required this.menu, this.timeDeal});

  final Store store;
  final Menu menu;
  final TimeDeal? timeDeal;

  @override
  Widget build(BuildContext context) {
    // 품절·가격 없음·영업 중 아님이면 담기 불가
    final disabled = !menu.canOrder || !store.isOpen;
    final reason = menu.isSoldOut
        ? '품절'
        : !store.isOpen
            ? store.statusLabel
            : '가격 문의';
    final textColor = disabled ? AppColors.textTertiary : AppColors.textPrimary;
    return Container(
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(18),
        boxShadow: cardShadow,
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: disabled ? null : () => showMenuDetailSheet(context, store: store, menu: menu, timeDeal: timeDeal),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // 타임딜 대상 메뉴 표시 (DUDU-113)
                      if (!disabled && timeDeal != null && timeDeal!.matchesMenu(menu)) ...[
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                          decoration: BoxDecoration(color: AppColors.dangerLight, borderRadius: BorderRadius.circular(8)),
                          child: Text('타임딜 ${timeDeal!.discountPercent}%', style: AppText.small.copyWith(color: AppColors.danger, fontWeight: FontWeight.w700)),
                        ),
                        const SizedBox(height: 6),
                      ],
                      if (menu.isRepresentative) ...[
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                          decoration: BoxDecoration(color: AppColors.primaryLight, borderRadius: BorderRadius.circular(8)),
                          child: Text('대표', style: AppText.small.copyWith(color: AppColors.primary, fontWeight: FontWeight.w700)),
                        ),
                        const SizedBox(height: 6),
                      ],
                      Text(menu.menuName, style: AppText.subtitle.copyWith(color: textColor, fontWeight: FontWeight.w700)),
                      if (menu.description != null && menu.description!.trim().isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          menu.description!.replaceAll('\n', ' '),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: AppText.caption.copyWith(color: disabled ? AppColors.textTertiary : AppColors.textSecondary),
                        ),
                      ],
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Text(menu.price == null ? '가격 문의' : won(menu.price!), style: AppText.price.copyWith(color: textColor)),
                          // 타임딜 메뉴는 반값 가격도 같이 (1개만)
                          if (!disabled && timeDeal != null && timeDeal!.matchesMenu(menu)) ...[
                            const SizedBox(width: 8),
                            Text('→ ${won(menu.price! - timeDeal!.discountOf(menu.price!))}',
                                style: AppText.price.copyWith(color: AppColors.danger)),
                          ],
                          if (disabled) ...[
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                              decoration: BoxDecoration(color: AppColors.dangerLight, borderRadius: BorderRadius.circular(8)),
                              child: Text('$reason · 담기 불가', style: AppText.small.copyWith(color: AppColors.danger, fontWeight: FontWeight.w600)),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Opacity(
                  opacity: disabled ? 0.45 : 1,
                  child: FoodImage(emoji: menu.emoji, imageUrl: menu.imageUrl, width: 88, height: 88, radius: 14),
                ),
              ],
            ),
          ),
        ),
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
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(color: AppColors.background, borderRadius: BorderRadius.circular(18), boxShadow: cardShadow),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text(showStore ? review.storeName : review.nickname, style: AppText.bodyBold)),
              Text(dateDot(review.createdAt), style: AppText.small),
            ],
          ),
          // 별점 없는 수집(네이버) 리뷰는 별 대신 안 보여 줌
          if (review.rating > 0) ...[
            const SizedBox(height: 10),
            StarRow(rating: review.rating, size: 18),
          ],
          if (review.menuSummary.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text('주문 메뉴 · ${review.menuSummary}', style: AppText.caption),
          ],
          const SizedBox(height: 12),
          Text(review.body, style: AppText.body),
          if (review.reply != null) ...[
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: AppColors.section, borderRadius: BorderRadius.circular(12)),
              child: Text('사장님 답글  ${review.reply}', style: AppText.caption),
            ),
          ],
        ],
      ),
    );
  }
}