import 'dart:async';

import 'package:flutter/foundation.dart';

import '../data/api.dart';
import '../data/models.dart';
import 'cart_controller.dart';
import 'push_service.dart';
import 'push_target.dart';

/// 로그인 사용자, 카테고리, 주소, 찜, 주문, 리뷰 상태
class AppState extends ChangeNotifier {
  AppState(this.api, {this.cart, this.push});

  final DdipApi api;

  /// 푸시 알림 기기 등록·해제 (DUDU-93). 웹·목에서는 아무것도 안 함
  final PushService? push;

  /// 로그인·로그아웃 때 서버 장바구니를 다시 읽거나 화면에서 비우려고 연결
  final CartController? cart;

  User? user;
  List<StoreCategory> categories = [];
  List<Address> addresses = [];
  List<Order> orders = [];
  List<Review> myReviews = [];
  /// 찜한 가게 (서버 저장, DUDU-76). 최신 찜이 앞
  final Map<int, Store> favoriteStores = {};

  bool get isLoggedIn => user != null;

  /// 앱이 꺼진 상태에서 푸시를 눌러 켰는데 아직 로그인 전일 때, 로그인 뒤 열 곳 (주문·리뷰·쿠폰·타임딜)
  PushTarget? pendingTarget;

  Address? get defaultAddress {
    for (final a in addresses) {
      if (a.isDefault) return a;
    }
    return addresses.isEmpty ? null : addresses.first;
  }

  Order? orderById(int orderId) {
    for (final o in orders) {
      if (o.orderId == orderId) return o;
    }
    return null;
  }

  // ---------- 인증 (쿠키 로그인, DUDU-13·32) ----------
  Future<void> login(String loginId, String password) async {
    user = await api.login(loginId, password);
    await refreshAll();
    push?.register(); // 기다리지 않음 (권한 창·서버 등록이 늦어도 로그인은 바로 진행)
  }

  /// 앱 시작 시: 쿠키가 남아 있으면 그대로 로그인 상태로 (새로고침해도 로그인 유지)
  Future<bool> restoreSession() async {
    try {
      final me = await api.me();
      if (me == null) return false;
      user = me;
      await refreshAll();
      push?.register();
      return true;
    } on ApiException {
      return false; // 서버에 못 닿으면 로그인 화면으로
    }
  }

  /// 가입만 함. 로그인은 로그인 화면에서 직접 (가입 API는 쿠키를 주지 않음)
  Future<void> signUp({
    required String loginId,
    required String password,
    required String name,
    required String nickname,
    required String phone,
    bool marketingPush = false,
    bool nightPush = false,
  }) async {
    await api.signUp(
      loginId: loginId,
      password: password,
      name: name,
      nickname: nickname,
      phone: phone,
      marketingPush: marketingPush,
      nightPush: nightPush,
    );
  }

  /// 닉네임·프로필 이모지 변경 → 마이·리뷰 화면에 바로 반영
  Future<void> updateProfile({String? nickname, String? profileEmoji}) async {
    user = await api.updateProfile(nickname: nickname, profileEmoji: profileEmoji);
    notifyListeners();
  }

  /// 사용자가 누른 로그아웃: 이 기기 푸시 해제 → 서버 쿠키·리프레시 폐기 + 화면 상태 비움
  /// (푸시 해제는 로그인 쿠키가 필요해서 로그아웃보다 먼저)
  Future<void> logout() async {
    await push?.unregister();
    api.logout();
    clearSession();
  }

  /// 화면 상태만 비움 (로그인이 만료됐을 때 등)
  void clearSession() {
    user = null;
    addresses = [];
    orders = [];
    myReviews = [];
    favoriteStores.clear();
    _stopAllTracking();
    cart?.reset();
    notifyListeners();
  }

