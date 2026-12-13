import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';
import '../../state/app_scope.dart';

/// 마이 > 쿠폰함 (DUDU-41). 쓸 수 있는 쿠폰 먼저, 사용·만료된 쿠폰은 흐리게
class CouponBoxScreen extends StatefulWidget {
  const CouponBoxScreen({super.key});

  @override
  State<CouponBoxScreen> createState() => _CouponBoxScreenState();
}

class _CouponBoxScreenState extends State<CouponBoxScreen> {
  Future<List<MyCoupon>>? _future;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _future ??= AppScope.of(context).api.getMyCoupons();
  }

  void _reload() {
    setState(() {
      _future = AppScope.of(context).api.getMyCoupons();
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: const SubAppBar(title: '쿠폰함'),
      body: FutureBuilder<List<MyCoupon>>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('${snapshot.error}', style: AppText.caption, textAlign: TextAlign.center),
                  TextButton(onPressed: _reload, child: const Text('다시 시도')),
                ],
              ),
            );
          }
          final coupons = snapshot.data ?? const <MyCoupon>[];
          if (coupons.isEmpty) {
            return const EmptyView(emoji: '🎟️', message: '아직 받은 쿠폰이 없어요.\n홈 배너에서 선착순 쿠폰을 받아 보세요.');
          }
          final usableCount = coupons.where((c) => c.usable).length;
          return RefreshIndicator(
            onRefresh: () async => _reload(),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
              children: [
                Text('사용 가능한 쿠폰 $usableCount장', style: AppText.caption),
                const SizedBox(height: 12),
                for (final c in coupons) ...[
                  CouponCard(coupon: c),
                  const SizedBox(height: 12),
                ],
              ],
            ),
          );
        },
      ),
    );
  }
}

/// 쿠폰 1장 카드 (쿠폰함·주문서 쿠폰 선택에서 같이 씀)
class CouponCard extends StatelessWidget {
  const CouponCard({super.key, required this.coupon, this.selected = false, this.disabledReason, this.onTap});

  final MyCoupon coupon;
  final bool selected;
  final String? disabledReason; // 주문서에서 이 주문에 못 쓰는 이유 (최소 주문금액 미달 등)
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final dimmed = !coupon.usable || disabledReason != null;
    final String status;
    if (coupon.used) {
      status = '사용 완료';
    } else if (!coupon.usable) {
      status = '기간 만료';
    } else {
      status = '${dateDot(coupon.expiresAt)}까지';
    }
    return Opacity(
      opacity: dimmed ? 0.45 : 1,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: dimmed ? null : onTap,
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: selected ? AppColors.primaryLight : Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: selected ? AppColors.primary : AppColors.border, width: selected ? 1.5 : 1),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(won(coupon.discountAmount), style: AppText.title.copyWith(color: AppColors.primary)),
                    const SizedBox(height: 4),
                    Text(coupon.name, style: AppText.bodyBold),
                    const SizedBox(height: 4),
                    Text('${won(coupon.minOrderAmount)} 이상 주문 시 · $status', style: AppText.small),
                    if (disabledReason != null) ...[
                      const SizedBox(height: 4),
                      Text(disabledReason!, style: AppText.small.copyWith(color: AppColors.danger)),
                    ],
                  ],
                ),
              ),
              if (onTap != null && !dimmed)
                Icon(
                  selected ? Icons.check_circle : Icons.radio_button_unchecked,
                  color: selected ? AppColors.primary : AppColors.textTertiary,
                ),
            ],
          ),
        ),
      ),
    );
  }
}
