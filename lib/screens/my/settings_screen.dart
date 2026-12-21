import 'package:material_ui/material_ui.dart';

import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/api.dart';
import '../../data/models.dart';
import '../../state/app_scope.dart';
import '../auth/login_screen.dart';
import 'consent_dialogs.dart';
import 'password_change_screen.dart';
import 'profile_edit_screen.dart';

/// 마이 > 설정 (우상단 ⚙️)
/// - 서비스 알림: 주문·배달현황, 리뷰 작성 요청
/// - 혜택 알림(광고성): 혜택 알림 동의, 야간(21~08시) 동의 → 바뀔 때마다 처리 결과 안내
/// - 계정: 프로필 수정, 비밀번호 변경, 로그아웃
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  NotificationSettings? _settings;
  String? _loadError;
  bool _saving = false; // 저장 중에는 토글을 잠가 연타로 순서가 꼬이지 않게

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    setState(() => _loadError = null);
    try {
      final s = await AppScope.of(context).api.getNotificationSettings();
      if (mounted) setState(() => _settings = s);
    } on ApiException catch (e) {
      if (mounted) setState(() => _loadError = e.message);
    } catch (_) {
      if (mounted) setState(() => _loadError = '설정을 불러오지 못했어요.');
    }
  }

  Future<void> _update({bool? orderPush, bool? reviewPush, bool? marketingPush, bool? nightPush}) async {
    final before = _settings;
    if (before == null || _saving) return;
    setState(() => _saving = true);
    try {
      final after = await AppScope.of(context).api.updateNotificationSettings(
            orderPush: orderPush,
            reviewPush: reviewPush,
            marketingPush: marketingPush,
            nightPush: nightPush,
          );
      if (!mounted) return;
      setState(() => _settings = after);
      // 혜택·야간 동의가 바뀌었으면 처리 결과 안내 (서비스 알림은 안내 없이 토스트만)
      final changes = consentChanges(before, after);
      if (changes.isNotEmpty) {
        await showConsentResult(context, changes);
      } else if (orderPush != null || reviewPush != null) {
        showToast(context, '알림 설정을 저장했어요.');
      }
    } on ApiException catch (e) {
      if (mounted) showToast(context, e.message);
    } catch (_) {
      if (mounted) showToast(context, '저장하지 못했어요. 잠시 후 다시 시도해 주세요.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _logout() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('로그아웃할까요?', style: AppText.subtitle),
        actions: [
          TextButton(onPressed: () => Navigator.of(dialogContext).pop(false), child: const Text('취소')),
          TextButton(onPressed: () => Navigator.of(dialogContext).pop(true), child: const Text('로그아웃')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    await AppScope.of(context).app.logout();
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const LoginScreen()),
      (_) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = _settings;
    return Scaffold(
      backgroundColor: AppColors.section,
      appBar: const SubAppBar(title: '설정'),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
        children: [
          const _SectionTitle('서비스 알림'),
          if (s == null)
            _LoadingBox(error: _loadError, onRetry: _load)
          else
            SectionBox(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  _ToggleRow(
                    title: '주문·배달현황 알림',
                    subtitle: '접수·조리 완료·배달 출발·도착을 알려 드려요',
                    value: s.orderPush,
                    onChanged: _saving ? null : (v) => _update(orderPush: v),
                  ),
                  const _Line(),
                  _ToggleRow(
                    title: '리뷰 작성 알림',
                    subtitle: '배달이 끝나고 리뷰를 남길 수 있을 때 알려 드려요',
                    value: s.reviewPush,
                    onChanged: _saving ? null : (v) => _update(reviewPush: v),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 28),
          const _SectionTitle('혜택 알림'),
          if (s != null)
            SectionBox(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  _ToggleRow(
                    title: '혜택 알림 수신 동의 (선택)',
                    subtitle: '선착순 쿠폰·타임딜 같은 혜택 소식 (광고성 정보)',
                    value: s.marketingPush,
                    onChanged: _saving ? null : (v) => _update(marketingPush: v),
                  ),
                  const _Line(),
                  _ToggleRow(
                    title: '야간 혜택 알림 수신 동의 (선택)',
                    subtitle: s.marketingPush ? '밤 9시~아침 8시에도 혜택 소식 받기' : '혜택 알림에 먼저 동의해야 켤 수 있어요',
                    value: s.nightPush,
                    onChanged: (_saving || !s.marketingPush) ? null : (v) => _update(nightPush: v),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 10),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Text(
              '리뷰 작성 알림은 오전 8시~오후 9시에만 보내드려요.\n'
              '혜택 알림은 야간 동의를 하지 않으면 오후 9시~오전 8시에 보내지 않아요.\n'
              '주문·배달현황 알림은 시간과 상관없이 보내드려요.',
              style: AppText.small,
            ),
          ),
          const SizedBox(height: 28),
          const _SectionTitle('계정'),
          SectionBox(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                _LinkRow(
                  title: '프로필 수정',
                  onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ProfileEditScreen())),
                ),
                const _Line(),
                _LinkRow(
                  title: '비밀번호 변경',
                  onTap: () =>
                      Navigator.of(context).push(MaterialPageRoute(builder: (_) => const PasswordChangeScreen())),
                ),
                const _Line(),
                _LinkRow(title: '로그아웃', onTap: _logout, showChevron: false),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 8, 4, 10),
      child: Text(text, style: AppText.caption),
    );
  }
}

class _Line extends StatelessWidget {
  const _Line();

  @override
  Widget build(BuildContext context) {
    return const Divider(height: 1, thickness: 1, indent: 18, endIndent: 18, color: AppColors.border);
  }
}

class _ToggleRow extends StatelessWidget {
  const _ToggleRow({required this.title, required this.subtitle, required this.value, required this.onChanged});

  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool>? onChanged; // null 이면 비활성

  @override
  Widget build(BuildContext context) {
    final enabled = onChanged != null;
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 14, 12, 14),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: AppText.bodyBold.copyWith(color: enabled ? null : AppColors.textTertiary)),
                const SizedBox(height: 4),
                Text(subtitle, style: AppText.small),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Switch(
            value: value,
            onChanged: onChanged,
            activeTrackColor: AppColors.primary,
          ),
        ],
      ),
    );
  }
}

class _LinkRow extends StatelessWidget {
  const _LinkRow({required this.title, required this.onTap, this.showChevron = true});

  final String title;
  final VoidCallback onTap;
  final bool showChevron;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 18, 12, 18),
        child: Row(
          children: [
            Expanded(child: Text(title, style: AppText.body)),
            if (showChevron) const Icon(Icons.chevron_right, color: AppColors.textTertiary),
          ],
        ),
      ),
    );
  }
}

class _LoadingBox extends StatelessWidget {
  const _LoadingBox({required this.error, required this.onRetry});

  final String? error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return SectionBox(
      child: SizedBox(
        height: 96,
        child: Center(
          child: error == null
              ? const CircularProgressIndicator()
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(error!, style: AppText.caption),
                    TextButton(onPressed: onRetry, child: const Text('다시 시도')),
                  ],
                ),
        ),
      ),
    );
  }
}
