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
import '../../state/app_state.dart';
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
  int _dealVersion = 0; // 시연 버튼으로 타임딜을 만들면 1 올림 → 타임딜 배너를 새로 그려서 다시 불러옴

  // 홈 검색창 (검색 탭으로 가지 않고 홈에서 바로 찾기)
  final _keyword = TextEditingController();
  final _searchFocus = FocusNode();
  Timer? _suggestTimer;
  int _suggestSeq = 0; // 늦게 온 자동완성 응답은 버리기 위한 번호
  List<String> _suggestions = [];
  String? _searched; // 검색한 말 (null 이면 평소 홈)
  Future<StoreSearchResult>? _searchResult;

  // 카테고리 카드가 주황 헤더 위로 겹쳐 올라가는 높이
  static const _overlap = 48.0;

  @override
  void initState() {
    super.initState();
    _searchFocus.addListener(() => setState(() {})); // 포커스가 바뀌면 자동완성 보이기/숨기기
  }

  @override
  void dispose() {
    _suggestTimer?.cancel();
    _keyword.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  // 입력이 멈추고 0.25초 뒤에 자동완성 (글자마다 요청하지 않게)
  void _onKeywordChanged(String text) {
    _suggestTimer?.cancel();
    final query = text.trim();
    if (query.isEmpty) {
      setState(() => _suggestions = []);
      return;
    }
    setState(() {}); // 지우기 버튼 표시
    _suggestTimer = Timer(const Duration(milliseconds: 250), () async {
      final seq = ++_suggestSeq;
      try {
        final list = await AppScope.of(context).api.suggest(query);
        if (!mounted || seq != _suggestSeq) return;
        setState(() => _suggestions = list);
      } catch (_) {
        // 자동완성은 실패해도 검색에는 영향 없음
      }
    });
  }

  // 엔터 또는 추천어 → 홈에서 바로 검색 결과
  void _search([String? word]) {
    final query = (word ?? _keyword.text).trim();
    if (query.isEmpty) return;
    _suggestTimer?.cancel();
    _suggestSeq++;
    _keyword.text = query;
    _searchFocus.unfocus();
    final api = AppScope.of(context).api;
    setState(() {
      _suggestions = [];
      _searched = query;
      _searchResult = api.searchStores(query);
    });
  }

  // 지우기 → 평소 홈으로
  void _clearSearch() {
    _suggestTimer?.cancel();
    _suggestSeq++;
    _keyword.clear();
    _searchFocus.unfocus();
    setState(() {
      _suggestions = [];
      _searched = null;
      _searchResult = null;
    });
  }

  // 입력 중이면 자동완성, 검색했으면 결과, 아니면 평소 홈
  bool get _showSuggestions => _searchFocus.hasFocus && _keyword.text.trim().isNotEmpty;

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

  // 시연용 [T] 버튼: 지금부터 30분짜리 타임딜 (아웃닭 순살 양념치킨 반값)
  Future<void> _startTimeDeal() async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final deal = await AppScope.of(context).api.startDemoTimeDeal();
      if (!mounted) return;
      setState(() => _dealVersion++);
      final end = deal?.endsAt;
      final until = end == null ? '' : ' · ${end.hour}:${end.minute.toString().padLeft(2, '0')}까지';
      messenger.showSnackBar(SnackBar(
        content: Text(deal == null
            ? '타임딜을 만들지 못했어요'
            : '타임딜: ${deal.brandKeyword} ${deal.menuKeyword} ${deal.discountPercent}%$until'),
      ));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  // 시연용 [C] 버튼: 가상 999명 + 나 = 1,000명이 동시에 선착순 쿠폰(100장)을 누르는 상황 (서버 DEMO_RUSH_ENABLED)
  bool _rushing = false;

  Future<void> _startCouponRush() async {
    if (_rushing) return;
    final api = AppScope.of(context).api;
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _rushing = true);
    try {
      final rush = await api.startDemoRush();
      CouponEvent? event;
      for (final e in await api.getCouponEvents()) {
        if (e.eventId == rush.eventId) event = e;
      }
      if (!mounted) return;
      if (event == null) {
        messenger.showSnackBar(const SnackBar(content: Text('시연 쿠폰을 찾지 못했어요')));
        return;
      }
      navigator.push(MaterialPageRoute(builder: (_) => CouponEventScreen(event: event!, rush: true)));
    } on ApiException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('$e')));
    } finally {
      if (mounted) setState(() => _rushing = false);
    }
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
            _Header(
              unread: _unread,
              onBell: _openNotifications,
              onTimeDeal: _startTimeDeal,
              onCouponRush: _startCouponRush,
              overlap: _overlap,
              keyword: _keyword,
              focus: _searchFocus,
              onChanged: _onKeywordChanged,
              onSubmitted: _search,
              onClear: _clearSearch,
            ),
            // 헤더 아래 내용 전체를 위로 올려서 카테고리 카드가 헤더에 겹치게 함
            // (Transform은 자리를 차지하지 않으므로 맨 아래에 overlap만큼 여백이 생김 → 하단 패딩으로 씀)
            Transform.translate(
              offset: const Offset(0, -_overlap),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: _showSuggestions
                      ? [_SuggestionCard(query: _keyword.text.trim(), suggestions: _suggestions, onPick: _search)]
                      : _searched != null
                          ? _searchResults()
                          : _homeContent(app),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // 평소 홈: 카테고리 · 배너 · 우리 동네 맛집
  List<Widget> _homeContent(AppState app) {
    return [
                    ListenableBuilder(
                      listenable: app,
                      builder: (context, _) => _CategoryCard(categories: app.categories),
                    ),
                    const SizedBox(height: 20),
                    _TimeDealBanner(key: ValueKey(_dealVersion)),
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
    ];
  }

  // 홈 검색 결과 (검색 탭과 같은 API: 가게 이름 일치 → 가까운 순, 일치한 메뉴, 오타 고침)
  List<Widget> _searchResults() {
    return [
      FutureBuilder<StoreSearchResult>(
        future: _searchResult,
        builder: (context, snapshot) {
          final result = snapshot.data;
          final children = <Widget>[
            Container(
              padding: const EdgeInsets.fromLTRB(18, 16, 10, 16),
              decoration: BoxDecoration(
                color: AppColors.background,
                borderRadius: BorderRadius.circular(20),
                boxShadow: cardShadowStrong,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text.rich(
                          TextSpan(children: [
                            TextSpan(text: "'${result?.correctedQuery ?? _searched}'",
                                style: const TextStyle(color: AppColors.primary)),
                            const TextSpan(text: ' 검색 결과'),
                            if (result != null) TextSpan(text: ' ${result.stores.length}곳',
                                style: const TextStyle(color: AppColors.textSecondary, fontWeight: FontWeight.w500)),
                          ]),
                          style: AppText.subtitle.copyWith(fontWeight: FontWeight.w800),
                        ),
                        if (result?.correctedQuery != null) ...[
                          const SizedBox(height: 4),
                          Text("'$_searched' 대신 '${result!.correctedQuery}'(으)로 찾았어요", style: AppText.caption),
                        ],
                      ],
                    ),
                  ),
                  TextButton(onPressed: _clearSearch, child: const Text('홈으로')),
                ],
              ),
            ),
            const SizedBox(height: 16),
          ];
          if (snapshot.hasError) {
            children.add(Padding(
              padding: const EdgeInsets.all(32),
              child: Text('${snapshot.error}', style: AppText.caption, textAlign: TextAlign.center),
            ));
          } else if (result == null) {
            children.add(const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator())));
          } else if (result.stores.isEmpty) {
            children.add(const EmptyView(emoji: '🔍', message: '검색 결과가 없어요.\n다른 키워드로 찾아보세요.'));
          } else {
            for (final s in result.stores) {
              final menus = result.matchedMenus[s.storeId] ?? const [];
              children.add(StoreCard(store: s, showFavorite: true));
              if (menus.isNotEmpty) {
                children.add(Padding(
                  padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
                  child: Text('메뉴: ${menus.join(', ')}',
                      maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: AppText.caption.copyWith(color: AppColors.textSecondary)),
                ));
              }
              children.add(const SizedBox(height: 16));
            }
          }
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children);
        },
      ),
    ];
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
  const _Header({
    required this.unread,
    required this.onBell,
    required this.onTimeDeal,
    required this.onCouponRush,
    required this.overlap,
    required this.keyword,
    required this.focus,
    required this.onChanged,
    required this.onSubmitted,
    required this.onClear,
  });

  final int unread;
  final VoidCallback onBell;
  final VoidCallback onTimeDeal; // 시연용 타임딜 만들기
  final VoidCallback onCouponRush; // 시연용 쿠폰 1,000명 동시 접속
  final double overlap;
  final TextEditingController keyword;
  final FocusNode focus;
  final ValueChanged<String> onChanged;
  final ValueChanged<String> onSubmitted;
  final VoidCallback onClear;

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
                      // 시연용: 누르면 30분짜리 타임딜 (아웃닭 순살 양념치킨 반값)
                      IconButton(
                        onPressed: onTimeDeal,
                        tooltip: '타임딜 시작 (시연용)',
                        style: IconButton.styleFrom(
                          backgroundColor: Colors.white.withValues(alpha: 0.18),
                          fixedSize: const Size(44, 44),
                        ),
                        icon: const Text('T',
                            style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: Colors.white)),
                      ),
                      const SizedBox(width: 6),
                      // 시연용: 누르면 가상 999명과 같이 선착순 쿠폰 100장에 줄 서기
                      IconButton(
                        onPressed: onCouponRush,
                        tooltip: '쿠폰 1,000명 동시 접속 (시연용)',
                        style: IconButton.styleFrom(
                          backgroundColor: Colors.white.withValues(alpha: 0.18),
                          fixedSize: const Size(44, 44),
                        ),
                        icon: const Text('C',
                            style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: Colors.white)),
                      ),
                      const SizedBox(width: 6),
                      IconButton(
                        onPressed: () => showVoiceOrderSheet(context),
                        tooltip: '띠비에게 말로 주문하기',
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
                  // 검색창: 홈에서 바로 입력 → 자동완성 → 엔터로 결과 (검색 탭으로 넘어가지 않음)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: Container(
                      height: 50,
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(16),
                        boxShadow: const [
                          BoxShadow(color: Color(0x2EA03C14), offset: Offset(0, 6), blurRadius: 16),
                        ],
                      ),
                      child: Row(
                        children: [
                          const SizedBox(width: 16),
                          const Icon(Icons.search, size: 22, color: AppColors.textSecondary),
                          const SizedBox(width: 10),
                          Expanded(
                            child: TextField(
                              controller: keyword,
                              focusNode: focus,
                              onChanged: onChanged,
                              onSubmitted: onSubmitted,
                              textInputAction: TextInputAction.search,
                              maxLength: 30,
                              style: AppText.body,
                              decoration: InputDecoration(
                                hintText: '가게나 메뉴를 검색해 보세요',
                                hintStyle: AppText.body.copyWith(color: AppColors.textTertiary),
                                border: InputBorder.none,
                                counterText: '',
                                isDense: true,
                              ),
                            ),
                          ),
                          ValueListenableBuilder<TextEditingValue>(
                            valueListenable: keyword,
                            builder: (context, value, _) => value.text.isEmpty
                                ? const SizedBox(width: 12)
                                : IconButton(
                                    onPressed: onClear,
                                    tooltip: '지우기',
                                    icon: const Icon(Icons.cancel, size: 20, color: AppColors.textTertiary),
                                  ),
                          ),
                        ],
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

/// 헤더에 겹쳐 올라가는 흰 카테고리 카드 (한 줄, 옆으로 스와이프, 서버 sort_order 순서)
/// 한 화면에 5개 반쯤 보이게 해서 옆으로 더 있다는 걸 알 수 있게 함
class _CategoryCard extends StatelessWidget {
  const _CategoryCard({required this.categories});

  final List<StoreCategory> categories;

  static const _itemWidth = 68.0;
  static const _itemHeight = 84.0;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(20),
        boxShadow: cardShadowStrong,
      ),
      child: SizedBox(
        height: _itemHeight,
        // 웹(크롬)에서는 기본으로 마우스 드래그 스크롤이 안 돼서 마우스도 허용
        child: ScrollConfiguration(
          behavior: ScrollConfiguration.of(context).copyWith(
            dragDevices: {PointerDeviceKind.touch, PointerDeviceKind.mouse, PointerDeviceKind.trackpad},
          ),
          child: ListView.builder(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            itemCount: categories.length,
            itemExtent: _itemWidth,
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

/// 입력 중 자동완성 (카테고리 카드 자리에 겹쳐서 보여 줌)
class _SuggestionCard extends StatelessWidget {
  const _SuggestionCard({required this.query, required this.suggestions, required this.onPick});

  final String query;
  final List<String> suggestions;
  final ValueChanged<String> onPick;

  @override
  Widget build(BuildContext context) {
    final words = suggestions.where((w) => w != query).toList();
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(20),
        boxShadow: cardShadowStrong,
      ),
      child: Column(
        children: [
          // 맨 위는 입력한 말 그대로 검색
          _SuggestionRow(icon: Icons.search, text: "'$query' 검색", bold: true, onTap: () => onPick(query)),
          for (final w in words.take(6)) _SuggestionRow(icon: Icons.north_west, text: w, onTap: () => onPick(w)),
        ],
      ),
    );
  }
}

class _SuggestionRow extends StatelessWidget {
  const _SuggestionRow({required this.icon, required this.text, required this.onTap, this.bold = false});

  final IconData icon;
  final String text;
  final VoidCallback onTap;
  final bool bold;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
        child: Row(
          children: [
            Icon(icon, size: 18, color: bold ? AppColors.primary : AppColors.textTertiary),
            const SizedBox(width: 12),
            Expanded(
              child: Text(text,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: bold ? AppText.bodyBold : AppText.body),
            ),
          ],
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
  const _TimeDealBanner({super.key});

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
  static const _height = 136.0;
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
    return Column(
      children: [
        SizedBox(
          height: _height,
          // 웹에서도 마우스로 끌어 넘길 수 있게
          child: ScrollConfiguration(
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
        ),
        // 아래 점 (몇 번째 쿠폰인지)
        if (_events.length > 1) ...[
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (var i = 0; i < _events.length; i++)
                AnimatedContainer(
                  duration: const Duration(milliseconds: 250),
                  margin: const EdgeInsets.symmetric(horizontal: 3),
                  width: i == _index ? 18 : 6,
                  height: 6,
                  decoration: BoxDecoration(
                    color: i == _index ? AppColors.primary : AppColors.border,
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
            ],
          ),
        ],
      ],
    );
  }
}

// 배너 한 장: 쿠폰 티켓 모양 (왼쪽 주황 금액 | 점선·반원 홈 | 오른쪽 이름·남은 수량·받기 버튼)
class _CouponSlide extends StatelessWidget {
  const _CouponSlide({required this.event, required this.onTap});

  final CouponEvent event;
  final VoidCallback onTap;

  static const _stubWidth = 112.0; // 왼쪽 금액 칸 너비
  static const _notch = 9.0; // 반원 홈 반지름

  @override
  Widget build(BuildContext context) {
    final soldOut = event.soldOut && !event.issued && !event.upcoming;
    final live = !event.issued && !event.upcoming && !soldOut; // 지금 받을 수 있음

    // 위 작은 배지 + 아래 설명
    final String badge;
    final Color badgeColor;
    final String desc;
    if (event.issued) {
      badge = '받은 쿠폰';
      badgeColor = AppColors.success;
      desc = '주문할 때 바로 쓸 수 있어요';
    } else if (event.upcoming && event.startsAt != null) {
      final window = couponWindowLabel(event);
      badge = '${couponTime(event.startsAt!)} 오픈';
      badgeColor = AppColors.textPrimary;
      desc = '${window ?? '선착순'}${event.notifyRequested ? ' · 알림 신청됨' : ' · 알림 받고 바로 받기'}';
    } else if (soldOut) {
      badge = '선착순 마감';
      badgeColor = AppColors.textTertiary;
      desc = '다음 쿠폰을 기다려 주세요';
    } else {
      badge = '선착순 ${comma(event.totalQuantity)}장';
      badgeColor = AppColors.danger;
      desc = '${comma(event.remaining)}장 남았어요';
    }
    final minOrder = event.minOrderAmount > 0 ? '${won(event.minOrderAmount)} 이상 주문 시' : '모든 주문';
    final ratio = event.totalQuantity == 0 ? 0.0 : (event.remaining / event.totalQuantity).clamp(0.0, 1.0);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 1, vertical: 2),
      child: Container(
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(18), boxShadow: cardShadowStrong),
        child: Stack(
          children: [
            Material(
              color: AppColors.background,
              borderRadius: BorderRadius.circular(18),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: onTap,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // 왼쪽: 금액
                    Container(
                      width: _stubWidth,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: soldOut
                              ? const [Color(0xFFC9CED6), Color(0xFFB0B8C1)]
                              : const [Color(0xFFFF8A50), AppColors.primary],
                        ),
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 8),
                              child: Text.rich(
                                TextSpan(children: [
                                  TextSpan(text: comma(event.discountAmount),
                                      style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w900)),
                                  const TextSpan(text: '원', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                                ]),
                                style: AppText.title.copyWith(color: Colors.white, height: 1.1),
                              ),
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text('할인 쿠폰',
                              style: AppText.small.copyWith(color: Colors.white.withValues(alpha: 0.9), fontWeight: FontWeight.w700)),
                        ],
                      ),
                    ),
                    // 가운데 점선
                    const SizedBox(width: 1, child: CustomPaint(painter: _DashedLine())),
                    // 오른쪽: 이름 · 남은 수량 · 받기
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(14, 10, 12, 10),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
                                    decoration: BoxDecoration(
                                      color: badgeColor.withValues(alpha: 0.1),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Text(badge,
                                        style: AppText.small.copyWith(color: badgeColor, fontWeight: FontWeight.w800)),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(event.name,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: AppText.bodyBold.copyWith(fontSize: 15, fontWeight: FontWeight.w800)),
                                  const SizedBox(height: 2),
                                  Text(minOrder,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: AppText.small.copyWith(color: AppColors.textSecondary)),
                                  const SizedBox(height: 6),
                                  if (live) ...[
                                    // 남은 수량 막대 (줄어드는 게 보여서 선착순 느낌)
                                    ClipRRect(
                                      borderRadius: BorderRadius.circular(3),
                                      child: LinearProgressIndicator(
                                        value: ratio,
                                        minHeight: 5,
                                        backgroundColor: AppColors.section,
                                        color: ratio < 0.2 ? AppColors.danger : AppColors.primary,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                  ],
                                  Text(desc,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: AppText.small.copyWith(
                                        color: live && ratio < 0.2 ? AppColors.danger : AppColors.textSecondary,
                                        fontWeight: live ? FontWeight.w700 : FontWeight.w500,
                                      )),
                                ],
                              ),
                            ),
                            const SizedBox(width: 10),
                            _CouponAction(
                              issued: event.issued,
                              upcoming: event.upcoming,
                              notify: event.notifyRequested,
                              soldOut: soldOut,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            // 위·아래 반원 홈 (바탕색 원을 겹쳐서 티켓처럼 보이게)
            for (final top in [true, false])
              Positioned(
                left: _stubWidth - _notch + 0.5,
                top: top ? -_notch : null,
                bottom: top ? null : -_notch,
                child: IgnorePointer(
                  child: Container(
                    width: _notch * 2,
                    height: _notch * 2,
                    decoration: const BoxDecoration(color: AppColors.warmBackground, shape: BoxShape.circle),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

// 쿠폰 가운데 세로 점선
class _DashedLine extends CustomPainter {
  const _DashedLine();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = AppColors.border
      ..strokeWidth = 1.2;
    const dash = 4.0, gap = 4.0;
    for (var y = 12.0; y < size.height - 12; y += dash + gap) {
      canvas.drawLine(Offset(0, y), Offset(0, y + dash), paint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

// 오른쪽 동그란 버튼: 받기(다운로드) / 받음(체크) / 오픈 예정(종) / 마감
class _CouponAction extends StatelessWidget {
  const _CouponAction({required this.issued, required this.upcoming, required this.notify, required this.soldOut});

  final bool issued;
  final bool upcoming;
  final bool notify;
  final bool soldOut;

  @override
  Widget build(BuildContext context) {
    final IconData icon;
    final String label;
    final Color bg;
    final Color fg;
    if (issued) {
      icon = Icons.check_rounded;
      label = '받음';
      bg = AppColors.successLight;
      fg = AppColors.success;
    } else if (upcoming) {
      icon = notify ? Icons.notifications_active : Icons.notifications_none;
      label = notify ? '알림 ON' : '알림';
      bg = AppColors.section;
      fg = AppColors.textPrimary;
    } else if (soldOut) {
      icon = Icons.block;
      label = '마감';
      bg = AppColors.section;
      fg = AppColors.textTertiary;
    } else {
      icon = Icons.download_rounded;
      label = '받기';
      bg = AppColors.primary;
      fg = Colors.white;
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(color: bg, shape: BoxShape.circle),
          child: Icon(icon, size: 22, color: fg),
        ),
        const SizedBox(height: 4),
        Text(label, style: AppText.small.copyWith(color: fg == Colors.white ? AppColors.primary : fg, fontWeight: FontWeight.w800)),
      ],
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
