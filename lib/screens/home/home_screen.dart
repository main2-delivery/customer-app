import 'package:material_ui/material_ui.dart';

import '../../core/category_image.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/api.dart';
import '../../data/models.dart';
import '../../state/app_scope.dart';
import '../address/address_sheet.dart';
import '../main_shell.dart';
import '../notification/notification_screen.dart';
import '../store/store_card.dart';

/// USR-03_홈
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  String _sort = 'distance';

  // 가게 목록: 처음엔 20개만 받고, 아래로 내리면 다음 20개 (무한 스크롤)
  final List<Store> _stores = [];
  int _page = 0;
  bool _hasMore = true;
  bool _loading = false;
  Object? _error;
  int _generation = 0; // 정렬을 바꾸면 이전 요청 결과는 버리기 위한 번호
  bool _started = false;
  int _unread = 0; // 안 읽은 알림 개수 (종 아이콘 숫자)

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      _reload();
      _loadUnread();
    }
  }

  // 안 읽은 알림 개수만 받음 (실패하면 숫자만 안 보임)
  Future<void> _loadUnread() async {
    try {
      final result = await AppScope.of(context).api.getNotifications(size: 1);
      if (mounted) setState(() => _unread = result.unreadCount);
    } catch (_) {}
  }

  // 알림센터를 닫고 돌아오면 숫자 다시 받음
  Future<void> _openNotifications() async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => const NotificationScreen()));
    _loadUnread();
  }

  void _reload() {
    _generation++;
    _stores.clear();
    _page = 0;
    _hasMore = true;
    _loading = false;
    _error = null;
    _loadMore();
  }

  Future<void> _loadMore() async {
    if (_loading || !_hasMore) return;
    final api = AppScope.of(context).api;
    final generation = _generation;
    _loading = true;
    try {
      final next = await api.getStores(sort: _sort, page: _page);
      if (!mounted || generation != _generation) return;
      setState(() {
        _stores.addAll(next);
        _page++;
        // 별점순은 한 번에 받아서 정렬하므로 다음 페이지 없음
        _hasMore = _sort == 'distance' && next.length == storePageSize;
        _loading = false;
      });
    } catch (e) {
      if (!mounted || generation != _generation) return;
      setState(() {
        _error = e;
        _loading = false;
      });
    }
  }

  // 목록 끝에 가까워지면 다음 페이지
  bool _onScroll(ScrollNotification n) {
    if (n.metrics.extentAfter < 600) _loadMore();
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context).app;
    return Scaffold(
      body: SafeArea(
        child: NotificationListener<ScrollNotification>(
          onNotification: _onScroll,
          child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          children: [
            // 주소 선택 + 알림 종
            Row(
              children: [
                Expanded(
                  child: ListenableBuilder(
                    listenable: app,
                    builder: (context, _) {
                      final address = app.defaultAddress;
                      return InkWell(
                        onTap: () => showAddressSheet(context),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          child: Row(
                            children: [
                              Flexible(
                                child: Text(
                                  address == null ? '배달 주소를 설정해주세요' : '${address.label}  ·  ${_short(address.address)}',
                                  style: AppText.subtitle,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              const Icon(Icons.keyboard_arrow_down, size: 22),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
                _NotificationBell(count: _unread, onTap: _openNotifications),
              ],
            ),
            const SizedBox(height: 12),
            // 검색창 → 검색 탭으로
            SectionBox(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              onTap: () => MainShell.switchTab(context, 1),
              child: Row(
                children: [
                  const Icon(Icons.search, size: 20, color: AppColors.textSecondary),
                  const SizedBox(width: 8),
                  Text('오늘은 어떤 메뉴가 당기세요?', style: AppText.body.copyWith(color: AppColors.textTertiary)),
                ],
              ),
            ),
            const SizedBox(height: 20),
            // 카테고리 전체 (한 줄에 4개씩, 서버 sort_order 순서)
            GridView.count(
              crossAxisCount: 4,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 12,
              childAspectRatio: 0.9,
              children: [
                for (final c in app.categories)
                  InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () => MainShell.switchTab(context, 1, categoryId: c.categoryId),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        _CategoryIcon(category: c),
                        const SizedBox(height: 6),
                        Text(c.name, style: AppText.small.copyWith(color: AppColors.textPrimary)),
                      ],
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            const _CouponBanner(),
            const SizedBox(height: 24),
            Row(
              children: [
                const Expanded(child: Text('우리 동네 맛집', style: AppText.title)),
                PopupMenuButton<String>(
                  initialValue: _sort,
                  onSelected: (v) => setState(() {
                    _sort = v;
                    _reload();
                  }),
                  itemBuilder: (_) => const [
                    PopupMenuItem(value: 'distance', child: Text('거리순')),
                    PopupMenuItem(value: 'rating', child: Text('별점순')),
                  ],
                  child: Row(
                    children: [
                      Text(_sort == 'distance' ? '거리순' : '별점순', style: AppText.caption),
                      const Icon(Icons.keyboard_arrow_down, size: 18, color: AppColors.textSecondary),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (_error != null && _stores.isEmpty)
              // 예: 기본 배달 주소가 없으면 서버가 가게 목록을 줄 수 없음
              Padding(
                padding: const EdgeInsets.all(32),
                child: Column(
                  children: [
                    Text('$_error', style: AppText.caption, textAlign: TextAlign.center),
                    const SizedBox(height: 8),
                    TextButton(onPressed: () => setState(_reload), child: const Text('다시 시도')),
                  ],
                ),
              )
            else if (_stores.isEmpty && (_loading || _hasMore))
              const Padding(
                padding: EdgeInsets.all(40),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_stores.isEmpty)
              const EmptyView(emoji: '🏪', message: '배달 가능한 가게가 없어요.\n배달 주소를 확인해 주세요.')
            else ...[
              for (final s in _stores) ...[
                StoreCard(store: s, showFavorite: true),
                const SizedBox(height: 16),
              ],
              if (_hasMore)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 16),
                  child: Center(child: CircularProgressIndicator()),
                ),
            ],
          ],
          ),
        ),
      ),
    );
  }

  /// "서울 마포구 월드컵북로 21" → "월드컵북로 21"
  String _short(String address) {
    final parts = address.split(' ');
    return parts.length > 2 ? parts.sublist(parts.length - 2).join(' ') : address;
  }
}

// 선착순 쿠폰 배너 (DUDU-41). 진행 중인 이벤트가 없거나 못 불러오면 기존 배너
class _CouponBanner extends StatefulWidget {
  const _CouponBanner();

  @override
  State<_CouponBanner> createState() => _CouponBannerState();
}

class _CouponBannerState extends State<_CouponBanner> {
  CouponEvent? _event;
  bool _started = false;
  bool _issuing = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      _load();
    }
  }

  Future<void> _load() async {
    try {
      final events = await AppScope.of(context).api.getCouponEvents();
      if (mounted) setState(() => _event = events.isEmpty ? null : events.first);
    } catch (_) {
      // 배너는 부가 기능이라 실패하면 기존 배너만 보여 줌
    }
  }

  Future<void> _issue() async {
    final event = _event;
    if (event == null || _issuing || event.issued || event.soldOut) return;
    setState(() => _issuing = true);
    try {
      await AppScope.of(context).api.issueCoupon(event.eventId);
      if (!mounted) return;
      setState(() => _event = event.copyWith(issued: true, remaining: event.remaining - 1));
      showToast(context, '쿠폰을 받았어요! 마이 > 쿠폰함에서 확인할 수 있어요.');
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.code == 'COUPON_ALREADY_ISSUED') {
        setState(() => _event = event.copyWith(issued: true));
      } else if (e.code == 'COUPON_SOLD_OUT') {
        setState(() => _event = event.copyWith(remaining: 0));
      }
      showToast(context, e.message);
    } finally {
      if (mounted) setState(() => _issuing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final event = _event;
    if (event == null) return const _Banner();
    final String buttonLabel;
    if (event.issued) {
      buttonLabel = '받았어요';
    } else if (event.soldOut) {
      buttonLabel = '마감';
    } else {
      buttonLabel = '받기';
    }
    final active = !event.issued && !event.soldOut;
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 14, 14, 14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        gradient: const LinearGradient(colors: [Color(0xFFFF6B35), Color(0xFFFF8F57)]),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  event.soldOut ? '선착순 쿠폰 · 마감' : '선착순 ${comma(event.totalQuantity)}장 · 남은 ${comma(event.remaining)}장',
                  style: AppText.small.copyWith(color: Colors.white),
                ),
                const SizedBox(height: 2),
                Text('${won(event.discountAmount)} 할인 쿠폰', style: AppText.title.copyWith(color: Colors.white)),
                const SizedBox(height: 2),
                Text(
                  '${won(event.minOrderAmount)} 이상 주문 시',
                  style: AppText.small.copyWith(color: Colors.white.withValues(alpha: 0.85)),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(
            height: 40,
            child: FilledButton(
              onPressed: active && !_issuing ? _issue : null,
              style: FilledButton.styleFrom(
                backgroundColor: Colors.white,
                foregroundColor: AppColors.primary,
                disabledBackgroundColor: Colors.white.withValues(alpha: 0.35),
                disabledForegroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 18),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
              ),
              child: _issuing
                  ? const SizedBox(
                      width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.primary))
                  : Text(buttonLabel, style: const TextStyle(fontWeight: FontWeight.w700)),
            ),
          ),
        ],
      ),
    );
  }
}

class _Banner extends StatelessWidget {
  const _Banner();

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 84,
      padding: const EdgeInsets.only(left: 18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        gradient: const LinearGradient(colors: [Color(0xFFFF6B35), Color(0xFFFF8F57)]),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('맛있는 첫 만남', style: AppText.small.copyWith(color: Colors.white)),
                const SizedBox(height: 2),
                Text('첫 주문 배달비 0원', style: AppText.title.copyWith(color: Colors.white)),
              ],
            ),
          ),
          const Padding(
            padding: EdgeInsets.all(8),
            child: FoodImage(emoji: '🍛', width: 80, height: 68, radius: 40),
          ),
        ],
      ),
    );
  }
}

