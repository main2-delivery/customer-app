import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'api.dart';
import 'api_config.dart';
import 'http/client_factory.dart';
import 'http/sse.dart';
import 'models.dart';
import 'chat.dart';
import 'voice_order.dart';

/// 실제 백엔드(customer-server)와 통신하는 API
///
/// 사용자는 로그인 쿠키로 정해진다 (DUDU-13·32, docs/auth.md).
/// - 웹: 브라우저가 쿠키를 저장·전송 (fetch credentials: include)
/// - 앱: client_io.dart의 쿠키 보관함이 저장·전송
/// - 액세스 토큰이 만료되면 /auth/refresh로 한 번 재발급하고 원래 요청을 다시 보냄
class HttpDdipApi implements DdipApi {
  HttpDdipApi({http.Client? client}) : _client = client ?? createHttpClient();

  final http.Client _client;

  @override
  void Function()? onUnauthorized;

  /// 재발급 요청은 동시에 하나만 (리프레시 토큰은 한 번 쓰면 폐기되므로 여러 번 보내면 실패함)
  Future<bool>? _refreshing;

  /// 가게 목록에서 받은 가게 (장바구니·주문 화면에서 아이콘·거리 등을 채울 때 씀)
  final Map<int, Store> _storeCache = {};
  // 메뉴 사진 (메뉴 번호 → 사진 주소). 서버 장바구니 응답에는 사진이 없어서 메뉴판에서 받은 값을 씀
  final Map<int, String?> _menuImageCache = {};

  static const _timeout = Duration(seconds: 10);
  // 결제 승인은 서버가 토스 응답을 최대 30초 기다리므로(TossPaymentsClient readTimeout) 그보다 길게
  // 10초로 두면 서버는 승인했는데 앱만 실패로 보여 줌 (결제됨 + 업주에게 주문 도착 + 장바구니 비워짐)
  static const _confirmTimeout = Duration(seconds: 40);
  static const _sseIdleLimit = Duration(seconds: 45); // 서버 하트비트는 15초마다

  // ---------------------------------------------------------------------------
  // 공통
  // ---------------------------------------------------------------------------

  Map<String, String> get _headers => {
        'Content-Type': 'application/json',
        if (ApiConfig.devHeader) 'X-Test-User-Id': ApiConfig.testUserId,
      };

  Uri _uri(String path, [Map<String, String>? query]) {
    final uri = Uri.parse('${ApiConfig.baseUrl}$path');
    return query == null ? uri : uri.replace(queryParameters: query);
  }

  static const _authPath = '/api/customer/auth/';

  /// 로그인이 필요하다는 응답 (만료·위조·로그인 안 함)
  static bool _isUnauthorized(String? code) =>
      code == 'AUTH_TOKEN_EXPIRED' ||
      code == 'COMMON_UNAUTHORIZED' ||
      code == 'AUTH_TOKEN_INVALID' ||
      code == 'AUTH_REFRESH_INVALID';

  /// 요청 + 401이면 재발급 후 한 번 다시 시도. 그래도 안 되면 로그인 화면으로 (onUnauthorized)
  Future<dynamic> _send(String method, String path, {Map<String, String>? query, Object? body, Duration? timeout}) async {
    try {
      return await _sendOnce(method, path, query: query, body: body, timeout: timeout);
    } on ApiException catch (e) {
      final isAuthApi = path.startsWith(_authPath);
      // 액세스 쿠키가 만료됐거나(AUTH_TOKEN_EXPIRED) 브라우저가 지워 버린 경우(COMMON_UNAUTHORIZED) → 리프레시로 살려 봄
      if (!isAuthApi && (e.code == 'AUTH_TOKEN_EXPIRED' || e.code == 'COMMON_UNAUTHORIZED') && await _refreshSession()) {
        return _sendOnce(method, path, query: query, body: body, timeout: timeout);
      }
      if (!isAuthApi && _isUnauthorized(e.code)) onUnauthorized?.call();
      rethrow;
    }
  }

  Future<bool> _refreshSession() => _refreshing ??= _doRefresh().whenComplete(() => _refreshing = null);

  Future<bool> _doRefresh() async {
    try {
      await _sendOnce('POST', '${_authPath}refresh');
      return true;
    } on ApiException {
      return false;
    }
  }

  /// 요청을 보내고 ApiResponse의 data를 꺼냄. 실패하면 서버 에러 메시지로 ApiException
  Future<dynamic> _sendOnce(String method, String path, {Map<String, String>? query, Object? body, Duration? timeout}) async {
    final limit = timeout ?? _timeout;
    final request = http.Request(method, _uri(path, query))..headers.addAll(_headers);
    if (body != null) request.body = jsonEncode(body);

    final http.Response response;
    try {
      final streamed = await _client.send(request).timeout(limit);
      response = await http.Response.fromStream(streamed).timeout(limit);
    } on TimeoutException {
      throw ApiException('서버 응답이 늦어요. 잠시 후 다시 시도해주세요.', code: 'TIMEOUT');
    } catch (_) {
      throw ApiException('서버에 연결할 수 없어요. 서버가 켜져 있는지 확인해주세요.', code: 'NETWORK');
    }
    return _unwrap(response.statusCode, utf8.decode(response.bodyBytes));
  }

  dynamic _unwrap(int statusCode, String body) {
    Map<String, dynamic>? json;
    try {
      json = jsonDecode(body) as Map<String, dynamic>;
    } catch (_) {
      json = null;
    }
    if (json == null) {
      throw ApiException('서버 응답을 읽을 수 없어요. ($statusCode)', code: 'HTTP_$statusCode');
    }
    if (json['success'] != true) {
      final error = json['error'] as Map<String, dynamic>?;
      throw ApiException(
        error?['message'] as String? ?? '요청을 처리하지 못했어요. ($statusCode)',
        code: error?['code'] as String?,
      );
    }
    return json['data'];
  }

  static int _int(Object? value) => (value as num?)?.toInt() ?? 0;
  static double _double(Object? value) => (value as num?)?.toDouble() ?? 0;
  static String _str(Object? value) => value as String? ?? '';

  /// "2026-11-28T18:25:16.8801042" 처럼 소수점 7자리가 와도 읽히게 6자리로 자름
  static DateTime? _date(Object? value) {
    if (value is! String || value.isEmpty) return null;
    var text = value;
    final dot = text.indexOf('.');
    if (dot > 0 && text.length - dot > 7) text = text.substring(0, dot + 7);
    return DateTime.tryParse(text);
  }

  /// "10:00:00" → "10:00"
  static String _time(Object? value) {
    final text = _str(value);
    return text.length >= 5 ? text.substring(0, 5) : text;
  }

  /// 주문번호 표시용 (서버에 주문번호 컬럼이 없어 주문 날짜 + 번호로 만듦)
  static String _orderNo(int orderId, DateTime createdAt) {
    String two(int v) => v.toString().padLeft(2, '0');
    return 'DD${two(createdAt.year % 100)}${two(createdAt.month)}${two(createdAt.day)}-${orderId.toString().padLeft(3, '0')}';
  }

