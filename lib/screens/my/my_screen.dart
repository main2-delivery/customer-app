import 'package:material_ui/material_ui.dart';

import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../state/app_scope.dart';
import '../address/address_list_screen.dart';
import '../auth/login_screen.dart';
import '../main_shell.dart';
import '../review/my_reviews_screen.dart';
import 'coupon_box_screen.dart';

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
              const Text('마이 띱', style: AppText.title),
              const SizedBox(height: 20),
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: AppColors.primaryLight,
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: cardShadow,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('${app.user?.nickname ?? '손님'}님, 반가워요!', style: AppText.subtitle),
                    const SizedBox(height: 12),
                    Text(app.user?.loginId ?? '', style: AppText.caption),
                  ],
                ),
              ),
              const SizedBox(height: 28),
              _MenuTile(
                title: '내 배달 주소',
                subtitle: '집 · 회사 주소 관리',
                onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const AddressListScreen())),
              ),
              _MenuTile(
                title: '쿠폰함',
                subtitle: '받은 쿠폰 확인하기',
                onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const CouponBoxScreen())),
              ),
              _MenuTile(
                title: '내가 쓴 리뷰',
                subtitle: '맛있는 경험을 기록해요',
                onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const MyReviewsScreen())),
              ),
              _MenuTile(
                title: '주문내역',
                subtitle: '지난 주문 다시 보기',
                onTap: () => MainShell.switchTab(context, 3),
              ),
              _MenuTile(
                title: '고객센터',
                subtitle: '도움이 필요하신가요?',
                onTap: () => showToast(context, '고객센터 1588-0000 (평일 09:00~18:00)'),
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
  const _MenuTile({required this.title, required this.subtitle, required this.onTap});

  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: SectionBox(
        padding: const EdgeInsets.all(18),
        onTap: onTap,
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: AppText.bodyBold),
                  const SizedBox(height: 4),
                  Text(subtitle, style: AppText.small),
                ],
              ),
            ),
            const Icon(Icons.chevron_right, color: AppColors.textSecondary),
          ],
        ),
      ),
    );
  }
}