  /// 로그인 직후·앱 시작 시 한 번에 불러오기
  /// 하나가 실패해도(예: 아직 쿠키 로그인을 지원하지 않는 API) 로그인은 유지하고 나머지는 계속 불러옴
  Future<void> refreshAll() async {
    // 서로 상관없는 요청이라 하나씩 기다리지 않고 동시에 보냄 (제일 느린 하나만큼만 걸림)
    final categoriesF = _tryLoad(api.getCategories, categories);
    final addressesF = _tryLoad(api.getAddresses, addresses);
    final ordersF = _tryLoad(api.getOrders, orders);
    final reviewsF = _tryLoad(api.getMyReviews, myReviews);
    final favoritesF = _tryLoad(api.getFavorites, favoriteStores.values.toList());
    categories = await categoriesF;
    addresses = await addressesF;
    orders = await ordersF;
    myReviews = await reviewsF;
    final favorites = await favoritesF;
    favoriteStores
      ..clear()
      ..addEntries(favorites.map((s) => MapEntry(s.storeId, s)));
    notifyListeners();
    await cart?.refresh();
  }

  /// 마지막으로 실패한 불러오기 이유 (디버깅·안내용)
  String? lastLoadError;

  Future<T> _tryLoad<T>(Future<T> Function() load, T fallback) async {
    try {
      return await load();
    } on ApiException catch (e) {
      lastLoadError = e.message;
      debugPrint('불러오기 실패: ${e.code} ${e.message}');
      return fallback;
    }
  }

  // ---------- 주소 ----------
  Future<void> setDefaultAddress(int addressId) async {
    await api.setDefaultAddress(addressId);
    addresses = await api.getAddresses();
    notifyListeners();
  }

  Future<void> deleteAddress(int addressId) async {
    await api.deleteAddress(addressId);
    addresses = await api.getAddresses();
    notifyListeners();
  }

  Future<Address> addAddress({
    required String label,
    required String address,
    required String detail,
    String? jibun,
    double? lat,
    double? lng,
  }) async {
    final created = await api.addAddress(label: label, address: address, detail: detail, jibun: jibun, lat: lat, lng: lng);
    addresses = await api.getAddresses();
    notifyListeners();
    return created;
  }

  Future<void> updateAddress(
    int addressId, {
    required String label,
    required String address,
    required String detail,
    double? lat,
    double? lng,
  }) async {
    await api.updateAddress(addressId, label: label, address: address, detail: detail, lat: lat, lng: lng);
    addresses = await api.getAddresses();
    notifyListeners();
  }

  // ---------- 찜 ----------
  bool isFavorite(int storeId) => favoriteStores.containsKey(storeId);

  /// 요청 중인 가게 (연타하면 PUT·DELETE 순서가 뒤바뀔 수 있어서, 끝날 때까지 다음 탭은 무시)
  final Set<int> _favoritePending = {};

  /// 하트: 화면을 먼저 바꾸고(낙관적 업데이트) 서버에 보냄. 실패하면 되돌림
  Future<void> toggleFavorite(Store store) async {
    final id = store.storeId;
    if (!_favoritePending.add(id)) return;
    final wasLiked = favoriteStores.containsKey(id);
    if (wasLiked) {
      favoriteStores.remove(id);
    } else {
      // 최신 찜을 맨 앞으로
      final rest = Map.of(favoriteStores);
      favoriteStores
        ..clear()
        ..[id] = store
        ..addAll(rest);
    }
    notifyListeners();
    try {
      if (wasLiked) {
        await api.removeFavorite(id);
      } else {
        await api.addFavorite(id);
      }
    } on ApiException catch (e) {
      lastLoadError = e.message;
      if (wasLiked) {
        favoriteStores[id] = store;
      } else {
        favoriteStores.remove(id);
      }
      notifyListeners();
    } finally {
      _favoritePending.remove(id);
    }
  }