  // ---------------------------------------------------------------------------
  // 인증 (DUDU-13·32)
  // ---------------------------------------------------------------------------

  /// 로그인 → 서버가 access_token(30분)·refresh_token(14일) 쿠키를 줌 → 내 정보 조회
  @override
  Future<User> login(String loginId, String password) async {
    await _send('POST', '${_authPath}login', body: {'loginId': loginId.trim(), 'password': password});
    final user = await me();
    if (user == null) {
      throw ApiException('로그인은 됐지만 쿠키가 저장되지 않았어요. 브라우저 쿠키 설정을 확인해주세요.', code: 'COOKIE_NOT_SAVED');
    }
    return user;
  }

  /// 로그인돼 있으면 내 정보, 아니면 null. 액세스가 만료됐으면 리프레시로 한 번 살려 봄
  @override
  Future<User?> me() async {
    try {
      return _userFrom(await _sendOnce('GET', '${_authPath}me'));
    } on ApiException catch (e) {
      if (!_isUnauthorized(e.code)) rethrow;
      if (!await _refreshSession()) return null;
      try {
        return _userFrom(await _sendOnce('GET', '${_authPath}me'));
      } on ApiException {
        return null;
      }
    }
  }

  User _userFrom(Object? data) {
    final json = data as Map<String, dynamic>;
    return User(
      userId: _int(json['userId']),
      loginId: _str(json['loginId']),
      nickname: _str(json['nickname']),
      name: json['name'] as String?,
      profileEmoji: json['profileEmoji'] as String?,
    );
  }

  /// 리프레시 폐기 + 쿠키 삭제 (서버는 항상 200)
  @override
  Future<void> logout() async {
    try {
      await _sendOnce('POST', '${_authPath}logout');
    } on ApiException {
      // 서버에 못 닿아도 앱은 로그아웃 상태로
    }
  }

  @override
  Future<User> signUp({
    required String loginId,
    required String password,
    required String name,
    required String nickname,
    required String phone,
    bool marketingPush = false,
    bool nightPush = false,
  }) async {
    final data = await _send('POST', '${_authPath}signup', body: {
      'loginId': loginId.trim(),
      'password': password,
      'name': name.trim(),
      'nickname': nickname.trim(),
      'phone': phone.trim(),
      'marketingPush': marketingPush,
      'nightPush': marketingPush && nightPush,
    });
    final json = data is Map<String, dynamic> ? data : const <String, dynamic>{};
    return User(
      userId: _int(json['userId']),
      loginId: loginId.trim(),
      nickname: nickname.trim(),
      name: name.trim(),
      phone: phone.trim(),
    );
  }

  // ---------------------------------------------------------------------------
  // 리뷰 · 주소 검색
  // ---------------------------------------------------------------------------

  @override
  Future<List<Review>> getStoreReviews(int storeId) async {
    final json = await _send('GET', '/api/customer/stores/$storeId/reviews', query: {
      'page': '0',
      'size': '20',
    }) as Map<String, dynamic>;
    final storeName = _storeCache[storeId]?.storeName ?? '';
    final reviews = (json['reviews'] as List<dynamic>? ?? const []).cast<Map<String, dynamic>>();
    return [
      for (final r in reviews)
        Review(
          reviewId: _int(r['reviewId']),
          storeId: storeId,
          storeName: storeName,
          nickname: _str(r['nickname']),
          rating: _double(r['rating']), // 수집(네이버) 리뷰는 별점이 없어서 0
          body: _str(r['body']),
          menuSummary: '', // 서버 리뷰 응답에는 주문 메뉴가 없음
          createdAt: _date(r['createdAt']) ?? DateTime.now(),
          reply: r['reply'] as String?,
        ),
    ];
  }

  // 주소 검색: 서버가 카카오 주소 검색으로 후보 목록을 돌려줌 (DUDU-77)
  // 후보에 좌표(lat, lng)가 들어 있어서, 선택한 주소를 저장할 때 같이 보냄
  @override
  Future<List<AddressSearchResult>> searchAddress(String keyword) async {
    final text = keyword.trim();
    if (text.isEmpty) {
      return [];
    }
    final data = await _send('GET', '/api/customer/addresses/search', query: {'keyword': text}) as List<dynamic>;
    return [
      for (final json in data.cast<Map<String, dynamic>>())
        AddressSearchResult(
          roadAddress: _str(json['roadAddress']),
          buildingName: _str(json['buildingName']),
          zipCode: _str(json['zipCode']),
          jibun: _str(json['jibun']),
          lat: (json['lat'] as num?)?.toDouble(),
          lng: (json['lng'] as num?)?.toDouble(),
        ),
    ];
  }

  // 현재 위치로 주소 찾기: 서버가 좌표를 주소로 바꿔서 한 건 돌려줌
  @override
  Future<AddressSearchResult> reverseGeocode(double lat, double lng) async {
    final json = await _send(
      'GET',
      '/api/customer/addresses/reverse',
      query: {'lat': '$lat', 'lng': '$lng'},
    ) as Map<String, dynamic>;
    return AddressSearchResult(
      roadAddress: _str(json['roadAddress']),
      buildingName: _str(json['buildingName']),
      zipCode: _str(json['zipCode']),
      jibun: _str(json['jibun']),
      lat: (json['lat'] as num?)?.toDouble(),
      lng: (json['lng'] as num?)?.toDouble(),
    );
  }

  // 내가 쓴 리뷰: 최신순 50개. orderId로 "이 주문은 리뷰 작성 완료"를 판단함 (DUDU-82)
  @override
  Future<List<Review>> getMyReviews() async {
    final data = await _send('GET', '/api/customer/reviews/me', query: {'page': '0', 'size': '50'}) as List<dynamic>;
    return [
      for (final r in data.cast<Map<String, dynamic>>())
        Review(
          reviewId: _int(r['reviewId']),
          storeId: _int(r['storeId']),
          storeName: _str(r['storeName']),
          nickname: '',
          rating: _double(r['rating']),
          body: _str(r['body']),
          menuSummary: '', // 서버 응답에 주문 메뉴가 없음
          createdAt: _date(r['createdAt']) ?? DateTime.now(),
          orderId: r['orderId'] == null ? null : _int(r['orderId']),
          reply: r['reply'] as String?,
        ),
    ];
  }

  // 리뷰 작성: 배달 완료·내 주문·주문당 1개는 서버가 검사 (DUDU-28)
  @override
  Future<Review> writeReview({required Order order, required int rating, required String body, required String nickname}) async {
    final r = await _send('POST', '/api/customer/orders/${order.orderId}/review', body: {
      'rating': rating,
      'body': body,
    }) as Map<String, dynamic>;
    return Review(
      reviewId: _int(r['reviewId']),
      storeId: order.storeId,
      storeName: order.storeName,
      nickname: _str(r['nickname']),
      rating: _double(r['rating']),
      body: _str(r['body']),
      menuSummary: order.itemSummary,
      createdAt: _date(r['createdAt']) ?? DateTime.now(),
      orderId: order.orderId,
    );
  }

