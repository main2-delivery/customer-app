import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';
import '../../state/app_scope.dart';
import 'store_detail_screen.dart';

/// 가게 카드 (홈·검색·찜 공통)
class StoreCard extends StatelessWidget {
  const StoreCard({super.key, required this.store, this.showFavorite = false});

  final Store store;
  final bool showFavorite;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context).app;
    return CardBox(
      padding: const EdgeInsets.all(14),
      onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => StoreDetailScreen(store: store))),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Stack(
            children: [
              AspectRatio(
                aspectRatio: 16 / 11,
                child: FoodImage(emoji: store.emoji, imageUrl: store.imageUrl, grayscale: !store.isOpen),
              ),
              Positioned(
                top: 10,
                right: 10,
                child: store.isOpen ? StatusBadge.success(store.statusLabel) : StatusBadge.neutral(store.statusLabel),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(child: Text(store.storeName, style: AppText.subtitle)),
              if (showFavorite)
                ListenableBuilder(
                  listenable: app,
                  builder: (context, _) => IconButton(
                    visualDensity: VisualDensity.compact,
                    icon: Icon(
                      app.isFavorite(store.storeId) ? Icons.favorite : Icons.favorite_border,
                      color: app.isFavorite(store.storeId) ? AppColors.primary : AppColors.textTertiary,
                    ),
                    onPressed: () => app.toggleFavorite(store),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              const Icon(Icons.star_rounded, size: 16, color: AppColors.star),
              const SizedBox(width: 2),
              Text('${store.rating}', style: AppText.caption.copyWith(color: AppColors.textPrimary)),
              Text(' (${store.reviewCount})  ·  ${distance(store.distanceM)}', style: AppText.caption),
            ],
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              Flexible(
                child: Text('배달비 ${won(store.deliveryFee)}  ·  최소주문 ${won(store.minOrderAmount)}',
                    style: AppText.caption),
              ),
              if (store.surgeLevel != 'NORMAL') ...[
                const SizedBox(width: 6),
                DeliveryFeeBadge(level: store.surgeLevel),
              ],
            ],
          ),
          if (store.firstOrderFree) ...[
            const SizedBox(height: 8),
            const StatusBadge.primary('첫 주문 배달비 무료'),
          ],
        ],
      ),
    );
  }
}
