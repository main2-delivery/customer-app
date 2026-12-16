import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';
import '../../state/app_scope.dart';
import '../order/checkout_screen.dart';
import '../store/store_detail_screen.dart';

/// USR-05_장바구니 (DUDU-47)
class CartScreen extends StatelessWidget {
  const CartScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final cart = AppScope.of(context).cart;
    return ListenableBuilder(
      listenable: cart,
      builder: (context, _) {
        final store = cart.store;
        return Scaffold(
          appBar: SubAppBar(
            title: '장바구니',
            actions: [
              if (!cart.isEmpty)
                TextButton(
                  onPressed: () => _confirmClear(context),
                  child: Text('전체 삭제', style: AppText.caption),
                ),
            ],
          ),
          body: cart.isEmpty || store == null
              ? const EmptyView(emoji: '🛒', message: '장바구니가 비어 있어요.\n맛있는 메뉴를 담아보세요.')
              : ListView(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
                  children: [
                    // 가게 카드 (누르면 가게로)
                    SectionBox(
                      padding: const EdgeInsets.all(14),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute(builder: (_) => StoreDetailScreen(store: store, timeDeal: cart.timeDeal)),
                      ),
                      child: Row(
                        children: [
                          FoodImage(emoji: store.emoji, imageUrl: store.imageUrl, width: 52, height: 52, radius: 14),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(store.storeName, style: AppText.subtitle.copyWith(fontWeight: FontWeight.w700)),
                                const SizedBox(height: 2),
                                Text('최소주문 ${won(store.minOrderAmount)}', style: AppText.caption),
                              ],
                            ),
                          ),
                          const Icon(Icons.chevron_right, color: AppColors.textTertiary),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    _MinOrderBar(
                      remaining: cart.remainingToMinOrder,
                      progress: store.minOrderAmount <= 0 ? 1 : (cart.menuAmount / store.minOrderAmount).clamp(0, 1).toDouble(),
                    ),
                    const SizedBox(height: 20),
                    const Text('담은 메뉴', style: AppText.subtitle),
                    const SizedBox(height: 10),
                    for (final item in cart.items) ...[
                      _CartItemCard(item: item),
                      const SizedBox(height: 12),
                    ],
                    // 메뉴 추가하기 (테두리만 있는 버튼)
                    Material(
                      color: AppColors.background,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                        side: const BorderSide(color: AppColors.border),
                      ),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(16),
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute(builder: (_) => StoreDetailScreen(store: store, timeDeal: cart.timeDeal)),
                        ),
                        child: SizedBox(
                          height: 50,
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              const Icon(Icons.add, size: 20, color: AppColors.primary),
                              const SizedBox(width: 4),
                              Text('메뉴 추가하기', style: AppText.bodyBold.copyWith(color: AppColors.primary)),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),
                    const Text('결제 금액', style: AppText.subtitle),
                    const SizedBox(height: 10),
                    CardBox(
                      padding: const EdgeInsets.fromLTRB(18, 12, 18, 12),
                      child: Column(
                        children: [
                          // 타임딜로 담았으면 반값 1개를 뺀 금액 (DUDU-113)
                          AmountRow(label: '주문 금액', value: won(cart.menuAmountAfterTimeDeal)),
                          AmountRow(label: '배달비', value: won(cart.deliveryFee)),
                          DeliveryFeeNote(level: cart.surgeLevel, baseFee: cart.baseDeliveryFee),
                          const SizedBox(height: 4),
                          AmountRow(label: '총 결제 예정 금액', value: won(cart.totalAmountAfterTimeDeal), emphasize: true),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text('메뉴를 더 담아도 배달비는 그대로예요', style: AppText.caption),
                  ],
                ),
          bottomNavigationBar: cart.isEmpty
              ? null
              : BottomCta(
                  caption: cart.blockReason,
                  child: PrimaryButton(
                    label: '${won(cart.totalAmountAfterTimeDeal)} 주문하기',
                    onPressed: cart.orderable
                        ? () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const CheckoutScreen()))
                        : null,
                  ),
                ),
        );
      },
    );
  }

  Future<void> _confirmClear(BuildContext context) async {
    final cart = AppScope.of(context).cart;
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('장바구니를 비울까요?', style: AppText.subtitle),
        actions: [
          TextButton(onPressed: () => Navigator.of(dialogContext).pop(false), child: const Text('취소')),
          TextButton(onPressed: () => Navigator.of(dialogContext).pop(true), child: const Text('비우기')),
        ],
      ),
    );
    if (ok == true) cart.clear();
  }
}

class _CartItemCard extends StatelessWidget {
  const _CartItemCard({required this.item});

  final CartItem item;

  @override
  Widget build(BuildContext context) {
    final cart = AppScope.of(context).cart;
    final unavailable = !item.menu.canOrder;
    final dealDiscount = cart.itemTimeDealDiscount(item); // 타임딜 반값 1개 (DUDU-113)
    return SectionBox(
      padding: const EdgeInsets.fromLTRB(14, 14, 6, 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Opacity(
            opacity: unavailable ? 0.45 : 1,
            child: FoodImage(emoji: item.menu.emoji, imageUrl: item.menu.imageUrl, width: 72, height: 72, radius: 14),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text(
                        item.menu.menuName,
                        style: AppText.subtitle.copyWith(
                          fontWeight: FontWeight.w700,
                          color: unavailable ? AppColors.textTertiary : AppColors.textPrimary,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: '삭제',
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(Icons.close, size: 20, color: AppColors.textTertiary),
                      onPressed: () => cart.remove(item.cartItemId),
                    ),
                  ],
                ),
                Text(unavailable ? '품절 · 주문할 수 없어요' : '기본 · ${item.quantity}개${dealDiscount > 0 ? ' · 타임딜 1개 반값' : ''}',
                    style: AppText.caption.copyWith(color: unavailable ? AppColors.danger : AppColors.textSecondary)),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: dealDiscount == 0
                          ? Text(won(item.itemAmount), style: AppText.price)
                          : Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                // 원래 가격은 줄 긋고, 할인된 가격을 크게
                                Text(won(item.itemAmount),
                                    style: AppText.caption.copyWith(decoration: TextDecoration.lineThrough)),
                                Text(won(item.itemAmount - dealDiscount),
                                    style: AppText.price.copyWith(color: AppColors.danger)),
                              ],
                            ),
                    ),
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: QuantityStepper(
                        value: item.quantity,
                        background: AppColors.section,
                        onChanged: (v) => cart.changeQuantity(item.cartItemId, v),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// 최소주문까지 남은 금액 막대
class _MinOrderBar extends StatelessWidget {
  const _MinOrderBar({required this.remaining, required this.progress});

  final int remaining;
  final double progress;

  @override
  Widget build(BuildContext context) {
    final done = remaining <= 0;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
      decoration: BoxDecoration(
        color: done ? AppColors.successLight : AppColors.primaryLight,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            done ? '최소주문 금액을 채웠어요' : '최소주문까지 ${won(remaining)} 남았어요',
            style: AppText.bodyBold.copyWith(color: done ? AppColors.success : AppColors.primary),
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 6,
              backgroundColor: Colors.white,
              color: done ? AppColors.success : AppColors.primary,
            ),
          ),
        ],
      ),
    );
  }
}
