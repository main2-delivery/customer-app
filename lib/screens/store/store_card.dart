import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';
import '../../state/app_scope.dart';
import 'store_detail_screen.dart';

/// 가게 카드 (홈·검색·찜 공통) — 리디자인 시안 A: 위쪽 큰 사진 + 아래 정보
class StoreCard extends StatelessWidget {
  const StoreCard({super.key, required this.store, this.showFavorite = false, this.timeDeal});

  final Store store;
  final bool showFavorite;
  final TimeDeal? timeDeal; // 타임딜 가게 목록에서 넘김 → 가게 상세에서 반값 표시 (DUDU-113)

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context).app;
    const radius = 20.0;
    return Container(
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(radius),
        boxShadow: cardShadow,
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(radius),
          onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => StoreDetailScreen(store: store, timeDeal: timeDeal))),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // 사진 (카드 위쪽 모서리만 둥글게)
              ClipRRect(
                borderRadius: const BorderRadius.vertical(top: Radius.circular(radius)),
                child: Stack(
                  children: [
                    AspectRatio(
                      aspectRatio: 16 / 9,
                      child: FoodImage(emoji: store.emoji, imageUrl: store.imageUrl, grayscale: !store.isOpen, radius: 0),
                    ),
                    if (store.firstOrderFree)
                      const Positioned(top: 12, left: 12, child: _PhotoTag('첫 주문 배달비 무료')),
                    Positioned(
                      top: 12,
                      right: 12,
                      child: store.isOpen ? StatusBadge.success(store.statusLabel) : StatusBadge.neutral(store.statusLabel),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 8, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            store.storeName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppText.subtitle.copyWith(fontWeight: FontWeight.w700),
                          ),
                        ),
                        const Icon(Icons.star_rounded, size: 17, color: AppColors.star),
                        const SizedBox(width: 2),
                        Text('${store.rating}', style: AppText.bodyBold),
                        Text(' (${store.reviewCount})', style: AppText.caption),
                        if (showFavorite)
                          ListenableBuilder(
                            listenable: app,
                            builder: (context, _) => IconButton(
                              tooltip: '찜',
                              visualDensity: VisualDensity.compact,
                              icon: Icon(
                                app.isFavorite(store.storeId) ? Icons.favorite : Icons.favorite_border,
                                color: app.isFavorite(store.storeId) ? AppColors.primary : AppColors.textTertiary,
                              ),
                              onPressed: () => app.toggleFavorite(store),
                            ),
                          )
                        else
                          const SizedBox(width: 8),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: Wrap(
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 6,
                        runSpacing: 4,
                        children: [
                          Text(
                            '${distance(store.distanceM)} · 배달비 ${won(store.deliveryFee)} · 최소 ${won(store.minOrderAmount)}',
                            style: AppText.caption,
                          ),
                          if (store.surgeLevel != 'NORMAL') DeliveryFeeBadge(level: store.surgeLevel),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 사진 왼쪽 위 흰 태그 (주황 글자)
class _PhotoTag extends StatelessWidget {
  const _PhotoTag(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(10)),
      child: Text(text, style: AppText.caption.copyWith(color: AppColors.primary, fontWeight: FontWeight.w700)),
    );
  }
}