// 카테고리 그림 (그림 파일이 없거나 못 읽으면 이모지로 대신 보여 줌)
class _CategoryIcon extends StatelessWidget {
  const _CategoryIcon({required this.category});

  final StoreCategory category;

  @override
  Widget build(BuildContext context) {
    final fallback = Container(
      width: 56,
      height: 56,
      alignment: Alignment.center,
      decoration: const BoxDecoration(color: AppColors.primaryLight, shape: BoxShape.circle),
      child: Text(category.emoji, style: const TextStyle(fontSize: 26)),
    );
    final path = categoryImage(category.name);
    if (path == null) return fallback;
    return Image.asset(
      path,
      width: 60,
      height: 60,
      fit: BoxFit.contain,
      errorBuilder: (context, error, stack) => fallback,
    );
  }
}

// 오른쪽 위 알림 종 (안 읽은 알림이 있으면 숫자)
class _NotificationBell extends StatelessWidget {
  const _NotificationBell({required this.count, required this.onTap});

  final int count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      onPressed: onTap,
      tooltip: '알림',
      icon: Stack(
        clipBehavior: Clip.none,
        children: [
          const Icon(Icons.notifications_none, size: 26, color: AppColors.textPrimary),
          if (count > 0)
            Positioned(
              right: -4,
              top: -4,
              child: Container(
                constraints: const BoxConstraints(minWidth: 18, minHeight: 18),
                padding: const EdgeInsets.symmetric(horizontal: 4),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: AppColors.primary,
                  borderRadius: BorderRadius.circular(9),
                  border: Border.all(color: Colors.white, width: 1.5),
                ),
                child: Text(
                  count > 99 ? '99+' : '$count',
                  style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w700),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
