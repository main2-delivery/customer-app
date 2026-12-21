import 'dart:async';

import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:material_ui/material_ui.dart';

import '../../core/category_image.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/api.dart';
import '../../data/models.dart';
import '../../state/app_scope.dart';
import '../address/address_sheet.dart';
import '../coupon/coupon_event_screen.dart';
import '../main_shell.dart';
import '../notification/notification_screen.dart';
import '../store/store_card.dart';
import '../timedeal/timedeal_screen.dart';
import '../voice/voice_order_sheet.dart';

/// USR-03_홈 (리디자인 시안 A: 주황 헤더 + 겹치는 카테고리 카드)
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

  // 카테고리 카드가 주황 헤더 위로 겹쳐 올라가는 높이
  static const _overlap = 48.0;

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

  void _changeSort(String sort) {
    if (_sort == sort) return;
    setState(() {
      _sort = sort;
      _reload();
    });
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
      backgroundColor: AppColors.warmBackground,
      body: NotificationListener<ScrollNotification>(
        onNotification: _onScroll,
        child: ListView(
          padding: EdgeInsets.zero,
          children: [
            _Header(unread: _unread, onBell: _openNotifications, overlap: _overlap),
            // 헤더 아래 내용 전체를 위로 올려서 카테고리 카드가 헤더에 겹치게 함
            // (Transform은 자리를 차지하지 않으므로 맨 아래에 overlap만큼 여백이 생김 → 하단 패딩으로 씀)
            Transform.translate(
              offset: const Offset(0, -_overlap),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ListenableBuilder(
                      listenable: app,
                      builder: (context, _) => _CategoryCard(categories: app.categories),
                    ),
                    const SizedBox(height: 20),
                    const _TimeDealBanner(),
                    const _CouponBanner(),
                    const SizedBox(height: 28),
                    Row(
                      children: [
                        Expanded(child: Text('우리 동네 맛집', style: AppText.title.copyWith(fontSize: 19))),
                        _SortChip(label: '거리순', selected: _sort == 'distance', onTap: () => _changeSort('distance')),
                        const SizedBox(width: 8),
                        _SortChip(label: '별점순', selected: _sort == 'rating', onTap: () => _changeSort('rating')),
                      ],
                    ),
                    const SizedBox(height: 14),
                    ..._storeList(),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _storeList() {
    if (_error != null && _stores.isEmpty) {
      // 예: 기본 배달 주소가 없으면 서버가 가게 목록을 줄 수 없음
      return [
        Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            children: [
              Text('$_error', style: AppText.caption, textAlign: TextAlign.center),
              const SizedBox(height: 8),
              TextButton(onPressed: () => setState(_reload), child: const Text('다시 시도')),
            ],
          ),
        ),
      ];
    }
    if (_stores.isEmpty && (_loading || _hasMore)) {
      return const [
        Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator())),
      ];
    }
    if (_stores.isEmpty) {
      return const [EmptyView(emoji: '🏪', message: '배달 가능한 가게가 없어요.\n배달 주소를 확인해 주세요.')];
    }
    return [
      for (final s in _stores) ...[
        StoreCard(store: s, showFavorite: true),
        const SizedBox(height: 16),
      ],
      if (_hasMore)
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 16),
          child: Center(child: CircularProgressIndicator()),
        ),
    ];
  }
}

/// 주황 헤더: 주소 + 알림 종 + 인사말 + 검색창
class _Header extends StatelessWidget {
  const _Header({required this.unread, required this.onBell, required this.overlap});

  final int unread;
  final VoidCallback onBell;
  final double overlap;

