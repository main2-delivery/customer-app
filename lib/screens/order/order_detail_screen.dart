import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';
import '../../state/app_scope.dart';
import '../review/review_write_screen.dart';
import 'order_tracking_screen.dart';
import 'refund_status_card.dart';

/// USR-08_주문상세
class OrderDetailScreen extends StatelessWidget {
  const OrderDetailScreen({super.key, required this.orderId});

  final int orderId;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context).app;
    return ListenableBuilder(
      listenable: app,
      builder: (context, _) {
        app.ensureOrderDetail(orderId); // 목록에는 메뉴가 없어서 상세를 한 번 받아 옴
        final order = app.orderById(orderId);
        if (order == null) return const Scaffold(body: Center(child: CircularProgressIndicator()));
        final status = order.status;
        final statusColor = status.isCanceledLike
            ? AppColors.danger
            : status == OrderStatus.delivered
                ? AppColors.success
                : AppColors.primary;

        return Scaffold(
          appBar: const SubAppBar(title: '주문 상세'),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
            children: [
              SectionBox(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: statusColor.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(status.badgeLabel, style: AppText.small.copyWith(color: statusColor, fontWeight: FontWeight.w700)),
                    ),
                    const SizedBox(height: 10),
                    Text(order.storeName, style: AppText.headline.copyWith(fontSize: 22, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 4),
                    Text('${dateTimeDot(order.createdAt)}  ·  ${order.orderNo}', style: AppText.caption),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              SectionBox(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('주문 메뉴', style: AppText.bodyBold),
                    const SizedBox(height: 12),
                    for (final item in order.items)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Row(
                          children: [
                            Expanded(child: Text('${item.menuName}  ${item.quantity}개', style: AppText.body)),
                            Text(won(item.amount), style: AppText.bodyBold),
                          ],
                        ),
                      ),
                    Text('주문 당시 가격 기준', style: AppText.small),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              SectionBox(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('배달 주소', style: AppText.bodyBold),
                    const SizedBox(height: 10),
                    Text(order.deliveryAddress, style: AppText.body),
                    const SizedBox(height: 4),
                    Text(order.deliveryAddressDetail, style: AppText.caption),
                  ],
                ),
              ),
              if (order.requestStore != null || order.requestRider != null || order.requestNote != null) ...[
                const SizedBox(height: 14),
                SectionBox(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('요청사항', style: AppText.bodyBold),
                      const SizedBox(height: 10),
                      if (order.requestStore != null) Text('가게 · ${order.requestStore}', style: AppText.body),
                      if (order.requestRider != null) Text('배달 · ${order.requestRider}', style: AppText.body),
                      if (order.requestNote != null) Text(order.requestNote!, style: AppText.body),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 14),
              CardBox(
                child: Column(
                  children: [
                    Row(
                      children: [
                        Expanded(child: Text(order.paymentLabel, style: AppText.caption)),
                        Text('일시불', style: AppText.body),
                      ],
                    ),
                    const SizedBox(height: 6),
                    AmountRow(label: '주문 금액', value: won(order.menuAmount)),
                    AmountRow(label: '배달비', value: won(order.deliveryFee)),
                    if (order.discountAmount > 0)
                      AmountRow(label: '쿠폰 할인', value: '-${won(order.discountAmount)}'),
                    AmountRow(label: '총 결제 금액', value: won(order.totalPrice), emphasize: true),
                  ],
                ),
              ),
              if (status.isCanceledLike) ...[
                const SizedBox(height: 14),
                RefundStatusCard(order: order), // 취소·거절 주문은 실제 환불 상태 (DUDU-103)
              ],
            ],
          ),
          bottomNavigationBar: _bottom(context, order),
        );
      },
    );
  }

  Widget? _bottom(BuildContext context, Order order) {
    if (order.status == OrderStatus.delivered) {
      final reviewed = AppScope.of(context).app.hasReview(order);
      return BottomCta(
        child: PrimaryButton(
          label: reviewed ? '리뷰 작성 완료' : '리뷰 쓰기',
          onPressed: reviewed
              ? null
              : () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => ReviewWriteScreen(order: order))),
        ),
      );
    }
    if (!order.status.isFinished) {
      return BottomCta(
        child: PrimaryButton(
          label: '주문 현황 보기',
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => OrderTrackingScreen(orderId: order.orderId)),
          ),
        ),
      );
    }
    return null;
  }
}
