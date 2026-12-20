import 'package:material_ui/material_ui.dart';

import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/api.dart';
import '../../state/app_scope.dart';

/// 설정 > 비밀번호 변경
/// 바꾸면 서버가 다른 기기의 로그인(리프레시)을 모두 끊고, 이 기기는 새 토큰을 쿠키로 다시 받아 로그인 유지
class PasswordChangeScreen extends StatefulWidget {
  const PasswordChangeScreen({super.key});

  @override
  State<PasswordChangeScreen> createState() => _PasswordChangeScreenState();
}

class _PasswordChangeScreenState extends State<PasswordChangeScreen> {
  // 회원가입과 같은 규칙 (서버 CustomerSignupRequest 와 동일)
  static final _passwordPattern = RegExp(r'^(?=.*[a-z])(?=.*\d)(?=.*[^A-Za-z0-9\s])\S{8,64}$');

  final _current = TextEditingController();
  final _next = TextEditingController();
  final _confirm = TextEditingController();
  String? _currentServerError; // 현재 비밀번호가 틀렸을 때
  String? _nextServerError; // 지금과 같은 비밀번호일 때 등
  bool _saving = false;

  @override
  void dispose() {
    for (final c in [_current, _next, _confirm]) {
      c.dispose();
    }
    super.dispose();
  }

  String? get _nextError {
    if (_nextServerError != null) return _nextServerError;
    if (_next.text.isEmpty) return null;
    if (!_passwordPattern.hasMatch(_next.text)) return '영문 소문자·숫자·특수문자 포함 8자 이상 (공백 없이)';
    if (_next.text == _current.text) return '지금 비밀번호와 다른 비밀번호를 입력해 주세요';
    return null;
  }

  String? get _confirmError => _confirm.text.isEmpty || _confirm.text == _next.text ? null : '비밀번호가 일치하지 않아요';

  bool get _canSave =>
      !_saving &&
      _current.text.isNotEmpty &&
      _passwordPattern.hasMatch(_next.text) &&
      _next.text != _current.text &&
      _confirm.text == _next.text;

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _currentServerError = null;
      _nextServerError = null;
    });
    final scope = AppScope.of(context);
    try {
      await scope.api.changePassword(currentPassword: _current.text, newPassword: _next.text);
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (dialogContext) => AlertDialog(
          title: const Text('비밀번호를 바꿨어요', style: AppText.subtitle),
          content: const Text('안전을 위해 다른 기기에서는 로그아웃돼요.\n이 기기는 그대로 쓰면 돼요.', style: AppText.body),
          actions: [
            TextButton(onPressed: () => Navigator.of(dialogContext).pop(), child: const Text('확인')),
          ],
        ),
      );
      if (mounted) Navigator.of(context).pop();
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        if (e.code == 'PASSWORD_MISMATCH') {
          _currentServerError = '지금 비밀번호가 맞지 않아요';
        } else if (e.code == 'PASSWORD_SAME_AS_CURRENT') {
          _nextServerError = '지금 비밀번호와 다른 비밀번호를 입력해 주세요';
        }
      });
      if (e.code != 'PASSWORD_MISMATCH' && e.code != 'PASSWORD_SAME_AS_CURRENT') showToast(context, e.message);
    } catch (_) {
      if (mounted) showToast(context, '바꾸지 못했어요. 잠시 후 다시 시도해 주세요.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: const SubAppBar(title: '비밀번호 변경'),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
        children: [
          AppInput(
            label: '지금 비밀번호',
            controller: _current,
            obscure: true,
            errorText: _currentServerError,
            onChanged: (_) => setState(() => _currentServerError = null),
          ),
          const SizedBox(height: 20),
          AppInput(
            label: '새 비밀번호',
            hint: '영문 소문자·숫자·특수문자 포함 8자 이상',
            controller: _next,
            obscure: true,
            errorText: _nextError,
            onChanged: (_) => setState(() => _nextServerError = null),
          ),
          const SizedBox(height: 20),
          AppInput(
            label: '새 비밀번호 확인',
            hint: '새 비밀번호를 한 번 더 입력해 주세요',
            controller: _confirm,
            obscure: true,
            errorText: _confirmError,
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 16),
          Text('비밀번호를 바꾸면 이 기기를 뺀 다른 기기에서는 모두 로그아웃돼요.', style: AppText.small),
        ],
      ),
      bottomNavigationBar: BottomCta(
        child: PrimaryButton(label: '비밀번호 바꾸기', loading: _saving, onPressed: _canSave ? _save : null),
      ),
    );
  }
}
