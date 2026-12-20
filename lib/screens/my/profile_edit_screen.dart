import 'package:material_ui/material_ui.dart';

import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/api.dart';
import '../../data/models.dart';
import '../../state/app_scope.dart';

/// 프로필 꾸미기: 이모지 + 닉네임 (마이 프로필 카드 "꾸미기", 설정 > 프로필 수정)
class ProfileEditScreen extends StatefulWidget {
  const ProfileEditScreen({super.key});

  /// 고를 수 있는 프로필 이모지 (서버는 16자 안의 문자열이면 받음)
  static const emojis = ['🤖', '🐶', '🐱', '🐰', '🐻', '🐼', '🦊', '🐯', '🍗', '🍕', '🍜', '🍔', '🍩', '🍣', '🌮', '🧋'];

  @override
  State<ProfileEditScreen> createState() => _ProfileEditScreenState();
}

class _ProfileEditScreenState extends State<ProfileEditScreen> {
  final _nickname = TextEditingController();
  String _emoji = User.defaultEmoji;
  String _originalNickname = '';
  String? _originalEmoji;
  String? _serverError; // 닉네임 중복처럼 칸에 붙이는 서버 에러
  bool _saving = false;
  bool _initialized = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialized) return;
    _initialized = true;
    final user = AppScope.of(context).app.user;
    _originalNickname = user?.nickname ?? '';
    _originalEmoji = user?.profileEmoji;
    _nickname.text = _originalNickname;
    _emoji = user?.emoji ?? User.defaultEmoji;
  }

  @override
  void dispose() {
    _nickname.dispose();
    super.dispose();
  }

  String get _trimmed => _nickname.text.trim();

  String? get _nicknameError {
    if (_serverError != null) return _serverError;
    final length = _trimmed.length;
    if (_nickname.text.isEmpty) return '닉네임을 입력해 주세요';
    return length >= 2 && length <= 20 ? null : '닉네임은 2~20자예요';
  }

  bool get _nicknameChanged => _trimmed != _originalNickname;
  bool get _emojiChanged => _emoji != (_originalEmoji ?? User.defaultEmoji);
  bool get _canSave => !_saving && _nicknameError == null && (_nicknameChanged || _emojiChanged);

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _serverError = null;
    });
    try {
      // 바뀐 것만 보냄
      await AppScope.of(context).app.updateProfile(
            nickname: _nicknameChanged ? _trimmed : null,
            profileEmoji: _emojiChanged ? _emoji : null,
          );
      if (!mounted) return;
      showToast(context, '프로필을 바꿨어요.');
      Navigator.of(context).pop();
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.code == 'AUTH_NICKNAME_DUPLICATED') {
        setState(() => _serverError = '이미 쓰고 있는 닉네임이에요');
      } else {
        showToast(context, e.message);
      }
    } catch (_) {
      if (mounted) showToast(context, '저장하지 못했어요. 잠시 후 다시 시도해 주세요.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: const SubAppBar(title: '프로필 꾸미기'),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
        children: [
          Center(
            child: Container(
              width: 96,
              height: 96,
              alignment: Alignment.center,
              decoration: const BoxDecoration(color: AppColors.primaryLight, shape: BoxShape.circle),
              child: Text(_emoji, style: const TextStyle(fontSize: 48)),
            ),
          ),
          const SizedBox(height: 10),
          Center(child: Text(_trimmed.isEmpty ? '닉네임' : _trimmed, style: AppText.title)),
          const SizedBox(height: 28),
          Text('프로필 이모지', style: AppText.bodyBold),
          const SizedBox(height: 12),
          GridView.count(
            crossAxisCount: 4,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            children: [
              for (final e in ProfileEditScreen.emojis)
                _EmojiCell(
                  emoji: e,
                  selected: e == _emoji,
                  onTap: () => setState(() => _emoji = e),
                ),
            ],
          ),
          const SizedBox(height: 28),
          AppInput(
            label: '닉네임',
            hint: '리뷰에 보이는 이름 (2~20자)',
            controller: _nickname,
            maxLength: 20,
            errorText: _nicknameError,
            onChanged: (_) => setState(() => _serverError = null),
          ),
        ],
      ),
      bottomNavigationBar: BottomCta(
        child: PrimaryButton(label: '저장하기', loading: _saving, onPressed: _canSave ? _save : null),
      ),
    );
  }
}

class _EmojiCell extends StatelessWidget {
  const _EmojiCell({required this.emoji, required this.selected, required this.onTap});

  final String emoji;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? AppColors.primaryLight : AppColors.section,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Container(
          alignment: Alignment.center,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: selected ? AppColors.primary : Colors.transparent, width: 2),
          ),
          child: Text(emoji, style: const TextStyle(fontSize: 30)),
        ),
      ),
    );
  }
}
