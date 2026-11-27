import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';

/// USR-09_주문취소_완료
class OrderCancelDoneScreen extends StatelessWidget {
  const OrderCancelDoneScreen({super.key, required this.order});

  final Order order;

  void _goHome(BuildContext context) => Navigator.of(context).popUntil((route) => route.isFirst);

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _goHome(context);
      },
      child: Scaffold(
        appBar: AppBar(
          leading: IconButton(icon: const Icon(Icons.arrow_back_ios_new, size: 20), onPressed: () => _goHome(context)),
          title: Text('주문 취소', style: AppText.subtitle.copyWith(color: AppColors.danger)),
        ),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
          children: [
            const Align(alignment: Alignment.centerLeft, child: StatusBadge.danger('주문 취소')),
            const SizedBox(height: 20),
            const Text('주문이 취소되었어요', style: AppText.headline),
            const SizedBox(height: 8),
            Text('다음에 더 맛있는 한 끼로 만나요.', style: AppText.body.copyWith(color: AppColors.textSecondary)),
            const SizedBox(height: 36),
            CardBox(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('환불 예정 금액', style: AppText.caption),
                  const SizedBox(height: 8),
                  Text(won(order.totalPrice), style: AppText.price.copyWith(color: AppColors.primary)),
                  const SizedBox(height: 24),
                  Text('결제 수단 · ${order.paymentLabel}', style: AppText.small.copyWith(color: AppColors.textPrimary)),
                  const SizedBox(height: 12),
                  Text('환불은 결제 수단에 따라\n영업일 기준 3~5일 걸릴 수 있어요.', style: AppText.small),
                ],
              ),
            ),
            const SizedBox(height: 24),
            Text('주문번호 ${order.orderNo}', style: AppText.small),
          ],
        ),
        bottomNavigationBar: BottomCta(child: PrimaryButton(label: '홈으로 돌아가기', onPressed: () => _goHome(context))),
      ),
    );
  }
}