  // 내 리뷰 수정 (별점·본문만)
  @override
  Future<void> updateReview({required int reviewId, required int rating, required String body}) async {
    await _send('PUT', '/api/customer/reviews/$reviewId', body: {
      'rating': rating,
      'body': body,
    });
  }

  // 내 리뷰 삭제
  @override
  Future<void> deleteReview(int reviewId) async {
    await _send('DELETE', '/api/customer/reviews/$reviewId');
  }

  // ---------------------------------------------------------------------------
  // 가게·메뉴 (DUDU-20, 45)
  // ---------------------------------------------------------------------------

  @override
  Future<List<StoreCategory>> getCategories() async {
    final data = await _send('GET', '/api/customer/categories') as List<dynamic>;
    return [
      for (final json in data.cast<Map<String, dynamic>>())
        StoreCategory(
          categoryId: _int(json['categoryId']),
          name: _str(json['categoryName']),
          emoji: categoryEmoji(_str(json['categoryName'])),
        ),
    ];
  }

  @override
  Future<List<Store>> getStores({
    int? categoryId,
    String? keyword,
    String sort = 'distance',
    int page = 0,
    int size = storePageSize,
  }) async {
    // 검색어·별점순은 받은 목록 안에서 거르고 정렬해야 해서 한 번에 50개(서버 최대)를 받음
    final paged = (keyword?.trim() ?? '').isEmpty && sort == 'distance';
    if (!paged && page > 0) return [];
    final data = await _send('GET', '/api/customer/stores', query: {
      'page': '$page',
      'size': paged ? '$size' : '50',
      if (categoryId != null) 'categoryId': '$categoryId',
      // 서버 기본은 추천순(DUDU-38)이라 거리순·별점순은 직접 알려 줌
      if (sort == 'distance') 'sort': 'DISTANCE',
      if (sort == 'rating') 'sort': 'RATING',
    }) as List<dynamic>;

    var stores = [for (final json in data.cast<Map<String, dynamic>>()) _storeFromList(json)];
    for (final store in stores) {
      _storeCache[store.storeId] = store;
    }

    // 서버 검색 API가 아직 없어서 받은 목록 안에서 가게 이름·카테고리로 거름
    final k = keyword?.trim() ?? '';
    if (k.isNotEmpty) {
      stores = stores.where((s) => s.storeName.contains(k) || s.categoryName.contains(k)).toList();
    }
    return stores;
  }

  @override
  Future<StoreSearchResult> searchStores(String query) async {
    final data = await _send('GET', '/api/customer/search', query: {'q': query.trim(), 'size': '50'})
        as Map<String, dynamic>;
    final stores = <Store>[];
    final matchedMenus = <int, List<String>>{};
    for (final item in (data['stores'] as List<dynamic>? ?? const []).cast<Map<String, dynamic>>()) {
      final store = _storeFromList(item['store'] as Map<String, dynamic>);
      _storeCache[store.storeId] = store;
      stores.add(store);
      matchedMenus[store.storeId] = [
        for (final name in (item['matchedMenus'] as List<dynamic>? ?? const [])) name as String,
      ];
    }
    return StoreSearchResult(
      stores: stores,
      matchedMenus: matchedMenus,
      correctedQuery: data['correctedQuery'] as String?,
    );
  }

  @override
  Future<List<String>> suggest(String query) async {
    final text = query.trim();
    if (text.isEmpty) return [];
    final data = await _send('GET', '/api/customer/search/suggest', query: {'q': text}) as Map<String, dynamic>;
    return [for (final name in (data['suggestions'] as List<dynamic>? ?? const [])) name as String];
  }

  Store _storeFromList(Map<String, dynamic> json) {
    final categoryName = _str(json['categoryName']);
    return Store(
      storeId: _int(json['storeId']),
      categoryId: 0,
      categoryName: categoryName,
      storeName: _str(json['storeName']),
      storePhone: '',
      address: '',
      rating: _double(json['ratingAvg']),
      reviewCount: _int(json['reviewCount']),
      distanceM: _int(json['distanceM']),
      minOrderAmount: _int(json['minOrderAmount']),
      deliveryFee: _int(json['deliveryFee']),
      baseDeliveryFee: (json['baseDeliveryFee'] as num?)?.toInt(),
      surgeLevel: json['surgeLevel'] as String? ?? 'NORMAL',
      openTime: '',
      closeTime: '',
      status: json['status'] as String? ?? 'CLOSED',
      emoji: categoryEmoji(categoryName),
      imageUrl: json['imageUrl'] as String?,
    );
  }

  @override
  Future<Store> getStore(int storeId) async {
    final json = await _send('GET', '/api/customer/stores/$storeId') as Map<String, dynamic>;
    final cached = _storeCache[storeId];
    final store = Store(
      storeId: _int(json['storeId']),
      categoryId: 0,
      categoryName: cached?.categoryName ?? '',
      storeName: _str(json['storeName']),
      storePhone: cached?.storePhone ?? '',
      address: cached?.address ?? '',
      rating: _double(json['ratingAvg']),
      reviewCount: _int(json['reviewCount']),
      distanceM: cached?.distanceM ?? 0,
      minOrderAmount: _int(json['minOrderAmount']),
      deliveryFee: _int(json['deliveryFee']),
      baseDeliveryFee: (json['baseDeliveryFee'] as num?)?.toInt(),
      surgeLevel: json['surgeLevel'] as String? ?? 'NORMAL',
      openTime: _time(json['openTime']),
      closeTime: _time(json['closeTime']),
      status: json['status'] as String? ?? 'CLOSED',
      emoji: cached?.emoji ?? '🍽️',
      imageUrl: json['imageUrl'] as String? ?? cached?.imageUrl,
    );
    _storeCache[storeId] = store;
    return store;
  }

  @override
  Future<List<Menu>> getMenus(int storeId) async {
    final data = await _send('GET', '/api/customer/stores/$storeId/menus') as List<dynamic>;
    final emoji = _storeCache[storeId]?.emoji ?? '🍽️';
    for (final json in data.cast<Map<String, dynamic>>()) {
      _menuImageCache[_int(json['menuId'])] = json['imageUrl'] as String?;   // 장바구니 사진용
    }
    return [
      for (final json in data.cast<Map<String, dynamic>>())
        Menu(
          menuId: _int(json['menuId']),
          storeId: storeId,
          menuName: _str(json['menuName']),
          menuCategory: json['representative'] == true ? '대표 메뉴' : '메뉴',
          price: (json['price'] as num?)?.toInt(),
          emoji: emoji,
          description: json['description'] as String?,
          isSoldOut: json['soldOut'] == true,
          isRepresentative: json['representative'] == true,
          imageUrl: json['imageUrl'] as String?,
        ),
    ];
  }

