import 'package:material_ui/material_ui.dart';

import '../../core/theme.dart';
import '../../data/payment/payment_config.dart';
import '../../state/app_scope.dart';
import '../main_shell.dart';
import '../order/payment_result_screen.dart';
import 'login_screen.dart';

/// 앱 시작: 로그인 쿠키가 남아 있는지(GET /auth/me) 확인해서 홈 또는 로그인 화면으로
/// → 브라우저를 새로고침해도 로그인이 유지됨
/// 토스 결제창에서 돌아온 경우(?payment=...)에는 결제 결과 화면으로 (DUDU-71)
class StartScreen extends StatefulWidget {
  const StartScreen({super.key});

  @override
  State<StartScreen> createState() => _StartScreenState();
}

class _StartScreenState extends State<StartScreen> {
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    _check();
  }

  Future<void> _check() async {
    // 결제창에서 막 돌아왔으면 결과를 한 번만 꺼냄 (꺼내면 지워져서 새로고침해도 다시 안 뜸)
    final paymentReturn = PaymentReturn.take();

    // 결제에서 돌아왔으면 로그인 확인만 하고 바로 승인 화면으로 (목록 불러오기는 승인 뒤에 뒤에서)
    final loggedIn = await AppScope.of(context).app.restoreSession(loadData: paymentReturn == null);
    if (!mounted) return;
    final Widget next;
    if (!loggedIn) {
      next = paymentReturn == null
          ? const LoginScreen()
          : const LoginScreen(notice: '로그인이 만료되어 결제를 확인하지 못했어요. 다시 로그인 후 주문해 주세요.');
    } else if (paymentReturn != null) {
      next = PaymentResultScreen(result: paymentReturn);
    } else {
      next = const MainShell();
    }
    Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => next));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('띱', style: AppText.headline.copyWith(color: AppColors.primary, fontSize: 40)),
            const SizedBox(height: 20),
            const CircularProgressIndicator(),
          ],
        ),
      ),
    );
  }
}
