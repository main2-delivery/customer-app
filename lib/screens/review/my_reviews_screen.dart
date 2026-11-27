import 'package:material_ui/material_ui.dart';

import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../state/app_scope.dart';
import '../store/store_detail_screen.dart';

/// USR-10_내가쓴리뷰 / USR-10_리뷰등록_완료토스트
class MyReviewsScreen extends StatefulWidget {
  const MyReviewsScreen({super.key, this.showRegisteredToast = false});

  final bool showRegisteredToast;

  @override
  State<MyReviewsScreen> createState() => _MyReviewsScreenState();
}

class _MyReviewsScreenState extends State<MyReviewsScreen> {
  @override
  void initState() {
    super.initState();
    if (widget.showRegisteredToast) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) showToast(context, '🤖  리뷰가 등록되었어요. 소중한 후기 고마워요!');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context).app;
    return Scaffold(
      appBar: const SubAppBar(title: '내가 쓴 리뷰'),
      body: ListenableBuilder(
        listenable: app,
        builder: (context, _) => ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          children: [
            Text('나의 맛있는 기록 ${app.myReviews.length}개', style: AppText.caption),
            const SizedBox(height: 16),
            if (app.myReviews.isEmpty) const EmptyView(emoji: '📝', message: '아직 작성한 리뷰가 없어요.'),
            for (final r in app.myReviews) ...[
              ReviewCard(review: r),
              const SizedBox(height: 14),
            ],
          ],
        ),
      ),
    );
  }
}