  // ---------------------------------------------------------------------------
  // 찜 (DUDU-76)
  // ---------------------------------------------------------------------------

  // ---------------------------------------------------------------------------
  // 타임딜 (DUDU-113)
  // ---------------------------------------------------------------------------

  @override
  Future<TimeDeal?> getCurrentTimeDeal() async {
    final json = await _send('GET', '/api/customer/timedeals/current');
    if (json == null) return null; // 진행 중인 타임딜 없음
    final data = json as Map<String, dynamic>;
    return TimeDeal(
      dealId: _int(data['dealId']),
      brandKeyword: _str(data['brandKeyword']),
      menuKeyword: _str(data['menuKeyword']),
      discountPercent: _int(data['discountPercent']),
      status: _str(data['status']),
      startsAt: _date(data['startsAt']),
      endsAt: _date(data['endsAt']),
    );
  }

  // 시연 버튼: 서버가 아웃닭 순살 양념치킨 반값 30분짜리를 만듦 → 만든 뒤 현재 타임딜을 다시 받음
  @override
  Future<TimeDeal?> startDemoTimeDeal() async {
    await _send('POST', '/api/customer/timedeals/demo');
    return getCurrentTimeDeal();
  }

  @override
  Future<List<Store>> getTimeDealStores(int dealId) async {
    final data = await _send('GET', '/api/customer/timedeals/$dealId/stores') as List<dynamic>;
    final stores = [for (final json in data.cast<Map<String, dynamic>>()) _storeFromList(json)];
    for (final store in stores) {
      _storeCache[store.storeId] = store;
    }
    return stores;
  }

  // ---------------------------------------------------------------------------
  // 선착순 쿠폰 (DUDU-41)
  // ---------------------------------------------------------------------------

  @override
  Future<List<CouponEvent>> getCouponEvents() async {
    final data = await _send('GET', '/api/customer/coupon-events') as List<dynamic>;
    return [
      for (final json in data.cast<Map<String, dynamic>>())
        CouponEvent(
          eventId: _int(json['eventId']),
          name: _str(json['name']),
          discountAmount: _int(json['discountAmount']),
          minOrderAmount: _int(json['minOrderAmount']),
          totalQuantity: _int(json['totalQuantity']),
          remaining: _int(json['remaining']),
          issued: json['issued'] == true,
          startsAt: _date(json['startsAt']),
          endsAt: _date(json['endsAt']),
          open: json['open'] != false, // 예전 서버(필드 없음)는 진행 중만 내려줬으므로 true
          notifyRequested: json['notifyRequested'] == true,
        ),
    ];
  }

  @override
  Future<void> requestCouponNotify(int eventId) => _send('POST', '/api/customer/coupon-events/$eventId/notify');

  @override
  Future<void> cancelCouponNotify(int eventId) => _send('DELETE', '/api/customer/coupon-events/$eventId/notify');

  @override
  Future<DemoRushStatus> startDemoRush() async =>
      _demoRush(await _send('POST', '/api/customer/coupon-events/demo-rush') as Map<String, dynamic>);

  @override
  Future<DemoRushStatus> getDemoRush(int eventId) async =>
      _demoRush(await _send('GET', '/api/customer/coupon-events/demo-rush/$eventId') as Map<String, dynamic>);

  @override
  Future<CouponQueueStatus> enterCouponQueue(int eventId) async =>
      _queue(await _send('POST', '/api/customer/coupon-events/$eventId/queue') as Map<String, dynamic>);

  @override
  Future<CouponQueueStatus> getCouponQueue(int eventId) async =>
      _queue(await _send('GET', '/api/customer/coupon-events/$eventId/queue') as Map<String, dynamic>);

  static CouponQueueStatus _queue(Map<String, dynamic> json) => CouponQueueStatus(
        eventId: _int(json['eventId']),
        status: _str(json['status']),
        position: _int(json['position']),
        waiting: _int(json['waiting']),
        result: json['result'] as String?,
        message: json['message'] as String?,
      );

  static DemoRushStatus _demoRush(Map<String, dynamic> json) => DemoRushStatus(
        eventId: _int(json['eventId']),
        total: _int(json['total']),
        arrived: _int(json['arrived']),
        processed: _int(json['processed']),
        issued: _int(json['issued']),
        soldOut: _int(json['soldOut']),
        remaining: (json['remaining'] as num?)?.toInt(),
        done: json['done'] == true,
      );

  @override
  Future<MyCoupon> issueCoupon(int eventId) async {
    final json = await _send('POST', '/api/customer/coupon-events/$eventId/issue') as Map<String, dynamic>;
    return MyCoupon(
      couponId: _int(json['couponId']),
      name: _str(json['name']),
      discountAmount: _int(json['discountAmount']),
      minOrderAmount: _int(json['minOrderAmount']),
      status: 'ISSUED',
      expiresAt: _date(json['expiresAt']) ?? DateTime.now(),
      usable: true,
    );
  }

  @override
  Future<List<MyCoupon>> getMyCoupons() async {
    final data = await _send('GET', '/api/customer/coupons') as List<dynamic>;
    return [
      for (final json in data.cast<Map<String, dynamic>>())
        MyCoupon(
          couponId: _int(json['couponId']),
          name: _str(json['name']),
          discountAmount: _int(json['discountAmount']),
          minOrderAmount: _int(json['minOrderAmount']),
          status: _str(json['status']),
          expiresAt: _date(json['expiresAt']) ?? DateTime.now(),
          usable: json['usable'] == true,
        ),
    ];
  }

  @override
  Future<List<Store>> getFavorites() async {
    final data = await _send('GET', '/api/customer/favorites') as List<dynamic>;
    return [
      for (final json in data.cast<Map<String, dynamic>>()) _storeFromFavorite(json),
    ];
  }

  Store _storeFromFavorite(Map<String, dynamic> json) {
    final storeId = _int(json['storeId']);
    final categoryName = _str(json['categoryName']);
    final cached = _storeCache[storeId];
    final store = Store(
      storeId: storeId,
      categoryId: 0,
      categoryName: categoryName,
      storeName: _str(json['storeName']),
      storePhone: cached?.storePhone ?? '',
      address: cached?.address ?? '',
      rating: _double(json['ratingAvg']),
      reviewCount: _int(json['reviewCount']),
      distanceM: cached?.distanceM ?? 0, // 찜 목록은 거리 계산을 안 함 (주소가 바뀔 수 있어서)
      minOrderAmount: _int(json['minOrderAmount']),
      deliveryFee: _int(json['deliveryFee']),
      baseDeliveryFee: (json['baseDeliveryFee'] as num?)?.toInt(),
      surgeLevel: json['surgeLevel'] as String? ?? 'NORMAL',
      openTime: cached?.openTime ?? '',
      closeTime: cached?.closeTime ?? '',
      status: json['status'] as String? ?? 'CLOSED',
      emoji: categoryEmoji(categoryName),
      imageUrl: json['imageUrl'] as String?,
    );
    _storeCache.putIfAbsent(storeId, () => store);
    return store;
  }

