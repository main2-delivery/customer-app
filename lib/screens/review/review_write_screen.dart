import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/api.dart';
import '../../data/models.dart';
import '../../state/app_scope.dart';
import 'my_reviews_screen.dart';

/// USR-10_리뷰작성 (별점 미선택 / 입력 완료) → USR-10_리뷰등록_완료토스트
/// order를 넘기면 새로 쓰기, review를 넘기면 내 리뷰 수정 (DUDU-82)
class ReviewWriteScreen extends StatefulWidget {
  const ReviewWriteScreen({super.key, this.order, this.review});

  final Order? order;
  final Review? review;

  @override
  State<ReviewWriteScreen> createState() => _ReviewWriteScreenState();
}

class _ReviewWriteScreenState extends State<ReviewWriteScreen> {
  static const _maxLength = 500;
  static const _ratingTexts = ['', '별로였어요', '아쉬웠어요', '괜찮았어요', '맛있었어요', '정말 맛있어요!'];

  // 수정이면 기존 별점·본문을 채워서 시작
  late final _body = TextEditingController(text: widget.review?.body ?? '');
  late int _rating = widget.review?.rating.round() ?? 0;
  bool _saving = false;

  bool get _editing => widget.review != null;

  @override
  void dispose() {
    _body.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() => _saving = true);
    final app = AppScope.of(context).app;
    final review = widget.review;
    try {
      if (review != null) {
        await app.updateReview(reviewId: review.reviewId, rating: _rating, body: _body.text.trim());
      } else {
        await app.writeReview(order: widget.order!, rating: _rating, body: _body.text.trim());
      }
    } on ApiException catch (e) {
      // 이미 쓴 주문(409)·배달 완료 전(400) 등 서버 메시지를 그대로 보여 줌
      if (!mounted) return;
      setState(() => _saving = false);
      showToast(context, e.message);
      return;
    }
    if (!mounted) return;
    if (review != null) {
      showToast(context, '리뷰를 수정했어요.');
      Navigator.of(context).pop();
      return;
    }
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(builder: (_) => const MyReviewsScreen(showRegisteredToast: true)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final order = widget.order;
    final review = widget.review;
    final storeName = order?.storeName ?? review?.storeName ?? '';
    final subText = order != null
        ? '${order.itemSummary}  ·  ${dateDot(order.createdAt)}'
        : '${dateDot(review!.createdAt)} 작성';
    return Scaffold(
      appBar: SubAppBar(title: _editing ? '리뷰 수정' : '리뷰 쓰기'),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
        children: [
          CardBox(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(storeName, style: AppText.subtitle),
                const SizedBox(height: 6),
                Text(subText, style: AppText.small),
              ],
            ),
          ),
          const SizedBox(height: 36),
          const Center(child: Text('오늘의 한 끼는 어떠셨나요?', style: AppText.title)),
          const SizedBox(height: 6),
          Center(child: Text('별점은 필수예요', style: AppText.small)),
          const SizedBox(height: 20),
          Center(child: StarRow(rating: _rating.toDouble(), size: 40, onChanged: (v) => setState(() => _rating = v))),
          const SizedBox(height: 16),
          Center(
            child: Text(
              _rating == 0 ? '별점을 선택해주세요' : _ratingTexts[_rating],
              style: AppText.caption.copyWith(color: _rating == 0 ? AppColors.textSecondary : AppColors.primary),
            ),
          ),
          const SizedBox(height: 32),
          const Text('어떤 점이 좋았나요?', style: AppText.subtitle),
          const SizedBox(height: 12),
          AppInput(
            hint: '음식의 맛, 양, 배달에 대한\n솔직한 이야기를 남겨주세요.',
            controller: _body,
            maxLines: 6,
            maxLength: _maxLength,
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 8),
          Text('리뷰는 다른 이웃의 선택에 큰 도움이 돼요.', style: AppText.small),
        ],
      ),
      bottomNavigationBar: BottomCta(
        child: PrimaryButton(
          label: _editing ? '수정 완료' : '리뷰 등록',
          loading: _saving,
          onPressed: _rating == 0 ? null : _submit,
        ),
      ),
    );
  }
}
