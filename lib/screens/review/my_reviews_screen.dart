import 'package:material_ui/material_ui.dart';

import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/api.dart';
import '../../data/models.dart';
import '../../state/app_scope.dart';
import '../store/store_detail_screen.dart';
import 'review_write_screen.dart';

/// USR-10_내가쓴리뷰 / USR-10_리뷰등록_완료토스트
/// 리뷰마다 수정·삭제 (DUDU-82)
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

  void _edit(Review review) {
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => ReviewWriteScreen(review: review)));
  }

  Future<void> _delete(Review review) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('리뷰를 삭제할까요?'),
        content: const Text('삭제한 리뷰는 되돌릴 수 없어요.'),
        actions: [
          TextButton(onPressed: () => Navigator.of(dialogContext).pop(false), child: const Text('취소')),
          TextButton(onPressed: () => Navigator.of(dialogContext).pop(true), child: const Text('삭제')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await AppScope.of(context).app.deleteReview(review);
      if (mounted) showToast(context, '리뷰를 삭제했어요.');
    } on ApiException catch (e) {
      if (mounted) showToast(context, e.message);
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
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(onPressed: () => _edit(r), child: const Text('수정')),
                  TextButton(onPressed: () => _delete(r), child: const Text('삭제')),
                ],
              ),
              const SizedBox(height: 6),
            ],
          ],
        ),
      ),
    );
  }
}