  @override
  Future<void> addFavorite(int storeId) => _send('PUT', '/api/customer/favorites/$storeId');

  @override
  Future<void> removeFavorite(int storeId) => _send('DELETE', '/api/customer/favorites/$storeId');

  // ---------------------------------------------------------------------------
  // 알림센터 (DUDU-93)
  // ---------------------------------------------------------------------------

  @override
  Future<NotificationPage> getNotifications({int page = 0, int size = 20}) async {
    final json = await _send('GET', '/api/customer/notifications', query: {
      'page': '$page',
      'size': '$size',
    }) as Map<String, dynamic>;
    final list = (json['notifications'] as List<dynamic>? ?? const []).cast<Map<String, dynamic>>();
    return NotificationPage(
      items: [
        for (final n in list)
          AppNotification(
            notificationId: _int(n['notificationId']),
            type: n['type'] == null ? 'ORDER' : _str(n['type']),
            targetId: n['targetId'] == null ? null : _int(n['targetId']),
            orderId: n['orderId'] == null ? null : _int(n['orderId']),
            status: n['status'] == null ? null : _str(n['status']),
            title: _str(n['title']),
            body: _str(n['body']),
            read: n['read'] == true,
            createdAt: _date(n['createdAt']) ?? DateTime.now(),
          ),
      ],
      unreadCount: _int(json['unreadCount']),
      hasNext: json['hasNext'] == true,
    );
  }

  @override
  Future<void> markNotificationRead(int notificationId) =>
      _send('PATCH', '/api/customer/notifications/$notificationId/read');

  // ---------------------------------------------------------------------------
  // 마이 > 설정 (알림 수신 설정 V17, 프로필·비밀번호)
  // ---------------------------------------------------------------------------

  NotificationSettings _settingsFrom(Object? data) {
    final json = data as Map<String, dynamic>;
    return NotificationSettings(
      orderPush: json['orderPush'] != false,
      reviewPush: json['reviewPush'] != false,
      marketingPush: json['marketingPush'] == true,
      nightPush: json['nightPush'] == true,
      marketingPushAt: _date(json['marketingPushAt']),
      nightPushAt: _date(json['nightPushAt']),
    );
  }

  @override
  Future<NotificationSettings> getNotificationSettings() async =>
      _settingsFrom(await _send('GET', '/api/customer/me/notification-settings'));

  @override
  Future<NotificationSettings> updateNotificationSettings(
      {bool? orderPush, bool? reviewPush, bool? marketingPush, bool? nightPush}) async {
    final body = <String, Object>{
      'orderPush': ?orderPush, // null 이면 항목을 아예 안 넣음 (바꿀 것만 전송)
      'reviewPush': ?reviewPush,
      'marketingPush': ?marketingPush,
      'nightPush': ?nightPush,
    };
    return _settingsFrom(await _send('PATCH', '/api/customer/me/notification-settings', body: body));
  }

  @override
  Future<User> updateProfile({String? nickname, String? profileEmoji}) async {
    final body = <String, Object>{
      'nickname': ?nickname?.trim(),
      'profileEmoji': ?profileEmoji,
    };
    return _userFrom(await _send('PATCH', '/api/customer/me/profile', body: body));
  }

  @override
  Future<void> changePassword({required String currentPassword, required String newPassword}) =>
      _send('PATCH', '/api/customer/me/password', body: {'currentPassword': currentPassword, 'newPassword': newPassword});

  // 토큰에 ':' 같은 문자가 있어서 주소에 넣을 때 인코딩
  @override
  Future<void> registerDevice(String fcmToken) =>
      _send('PUT', '/api/customer/devices/${Uri.encodeComponent(fcmToken)}');

  @override
  Future<void> unregisterDevice(String fcmToken) =>
      _send('DELETE', '/api/customer/devices/${Uri.encodeComponent(fcmToken)}');

  // ---------------------------------------------------------------------------
  // 음성 주문 (STT 주문 자동화 에이전트)
  // ---------------------------------------------------------------------------

  @override
  Future<VoiceOrderDraft> parseVoiceOrder(String text, {int? storeId}) async {
    final json = await _send(
      'POST',
      '/api/customer/voice-orders/parse',
      body: {'text': text, 'storeId': storeId},
      timeout: const Duration(seconds: 25), // 에이전트(LLM)가 몇 초 걸릴 수 있음
    ) as Map<String, dynamic>;
    return VoiceOrderDraft.fromJson(json);
  }

  // ---------------------------------------------------------------------------
  // AI 상담 챗봇
  // ---------------------------------------------------------------------------

  @override
  Future<ChatSessionState> getChatSession() async =>
      ChatSessionState.fromJson(await _send('GET', '/api/customer/chat/session') as Map<String, dynamic>);

  @override
  Future<ChatSessionState> askChat(String message, {String? question}) async {
    final json = await _send(
      'POST',
      '/api/customer/chat',
      body: {'message': message, 'question': question},
      timeout: const Duration(seconds: 25), // 검색 + LLM 이 몇 초 걸릴 수 있음
    ) as Map<String, dynamic>;
    return ChatSessionState.fromJson(json);
  }

  @override
  Future<ChatSessionState> startGeneralChat() async =>
      ChatSessionState.fromJson(await _send('POST', '/api/customer/chat/general') as Map<String, dynamic>);

  @override
  Future<ChatSessionState> endChat() async =>
      ChatSessionState.fromJson(await _send('POST', '/api/customer/chat/end') as Map<String, dynamic>);

  @override
  Future<ChatSessionState> newChat() async =>
      ChatSessionState.fromJson(await _send('POST', '/api/customer/chat/new') as Map<String, dynamic>);

  @override
  Future<ChatSessionState> pressChatAction(int index) async =>
      ChatSessionState.fromJson(await _send('POST', '/api/customer/chat/actions/$index') as Map<String, dynamic>);

  @override
  Future<List<FaqItem>> getFaq() async {
    final json = await _send('GET', '/api/customer/chat/faq') as List<dynamic>;
    return json.cast<Map<String, dynamic>>().map(FaqItem.fromJson).toList();
  }

  // ---------------------------------------------------------------------------
  // 주소 (DUDU-19)
  // ---------------------------------------------------------------------------

  @override
  Future<List<Address>> getAddresses() async {
    final data = await _send('GET', '/api/customer/addresses') as List<dynamic>;
    return [
      for (final json in data.cast<Map<String, dynamic>>())
        Address(
          addressId: _int(json['addressId']),
          label: _str(json['label']),
          address: _str(json['address']),
          addressDetail: _str(json['addressDetail']),
          lat: json['lat'] == null ? null : _double(json['lat']),
          lng: json['lng'] == null ? null : _double(json['lng']),
          isDefault: json['defaultAddress'] == true,
        ),
    ];
  }

