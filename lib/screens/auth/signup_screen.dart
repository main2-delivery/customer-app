import 'package:material_ui/material_ui.dart';

import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../state/app_scope.dart';
import '../main_shell.dart';

/// USR-01_회원가입 / USR-01_회원가입_이메일중복
class SignUpScreen extends StatefulWidget {
  const SignUpScreen({super.key});

  @override
  State<SignUpScreen> createState() => _SignUpScreenState();
}

class _SignUpScreenState extends State<SignUpScreen> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _passwordConfirm = TextEditingController();
  final _nickname = TextEditingController();
  final _phone = TextEditingController();

  bool? _emailAvailable; // null: 확인 전
  String? _emailError;
  bool _loading = false;

  static final _emailPattern = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');
  static final _passwordPattern = RegExp(r'^(?=.*[A-Za-z])(?=.*\d).{8,}$');

  @override
  void dispose() {
    for (final c in [_email, _password, _passwordConfirm, _nickname, _phone]) {
      c.dispose();
    }
    super.dispose();
  }

  String? get _passwordError =>
      _password.text.isEmpty || _passwordPattern.hasMatch(_password.text) ? null : '영문·숫자 포함 8자 이상으로 입력해주세요';

  String? get _confirmError =>
      _passwordConfirm.text.isEmpty || _passwordConfirm.text == _password.text ? null : '비밀번호가 일치하지 않아요';

  bool get _canSubmit =>
      _emailAvailable == true &&
      _passwordPattern.hasMatch(_password.text) &&
      _password.text == _passwordConfirm.text &&
      _nickname.text.trim().isNotEmpty &&
      _phone.text.trim().length >= 10;

  Future<void> _checkEmail() async {
    final email = _email.text.trim();
    if (!_emailPattern.hasMatch(email)) {
      setState(() {
        _emailAvailable = false;
        _emailError = '이메일 형식을 확인해주세요';
      });
      return;
    }
    final taken = await AppScope.of(context).api.isEmailTaken(email);
    if (!mounted) return;
    setState(() {
      _emailAvailable = !taken;
      _emailError = taken ? '이미 사용 중인 이메일입니다' : null;
    });
  }

  Future<void> _submit() async {
    setState(() => _loading = true);
    try {
      await AppScope.of(context).app.signUp(
            email: _email.text,
            password: _password.text,
            nickname: _nickname.text.trim(),
            phone: _phone.text.trim(),
          );
      if (!mounted) return;
      Navigator.of(context).pushAndRemoveUntil(MaterialPageRoute(builder: (_) => const MainShell()), (_) => false);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: const SubAppBar(title: '회원가입'),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
        children: [
          const Text('반가워요!\n띱 가족이 되어주세요', style: AppText.headline),
          const SizedBox(height: 28),
          AppInput(
            label: '이메일',
            hint: '이메일을 입력해주세요',
            controller: _email,
            keyboardType: TextInputType.emailAddress,
            errorText: _emailError,
            helperText: _emailAvailable == true ? '사용할 수 있는 이메일이에요' : '사용할 이메일을 입력하고 중복확인하세요',
            onChanged: (_) => setState(() {
              _emailAvailable = null;
              _emailError = null;
            }),
            suffix: TextButton(
              style: TextButton.styleFrom(
                backgroundColor: AppColors.primaryLight,
                foregroundColor: AppColors.primary,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              onPressed: _checkEmail,
              child: const Text('중복확인', style: TextStyle(fontSize: 13)),
            ),
          ),
          const SizedBox(height: 20),
          AppInput(
            label: '비밀번호',
            hint: '영문·숫자 포함 8자 이상',
            controller: _password,
            obscure: true,
            errorText: _passwordError,
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 20),
          AppInput(
            label: '비밀번호 확인',
            hint: '비밀번호를 한 번 더 입력해주세요',
            controller: _passwordConfirm,
            obscure: true,
            errorText: _confirmError,
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 20),
          AppInput(label: '닉네임', hint: '띱러버', controller: _nickname, onChanged: (_) => setState(() {})),
          const SizedBox(height: 20),
          AppInput(
            label: '휴대폰 번호',
            hint: '010-1234-5678',
            controller: _phone,
            keyboardType: TextInputType.phone,
            onChanged: (_) => setState(() {}),
          ),
        ],
      ),
      bottomNavigationBar: BottomCta(
        child: PrimaryButton(label: '가입하기', loading: _loading, onPressed: _canSubmit ? _submit : null),
      ),
    );
  }
}
