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
                    InkWell(
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute(builder: (_) => StoreDetailScreen(store: store)),
                      ),
                      child: Text(store.storeName, style: AppText.title),
                    ),
                    const SizedBox(height: 6),
                    Text('최소주문 ${won(store.minOrderAmount)}', style: AppText.caption),
                    const SizedBox(height: 24),
                    for (final item in cart.items) ...[
                      _CartItemCard(item: item),
                      const SizedBox(height: 12),
                    ],
                    TextButton.icon(
                      onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute(builder: (_) => StoreDetailScreen(store: store)),
                      ),
                      icon: const Icon(Icons.add, size: 18, color: AppColors.textSecondary),
                      label: Text('메뉴 추가하기', style: AppText.caption),
                    ),
                    const SizedBox(height: 16),
                    CardBox(
                      padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
                      child: Column(
                        children: [
                          AmountRow(label: '주문 금액', value: won(cart.menuAmount)),
                          AmountRow(label: '배달비', value: won(cart.deliveryFee)),
                          DeliveryFeeNote(level: cart.surgeLevel, baseFee: cart.baseDeliveryFee),
                          const SizedBox(height: 4),
                          AmountRow(label: '총 결제 예정 금액', value: won(cart.totalAmount), emphasize: true),
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),
                    if (!cart.meetsMinOrder)
                      Text(
                        '최소 주문 금액까지 ${won(cart.remainingToMinOrder)} 남았어요',
                        style: AppText.caption.copyWith(color: AppColors.primary),
                      )
                    else
                      Text('메뉴를 더 담아도 배달비는 그대로예요', style: AppText.caption),
                  ],
                ),
          bottomNavigationBar: cart.isEmpty
              ? null
              : BottomCta(
                  caption: cart.blockReason,
                  child: PrimaryButton(
                    label: '${won(cart.totalAmount)} 주문하기',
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
    return SectionBox(
      padding: const EdgeInsets.fromLTRB(16, 16, 8, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  item.menu.menuName,
                  style: AppText.subtitle.copyWith(color: unavailable ? AppColors.textTertiary : AppColors.textPrimary),
                ),
              ),
              IconButton(
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.close, size: 20, color: AppColors.textSecondary),
                onPressed: () => cart.remove(item.cartItemId),
              ),
            ],
          ),
          Text(unavailable ? '품절 · 주문할 수 없어요' : '기본 · ${item.quantity}개',
              style: AppText.small.copyWith(color: unavailable ? AppColors.danger : AppColors.textSecondary)),
          const SizedBox(height: 10),
          Text(won(item.itemAmount), style: AppText.price),
          const SizedBox(height: 8),
          QuantityStepper(
            value: item.quantity,
            background: Colors.transparent,
            onChanged: (v) => cart.changeQuantity(item.cartItemId, v),
          ),
        ],
      ),
    );
  }
}