  @override
  Future<Address> addAddress({
    required String label,
    required String address,
    required String detail,
    String? jibun,
    double? lat,
    double? lng,
  }) async {
    // 좌표를 모르면 비워서 보냄 → 서버가 주소로 좌표를 찾음 (카카오 지오코딩)
    final json = await _send('POST', '/api/customer/addresses', body: {
      'label': label,
      'address': address,
      'addressDetail': detail,
      'lat': lat,
      'lng': lng,
    }) as Map<String, dynamic>;
    return Address(
      addressId: _int(json['addressId']),
      label: _str(json['label']),
      address: _str(json['address']),
      addressDetail: _str(json['addressDetail']),
      lat: json['lat'] == null ? null : _double(json['lat']),
      lng: json['lng'] == null ? null : _double(json['lng']),
      isDefault: json['defaultAddress'] == true,
    );
  }

  @override
  Future<Address> updateAddress(
    int addressId, {
    required String label,
    required String address,
    required String detail,
    double? lat,
    double? lng,
  }) async {
    final json = await _send('PUT', '/api/customer/addresses/$addressId', body: {
      'label': label,
      'address': address,
      'addressDetail': detail,
      'lat': lat,
      'lng': lng,
    }) as Map<String, dynamic>;
    return Address(
      addressId: _int(json['addressId']),
      label: _str(json['label']),
      address: _str(json['address']),
      addressDetail: _str(json['addressDetail']),
      lat: json['lat'] == null ? null : _double(json['lat']),
      lng: json['lng'] == null ? null : _double(json['lng']),
      isDefault: json['defaultAddress'] == true,
    );
  }

  @override
  Future<void> deleteAddress(int addressId) => _send('DELETE', '/api/customer/addresses/$addressId');

  @override
  Future<void> setDefaultAddress(int addressId) => _send('PUT', '/api/customer/addresses/$addressId/default');

  // ---------------------------------------------------------------------------
  // 장바구니 (DUDU-21)
  // ---------------------------------------------------------------------------

  // 장바구니 응답 → 화면용. 사진을 모르는 메뉴가 있으면 그 가게 메뉴판을 한 번 받아 사진을 채움
  // (앱을 새로 켜고 가게에 들어가기 전에 장바구니부터 열어도 사진이 보이게)
  Future<CartSnapshot> _cartWithImages(Object? data) async {
    if (data is Map<String, dynamic>) {
      final storeId = (data['storeId'] as num?)?.toInt();
      final items = (data['items'] as List<dynamic>? ?? const []).cast<Map<String, dynamic>>();
      final missing = items.any((json) => !_menuImageCache.containsKey(_int(json['menuId'])));
      if (storeId != null && missing) {
        try {
          await getMenus(storeId);
        } on ApiException {
          // 사진을 못 받아도 장바구니는 그대로 보여 줌 (이모지)
        }
        // 메뉴판에 없는 메뉴(삭제 등)는 사진 없음으로 기록 → 장바구니를 열 때마다 다시 받지 않게
        for (final json in items) {
          _menuImageCache.putIfAbsent(_int(json['menuId']), () => null);
        }
      }
    }
    return _cart(data);
  }

  CartSnapshot _cart(Object? data) {
    if (data is! Map<String, dynamic>) return CartSnapshot.empty;
    final storeId = (data['storeId'] as num?)?.toInt();
    final emoji = _storeCache[storeId]?.emoji ?? '🍽️';
    final items = [
      for (final json in (data['items'] as List<dynamic>? ?? const []).cast<Map<String, dynamic>>())
        _cartItem(json, storeId ?? 0, emoji),
    ];
    return CartSnapshot(
      storeId: storeId,
      storeName: data['storeName'] as String?,
      items: items,
      menuAmount: _int(data['menuAmount']),
      deliveryFee: _int(data['deliveryFee']),
      totalAmount: _int(data['totalAmount']),
      minOrderAmount: _int(data['minOrderAmount']),
      orderable: data['orderable'] == true,
      baseDeliveryFee: _int(data['baseDeliveryFee'] ?? data['deliveryFee']),
      surgeLevel: data['surgeLevel'] as String? ?? 'NORMAL',
    );
  }

  CartItem _cartItem(Map<String, dynamic> json, int storeId, String emoji) {
    final orderable = json['orderable'] == true;
    final unitPrice = _int(json['unitPrice']);
    return CartItem(
      cartItemId: '${json['cartItemId']}',
      quantity: _int(json['quantity']),
      menu: Menu(
        menuId: _int(json['menuId']),
        storeId: storeId,
        menuName: _str(json['menuName']),
        menuCategory: '',
        price: orderable || unitPrice > 0 ? unitPrice : null,
        emoji: emoji,
        isSoldOut: !orderable, // 품절·숨김·삭제·가격 없음이면 서버가 orderable=false
        imageUrl: _menuImageCache[_int(json['menuId'])],   // 메뉴판에서 받아 둔 사진
      ),
    );
  }

  @override
  Future<CartSnapshot> getCart() async => _cartWithImages(await _send('GET', '/api/customer/cart'));

  @override
  Future<CartSnapshot> addCartItem({required Store store, required Menu menu, required int quantity, bool clearExisting = false}) async {
    _storeCache.putIfAbsent(store.storeId, () => store);
    return _cartWithImages(await _send('POST', '/api/customer/cart/items', body: {
      'menuId': menu.menuId,
      'quantity': quantity,
      'clearExisting': clearExisting,
    }));
  }

  @override
  Future<CartSnapshot> changeCartQuantity(String cartItemId, int quantity) async =>
      _cartWithImages(await _send('PUT', '/api/customer/cart/items/$cartItemId', body: {'quantity': quantity}));

  @override
  Future<CartSnapshot> removeCartItem(String cartItemId) async =>
      _cartWithImages(await _send('DELETE', '/api/customer/cart/items/$cartItemId'));

  @override
  Future<void> clearCart() => _send('DELETE', '/api/customer/cart');

  // ---------------------------------------------------------------------------
  // 주문 (DUDU-33, 30)
  // ---------------------------------------------------------------------------