  /// "서울 마포구 월드컵북로 21" → "월드컵북로 21"
  String _short(String address) {
    final parts = address.split(' ');
    return parts.length > 2 ? parts.sublist(parts.length - 2).join(' ') : address;
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context).app;
    return Container(
      decoration: const BoxDecoration(
        color: AppColors.primary,
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(28)),
      ),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: EdgeInsets.fromLTRB(20, 8, 12, overlap + 24),
          child: ListenableBuilder(
            listenable: app,
            builder: (context, _) {
              final address = app.defaultAddress;
              final nickname = app.user?.nickname;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: InkWell(
                          borderRadius: BorderRadius.circular(10),
                          onTap: () => showAddressSheet(context),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 10),
                            child: Row(
                              children: [
                                const Icon(Icons.location_on_outlined, size: 22, color: Colors.white),
                                const SizedBox(width: 4),
                                Flexible(
                                  child: Text(
                                    address == null ? '배달 주소를 설정해주세요' : '${address.label} · ${_short(address.address)}',
                                    style: AppText.subtitle.copyWith(color: Colors.white, fontSize: 16),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                const Icon(Icons.keyboard_arrow_down, size: 22, color: Colors.white),
                              ],
                            ),
                          ),
                        ),
                      ),
                      IconButton(
                        onPressed: () => showVoiceOrderSheet(context),
                        tooltip: '말로 주문하기',
                        style: IconButton.styleFrom(
                          backgroundColor: Colors.white.withValues(alpha: 0.18),
                          fixedSize: const Size(44, 44),
                        ),
                        icon: const Icon(Icons.mic_none, size: 24, color: Colors.white),
                      ),
                      const SizedBox(width: 6),
                      _NotificationBell(count: unread, onTap: onBell),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: Text(
                      nickname == null || nickname.isEmpty ? '오늘은\n뭐 먹을까요?' : '$nickname님, 오늘은\n뭐 먹을까요?',
                      style: AppText.headline.copyWith(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800, height: 1.3),
                    ),
                  ),
                  const SizedBox(height: 18),
                  // 검색창 → 검색 탭으로
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: Material(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      elevation: 0,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(16),
                        onTap: () => MainShell.switchTab(context, 1),
                        child: Container(
                          height: 50,
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(16),
                            boxShadow: const [
                              BoxShadow(color: Color(0x2EA03C14), offset: Offset(0, 6), blurRadius: 16),
                            ],
                          ),
                          child: Row(
                            children: [
                              const Icon(Icons.search, size: 22, color: AppColors.textSecondary),
                              const SizedBox(width: 10),
                              Text('가게나 메뉴를 검색해 보세요',
                                  style: AppText.body.copyWith(color: AppColors.textTertiary)),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

/// 헤더에 겹쳐 올라가는 흰 카테고리 카드 (2줄, 옆으로 스와이프, 서버 sort_order 순서)
/// 한 화면에 4개 반쯤 보이게 해서 옆으로 더 있다는 걸 알 수 있게 함
class _CategoryCard extends StatelessWidget {
  const _CategoryCard({required this.categories});

  final List<StoreCategory> categories;

  static const _itemWidth = 70.0;
  static const _itemHeight = 80.0;
  static const _rowGap = 8.0;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 14),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(20),
        boxShadow: cardShadowStrong,
      ),
      child: SizedBox(
        height: 2 * _itemHeight + _rowGap,
        // 웹(크롬)에서는 기본으로 마우스 드래그 스크롤이 안 돼서 마우스도 허용
        child: ScrollConfiguration(
          behavior: ScrollConfiguration.of(context).copyWith(
            dragDevices: {PointerDeviceKind.touch, PointerDeviceKind.mouse, PointerDeviceKind.trackpad},
          ),
          child: GridView.builder(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          itemCount: categories.length,
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2, // 2줄
            mainAxisExtent: _itemWidth, // 가로 스크롤이라 main 축 = 칸 너비
            crossAxisSpacing: _rowGap,
            mainAxisSpacing: 2,
          ),
          itemBuilder: (context, i) {
            final c = categories[i];
            return InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () => MainShell.switchTab(context, 1, categoryId: c.categoryId),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  _CategoryIcon(category: c),
                  const SizedBox(height: 6),
                  Text(
                    c.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.caption.copyWith(color: AppColors.textPrimary, fontWeight: FontWeight.w500),
                  ),
                ],
              ),
            );
          },
          ),
        ),
      ),
    );
  }
}

/// 거리순 / 별점순 알약 버튼
class _SortChip extends StatelessWidget {
  const _SortChip({required this.label, required this.selected, required this.onTap});

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? AppColors.primary : AppColors.background,
      shape: StadiumBorder(side: BorderSide(color: selected ? AppColors.primary : AppColors.border)),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: Container(
          height: 38,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          alignment: Alignment.center,
          child: Text(
            label,
            style: AppText.caption.copyWith(
              color: selected ? Colors.white : AppColors.textSecondary,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            ),
          ),
        ),
      ),
    );
  }
}

// 타임딜 배너 (DUDU-113). 타임딜이 없거나 못 불러오면 안 보임
class _TimeDealBanner extends StatefulWidget {
  const _TimeDealBanner();

  @override
  State<_TimeDealBanner> createState() => _TimeDealBannerState();
}

