import 'dart:async';
import 'dart:math';

import 'mock_data.dart';
import 'models.dart';
import 'chat.dart';
import 'voice_order.dart';

/// 가게 목록 한 번에 받는 개수 (홈 무한 스크롤)
const storePageSize = 20;

/// 서버 API 인터페이스
/// - HttpDdipApi: 실제 백엔드 (http_api.dart)
/// - MockDdipApi: 서버 없이 화면만 볼 때 (flutter run --dart-define=USE_MOCK=true)
abstract class DdipApi {
  // 인증 (DUDU-13·32: 로그인하면 서버가 HttpOnly 쿠키를 줌. 앱은 토큰을 직접 다루지 않음)
  Future<User> login(String loginId, String password);

  /// 지금 로그인돼 있으면 내 정보, 아니면 null (앱 시작 시 로그인 유지 확인)
  Future<User?> me();
  Future<void> logout();
  Future<User> signUp({
    required String loginId,
    required String password,
    required String name,
    required String nickname,
    required String phone,
    bool marketingPush = false, // [선택] 혜택 알림 수신 동의
    bool nightPush = false, // [선택] 야간 혜택 알림 수신 동의 (혜택 동의 시에만 반영)
  });

  // 마이 > 설정 (알림 수신 설정 V17, 프로필·비밀번호)
  Future<NotificationSettings> getNotificationSettings();
  /// 바꿀 항목만 보냄. 혜택을 끄면 서버가 야간도 같이 끔. 혜택 없이 야간만 켜면 400 NIGHT_PUSH_REQUIRES_MARKETING
  Future<NotificationSettings> updateNotificationSettings({bool? orderPush, bool? reviewPush, bool? marketingPush, bool? nightPush});
  /// 닉네임·프로필 이모지 변경. 닉네임이 겹치면 409 AUTH_NICKNAME_DUPLICATED
  Future<User> updateProfile({String? nickname, String? profileEmoji});
  /// 현재 비밀번호 확인 후 변경 (다른 기기는 로그아웃됨)
  Future<void> changePassword({required String currentPassword, required String newPassword});

  /// 로그인이 풀렸을 때(재발급까지 실패) 불림 → 로그인 화면으로 보냄 (main.dart에서 연결)
  void Function()? onUnauthorized;

  // 가게·메뉴
  Future<List<StoreCategory>> getCategories();
  /// 거리순·검색어 없음이면 [page] 단위(storePageSize개)로 받음.
  /// 별점순은 서버가 정렬해서 page 0에 최대 50개. 검색은 [searchStores]를 씀 (DUDU-40)
  Future<List<Store>> getStores({
    int? categoryId,
    String? keyword,
    String sort = 'distance',
    int page = 0,
    int size = storePageSize,
  });
  Future<Store> getStore(int storeId);
  Future<List<Menu>> getMenus(int storeId);
  Future<List<Review>> getStoreReviews(int storeId);

  /// 가게·메뉴 검색 (DUDU-40): 배달 가능 가게 안에서 초성·오타 보정까지
  Future<StoreSearchResult> searchStores(String query);

  /// 검색어 자동완성 (DUDU-40)
  Future<List<String>> suggest(String query);

  // 주소
  Future<List<Address>> getAddresses();
  Future<List<AddressSearchResult>> searchAddress(String keyword);

  /// 현재 위치(위도·경도)로 주소 한 건 찾기 (못 찾으면 ApiException)
  Future<AddressSearchResult> reverseGeocode(double lat, double lng);
  Future<Address> addAddress({
    required String label,
    required String address,
    required String detail,
    String? jibun,
    double? lat,
    double? lng,
  });
  /// 저장된 주소 수정 (내 주소만). 기본 주소 여부는 바뀌지 않음
  Future<Address> updateAddress(
    int addressId, {
    required String label,
    required String address,
    required String detail,
    double? lat,
    double? lng,
  });
  Future<void> deleteAddress(int addressId);
  Future<void> setDefaultAddress(int addressId);

  // 장바구니 (서버 저장, DUDU-21). 금액·주문 가능 여부는 서버 계산값을 그대로 씀
  Future<CartSnapshot> getCart();
  Future<CartSnapshot> addCartItem({required Store store, required Menu menu, required int quantity, bool clearExisting = false});
  Future<CartSnapshot> changeCartQuantity(String cartItemId, int quantity);
  Future<CartSnapshot> removeCartItem(String cartItemId);
  Future<void> clearCart();