  @override
  Future<CheckoutResult> createOrder({
    required String orderKey,
    required Store store,
    required List<CartItem> items,
    required Address address,
    required String paymentMethod,
    String? requestStore,
    String? requestRider,
    int? expectedDeliveryFee,
    int? couponId,
    int? timeDealId,
  }) async {
    // 서버 요청사항은 한 칸이라 가게·배달 요청을 한 줄로 합침
    final note = [
      if (requestStore != null) '가게: $requestStore',
      if (requestRider != null) '배달: $requestRider',
    ].join(' / ');
    // 금액은 보내지 않음. 서버가 장바구니와 DB 가격으로 다시 계산
    final json = await _send('POST', '/api/customer/orders', body: {
      'orderKey': orderKey,
      'addressId': address.addressId,
      'requestNote': note.isEmpty ? null : note,
      'paymentMethod': paymentMethod,
      // 주문서에서 본 배달팁. 그사이 동적 배달팁이 바뀌었으면 서버가 409 DELIVERY_FEE_CHANGED (DUDU-62)
      'expectedDeliveryFee': expectedDeliveryFee,
      // 쓸 쿠폰. 할인액은 서버가 계산 (쿠폰 검증 실패면 COUPON_* 에러, DUDU-41)
      'couponId': couponId,
      // 타임딜 화면으로 들어와 담은 주문만 보냄. 반값 할인액·선착순 판정은 서버가 함 (DUDU-113)
      'timeDealId': timeDealId,
    }) as Map<String, dynamic>;
    final orderId = _int(json['orderId']);
    // 결제대기면 토스 결제창으로. 같은 orderKey로 다시 눌렀는데 이미 결제된 주문이면 바로 추적 화면으로
    final needsPayment = json['status'] == 'PAYMENT_PENDING' && json['pgOrderId'] != null;
    return CheckoutResult(
      orderId: orderId,
      needsPayment: needsPayment,
      pgOrderId: json['pgOrderId'] as String?,
      orderName: json['orderName'] as String?,
      amount: (json['amount'] as num?)?.toInt(),
      order: needsPayment ? null : await getOrder(orderId),
    );
  }

  @override
  Future<int> confirmPayment({required String paymentKey, required String pgOrderId, required int amount}) async {
    final json = await _send('POST', '/api/customer/payments/confirm', timeout: _confirmTimeout, body: {
      'paymentKey': paymentKey,
      'orderId': pgOrderId,
      'amount': amount,
    }) as Map<String, dynamic>;
    return _int(json['orderId']);
  }

  @override
  Future<bool> isOrderPaid(int orderId) async {
    final json = await _send('GET', '/api/customer/orders/$orderId') as Map<String, dynamic>;
    return !_hiddenOrderStatuses.contains(json['status']);
  }

  // 결제 안 끝난 주문은 고객 주문 내역에 안 보여 줌 (결제대기·결제 시간 초과)
  static const _hiddenOrderStatuses = {'PAYMENT_PENDING', 'PAYMENT_EXPIRED'};

  @override
  Future<List<Order>> getOrders() async {
    final data = await _send('GET', '/api/customer/orders', query: {'page': '0', 'size': '50'}) as Map<String, dynamic>;
    return [
      for (final json in (data['orders'] as List<dynamic>).cast<Map<String, dynamic>>())
        if (!_hiddenOrderStatuses.contains(json['status'])) _orderFromSummary(json),
    ];
  }

  Order _orderFromSummary(Map<String, dynamic> json) {
    final orderId = _int(json['orderId']);
    final storeId = _int(json['storeId']);
    final createdAt = _date(json['orderedAt']) ?? DateTime.now();
    final cached = _storeCache[storeId];
    final total = _int(json['totalAmount']);
    return Order(
      orderId: orderId,
      orderKey: '',
      orderNo: _orderNo(orderId, createdAt),
      storeId: storeId,
      storeName: _str(json['storeName']),
      storePhone: cached?.storePhone ?? '',
      storeEmoji: cached?.emoji ?? '🍽️',
      items: const [], // 목록에는 메뉴가 없음 → 상세 화면에서 getOrder로 채움
      menuSummary: _str(json['menuSummary']),
      menuAmount: total, // 목록은 합계만 옴 (상세에서 메뉴 금액·배달비로 나뉨)
      deliveryFee: 0,
      deliveryAddress: '',
      deliveryAddressDetail: '',
      paymentMethod: 'CARD',
      status: OrderStatus.fromServer(_str(json['status'])),
      createdAt: createdAt,
    );
  }

  @override
  Future<TrackingPoints?> getTrackingPoints(int orderId) async {
    final json = await _send('GET', '/api/customer/orders/$orderId/tracking') as Map<String, dynamic>;
    final store = json['store'] as Map<String, dynamic>?;
    final dest = json['destination'] as Map<String, dynamic>?;
    final storeLat = _coord(store?['lat']);
    final storeLng = _coord(store?['lng']);
    final destLat = _coord(dest?['lat']);
    final destLng = _coord(dest?['lng']);
    if (storeLat == null || storeLng == null || destLat == null || destLng == null) return null;
    return TrackingPoints(
      storeLat: storeLat,
      storeLng: storeLng,
      destLat: destLat,
      destLng: destLng,
      deliveryStatus: json['deliveryStatus'] as String?,
      robot: _trackingRobot(json['robot'] as Map<String, dynamic>?),
      routePhase: (json['route'] as Map<String, dynamic>?)?['phase'] as String?,
      route: _routePoints(json['route'] as Map<String, dynamic>?),
    );
  }

  // 배달 경로 {phase, points: [[위도, 경도], ...]} → [(위도, 경도)]. 없거나 형식이 이상하면 빈 목록
  static List<(double, double)> _routePoints(Map<String, dynamic>? route) {
    final points = route?['points'];
    if (points is! List) return const [];
    final out = <(double, double)>[];
    for (final p in points) {
      if (p is List && p.length >= 2 && p[0] is num && p[1] is num) {
        out.add(((p[0] as num).toDouble(), (p[1] as num).toDouble()));
      }
    }
    return out;
  }

  // SSE robot-location 한 건 → (주문 번호, 로봇). 형식이 이상하면 무시
  static (int, TrackingRobot)? _robotLocation(String data) {
    try {
      final json = jsonDecode(data) as Map<String, dynamic>;
      final lat = _coord(json['lat']);
      final lng = _coord(json['lng']);
      if (lat == null || lng == null) return null;
      return (
        _int(json['orderId']),
        TrackingRobot(
          robotId: _int(json['robotId']),
          name: _str(json['robotName']),
          lat: lat,
          lng: lng,
          phase: _str(json['phase']),
          remainingSeconds: (json['remainingSeconds'] as num?)?.toInt(),
          measuredAt: _date(json['measuredAt']),
        ),
      );
    } catch (_) {
      return null;
    }
  }

  // 배정 로봇 (배정 전이거나 좌표가 없으면 null, DUDU-81)
  static TrackingRobot? _trackingRobot(Map<String, dynamic>? json) {
    if (json == null) return null;
    final lat = _coord(json['lat']);
    final lng = _coord(json['lng']);
    if (lat == null || lng == null) return null;
    return TrackingRobot(
      robotId: _int(json['robotId']),
      name: _str(json['name']),
      lat: lat,
      lng: lng,
      phase: _str(json['phase']),
      remainingMeters: (json['remainingMeters'] as num?)?.toInt(),
    );
  }

