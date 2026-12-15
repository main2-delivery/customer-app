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
/// - 승인 응답을 못 받으면(시간 초과·연결 끊김) 실패로 단정하지 않고 주문 상태로 결과를 확인
///   (서버는 승인을 끝냈는데 앱만 실패로 보이면 결제됨 + 업주에게 주문 도착 + 장바구니 비워짐)
/// - 실패·취소로 돌아오면 이유만 보여 줌
class PaymentResultScreen extends StatefulWidget {
  const PaymentResultScreen({super.key, required this.result});

  final PaymentReturn result;

  @override
  State<PaymentResultScreen> createState() => _PaymentResultScreenState();
}

class _PaymentResultScreenState extends State<PaymentResultScreen> {
  bool _confirming = false;
  bool _checking = false; // 승인 응답을 못 받아 결제 결과를 확인하는 중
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
        await app.afterPaid(r.appOrderId!);
        if (mounted) _goTracking(r.appOrderId!);
        return;
      }
      // 응답을 못 받음(시간 초과·연결 끊김) 또는 서버가 아직 승인 중 → 결과를 모르는 것이지 실패가 아님
      if (_resultUnknown(e.code) && r.appOrderId != null) {
        await _waitForPaid(r.appOrderId!);
        return;
      }
      if (!mounted) return;
      // 타임딜 선착순에서 밀림 → 돈은 안 빠짐. 장바구니 그대로라 정가로 다시 주문 (DUDU-113)
      final timeDealError = e.code?.startsWith('TIMEDEAL_') ?? false;
      setState(() {
        _confirming = false;
        _errorTitle = timeDealError ? '타임딜 할인을 받지 못했어요' : '결제 승인에 실패했어요';
        _errorMessage = timeDealError ? '${e.message}\n결제는 되지 않았어요. 장바구니에서 정가로 다시 주문할 수 있어요.' : e.message;
      });
    }
  }

  static bool _resultUnknown(String? code) =>
      code == 'TIMEOUT' || code == 'NETWORK' || code == 'PAYMENT_IN_PROGRESS';

  /// 주문 상태로 결제 결과 확인: 2초마다, 최대 30초
  /// 결제됨 → 추적 화면 / 끝까지 결제대기 → 실패가 아니라 "확인되지 않음"으로 안내
  Future<void> _waitForPaid(int orderId) async {
    final app = AppScope.of(context).app;
    setState(() {
      _confirming = true;
      _checking = true;
    });
    for (var i = 0; i < 15; i++) {
      try {
        if (await app.api.isOrderPaid(orderId)) {
          await app.afterPaid(orderId);
          if (mounted) _goTracking(orderId);
          return;
        }
      } on ApiException {
        // 확인 요청도 실패하면 잠시 뒤 다시
      }
      await Future<void>.delayed(const Duration(seconds: 2));
      if (!mounted) return;
    }
    setState(() {
      _confirming = false;
      _checking = false;
      _errorTitle = '결제가 확인되지 않았어요';
      _errorMessage = '장바구니는 그대로 있어요. 결제가 됐다면 잠시 뒤 주문 내역에 나타나요.';
    });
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
                Container(
                  width: 96,
                  height: 96,
                  alignment: Alignment.center,
                  decoration: const BoxDecoration(color: AppColors.primaryLight, shape: BoxShape.circle),
                  child: const SizedBox(
                    width: 40,
                    height: 40,
                    child: CircularProgressIndicator(strokeWidth: 3.5),
                  ),
                ),
                const SizedBox(height: 24),
                Text(
                  _checking ? '결제 결과를 확인하고 있어요' : (_confirming ? '결제를 확인하고 있어요' : '잠시만 기다려 주세요'),
                  style: AppText.title,
                ),
                const SizedBox(height: 8),
                Text('창을 닫지 말아 주세요', style: AppText.caption),
              ] else ...[
                Container(
                  width: 96,
                  height: 96,
                  alignment: Alignment.center,
                  decoration: const BoxDecoration(color: AppColors.primaryLight, shape: BoxShape.circle),
                  child: Text(widget.result.canceledByUser ? '🛒' : '⚠️', style: const TextStyle(fontSize: 44)),
                ),
                const SizedBox(height: 20),
                Text(_errorTitle!, style: AppText.title, textAlign: TextAlign.center),
                const SizedBox(height: 8),
                Text(_errorMessage ?? '', style: AppText.body.copyWith(color: AppColors.textSecondary), textAlign: TextAlign.center),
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