  // 주문
  /// 주문 생성 = 결제 준비. 실제 서버는 결제대기 주문과 토스 결제창 값을 돌려줌 (DUDU-71)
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
  });
  Future<List<Order>> getOrders();
  Future<Order> getOrder(int orderId);
  Future<Order> cancelOrder(int orderId);

  /// 토스 결제창에서 돌아온 값으로 결제 승인 → 주문 번호 (금액은 서버가 저장값과 비교)
  Future<int> confirmPayment({required String paymentKey, required String pgOrderId, required int amount});

  /// 결제가 끝난 주문인지 (결제대기·결제 시간 초과가 아님). 승인 응답을 못 받았을 때 결과 확인용
  Future<bool> isOrderPaid(int orderId);

  /// 주문 추적 지도 좌표 (가게·배달지). 좌표가 없으면 null → 화면은 가짜 지도
  Future<TrackingPoints?> getTrackingPoints(int orderId);

  /// 주문의 결제·환불 내역. 결제 기록이 없는 옛날 주문이면 null
  Future<PaymentDetail?> getPayment(int orderId);

  /// 주문 상태 실시간 구독 (SSE, DUDU-35). 구독하면 현재 상태부터 옴. 구독을 취소하면 연결도 끊김
  /// 주문 상태 SSE. 같은 연결로 오는 로봇 위치(robot-location, 1초마다)는 onRobot으로 (DUDU-81)
  Stream<OrderStatusEvent> watchOrder(int orderId, {void Function(int orderId, TrackingRobot robot)? onRobot});

  // 선착순 쿠폰 (DUDU-41)
  /// 진행 중인 이벤트 (남은 수량·내가 받았는지)
  Future<List<CouponEvent>> getCouponEvents();
  /// 쿠폰 받기. 이미 받았으면 409 COUPON_ALREADY_ISSUED, 소진이면 410 COUPON_SOLD_OUT
  Future<MyCoupon> issueCoupon(int eventId);

  /// 시연: 가상 사용자 999명이 몰리는 선착순 쿠폰 이벤트를 새로 만들고 시작 (서버 DEMO_RUSH_ENABLED일 때만)
  Future<DemoRushStatus> startDemoRush();

  /// 시연: 진행 상황 (대기 화면이 0.2초마다 조회)
  Future<DemoRushStatus> getDemoRush(int eventId);

  /// 선착순 쿠폰 대기열에 줄 서기 (서버 COUPON_QUEUE_ENABLED일 때만. 꺼져 있으면 COMMON_NOT_FOUND → 바로 발급으로)
  Future<CouponQueueStatus> enterCouponQueue(int eventId);

  /// 대기열에서 내 순서·결과 (대기 화면이 계속 조회)
  Future<CouponQueueStatus> getCouponQueue(int eventId);
  /// 오픈 알림 신청 (시작 전 이벤트만). 시작 5분 전·시작할 때 푸시
  Future<void> requestCouponNotify(int eventId);
  /// 오픈 알림 취소
  Future<void> cancelCouponNotify(int eventId);
  /// 내 쿠폰함 (쓸 수 있는 것 먼저)
  Future<List<MyCoupon>> getMyCoupons();

  // 타임딜 (DUDU-113)
  /// 진행 중이거나 곧 시작할 타임딜 (없으면 null)
  Future<TimeDeal?> getCurrentTimeDeal();
  /// 타임딜 브랜드 가게 중 내 주소로 배달 가능한 곳 (가까운 순)
  Future<List<Store>> getTimeDealStores(int dealId);
  /// 시연 버튼: 지금부터 30분짜리 타임딜 만들기 (이미 있으면 그걸 그대로)
  Future<TimeDeal?> startDemoTimeDeal();

  // 찜 (DUDU-76). 찜하기·해제는 여러 번 보내도 결과가 같음
  Future<List<Store>> getFavorites();
  Future<void> addFavorite(int storeId);
  Future<void> removeFavorite(int storeId);

  // 리뷰 (DUDU-28·82)
  Future<List<Review>> getMyReviews();
  Future<Review> writeReview({required Order order, required int rating, required String body, required String nickname});
  Future<void> updateReview({required int reviewId, required int rating, required String body});
  Future<void> deleteReview(int reviewId);

  // 알림센터 (DUDU-93)
  Future<NotificationPage> getNotifications({int page = 0, int size = 20});
  Future<void> markNotificationRead(int notificationId);

  /// 푸시 받을 기기 토큰 등록 (로그인 후) · 해제 (로그아웃 전)
  Future<void> registerDevice(String fcmToken);
  Future<void> unregisterDevice(String fcmToken);

  // 음성 주문 (STT 주문 자동화 에이전트)
  /// 말한 문장 → 장바구니 초안. 가게 화면에서 말했으면 [storeId]도 (그 가게 메뉴 안에서만 찾음)
  /// 담기·결제는 사용자가 확인한 뒤 기존 장바구니 API로
  Future<VoiceOrderDraft> parseVoiceOrder(String text, {int? storeId});

  // 채팅 상담 (일부 AI 안내: 정책 + 진행 중인 내 주문). 취소·환불 같은 처리는 하지 않음
  // 대화는 서버에 보관 → 모든 함수가 상담 화면 전체를 돌려줌
  Future<ChatSessionState> getChatSession();

  /// [message] 말풍선에 보일 말, [question] 챗봇에 보낼 질문 (버튼은 둘이 다름, 없으면 message)
  Future<ChatSessionState> askChat(String message, {String? question});
  Future<ChatSessionState> startGeneralChat(); // [일반 문의]
  Future<ChatSessionState> endChat(); // [상담종료]
  Future<ChatSessionState> newChat(); // [새 상담 시작]

  /// 말풍선 [index] 의 확인 버튼 누르기 (서버가 다시 검사하고 실행 → 결과 말풍선이 붙은 상담 전체)
  Future<ChatSessionState> pressChatAction(int index);

  /// 자주 묻는 질문 (챗봇과 같은 정책 문서)
  Future<List<FaqItem>> getFaq();
}

