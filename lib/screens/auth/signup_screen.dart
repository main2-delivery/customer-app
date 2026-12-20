import 'package:material_ui/material_ui.dart';

import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/api.dart';
import '../../state/app_scope.dart';
import 'login_screen.dart';

/// USR-01_회원가입 (DUDU-13: 아이디·비밀번호·이름·닉네임·휴대폰)
/// 형식은 화면에서 먼저 확인하고, 아이디·닉네임·휴대폰 중복은 가입할 때 서버가 알려 줌
class SignUpScreen extends StatefulWidget {
  const SignUpScreen({super.key});

  @override
  State<SignUpScreen> createState() => _SignUpScreenState();
}

class _SignUpScreenState extends State<SignUpScreen> {
  final _loginId = TextEditingController();
  final _password = TextEditingController();
  final _passwordConfirm = TextEditingController();
  final _name = TextEditingController();
  final _nickname = TextEditingController();
  final _phone = TextEditingController();

  bool _loading = false;
  // [선택] 혜택 알림 수신 동의 (광고성). 야간은 혜택에 동의했을 때만 고를 수 있음
  bool _marketingPush = false;
  bool _nightPush = false;
  String? _serverError; // 서버가 알려 준 실패 이유 (중복 등)
  String? _serverErrorCode;

  // 서버(CustomerSignupRequest)와 같은 규칙
  static final _loginIdPattern = RegExp(r'^[a-z0-9]{4,20}$');
  static final _passwordPattern = RegExp(r'^(?=.*[a-z])(?=.*\d)(?=.*[^A-Za-z0-9\s])\S{8,64}$');

  @override
  void dispose() {
    for (final c in [_loginId, _password, _passwordConfirm, _name, _nickname, _phone]) {
      c.dispose();
    }
    super.dispose();
  }

  String? get _loginIdError {
    if (_serverErrorCode == 'AUTH_LOGIN_ID_DUPLICATED') return _serverError;
    final v = _loginId.text;
    return v.isEmpty || _loginIdPattern.hasMatch(v) ? null : '영문 소문자·숫자 4~20자로 입력해주세요';
  }

  String? get _passwordError =>
      _password.text.isEmpty || _passwordPattern.hasMatch(_password.text) ? null : '영문 소문자·숫자·특수문자 포함 8자 이상 (공백 없이)';

  String? get _confirmError =>
      _passwordConfirm.text.isEmpty || _passwordConfirm.text == _password.text ? null : '비밀번호가 일치하지 않아요';

  String? get _nicknameError {
    if (_serverErrorCode == 'AUTH_NICKNAME_DUPLICATED') return _serverError;
    final length = _nickname.text.trim().length;
    return _nickname.text.isEmpty || (length >= 2 && length <= 20) ? null : '닉네임은 2~20자예요';
  }

  String? get _phoneError =>
      _serverErrorCode == 'AUTH_PHONE_DUPLICATED' || _serverErrorCode == 'AUTH_INVALID_PHONE' ? _serverError : null;

  bool get _canSubmit =>
      _loginIdPattern.hasMatch(_loginId.text) &&
      _passwordPattern.hasMatch(_password.text) &&
      _password.text == _passwordConfirm.text &&
      _name.text.trim().isNotEmpty &&
      _nicknameError == null &&
      _nickname.text.trim().length >= 2 &&
      _phone.text.trim().length >= 10;

  void _clearServerError() {
    _serverError = null;
    _serverErrorCode = null;
  }

  Future<void> _submit() async {
    setState(() {
      _loading = true;
      _clearServerError();
    });
    try {
      await AppScope.of(context).app.signUp(
            loginId: _loginId.text,
            password: _password.text,
            name: _name.text,
            nickname: _nickname.text,
            phone: _phone.text,
            marketingPush: _marketingPush,
            nightPush: _marketingPush && _nightPush,
          );
      if (!mounted) return;
      // 가입 완료 → 로그인 화면 (아이디는 채워 둠)
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(
          builder: (_) => LoginScreen(notice: '가입이 완료되었어요. 로그인해주세요.', initialLoginId: _loginId.text.trim()),
        ),
        (_) => false,
      );
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _serverError = e.message;
        _serverErrorCode = e.code;
      });
      // 칸에 붙일 수 없는 에러(형식 검사 등)는 토스트로
      if (_loginIdError != e.message && _nicknameError != e.message && _phoneError != e.message) {
        showToast(context, e.message);
      }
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
            label: '아이디',
            hint: '영문 소문자·숫자 4~20자',
            controller: _loginId,
            errorText: _loginIdError,
            onChanged: (_) => setState(_clearServerError),
          ),
          const SizedBox(height: 20),
          AppInput(
            label: '비밀번호',
            hint: '영문 소문자·숫자·특수문자 포함 8자 이상',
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
          AppInput(label: '이름', hint: '홍길동', controller: _name, onChanged: (_) => setState(() {})),
          const SizedBox(height: 20),
          AppInput(
            label: '닉네임',
            hint: '띱러버 (2~20자)',
            controller: _nickname,
            errorText: _nicknameError,
            onChanged: (_) => setState(_clearServerError),
          ),
          const SizedBox(height: 20),
          AppInput(
            label: '휴대폰 번호',
            hint: '010-1234-5678',
            controller: _phone,
            keyboardType: TextInputType.phone,
            errorText: _phoneError,
            onChanged: (_) => setState(_clearServerError),
          ),
          const SizedBox(height: 28),
          _ConsentCheck(
            title: '[선택] 혜택 알림 수신 동의',
            description: '선착순 쿠폰·타임딜 같은 혜택 소식을 알림으로 받아요. (광고성 정보)',
            value: _marketingPush,
            onChanged: (v) => setState(() {
              _marketingPush = v;
              if (!v) _nightPush = false;
            }),
          ),
          _ConsentCheck(
            title: '[선택] 야간 혜택 알림 수신 동의',
            description: '밤 9시~아침 8시에도 혜택 소식을 받아요.',
            value: _marketingPush && _nightPush,
            onChanged: _marketingPush ? (v) => setState(() => _nightPush = v) : null,
          ),
          const SizedBox(height: 4),
          Text('동의하지 않아도 가입할 수 있고, 마이 > 설정에서 언제든 바꿀 수 있어요.', style: AppText.small),
        ],
      ),
      bottomNavigationBar: BottomCta(
        child: PrimaryButton(label: '가입하기', loading: _loading, onPressed: _canSubmit ? _submit : null),
      ),
    );
  }
}

/// 선택 동의 체크 한 줄 (비활성이면 흐리게)
class _ConsentCheck extends StatelessWidget {
  const _ConsentCheck({required this.title, required this.description, required this.value, required this.onChanged});

  final String title;
  final String description;
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final enabled = onChanged != null;
    return InkWell(
      onTap: enabled ? () => onChanged!(!value) : null,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Checkbox(
              value: value,
              onChanged: enabled ? (v) => onChanged!(v ?? false) : null,
              activeColor: AppColors.primary,
            ),
            const SizedBox(width: 4),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: AppText.bodyBold.copyWith(color: enabled ? null : AppColors.textTertiary)),
                    const SizedBox(height: 2),
                    Text(description, style: AppText.small),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
