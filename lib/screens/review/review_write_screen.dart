import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';
import '../../state/app_scope.dart';
import 'my_reviews_screen.dart';

/// USR-10_리뷰작성 (별점 미선택 / 입력 완료) → USR-10_리뷰등록_완료토스트
class ReviewWriteScreen extends StatefulWidget {
  const ReviewWriteScreen({super.key, required this.order});

  final Order order;

  @override
  State<ReviewWriteScreen> createState() => _ReviewWriteScreenState();
}

class _ReviewWriteScreenState extends State<ReviewWriteScreen> {
  static const _maxLength = 500;
  static const _ratingTexts = ['', '별로였어요', '아쉬웠어요', '괜찮았어요', '맛있었어요', '정말 맛있어요!'];

  final _body = TextEditingController();
  int _rating = 0;
  bool _saving = false;

  @override
  void dispose() {
    _body.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() => _saving = true);
    await AppScope.of(context).app.writeReview(order: widget.order, rating: _rating, body: _body.text.trim());
    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(builder: (_) => const MyReviewsScreen(showRegisteredToast: true)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final order = widget.order;
    return Scaffold(
      appBar: const SubAppBar(title: '리뷰 쓰기'),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
        children: [
          CardBox(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(order.storeName, style: AppText.subtitle),
                const SizedBox(height: 6),
                Text('${order.itemSummary}  ·  ${dateDot(order.createdAt)}', style: AppText.small),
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
        child: PrimaryButton(label: '리뷰 등록', loading: _saving, onPressed: _rating == 0 ? null : _submit),
      ),
    );
  }
}
