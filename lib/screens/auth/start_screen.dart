import 'package:material_ui/material_ui.dart';

import '../../core/theme.dart';
import '../../state/app_scope.dart';
import '../main_shell.dart';
import 'login_screen.dart';

/// 앱 시작: 로그인 쿠키가 남아 있는지(GET /auth/me) 확인해서 홈 또는 로그인 화면으로
/// → 브라우저를 새로고침해도 로그인이 유지됨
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
    final loggedIn = await AppScope.of(context).app.restoreSession();
    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(builder: (_) => loggedIn ? const MainShell() : const LoginScreen()),
    );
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
