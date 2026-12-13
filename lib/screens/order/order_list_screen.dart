import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';
import '../../state/app_scope.dart';
import '../review/review_write_screen.dart';
import 'order_detail_screen.dart';
import 'order_tracking_screen.dart';

/// USR-08_주문내역 / USR-08_주문내역_리뷰작성완료
class OrderListScreen extends StatelessWidget {
  const OrderListScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context).app;
    return Scaffold(
      body: SafeArea(
        child: ListenableBuilder(
          listenable: app,
          builder: (context, _) => RefreshIndicator(
            onRefresh: app.refreshAll,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
              children: [
                Text('주문내역', style: AppText.headline.copyWith(fontWeight: FontWeight.w800)),
                const SizedBox(height: 8),
                Text('최근 주문부터 보여드려요', style: AppText.caption),
                const SizedBox(height: 20),
                if (app.orders.isEmpty) const EmptyView(emoji: '🧾', message: '아직 주문한 내역이 없어요.'),
                for (final order in app.orders) ...[
                  _OrderCard(order: order),
                  const SizedBox(height: 16),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _OrderCard extends StatelessWidget {
  const _OrderCard({required this.order});

  final Order order;

  @override
  Widget build(BuildContext context) {
    final status = order.status;
    final Widget badge;
    if (status == OrderStatus.delivered) {
      badge = StatusBadge.success(status.badgeLabel);
    } else if (status.isCanceledLike) {
      badge = StatusBadge.danger(status.badgeLabel);
    } else {
      badge = StatusBadge.primary(status.badgeLabel);
    }

    return SectionBox(
      padding: const EdgeInsets.all(18),
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => status.isFinished
              ? OrderDetailScreen(orderId: order.orderId)
              : OrderTrackingScreen(orderId: order.orderId),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text(dateTimeDot(order.createdAt), style: AppText.caption)),
              badge,
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(child: Text(order.storeName, style: AppText.subtitle.copyWith(fontWeight: FontWeight.w700))),
              const Icon(Icons.chevron_right, color: AppColors.textTertiary),
            ],
          ),
          const SizedBox(height: 4),
          Text(order.itemSummary, style: AppText.caption),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(child: Text(won(order.totalPrice), style: AppText.price)),
              _action(context),
            ],
          ),
        ],
      ),
    );
  }

  Widget _action(BuildContext context) {
    final status = order.status;
    if (status.isCanceledLike) {
      // 환불 여부는 상세에서 서버 기준으로 확인 (목록엔 결제 정보가 없어서 "환불 완료"라고 단정하지 않음)
      return _Pill(
        label: '환불 내역 보기',
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => OrderDetailScreen(orderId: order.orderId)),
        ),
      );
    }
    if (status != OrderStatus.delivered) return const _Pill(label: '주문 현황 보기', primary: true);
    if (AppScope.of(context).app.hasReview(order)) return const _Pill(label: '리뷰 작성 완료');
    return _Pill(
      label: '리뷰 쓰기',
      primary: true,
      onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => ReviewWriteScreen(order: order))),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({required this.label, this.primary = false, this.onTap});

  final String label;
  final bool primary;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: primary ? AppColors.primary : AppColors.section,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Text(
            label,
            style: AppText.caption.copyWith(
              color: primary ? Colors.white : AppColors.textSecondary,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ),
    );
  }
}