class MockDdipApi implements DdipApi {
  final _addresses = List<Address>.of(MockData.addresses);
  final _orders = List<Order>.of(MockData.orders);
  final _myReviews = List<Review>.of(MockData.myReviews);
  final _takenLoginIds = {'hello'};
  User? _currentUser;

  @override
  void Function()? onUnauthorized;
  final _random = Random();

  Future<void> _delay([int ms = 300]) => Future.delayed(Duration(milliseconds: ms));

  @override
  Future<User> login(String loginId, String password) async {
    await _delay(500);
    if (loginId.trim().isEmpty || password.isEmpty) {
      throw ApiException('아이디와 비밀번호를 입력해주세요.', code: 'COMMON_INVALID_INPUT');
    }
    return _currentUser = User(userId: 1, loginId: loginId.trim(), nickname: '띱러버', phone: '010-1234-5678');
  }

  @override
  Future<User?> me() async {
    await _delay(150);
    return _currentUser;
  }

  @override
  Future<void> logout() async {
    _currentUser = null;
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
    await _delay(500);
    if (!_takenLoginIds.add(loginId.trim())) {
      throw ApiException('이미 사용 중인 아이디예요.', code: 'AUTH_LOGIN_ID_DUPLICATED');
    }
    final now = DateTime.now();
    _settings = _settings.copyWith(
      marketingPush: marketingPush,
      nightPush: marketingPush && nightPush,
      marketingPushAt: marketingPush ? now : null,
      nightPushAt: marketingPush && nightPush ? now : null,
    );
    return User(userId: 2, loginId: loginId.trim(), nickname: nickname, name: name, phone: phone);
  }

  // ---------- 마이 > 설정 (목) ----------
  NotificationSettings _settings =
      const NotificationSettings(orderPush: true, reviewPush: true, marketingPush: false, nightPush: false);

  @override
  Future<NotificationSettings> getNotificationSettings() async {
    await _delay(150);
    return _settings;
  }

  @override
  Future<NotificationSettings> updateNotificationSettings(
      {bool? orderPush, bool? reviewPush, bool? marketingPush, bool? nightPush}) async {
    await _delay(200);
    final now = DateTime.now();
    var s = _settings.copyWith(orderPush: orderPush, reviewPush: reviewPush);
    if (marketingPush != null && marketingPush != s.marketingPush) {
      s = s.copyWith(marketingPush: marketingPush, marketingPushAt: now);
    }
    if (marketingPush == false && s.nightPush) {
      s = s.copyWith(nightPush: false, nightPushAt: now);
    }
    if (nightPush != null) {
      if (nightPush && !s.marketingPush) {
        throw ApiException('야간 혜택 알림은 혜택 알림에 먼저 동의해야 해요.', code: 'NIGHT_PUSH_REQUIRES_MARKETING');
      }
      if (nightPush != s.nightPush) s = s.copyWith(nightPush: nightPush, nightPushAt: now);
    }
    return _settings = s;
  }

  @override
  Future<User> updateProfile({String? nickname, String? profileEmoji}) async {
    await _delay(300);
    final user = _currentUser;
    if (user == null) throw ApiException('로그인이 필요해요.', code: 'AUTH_TOKEN_INVALID');
    if (nickname != null && nickname.trim() == '중복닉네임') {
      throw ApiException('이미 사용 중인 닉네임입니다.', code: 'AUTH_NICKNAME_DUPLICATED');
    }
    return _currentUser = user.copyWith(nickname: nickname?.trim(), profileEmoji: profileEmoji);
  }

  @override
  Future<void> changePassword({required String currentPassword, required String newPassword}) async {
    await _delay(400);
    if (currentPassword == newPassword) {
      throw ApiException('지금 비밀번호와 다른 비밀번호를 입력해 주세요.', code: 'PASSWORD_SAME_AS_CURRENT');
    }
  }

  @override
  Future<List<StoreCategory>> getCategories() async => MockData.categories;

  @override
  Future<List<Store>> getStores({
    int? categoryId,
    String? keyword,
    String sort = 'distance',
    int page = 0,
    int size = storePageSize,
  }) async {
    await _delay();
    if (page > 0) return []; // 목은 첫 페이지에 다 줌
    var list = MockData.stores.where((s) {
      if (categoryId != null && s.categoryId != categoryId) return false;
      if (keyword != null && keyword.trim().isNotEmpty) {
        final k = keyword.trim();
        final categoryName = MockData.categories.firstWhere((c) => c.categoryId == s.categoryId).name;
        final menuHit = MockData.menus.any((m) => m.storeId == s.storeId && m.menuName.contains(k));
        return s.storeName.contains(k) || categoryName.contains(k) || menuHit;
      }
      return true;
    }).toList();
    list.sort((a, b) => sort == 'rating' ? b.rating.compareTo(a.rating) : a.distanceM.compareTo(b.distanceM));
    return list;
  }

  @override
  Future<Store> getStore(int storeId) async => MockData.stores.firstWhere((s) => s.storeId == storeId);

  @override
  Future<List<Menu>> getMenus(int storeId) async {
    await _delay();
    return MockData.menus.where((m) => m.storeId == storeId).toList();
  }