class _TimeDealBannerState extends State<_TimeDealBanner> {
  TimeDeal? _deal;
  bool _started = false;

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
      final deal = await AppScope.of(context).api.getCurrentTimeDeal();
      if (mounted) setState(() => _deal = deal);
    } catch (_) {
      // 배너는 부가 기능이라 실패하면 안 보여 줌
    }
  }

  Future<void> _open() async {
    final deal = _deal;
    if (deal == null) return;
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => TimeDealScreen(deal: deal)));
    if (mounted) _load(); // 돌아오면 마감 여부 다시 확인
  }

  @override
  Widget build(BuildContext context) {
    final deal = _deal;
    if (deal == null) return const SizedBox.shrink();
    final String label;
    final String buttonLabel;
    if (deal.soldOut) {
      label = '타임딜 · 마감';
      buttonLabel = '마감';
    } else if (deal.isOpen) {
      label = '선착순 타임딜 · 진행 중';
      buttonLabel = '보러가기';
    } else {
      label = '선착순 타임딜 · ${deal.startsAt == null ? '곧' : ampmTime(deal.startsAt!)} 시작';
      buttonLabel = '곧 시작';
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: _DarkBanner(
        label: label,
        title: '${deal.brandKeyword} ${deal.menuKeyword} ${deal.discountPercent}%',
        sub: deal.endsAt == null ? '' : '${ampmTime(deal.endsAt!)}까지',
        trailing: SizedBox(
          height: 48,
          child: FilledButton(
            onPressed: deal.isOpen ? _open : null,
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.danger,
              foregroundColor: Colors.white,
              disabledBackgroundColor: Colors.white.withValues(alpha: 0.16),
              disabledForegroundColor: Colors.white70,
              padding: const EdgeInsets.symmetric(horizontal: 18),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            ),
            child: Text(buttonLabel, style: AppText.button),
          ),
        ),
      ),
    );
  }
}

// 선착순 쿠폰 배너 (DUDU-41)
// 진행 중인 쿠폰 이벤트를 옆으로 넘기는 배너로 보여 주고, 누르면 쿠폰 화면(CouponEventScreen)에서 받음
// 이벤트가 없거나 못 불러오면 기존 기본 배너
class _CouponBanner extends StatefulWidget {
  const _CouponBanner();

  @override
  State<_CouponBanner> createState() => _CouponBannerState();
}

class _CouponBannerState extends State<_CouponBanner> {
  static const _height = 132.0;
  static const _autoSlide = Duration(seconds: 4);

  final PageController _controller = PageController();
  List<CouponEvent> _events = const [];
  int _index = 0;
  bool _started = false;
  Timer? _timer;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      _load();
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final events = await AppScope.of(context).api.getCouponEvents();
      if (!mounted) return;
      setState(() {
        _events = events;
        if (_index >= events.length) _index = 0;
      });
      _restartTimer();
    } catch (_) {
      // 배너는 부가 기능이라 실패하면 기본 배너만 보여 줌
    }
  }

  // 2장 이상이면 몇 초마다 다음 장으로 (손으로 넘기면 그때부터 다시 셈)
  void _restartTimer() {
    _timer?.cancel();
    if (_events.length < 2) return;
    _timer = Timer.periodic(_autoSlide, (_) {
      if (!mounted || !_controller.hasClients) return;
      final next = (_index + 1) % _events.length;
      _controller.animateToPage(next, duration: const Duration(milliseconds: 400), curve: Curves.easeOut);
    });
  }

  Future<void> _open(CouponEvent event) async {
    _timer?.cancel();
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => CouponEventScreen(event: event)));
    if (mounted) _load(); // 돌아오면 남은 수량·받음 여부 다시 확인
  }

  @override
  Widget build(BuildContext context) {
    if (_events.isEmpty) return const _Banner();
    return SizedBox(
      height: _height,
      child: Stack(
        children: [
          // 웹에서도 마우스로 끌어 넘길 수 있게
          ScrollConfiguration(
            behavior: ScrollConfiguration.of(context).copyWith(
              dragDevices: {PointerDeviceKind.touch, PointerDeviceKind.mouse, PointerDeviceKind.trackpad},
            ),
            child: PageView.builder(
              controller: _controller,
              itemCount: _events.length,
              onPageChanged: (i) {
                setState(() => _index = i);
                _restartTimer();
              },
              itemBuilder: (context, i) => _CouponSlide(event: _events[i], onTap: () => _open(_events[i])),
            ),
          ),
          // 오른쪽 아래 "1 / 3"
          if (_events.length > 1)
            Positioned(
              right: 14,
              bottom: 12,
              child: IgnorePointer(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.35),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text('${_index + 1} / ${_events.length}',
                      style: AppText.small.copyWith(color: Colors.white, fontWeight: FontWeight.w600)),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

// 배너 한 장: 위 작은 문구 + 이벤트 이름 + 크게 할인 금액, 오른쪽에 쿠폰 그림
class _CouponSlide extends StatelessWidget {
  const _CouponSlide({required this.event, required this.onTap});

  final CouponEvent event;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final String top;
    if (event.issued) {
      top = '받은 쿠폰 · 주문할 때 바로 써요';
    } else if (event.upcoming && event.startsAt != null) {
      // 시작 전: "오후 5:00 오픈 · 10분 한정" (알림 신청했으면 표시)
      final window = couponWindowLabel(event);
      top = '${couponTime(event.startsAt!)} 오픈${window == null ? '' : ' · $window'}'
          '${event.notifyRequested ? ' · 알림 신청됨' : ''}';
    } else if (event.soldOut) {
      top = '선착순 마감';
    } else {
      top = '선착순 ${comma(event.totalQuantity)}장 · ${comma(event.remaining)}장 남았어요!';
    }
    final dimmed = event.soldOut && !event.issued && !event.upcoming;
    return Material(
      color: dimmed ? AppColors.textSecondary : AppColors.textPrimary,
      borderRadius: BorderRadius.circular(20),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 16, 16),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(top,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.caption.copyWith(color: AppColors.primarySoft, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 4),
                    Text(event.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.title.copyWith(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w800)),
                    Text('${won(event.discountAmount)} 할인',
                        style: AppText.title.copyWith(color: AppColors.primarySoft, fontSize: 22, fontWeight: FontWeight.w800)),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              _CouponTicket(issued: event.issued, upcoming: event.upcoming, notify: event.notifyRequested),
            ],
          ),
        ),
      ),
    );
  }
}