  // ---------- 주문 ----------
  /// 주문 생성 = 결제 준비. 결제가 필요하면(needsPayment) 화면이 토스 결제창을 염
  Future<CheckoutResult> placeOrder({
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
    final result = await api.createOrder(
      orderKey: orderKey,
      store: store,
      items: items,
      address: address,
      paymentMethod: paymentMethod,
      requestStore: requestStore,
      requestRider: requestRider,
      expectedDeliveryFee: expectedDeliveryFee,
      couponId: couponId,
      timeDealId: timeDealId,
    );
    final order = result.order;
    if (order != null) {
      orders = await api.getOrders();
      _upsertOrder(order); // 목록 항목을 메뉴까지 있는 상세로 바꿔 둠
    }
    return result;
  }

  /// 토스 결제창에서 돌아온 값으로 승인 → 주문 번호. 서버가 승인 후 장바구니를 비움
  Future<int> confirmPayment({required String paymentKey, required String pgOrderId, required int amount}) async {
    final orderId = await api.confirmPayment(paymentKey: paymentKey, pgOrderId: pgOrderId, amount: amount);
    await afterPaid(orderId);
    return orderId;
  }

  /// 결제가 끝난 뒤 목록·상세·장바구니 다시 받기
  /// 여기서 실패해도 결제는 이미 끝났으므로 에러를 밖으로 던지지 않음 (결제 실패로 보이면 안 됨)
  Future<void> afterPaid(int orderId) async {
    try {
      orders = await _tryLoad(api.getOrders, orders);
      await loadOrder(orderId);
      await cart?.refresh();
    } catch (e) {
      lastLoadError = '$e';
    }
    notifyListeners();
  }

  Future<Order> cancelOrder(int orderId) async {
    final canceled = await api.cancelOrder(orderId);
    orders = await api.getOrders();
    _upsertOrder(canceled);
    return canceled;
  }

  /// 주문 목록에는 메뉴가 없어서, 상세·추적 화면에 들어가면 한 번 상세를 받아 채움
  final Set<int> _loadingOrders = {};

  void ensureOrderDetail(int orderId) {
    final order = orderById(orderId);
    if (order != null && order.items.isNotEmpty) return;
    loadOrder(orderId);
  }

  Future<void> loadOrder(int orderId) async {
    if (!_loadingOrders.add(orderId)) return; // 이미 받는 중
    try {
      _upsertOrder(await api.getOrder(orderId));
    } on ApiException {
      // 목록에 있는 요약으로 계속 보여 줌
    } finally {
      _loadingOrders.remove(orderId);
    }
  }

  // ---------- 주문 상태 실시간 추적 (SSE, DUDU-35·48) ----------
  final Map<int, StreamSubscription<OrderStatusEvent>> _subscriptions = {};
  final Map<int, Timer> _reconnectTimers = {};
  final Set<int> _watching = {}; // 추적 화면이 열려 있는 주문

  // 주문별 실시간 로봇 위치 (SSE robot-location, 1초마다, DUDU-81)
  // AppState 전체 알림(notifyListeners)을 쓰면 1초마다 화면 전체가 다시 그려져서, 따로 둔 ValueNotifier로 마커만 갱신
  final Map<int, ValueNotifier<TrackingRobot?>> _liveRobots = {};

  ValueNotifier<TrackingRobot?> liveRobot(int orderId) =>
      _liveRobots.putIfAbsent(orderId, () => ValueNotifier<TrackingRobot?>(null));

  void _onRobot(int orderId, TrackingRobot robot) {
    final notifier = _liveRobots[orderId];
    if (notifier == null) return; // 추적 화면이 닫힌 주문
    final previous = notifier.value;
    // 늦게 도착한 이전 위치는 버림 (재연결·네트워크 지연으로 순서가 바뀔 수 있음)
    if (previous?.measuredAt != null && robot.measuredAt != null && robot.measuredAt!.isBefore(previous!.measuredAt!)) {
      return;
    }
    notifier.value = robot;
  }

  /// 추적 화면에 들어오면 구독. 구독하면 서버가 현재 상태부터 보내 줌
  void startTracking(int orderId) {
    if (!_watching.add(orderId)) return;
    loadOrder(orderId);
    _subscribe(orderId);
  }

  /// 추적 화면을 나가면 연결 정리 (연결이 쌓이지 않게)
  void stopTracking(int orderId) {
    _watching.remove(orderId);
    _reconnectTimers.remove(orderId)?.cancel();
    _subscriptions.remove(orderId)?.cancel();
    _liveRobots.remove(orderId)?.dispose();
  }

  void _subscribe(int orderId) {
    _subscriptions[orderId]?.cancel();
    _subscriptions[orderId] = api.watchOrder(orderId, onRobot: _onRobot).listen(
      _applyEvent,
      onError: (Object _) {}, // 끊김은 onDone에서 다시 연결
      onDone: () {
        _subscriptions.remove(orderId);
        final order = orderById(orderId);
        if (!_watching.contains(orderId) || (order != null && order.status.isFinished)) return;
        // 네트워크가 끊겼거나 앱이 백그라운드에 갔다 옴 → 3초 뒤 다시 구독 (현재 상태부터 다시 받음)
        _reconnectTimers[orderId]?.cancel();
        _reconnectTimers[orderId] = Timer(const Duration(seconds: 3), () {
          _reconnectTimers.remove(orderId);
          if (_watching.contains(orderId)) _subscribe(orderId);
        });
      },
    );
  }

  void _applyEvent(OrderStatusEvent event) {
    final order = orderById(event.orderId);
    if (order == null) {
      loadOrder(event.orderId);
      return;
    }
    _replaceOrder(order.copyWith(
      status: event.status,
      estimatedReadyAt: event.estimatedReadyAt, // 화면은 접수·조리 중일 때만 보여 줌
      cancelReason: event.reason,
    ));
  }

  void _stopAllTracking() {
    for (final id in _watching.toList()) {
      stopTracking(id);
    }
  }

  /// 로봇 보관함 열기 → 수령 완료 (Sprint 2: PIN 인증. 지금은 목 모드에서만)
  void completePickup(int orderId) {
    final mock = api;
    if (mock is MockDdipApi) _replaceOrder(mock.advanceOrder(orderId, OrderStatus.delivered));
  }

  void _replaceOrder(Order updated) {
    orders = [for (final o in orders) o.orderId == updated.orderId ? updated : o];
    notifyListeners();
  }

  void _upsertOrder(Order order) {
    final exists = orders.any((o) => o.orderId == order.orderId);
    orders = exists
        ? [for (final o in orders) o.orderId == order.orderId ? order : o]
        : [order, ...orders];
    notifyListeners();
  }

  // ---------- 리뷰 (DUDU-28·82) ----------
  /// 이 주문에 리뷰를 썼는지 (서버 주문 응답에는 없어서 내 리뷰 목록의 orderId로 확인)
  bool hasReview(Order order) => order.reviewed || myReviews.any((r) => r.orderId == order.orderId);

  Future<void> writeReview({required Order order, required int rating, required String body}) async {
    await api.writeReview(order: order, rating: rating, body: body, nickname: user?.nickname ?? '띱러버');
    myReviews = await api.getMyReviews();
    notifyListeners();
  }

  Future<void> updateReview({required int reviewId, required int rating, required String body}) async {
    await api.updateReview(reviewId: reviewId, rating: rating, body: body);
    myReviews = await api.getMyReviews();
    notifyListeners();
  }

  /// 삭제하면 그 주문은 다시 리뷰를 쓸 수 있음
  Future<void> deleteReview(Review review) async {
    await api.deleteReview(review.reviewId);
    myReviews = await api.getMyReviews();
    final orderId = review.orderId;
    final order = orderId == null ? null : orderById(orderId);
    if (order != null) {
      _replaceOrder(order.copyWith(reviewed: false));
    } else {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _stopAllTracking();
    super.dispose();
  }
}