  @override
  Future<StoreSearchResult> searchStores(String query) async {
    final stores = await getStores(keyword: query, size: 50);
    return StoreSearchResult(stores: stores, matchedMenus: const {});
  }

  @override
  Future<List<String>> suggest(String query) async {
    final k = query.trim();
    if (k.isEmpty) return [];
    return MockData.menus.map((m) => m.menuName).where((name) => name.startsWith(k)).toSet().take(10).toList();
  }

  @override
  Future<List<Review>> getStoreReviews(int storeId) async {
    await _delay();
    final mine = _myReviews.where((r) => r.storeId == storeId);
    final others = MockData.storeReviews.where((r) => r.storeId == storeId);
    return [...mine, ...others];
  }

  @override
  Future<List<Address>> getAddresses() async {
    await _delay(150);
    return List.of(_addresses);
  }

  @override
  Future<List<AddressSearchResult>> searchAddress(String keyword) async {
    await _delay();
    final k = keyword.trim();
    if (k.isEmpty) return [];
    return MockData.searchResults.where((r) => r.roadAddress.contains(k) || r.buildingName.contains(k)).toList();
  }

  @override
  Future<AddressSearchResult> reverseGeocode(double lat, double lng) async {
    await _delay();
    return MockData.searchResults.first;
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
    await _delay();
    final isFirst = _addresses.isEmpty;
    final created = Address(
      addressId: DateTime.now().millisecondsSinceEpoch,
      label: label,
      address: address,
      addressDetail: detail,
      jibun: jibun,
      lat: lat,
      lng: lng,
      isDefault: isFirst,
    );
    _addresses.add(created);
    return created;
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
    await _delay();
    final index = _addresses.indexWhere((a) => a.addressId == addressId);
    if (index < 0) throw ApiException('주소를 찾을 수 없어요');
    final old = _addresses[index];
    final updated = Address(
      addressId: addressId,
      label: label,
      address: address,
      addressDetail: detail,
      lat: lat ?? old.lat,
      lng: lng ?? old.lng,
      isDefault: old.isDefault,
    );
    _addresses[index] = updated;
    return updated;
  }

  @override
  Future<void> deleteAddress(int addressId) async {
    await _delay(150);
    // 서버와 같은 규칙: 마지막 1개는 삭제할 수 없음
    if (_addresses.length <= 1) throw ApiException('배달 주소는 최소 1개 있어야 해요');
    final wasDefault = _addresses.any((a) => a.addressId == addressId && a.isDefault);
    _addresses.removeWhere((a) => a.addressId == addressId);
    if (wasDefault && _addresses.isNotEmpty) {
      // 기본 주소를 지우면 가장 최근 주소를 기본으로
      final last = _addresses.removeLast();
      _addresses.add(last.copyWith(isDefault: true));
    }
  }

  @override
  Future<void> setDefaultAddress(int addressId) async {
    await _delay(150);
    for (var i = 0; i < _addresses.length; i++) {
      _addresses[i] = _addresses[i].copyWith(isDefault: _addresses[i].addressId == addressId);
    }
  }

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
    await _delay(1500);

    // 같은 orderKey로 다시 오면 기존 주문 반환 (DUDU-33 멱등성)
    for (final o in _orders) {
      if (o.orderKey == orderKey) return CheckoutResult(orderId: o.orderId, needsPayment: false, order: o);
    }

    // 서버가 다시 계산하는 금액 (앱이 보낸 금액은 믿지 않음)
    final menus = {for (final m in MockData.menus) m.menuId: m};
    for (final item in items) {
      final menu = menus[item.menu.menuId];
      if (menu == null || !menu.canOrder) {
        throw ApiException('${item.menu.menuName}은(는) 지금 주문할 수 없어요.', code: 'MENU_SOLD_OUT');
      }
    }
    final menuAmount = items.fold<int>(0, (sum, i) => sum + (menus[i.menu.menuId]!.price! * i.quantity));
    if (!store.isOpen) throw ApiException('지금은 주문할 수 없는 가게예요.', code: 'STORE_CLOSED');
    if (menuAmount < store.minOrderAmount) {
      throw ApiException('최소 주문 금액을 채워주세요.', code: 'MIN_ORDER_AMOUNT');
    }

    // 쿠폰 (DUDU-41): 서버와 같은 검증 → 할인은 메뉴 금액을 넘지 않음
    var discountAmount = 0;
    if (couponId != null) {
      final index = _myCoupons.indexWhere((c) => c.couponId == couponId);
      if (index < 0) throw ApiException('쿠폰을 찾을 수 없습니다.', code: 'COUPON_NOT_FOUND');
      final coupon = _myCoupons[index];
      if (!coupon.usable) throw ApiException('사용할 수 없는 쿠폰입니다. (이미 사용했거나 만료됨)', code: 'COUPON_NOT_USABLE');
      if (menuAmount < coupon.minOrderAmount) {
        throw ApiException('쿠폰 최소 주문금액을 채우지 못했습니다.', code: 'COUPON_MIN_ORDER_NOT_MET');
      }
      discountAmount = coupon.discountFor(menuAmount);
      _myCoupons[index] = _usedCopy(coupon);
    }