  @override
  Future<PaymentDetail?> getPayment(int orderId) async {
    final Map<String, dynamic> json;
    try {
      json = await _send('GET', '/api/customer/orders/$orderId/payment') as Map<String, dynamic>;
    } on ApiException catch (e) {
      if (e.code == 'PAYMENT_NOT_FOUND') return null; // 결제 기능 전에 만든 옛날 주문
      rethrow;
    }
    final refunds = (json['refunds'] as List<dynamic>? ?? const [])
        .map((r) => r as Map<String, dynamic>)
        .map((r) => RefundRecord(
              amount: _int(r['amount']),
              reason: _str(r['reason']),
              status: _str(r['status']),
              canceledAt: DateTime.tryParse(_str(r['canceledAt'])),
            ))
        .toList();
    return PaymentDetail(
      paymentStatus: _str(json['paymentStatus']),
      amount: _int(json['amount']),
      refundedAmount: _int(json['refundedAmount']),
      refundInProgress: json['refundInProgress'] == true,
      method: json['method'] as String?,
      refunds: refunds,
    );
  }

  // 좌표는 BigDecimal이라 숫자 또는 문자열로 올 수 있음
  static double? _coord(Object? value) => switch (value) {
        num n => n.toDouble(),
        String s => double.tryParse(s),
        _ => null,
      };

  @override
  Future<Order> getOrder(int orderId) async {
    final json = await _send('GET', '/api/customer/orders/$orderId') as Map<String, dynamic>;
    final storeId = _int(json['storeId']);
    final createdAt = _date(json['orderedAt']) ?? DateTime.now();
    final cached = _storeCache[storeId];
    final items = (json['items'] as List<dynamic>? ?? const []).cast<Map<String, dynamic>>();
    return Order(
      orderId: _int(json['orderId']),
      orderKey: '',
      orderNo: _orderNo(orderId, createdAt),
      storeId: storeId,
      storeName: _str(json['storeName']),
      storePhone: cached?.storePhone ?? '',
      storeEmoji: cached?.emoji ?? '🍽️',
      items: [
        for (final item in items)
          OrderItem(
            menuId: 0, // 주문 시점 이름·가격만 기록됨 (메뉴가 지워져도 내역은 남게)
            menuName: _str(item['menuName']),
            unitPrice: _int(item['unitPrice']),
            quantity: _int(item['quantity']),
          ),
      ],
      menuAmount: _int(json['menuAmount']),
      deliveryFee: _int(json['deliveryFee']),
      deliveryAddress: _str(json['deliveryAddress']),
      deliveryAddressDetail: _str(json['deliveryAddressDetail']),
      paymentMethod: json['paymentMethod'] as String? ?? 'CARD',
      status: OrderStatus.fromServer(_str(json['status'])),
      createdAt: createdAt,
      requestNote: json['requestNote'] as String?,
      cancelReason: json['cancelReason'] as String?,
      discountAmount: _int(json['discountAmount']),
    );
  }

  @override
  Future<Order> cancelOrder(int orderId) async {
    await _send('POST', '/api/customer/orders/$orderId/cancel');
    return getOrder(orderId);
  }

  // ---------------------------------------------------------------------------
  // 주문 추적 SSE (DUDU-35)
  // ---------------------------------------------------------------------------

  @override
  Stream<OrderStatusEvent> watchOrder(int orderId, {void Function(int orderId, TrackingRobot robot)? onRobot}) {
    late final StreamController<OrderStatusEvent> controller;
    http.Client? client;
    StreamSubscription<SseEvent>? subscription;
    Timer? idleTimer;

    void fail(String message) {
      if (controller.isClosed) return;
      controller.addError(ApiException(message, code: 'SSE_DISCONNECTED'));
      controller.close();
    }

    // 하트비트(:ping)조차 45초 동안 안 오면 끊긴 연결로 보고 닫음 → AppState가 다시 구독
    void restartIdleTimer() {
      idleTimer?.cancel();
      idleTimer = Timer(_sseIdleLimit, () {
        client?.close();
        fail('실시간 연결이 끊겼어요.');
      });
    }

    controller = StreamController<OrderStatusEvent>(
      onListen: () async {
        final sseClient = createHttpClient(); // 구독마다 따로 → 취소할 때 이 연결만 닫음
        client = sseClient;
        try {
          final request = http.Request('GET', _uri('/api/customer/orders/$orderId/stream'))
            ..headers['Accept'] = 'text/event-stream';
          if (ApiConfig.devHeader) request.headers['X-Test-User-Id'] = ApiConfig.testUserId;
          final response = await sseClient.send(request).timeout(_timeout);
          if (response.statusCode != 200) {
            final body = await response.stream.bytesToString();
            try {
              _unwrap(response.statusCode, body);
              fail('실시간 연결을 열 수 없어요. (${response.statusCode})');
            } on ApiException catch (e) {
              // 액세스 만료면 재발급만 해 두고 끊음 → AppState가 3초 뒤 다시 구독할 때 새 쿠키로 붙음
              if (e.code == 'AUTH_TOKEN_EXPIRED' || e.code == 'COMMON_UNAUTHORIZED') {
                if (!await _refreshSession()) onUnauthorized?.call();
                fail('로그인을 다시 확인하고 있어요.');
                return;
              }
              if (!controller.isClosed) {
                controller.addError(e);
                await controller.close();
              }
            }
            return;
          }
          restartIdleTimer();
          subscription = parseSse(response.stream).listen(
            (event) {
              restartIdleTimer();
              if (controller.isClosed) return;
              // 로봇 위치 (배달 서버 → Redis → 고객 서버 → 1초마다, DUDU-37·81). 화면 전체가 아니라 마커만 갱신하게 따로 넘김
              if (event.name == 'robot-location') {
                final robot = _robotLocation(event.data);
                if (robot != null) onRobot?.call(robot.$1, robot.$2);
                return;
              }
              if (event.name != 'order-status') return;
              final json = jsonDecode(event.data) as Map<String, dynamic>;
              controller.add(OrderStatusEvent(
                orderId: _int(json['orderId']),
                status: OrderStatus.fromServer(_str(json['status'])),
                cookingMinutes: (json['cookingMinutes'] as num?)?.toInt(),
                estimatedReadyAt: _date(json['estimatedReadyAt']),
                reason: json['reason'] as String?,
              ));
            },
            onError: (Object _) => fail('실시간 연결이 끊겼어요.'),
            onDone: () {
              idleTimer?.cancel();
              if (!controller.isClosed) controller.close(); // 서버가 닫음 (끝난 주문·타임아웃)
            },
          );
        } catch (_) {
          fail('실시간 연결을 열 수 없어요.');
        }
      },
      onCancel: () async {
        idleTimer?.cancel();
        await subscription?.cancel();
        client?.close(); // 화면을 나가면 연결을 끊음 → 서버는 다음 전송·하트비트 때 정리
      },
    );
    return controller.stream;
  }
}