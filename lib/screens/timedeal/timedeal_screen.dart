import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';
import '../../state/app_scope.dart';
import '../store/store_card.dart';

/// 타임딜 가게 목록 (DUDU-113)
/// 여기서 들어간 가게에서 담아야만 반값 (검색·카테고리로 들어가면 정가)
class TimeDealScreen extends StatefulWidget {
  const TimeDealScreen({super.key, required this.deal});

  final TimeDeal deal;

  @override
  State<TimeDealScreen> createState() => _TimeDealScreenState();
}

class _TimeDealScreenState extends State<TimeDealScreen> {
  Future<List<Store>>? _stores;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    _load();
  }

  void _load() {
    setState(() {
      _stores = AppScope.of(context).api.getTimeDealStores(widget.deal.dealId);
    });
  }

  @override
  Widget build(BuildContext context) {
    final deal = widget.deal;
    return Scaffold(
      appBar: const SubAppBar(title: '타임딜'),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
        children: [
          _DealHeader(deal: deal),
          const SizedBox(height: 24),
          if (!deal.isOpen)
            EmptyView(
              emoji: '⏰',
              message: deal.soldOut
                  ? '이번 타임딜은 마감됐어요.'
                  : '${deal.startsAt == null ? '곧' : ampmTime(deal.startsAt!)} 시작해요.',
            )
          else
            FutureBuilder<List<Store>>(
              future: _stores,
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return Column(
                    children: [
                      Text('가게를 불러오지 못했어요.', style: AppText.body),
                      TextButton(onPressed: _load, child: const Text('다시 시도')),
                    ],
                  );
                }
                if (!snapshot.hasData) {
                  return const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator()));
                }
                final stores = snapshot.data!;
                if (stores.isEmpty) {
                  return const EmptyView(emoji: '🛵', message: '내 주소로 배달 가능한 타임딜 가게가 없어요.');
                }
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text('배달 가능한 가게 ${stores.length}곳', style: AppText.subtitle),
                    const SizedBox(height: 12),
                    for (final store in stores) ...[
                      StoreCard(store: store, timeDeal: deal),
                      const SizedBox(height: 16),
                    ],
                  ],
                );
              },
            ),
        ],
      ),
    );
  }
}

// 타임딜 안내 (브랜드·메뉴·할인·규칙)
class _DealHeader extends StatelessWidget {
  const _DealHeader({required this.deal});

  final TimeDeal deal;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(color: AppColors.textPrimary, borderRadius: BorderRadius.circular(20)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            deal.soldOut ? '타임딜 · 마감' : '선착순 타임딜',
            style: AppText.caption.copyWith(color: AppColors.primarySoft, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 6),
          Text(
            '${deal.brandKeyword} ${deal.menuKeyword} ${deal.discountPercent}% 할인',
            style: AppText.title.copyWith(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w800),
          ),
        ],
      ),
    );
  }
}
