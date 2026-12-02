import 'package:material_ui/material_ui.dart';

import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/api.dart';
import '../../data/payment/payment_config.dart';
import '../../state/app_scope.dart';
import '../cart/cart_screen.dart';
import '../main_shell.dart';
import 'order_tracking_screen.dart';

/// 토스 결제창에서 돌아온 뒤 결과 화면 (DUDU-71)
/// - 성공으로 돌아오면 바로 서버에 승인 요청 (토스 결제 세션이 만료되기 전에)
///   → 승인되면 주문 추적 화면, 실패하면 이유와 함께 장바구니로 (장바구니는 그대로)
/// - 실패·취소로 돌아오면 이유만 보여 줌
class PaymentResultScreen extends StatefulWidget {
  const PaymentResultScreen({super.key, required this.result});

  final PaymentReturn result;

  @override
  State<PaymentResultScreen> createState() => _PaymentResultScreenState();
}

class _PaymentResultScreenState extends State<PaymentResultScreen> {
  bool _confirming = false;
  String? _errorTitle;
  String? _errorMessage;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    final r = widget.result;
    if (!r.success) {
      _errorTitle = r.canceledByUser ? '결제를 취소했어요' : '결제하지 못했어요';
      _errorMessage = r.canceledByUser ? '장바구니는 그대로 있어요. 다시 주문할 수 있어요.' : (r.message ?? '잠시 후 다시 시도해 주세요.');
      return;
    }
    _confirm();
  }

  Future<void> _confirm() async {
    final r = widget.result;
    if (r.paymentKey == null || r.pgOrderId == null || r.amount == null) {
      setState(() {
        _errorTitle = '결제 정보가 없어요';
        _errorMessage = '주문서에서 다시 시도해 주세요.';
      });
      return;
    }
    setState(() => _confirming = true);
    final app = AppScope.of(context).app;
    try {
      final orderId = await app.confirmPayment(paymentKey: r.paymentKey!, pgOrderId: r.pgOrderId!, amount: r.amount!);
      if (mounted) _goTracking(orderId);
    } on ApiException catch (e) {
      // 새로고침 등으로 이미 승인된 결제를 다시 확인한 경우 → 성공으로 봄
      if (e.code == 'PAYMENT_ALREADY_DONE' && r.appOrderId != null) {
        if (mounted) _goTracking(r.appOrderId!);
        return;
      }
      if (!mounted) return;
      setState(() {
        _confirming = false;
        _errorTitle = '결제 승인에 실패했어요';
        _errorMessage = e.message;
      });
    }
  }

  // 홈을 맨 아래에 깔고 추적 화면을 올림 (뒤로 가면 홈)
  void _goTracking(int orderId) {
    final navigator = Navigator.of(context);
    navigator.pushAndRemoveUntil(MaterialPageRoute(builder: (_) => const MainShell()), (_) => false);
    navigator.push(MaterialPageRoute(builder: (_) => OrderTrackingScreen(orderId: orderId)));
  }

  void _goCart() {
    final navigator = Navigator.of(context);
    navigator.pushAndRemoveUntil(MaterialPageRoute(builder: (_) => const MainShell()), (_) => false);
    navigator.push(MaterialPageRoute(builder: (_) => const CartScreen()));
  }

  void _goHome() {
    Navigator.of(context).pushAndRemoveUntil(MaterialPageRoute(builder: (_) => const MainShell()), (_) => false);
  }

  @override
  Widget build(BuildContext context) {
    final error = _errorTitle != null;
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            children: [
              const Spacer(),
              if (!error) ...[
                const CircularProgressIndicator(),
                const SizedBox(height: 24),
                Text(_confirming ? '결제를 확인하고 있어요' : '잠시만 기다려 주세요', style: AppText.title),
                const SizedBox(height: 8),
                Text('창을 닫지 말아 주세요', style: AppText.caption),
              ] else ...[
                Text(widget.result.canceledByUser ? '🛒' : '⚠️', style: const TextStyle(fontSize: 48)),
                const SizedBox(height: 16),
                Text(_errorTitle!, style: AppText.title, textAlign: TextAlign.center),
                const SizedBox(height: 8),
                Text(_errorMessage ?? '', style: AppText.caption, textAlign: TextAlign.center),
              ],
              const Spacer(),
              if (error) ...[
                PrimaryButton(label: '장바구니로 돌아가기', onPressed: _goCart),
                const SizedBox(height: 10),
                PrimaryButton(label: '홈으로', secondary: true, onPressed: _goHome),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
