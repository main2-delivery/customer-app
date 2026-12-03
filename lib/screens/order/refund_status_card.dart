import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';
import '../../state/app_scope.dart';

/// 취소·거절된 주문의 실제 환불 상태 (DUDU-103)
/// 서버의 결제·환불 내역으로 "환불 완료 / 환불 처리 중 / 결제 안 됨"을 보여 줌
/// 내역을 못 받으면(옛날 주문·네트워크) 주문 금액으로 "환불 예정 금액"을 보여 줌
class RefundStatusCard extends StatefulWidget {
  const RefundStatusCard({super.key, required this.order});

  final Order order;

  @override
  State<RefundStatusCard> createState() => _RefundStatusCardState();
}

class _RefundStatusCardState extends State<RefundStatusCard> {
  PaymentDetail? _payment;
  bool _loading = true;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      _load();
    }
  }

  Future<void> _load() async {
    final api = AppScope.of(context).api;
    if (mounted) setState(() => _loading = true);
    PaymentDetail? payment;
    try {
      payment = await api.getPayment(widget.order.orderId);
    } catch (e) {
      debugPrint('[RefundStatus] 환불 내역을 못 받아서 예정 금액으로 보여 줌: $e');
    }
    if (mounted) {
      setState(() {
        _payment = payment;
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const CardBox(
        padding: EdgeInsets.all(18),
        child: SizedBox(height: 72, child: Center(child: CircularProgressIndicator(strokeWidth: 2))),
      );
    }
    final payment = _payment;
    if (payment == null) return _card(badge: null, title: '환불 예정 금액', amount: widget.order.totalPrice, note: _defaultNote);
    if (!payment.wasPaid) {
      return _card(
        badge: const StatusBadge.neutral('결제 안 됨'),
        title: '환불할 금액',
        amount: 0,
        note: '결제가 완료되지 않은 주문이라 빠져나간 돈이 없어요.',
      );
    }
    if (payment.fullyRefunded) {
      final at = payment.refundedAt;
      return _card(
        badge: const StatusBadge.success('환불 완료'),
        title: '환불된 금액',
        amount: payment.refundedAmount,
        method: payment.method,
        note: '${at == null ? '' : '${dateTimeDot(at)}에 '}결제사에 환불을 요청했어요.\n$_defaultNote',
      );
    }
    return _card(
      badge: const StatusBadge.primary('환불 처리 중'),
      title: '환불 진행 금액',
      amount: payment.amount - payment.refundedAmount,
      method: payment.method,
      note: '결제사 응답을 기다리고 있어요. 자동으로 다시 확인하니 따로 요청하지 않아도 돼요.',
      onRefresh: _load,
    );
  }

  static const _defaultNote = '카드사·은행에 따라 영업일 기준 3~5일 걸릴 수 있어요.';

  Widget _card({
    required Widget? badge,
    required String title,
    required int amount,
    required String note,
    String? method,
    VoidCallback? onRefresh,
  }) {
    return CardBox(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (badge != null) ...[badge, const SizedBox(height: 12)],
          Text(title, style: AppText.caption),
          const SizedBox(height: 8),
          Text(won(amount), style: AppText.price.copyWith(color: AppColors.primary)),
          const SizedBox(height: 20),
          Text('결제 수단 · ${method ?? widget.order.paymentLabel}', style: AppText.small.copyWith(color: AppColors.textPrimary)),
          const SizedBox(height: 10),
          Text(note, style: AppText.small),
          if (onRefresh != null) ...[
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: onRefresh,
                icon: const Icon(Icons.refresh, size: 16),
                label: const Text('다시 확인'),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