// 오른쪽 쿠폰 그림 (그림 파일 없이 그림)
class _CouponTicket extends StatelessWidget {
  const _CouponTicket({required this.issued, this.upcoming = false, this.notify = false});

  final bool issued;
  final bool upcoming; // 시작 전
  final bool notify; // 오픈 알림 신청함

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 72,
      height: 72,
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16)),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(issued ? '✅' : upcoming ? (notify ? '🔔' : '⏰') : '🎟️', style: const TextStyle(fontSize: 26)),
          const SizedBox(height: 2),
          Text(issued ? '받음' : upcoming ? (notify ? '알림 ON' : '오픈 예정') : '쿠폰',
              style: AppText.small.copyWith(color: AppColors.textPrimary, fontWeight: FontWeight.w800)),
        ],
      ),
    );
  }
}

// 진행 중인 쿠폰 이벤트가 없을 때 보여 주는 기본 배너
class _Banner extends StatelessWidget {
  const _Banner();

  @override
  Widget build(BuildContext context) {
    return const _DarkBanner(
      label: '맛있는 첫 만남',
      title: '첫 주문 배달비 0원',
      sub: '로봇이 문 앞까지 배달해 드려요',
      trailing: FoodImage(emoji: '🍛', width: 64, height: 64, radius: 32),
    );
  }
}

/// 진한 남색 띠 배너 (쿠폰 / 기본 배너 공통)
class _DarkBanner extends StatelessWidget {
  const _DarkBanner({required this.label, required this.title, required this.sub, required this.trailing});

  final String label;
  final String title;
  final String sub;
  final Widget trailing;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 18, 16, 18),
      decoration: BoxDecoration(
        color: AppColors.textPrimary,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: AppText.caption.copyWith(color: AppColors.primarySoft, fontWeight: FontWeight.w700)),
                const SizedBox(height: 4),
                Text(title, style: AppText.title.copyWith(color: Colors.white, fontSize: 19, fontWeight: FontWeight.w800)),
                const SizedBox(height: 2),
                Text(sub, style: AppText.caption.copyWith(color: AppColors.textTertiary)),
              ],
            ),
          ),
          const SizedBox(width: 12),
          trailing,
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
      width: 48,
      height: 48,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: AppColors.primaryLight, borderRadius: BorderRadius.circular(18)),
      child: Text(category.emoji, style: const TextStyle(fontSize: 26)),
    );
    final path = categoryImage(category.name);
    if (path == null) return fallback;
    return Image.asset(
      path,
      width: 50,
      height: 50,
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
      style: IconButton.styleFrom(
        backgroundColor: Colors.white.withValues(alpha: 0.18),
        fixedSize: const Size(44, 44),
      ),
      icon: Stack(
        clipBehavior: Clip.none,
        children: [
          const Icon(Icons.notifications_none, size: 24, color: Colors.white),
          if (count > 0)
            Positioned(
              right: -6,
              top: -6,
              child: Container(
                constraints: const BoxConstraints(minWidth: 18, minHeight: 18),
                padding: const EdgeInsets.symmetric(horizontal: 4),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: AppColors.textPrimary,
                  borderRadius: BorderRadius.circular(9),
                  border: Border.all(color: AppColors.primary, width: 1.5),
                ),
                child: Text(
                  count > 99 ? '99+' : '$count',
                  style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
