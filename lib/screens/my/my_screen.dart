import 'package:material_ui/material_ui.dart';

import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../state/app_scope.dart';
import '../address/address_list_screen.dart';
import '../auth/login_screen.dart';
import '../main_shell.dart';
import '../review/my_reviews_screen.dart';
import '../support/support_screen.dart';
import 'coupon_box_screen.dart';
import 'profile_edit_screen.dart';
import 'settings_screen.dart';

/// USR-03_마이
class MyScreen extends StatelessWidget {
  const MyScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final app = scope.app;
    return Scaffold(
      body: SafeArea(
        child: ListenableBuilder(
          listenable: app,
          builder: (context, _) => ListView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
            children: [
              Row(
                children: [
                  Expanded(child: Text('마이 띱', style: AppText.headline.copyWith(fontWeight: FontWeight.w800))),
                  IconButton(
                    tooltip: '설정',
                    icon: const Icon(Icons.settings_outlined, size: 26),
                    onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const SettingsScreen())),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: AppColors.primary,
                  borderRadius: BorderRadius.circular(22),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 56,
                      height: 56,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.22), shape: BoxShape.circle),
                      child: Text(app.user?.emoji ?? '🤖', style: const TextStyle(fontSize: 28)),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('${app.user?.nickname ?? '손님'}님, 반가워요!',
                              style: AppText.title.copyWith(color: Colors.white, fontSize: 19, fontWeight: FontWeight.w800)),
                          const SizedBox(height: 2),
                          Text(app.user?.loginId ?? '', style: AppText.caption.copyWith(color: const Color(0xFFFFE3D6))),
                        ],
                      ),
                    ),
                    // 프로필 꾸미기 (이모지·닉네임)
                    Material(
                      color: Colors.white.withValues(alpha: 0.22),
                      borderRadius: BorderRadius.circular(999),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(999),
                        onTap: () =>
                            Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ProfileEditScreen())),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                          child: Text('꾸미기',
                              style: AppText.caption.copyWith(color: Colors.white, fontWeight: FontWeight.w700)),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 28),
              _MenuTile(
                icon: Icons.location_on_outlined,
                title: '내 배달 주소',
                subtitle: '집 · 회사 주소 관리',
                onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const AddressListScreen())),
              ),
              _MenuTile(
                icon: Icons.confirmation_number_outlined,
                title: '쿠폰함',
                subtitle: '받은 쿠폰 확인하기',
                onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const CouponBoxScreen())),
              ),
              _MenuTile(
                icon: Icons.rate_review_outlined,
                title: '내가 쓴 리뷰',
                subtitle: '맛있는 경험을 기록해요',
                onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const MyReviewsScreen())),
              ),
              _MenuTile(
                icon: Icons.receipt_long_outlined,
                title: '주문내역',
                subtitle: '지난 주문 다시 보기',
                onTap: () => MainShell.switchTab(context, 3),
              ),
              _MenuTile(
                icon: Icons.headset_mic_outlined,
                title: '고객센터',
                subtitle: '도움이 필요하신가요?',
                onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const SupportScreen())),
              ),
              const SizedBox(height: 12),
              Center(
                child: TextButton(
                  onPressed: () {
                    app.logout();
                    Navigator.of(context).pushAndRemoveUntil(
                      MaterialPageRoute(builder: (_) => const LoginScreen()),
                      (_) => false,
                    );
                  },
                  child: Text('로그아웃', style: AppText.caption),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MenuTile extends StatelessWidget {
  const _MenuTile({required this.icon, required this.title, required this.subtitle, required this.onTap});

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: SectionBox(
        padding: const EdgeInsets.all(16),
        onTap: onTap,
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(color: AppColors.primaryLight, borderRadius: BorderRadius.circular(14)),
              child: Icon(icon, color: AppColors.primary),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: AppText.bodyBold),
                  const SizedBox(height: 4),
                  Text(subtitle, style: AppText.caption),
                ],
              ),
            ),
            const Icon(Icons.chevron_right, color: AppColors.textTertiary),
          ],
        ),
      ),
    );
  }
}