    final now = DateTime.now();
    final id = _orders.fold<int>(0, (m, o) => max(m, o.orderId)) + 1;
    final order = Order(
      orderId: id,
      orderKey: orderKey,
      orderNo: 'DD${now.year % 100}${now.month.toString().padLeft(2, '0')}${now.day.toString().padLeft(2, '0')}'
          '-${(_random.nextInt(900) + 100)}',
      storeId: store.storeId,
      storeName: store.storeName,
      storePhone: store.storePhone,
      storeEmoji: store.emoji,
      items: [
        for (final i in items)
          OrderItem(
            menuId: i.menu.menuId,
            menuName: menus[i.menu.menuId]!.menuName,
            unitPrice: menus[i.menu.menuId]!.price!,
            quantity: i.quantity,
          ),
      ],
      menuAmount: menuAmount,
      deliveryFee: store.deliveryFee,
      deliveryAddress: address.address,
      deliveryAddressDetail: address.addressDetail,
      paymentMethod: paymentMethod,
      status: OrderStatus.pending,
      createdAt: now,
      requestStore: requestStore,
      requestRider: requestRider,
      estimatedArrivalAt: now.add(const Duration(minutes: 35)),
      remainingMeters: store.distanceM + 500,
      discountAmount: discountAmount,
    );
    _orders.insert(0, order);
    _cartQuantities.clear(); // 서버도 주문이 저장되면 장바구니를 비움
    _cartStoreId = null;
    // 목 모드는 결제창 없이 바로 접수 대기
    return CheckoutResult(orderId: order.orderId, needsPayment: false, order: order);
  }

  @override
  Future<int> confirmPayment({required String paymentKey, required String pgOrderId, required int amount}) async =>
      throw ApiException('목 모드에서는 결제창을 쓰지 않아요.');

  @override
  Future<bool> isOrderPaid(int orderId) async {
    await _delay(150);
    return _orders.any((o) => o.orderId == orderId); // 목 모드 주문은 만들 때 바로 접수 대기
  }

  @override
  Future<List<Order>> getOrders() async {
    await _delay();
    return List.of(_orders);
  }

  @override
  Future<Order> cancelOrder(int orderId) async {
    await _delay(500);
    final index = _orders.indexWhere((o) => o.orderId == orderId);
    if (index < 0) throw ApiException('주문을 찾을 수 없어요.');
    final order = _orders[index];
    if (!order.status.isCancelable) {
      throw ApiException('가게에서 이미 주문을 접수해서 취소할 수 없어요.', code: 'ORDER_NOT_CANCELABLE');
    }
    final canceled = order.copyWith(status: OrderStatus.canceled);
    _orders[index] = canceled;
    return canceled;
  }

  @override
  Future<TrackingPoints?> getTrackingPoints(int orderId) async => null; // 목: 가짜 지도로 보여 줌

  @override
  Future<PaymentDetail?> getPayment(int orderId) async {
    await _delay(150);
    final index = _orders.indexWhere((o) => o.orderId == orderId);
    if (index < 0) return null;
    final order = _orders[index];
    final refunded = order.status.isCanceledLike; // 목: 취소·거절되면 바로 환불 완료
    return PaymentDetail(
      paymentStatus: refunded ? 'CANCELED' : 'DONE',
      amount: order.totalPrice,
      refundedAmount: refunded ? order.totalPrice : 0,
      refundInProgress: false,
      method: order.paymentLabel,
      refunds: refunded
          ? [RefundRecord(amount: order.totalPrice, reason: '고객 취소', status: 'DONE', canceledAt: DateTime.now())]
          : const [],
    );
  }

  @override
  Future<Order> getOrder(int orderId) async {
    await _delay(150);
    final index = _orders.indexWhere((o) => o.orderId == orderId);
    if (index < 0) throw ApiException('주문을 찾을 수 없어요.', code: 'ORDER_NOT_FOUND');
    return _orders[index];
  }

  /// 목: 6초마다 다음 단계로 (접수 대기 → 접수 → 조리 중 → 조리 완료 → 배달 중 → 도착)
  @override
  Stream<OrderStatusEvent> watchOrder(int orderId, {void Function(int orderId, TrackingRobot robot)? onRobot}) {
    const flow = [
      OrderStatus.pending,
      OrderStatus.accepted,
      OrderStatus.cooking,
      OrderStatus.cooked,
      OrderStatus.delivering,
      OrderStatus.arrived,
    ];
    Timer? timer;
    late final StreamController<OrderStatusEvent> controller;
    controller = StreamController<OrderStatusEvent>(
      onListen: () {
        final index = _orders.indexWhere((o) => o.orderId == orderId);
        if (index < 0) {
          controller.addError(ApiException('주문을 찾을 수 없어요.', code: 'ORDER_NOT_FOUND'));
          controller.close();
          return;
        }
        final current = _orders[index];
        controller.add(OrderStatusEvent(
          orderId: orderId,
          status: current.status,
          estimatedReadyAt: current.estimatedReadyAt,
          reason: current.cancelReason,
        ));
        if (current.status.isFinished) {
          controller.close();
          return;
        }
        timer = Timer.periodic(const Duration(seconds: 6), (t) {
          final i = _orders.indexWhere((o) => o.orderId == orderId);
          final order = _orders[i];
          final position = flow.indexOf(order.status);
          if (order.status.isFinished) {
            t.cancel();
            controller.close();
            return;
          }
          if (position < 0 || position == flow.length - 1) {
            t.cancel(); // 도착 이후는 수령 버튼(completePickup)으로
            return;
          }
          final next = flow[position + 1];
          var updated = advanceOrder(orderId, next);
          if (next == OrderStatus.accepted) {
            updated = updated.copyWith(estimatedReadyAt: DateTime.now().add(const Duration(minutes: 15)));
            _orders[i] = updated;
          }
          controller.add(OrderStatusEvent(
            orderId: orderId,
            status: next,
            cookingMinutes: next == OrderStatus.accepted ? 15 : null,
            estimatedReadyAt: updated.estimatedReadyAt,
          ));
        });
      },
      onCancel: () => timer?.cancel(),
    );
    return controller.stream;
  }

  // ---------- 장바구니 (목: 서버 규칙을 그대로 흉내) ----------
  int? _cartStoreId;
  final Map<int, int> _cartQuantities = {}; // menuId → 수량 (담은 순서 유지)

  CartSnapshot _cartSnapshot() {
    if (_cartQuantities.isEmpty || _cartStoreId == null) return CartSnapshot.empty;
    final store = MockData.stores.firstWhere((s) => s.storeId == _cartStoreId);
    final items = [
      for (final entry in _cartQuantities.entries)
        CartItem(menu: MockData.menus.firstWhere((m) => m.menuId == entry.key), quantity: entry.value),
    ];
    final menuAmount = items.fold<int>(0, (sum, i) => sum + i.itemAmount);
    final allOrderable = items.every((i) => i.menu.canOrder);
    return CartSnapshot(
      storeId: store.storeId,
      storeName: store.storeName,
      items: items,
      menuAmount: menuAmount,
      deliveryFee: store.deliveryFee,
      totalAmount: menuAmount + store.deliveryFee,
      minOrderAmount: store.minOrderAmount,
      orderable: store.isOpen && allOrderable && menuAmount >= store.minOrderAmount,
    );
  }

  @override
  Future<CartSnapshot> getCart() async {
    await _delay(100);
    return _cartSnapshot();
  }

  @override
  Future<CartSnapshot> addCartItem({required Store store, required Menu menu, required int quantity, bool clearExisting = false}) async {
    await _delay(150);
    if (!menu.canOrder) throw ApiException('지금은 담을 수 없는 메뉴예요.', code: 'CART_MENU_UNAVAILABLE');
    if (!store.isOpen) throw ApiException('지금은 주문할 수 없는 가게예요.', code: 'CART_STORE_CLOSED');
    if (_cartStoreId != null && _cartStoreId != store.storeId && _cartQuantities.isNotEmpty) {
      if (!clearExisting) throw ApiException('다른 가게 메뉴가 담겨 있어요.', code: 'CART_STORE_MISMATCH');
      _cartQuantities.clear();
    }
    final next = (_cartQuantities[menu.menuId] ?? 0) + quantity;
    if (next > 99) throw ApiException('메뉴당 최대 99개까지 담을 수 있어요.', code: 'CART_QUANTITY_EXCEEDED');
    _cartStoreId = store.storeId;
    _cartQuantities[menu.menuId] = next;
    return _cartSnapshot();
  }

  @override
  Future<CartSnapshot> changeCartQuantity(String cartItemId, int quantity) async {
    await _delay(100);
    final menuId = int.tryParse(cartItemId);
    if (menuId == null || !_cartQuantities.containsKey(menuId)) {
      throw ApiException('장바구니에 없는 메뉴예요.', code: 'CART_ITEM_NOT_FOUND');
    }
    if (quantity < 1 || quantity > 99) throw ApiException('수량은 1~99개예요.', code: 'CART_QUANTITY_EXCEEDED');
    _cartQuantities[menuId] = quantity;
    return _cartSnapshot();
  }

  @override
  Future<CartSnapshot> removeCartItem(String cartItemId) async {
    await _delay(100);
    _cartQuantities.remove(int.tryParse(cartItemId));
    if (_cartQuantities.isEmpty) _cartStoreId = null;
    return _cartSnapshot();
  }

  @override
  Future<void> clearCart() async {
    await _delay(100);
    _cartQuantities.clear();
    _cartStoreId = null;
  }

  /// 목 전용: 주문 상태를 다음 단계로 (실제로는 서버 SSE로 받음)
  Order advanceOrder(int orderId, OrderStatus next) {
    final index = _orders.indexWhere((o) => o.orderId == orderId);
    final order = _orders[index];
    final remaining = switch (next) {
      OrderStatus.delivering => 850,
      OrderStatus.arrived || OrderStatus.delivered => 0,
      _ => order.remainingMeters,
    };
    final updated = order.copyWith(status: next, remainingMeters: remaining);
    _orders[index] = updated;
    return updated;
  }

  // ---------- 선착순 쿠폰 (목, DUDU-41) ----------
  final List<MyCoupon> _myCoupons = [];
  var _mockEvent = CouponEvent(
    eventId: 1,
    name: '점심 선착순 3,000원',
    discountAmount: 3000,
    minOrderAmount: 15000,
    totalQuantity: 100,
    remaining: 37,
    issued: false,
    endsAt: DateTime.now().add(const Duration(days: 7)),
  );

  MyCoupon _usedCopy(MyCoupon c) => MyCoupon(
        couponId: c.couponId,
        name: c.name,
        discountAmount: c.discountAmount,
        minOrderAmount: c.minOrderAmount,
        status: 'USED',
        expiresAt: c.expiresAt,
        usable: false,
      );

  @override
  Future<List<CouponEvent>> getCouponEvents() async {
    await _delay(150);
    return [_mockEvent];
  }

  @override
  Future<void> requestCouponNotify(int eventId) async {
    await _delay(150);
    _mockEvent = _mockEvent.copyWith(notifyRequested: true);
  }

  @override
  Future<void> cancelCouponNotify(int eventId) async {
    await _delay(150);
    _mockEvent = _mockEvent.copyWith(notifyRequested: false);
  }

  @override
  Future<DemoRushStatus> startDemoRush() async => throw ApiException('목 데이터에서는 시연 러시를 쓸 수 없어요.');

  @override
  Future<DemoRushStatus> getDemoRush(int eventId) async => throw ApiException('목 데이터에서는 시연 러시를 쓸 수 없어요.');

  // 목 데이터에는 대기열이 없음 → 화면은 바로 발급으로
  @override
  Future<CouponQueueStatus> enterCouponQueue(int eventId) async =>
      throw ApiException('대기열 없음', code: 'COMMON_NOT_FOUND');

  @override
  Future<CouponQueueStatus> getCouponQueue(int eventId) async =>
      throw ApiException('대기열 없음', code: 'COMMON_NOT_FOUND');

  @override
  Future<MyCoupon> issueCoupon(int eventId) async {
    await _delay(300);
    if (_mockEvent.issued) throw ApiException('이미 받은 쿠폰입니다.', code: 'COUPON_ALREADY_ISSUED');
    if (_mockEvent.soldOut) throw ApiException('쿠폰이 모두 소진되었습니다.', code: 'COUPON_SOLD_OUT');
    _mockEvent = _mockEvent.copyWith(remaining: _mockEvent.remaining - 1, issued: true);
    final coupon = MyCoupon(
      couponId: _myCoupons.length + 1,
      name: _mockEvent.name,
      discountAmount: _mockEvent.discountAmount,
      minOrderAmount: _mockEvent.minOrderAmount,
      status: 'ISSUED',
      expiresAt: DateTime.now().add(const Duration(days: 7)),
      usable: true,
    );
    _myCoupons.insert(0, coupon);
    return coupon;
  }

  @override
  Future<List<MyCoupon>> getMyCoupons() async {
    await _delay(150);
    return [..._myCoupons.where((c) => c.usable), ..._myCoupons.where((c) => !c.usable)];
  }

  // ---------- 타임딜 (목: 진행 중인 타임딜 없음) ----------
  @override
  Future<TimeDeal?> getCurrentTimeDeal() async => null;

  @override
  Future<List<Store>> getTimeDealStores(int dealId) async => [];

  @override
  Future<TimeDeal?> startDemoTimeDeal() async => null;

  // ---------- 찜 (목) ----------
  final List<int> _favoriteIds = []; // 최신이 앞

  @override
  Future<List<Store>> getFavorites() async {
    await _delay(150);
    return [for (final id in _favoriteIds) MockData.stores.firstWhere((s) => s.storeId == id)];
  }

  @override
  Future<void> addFavorite(int storeId) async {
    await _delay(100);
    if (!MockData.stores.any((s) => s.storeId == storeId)) {
      throw ApiException('가게를 찾을 수 없습니다.', code: 'FAVORITE_STORE_NOT_FOUND');
    }
    if (!_favoriteIds.contains(storeId)) _favoriteIds.insert(0, storeId);
  }

  @override
  Future<void> removeFavorite(int storeId) async {
    await _delay(100);
    _favoriteIds.remove(storeId);
  }

  @override
  Future<List<Review>> getMyReviews() async {
    await _delay();
    return List.of(_myReviews);
  }

  @override
  Future<Review> writeReview({required Order order, required int rating, required String body, required String nickname}) async {
    await _delay(500);
    final review = Review(
      reviewId: DateTime.now().millisecondsSinceEpoch,
      storeId: order.storeId,
      storeName: order.storeName,
      nickname: nickname,
      rating: rating.toDouble(),
      body: body,
      menuSummary: order.itemSummary,
      createdAt: DateTime.now(),
      orderId: order.orderId,
    );
    _myReviews.insert(0, review);
    final index = _orders.indexWhere((o) => o.orderId == order.orderId);
    if (index >= 0) _orders[index] = _orders[index].copyWith(reviewed: true);
    return review;
  }

  @override
  Future<void> updateReview({required int reviewId, required int rating, required String body}) async {
    await _delay();
    final index = _myReviews.indexWhere((r) => r.reviewId == reviewId);
    if (index < 0) return;
    final old = _myReviews[index];
    _myReviews[index] = Review(
      reviewId: old.reviewId,
      storeId: old.storeId,
      storeName: old.storeName,
      nickname: old.nickname,
      rating: rating.toDouble(),
      body: body,
      menuSummary: old.menuSummary,
      createdAt: old.createdAt,
      orderId: old.orderId,
      reply: old.reply,
    );
  }

  @override
  Future<void> deleteReview(int reviewId) async {
    await _delay();
    _myReviews.removeWhere((r) => r.reviewId == reviewId);
  }

  // 알림센터: 목 주문 첫 번째 기준으로 알림 두 개
  late final List<AppNotification> _notifications = [
    AppNotification(
      notificationId: 2,
      orderId: MockData.orders.first.orderId,
      status: 'COOKED',
      title: '음식이 다 됐어요',
      body: '${MockData.orders.first.storeName} · 곧 배달을 시작해요',
      read: false,
      createdAt: DateTime.now().subtract(const Duration(minutes: 5)),
    ),
    AppNotification(
      notificationId: 1,
      orderId: MockData.orders.first.orderId,
      status: 'ACCEPTED',
      title: '주문이 접수됐어요',
      body: '${MockData.orders.first.storeName} · 약 20분 뒤 조리 완료',
      read: true,
      createdAt: DateTime.now().subtract(const Duration(minutes: 25)),
    ),
  ];

  @override
  Future<NotificationPage> getNotifications({int page = 0, int size = 20}) async {
    await _delay();
    var unread = 0;
    for (final n in _notifications) {
      if (!n.read) unread++;
    }
    return NotificationPage(items: page == 0 ? List.of(_notifications) : const [], unreadCount: unread, hasNext: false);
  }

  @override
  Future<void> markNotificationRead(int notificationId) async {
    await _delay(100);
    final index = _notifications.indexWhere((n) => n.notificationId == notificationId);
    if (index >= 0) _notifications[index] = _notifications[index].copyWith(read: true);
  }

  // 목에서는 푸시를 보내지 않으므로 기기 등록은 아무것도 안 함
  @override
  Future<void> registerDevice(String fcmToken) async {}

  @override
  Future<void> unregisterDevice(String fcmToken) async {}

  @override
  Future<VoiceOrderDraft> parseVoiceOrder(String text, {int? storeId}) async {
    await _delay(800);
    return const VoiceOrderDraft(status: 'NOT_UNDERSTOOD', items: [], menuAmount: 0, unmatched: []);
  }

  // 목 모드: 서버 없이 화면만 확인 (시간 규칙·푸시 없음)
  final _chat = <ChatMessage>[];
  bool _chatStarted = false;
  bool _chatEnded = false;

  ChatSessionState _chatState() {
    if (_chat.isEmpty) {
      _chat
        ..add(ChatMessage(text: '안녕하세요, 띱 상담센터입니다. 무엇을 도와드릴까요?', mine: false, sources: const [], time: DateTime.now()))
        ..add(ChatMessage(text: '목 모드에서는 상담 답이 정해진 문장으로 나와요.', mine: false, sources: const [], time: DateTime.now()));
    }
    return ChatSessionState(messages: List.of(_chat), started: _chatStarted, ended: _chatEnded);
  }

  void _chatAdd(String text, bool mine) =>
      _chat.add(ChatMessage(text: text, mine: mine, sources: const [], time: DateTime.now()));

  @override
  Future<ChatSessionState> getChatSession() async => _chatState();

  @override
  Future<ChatSessionState> askChat(String message, {String? question}) async {
    _chatState();
    await _delay(800);
    _chatStarted = true;
    _chatAdd(message, true);
    _chatAdd('목 모드에서는 AI 상담을 쓸 수 없어요.', false);
    return _chatState();
  }

  @override
  Future<ChatSessionState> startGeneralChat() async {
    _chatState();
    _chatStarted = true;
    _chatAdd('일반 문의', true);
    _chatAdd('어떤 문의가 있으신가요?', false);
    return _chatState();
  }

  @override
  Future<ChatSessionState> endChat() async {
    _chatAdd('상담이 종료되었어요. 이용해 주셔서 감사합니다.', false);
    _chatEnded = true;
    return _chatState();
  }

  @override
  Future<ChatSessionState> pressChatAction(int index) async {
    _chatAdd('목 모드에서는 처리할 수 없어요.', false);
    return _chatState();
  }

  @override
  Future<ChatSessionState> newChat() async {
    _chat.clear();
    _chatStarted = false;
    _chatEnded = false;
    return _chatState();
  }

  @override
  Future<List<FaqItem>> getFaq() async {
    await _delay();
    return const [
      FaqItem(id: '06_order_delivery#3', category: '주문·배달 진행', question: '주문을 취소하고 싶어요',
          answer: '가게가 주문을 접수하기 전(접수 대기 중)에만 앱에서 직접 취소할 수 있습니다.'),
      FaqItem(id: '02_coupon#3', category: '쿠폰', question: '쿠폰이 적용되지 않아요',
          answer: '이미 사용했거나 기간이 지난 쿠폰은 쓸 수 없습니다.'),
    ];
  }
}

class ApiException implements Exception {
  ApiException(this.message, {this.code});

  final String message;
  final String? code;

  @override
  String toString() => message;
}
