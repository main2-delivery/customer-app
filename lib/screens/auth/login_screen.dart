import 'package:material_ui/material_ui.dart';

import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../state/app_scope.dart';
import '../main_shell.dart';
import 'signup_screen.dart';

/// USR-01_로그인
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key, this.notice, this.initialLoginId});

  /// 로그인 화면에 띄울 안내 (예: 로그인 만료, 가입 완료)
  final String? notice;

  /// 미리 채워 둘 아이디 (가입 직후)
  final String? initialLoginId;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  late final _loginId = TextEditingController(text: widget.initialLoginId ?? '');
  final _password = TextEditingController();
  bool _loading = false;
  String? _error;

  @override
  void dispose() {
    _loginId.dispose();
    _password.dispose();
    super.dispose();
  }

  // 시연용 테스트 계정 (버튼 한 번에 바로 로그인)
  static const _testLoginId = 'customer01';
  static const _testPassword = 'test1234!';

  bool _testLoading = false;

  Future<void> _testLogin() async {
    _loginId.text = _testLoginId;
    _password.text = _testPassword;
    setState(() => _testLoading = true);
    await _login();
    if (mounted) setState(() => _testLoading = false);
  }

  Future<void> _login() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await AppScope.of(context).app.login(_loginId.text, _password.text);
      if (!mounted) return;
      Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => const MainShell()));
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('로그인'), titleSpacing: 20),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
        children: [
          const _Hero(),
          if (widget.notice != null) ...[
            const SizedBox(height: 16),
            Text(widget.notice!, style: AppText.caption.copyWith(color: AppColors.primary)),
          ],
          const SizedBox(height: 32),
          AppInput(label: '아이디', hint: '아이디를 입력해주세요', controller: _loginId),
          const SizedBox(height: 20),
          AppInput(label: '비밀번호', hint: '비밀번호', controller: _password, obscure: true, errorText: _error,
              onSubmitted: (_) => _login()),
          const SizedBox(height: 28),
          PrimaryButton(label: '로그인', loading: _loading && !_testLoading, onPressed: _loading ? null : _login),
          const SizedBox(height: 12),
          PrimaryButton(
            label: _testLoading ? '로그인 중…' : '테스트 계정으로 바로 로그인',
            secondary: true,
            onPressed: _loading ? null : _testLogin,
          ),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text('처음 오셨나요?', style: AppText.caption),
              TextButton(
                onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const SignUpScreen())),
                child: Text('회원가입', style: AppText.caption.copyWith(color: AppColors.textPrimary)),
              ),
            ],
          ),
          const SizedBox(height: 60),
          Text('한 입의 행복을, 문 앞까지.', style: AppText.small),
        ],
      ),
    );
  }
}

class _Hero extends StatelessWidget {
  const _Hero();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        color: AppColors.primary,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 44,
            height: 44,
            alignment: Alignment.center,
            decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
            child: Text('띱', style: AppText.subtitle.copyWith(color: AppColors.primary, fontWeight: FontWeight.w800)),
          ),
          const SizedBox(height: 16),
          Text('오늘의 한 끼,\n띱에서 만나요', style: AppText.title.copyWith(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800)),
          const SizedBox(height: 16),
          Text('가까운 맛집을 로봇이 문 앞까지', style: AppText.body.copyWith(color: const Color(0xFFFFE3D6))),
        ],
      ),
    );
  }
}
