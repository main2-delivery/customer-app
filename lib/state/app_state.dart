import 'dart:async';

import 'package:flutter/foundation.dart';

import '../data/api.dart';
import '../data/models.dart';

/// 로그인 사용자, 주소, 찜, 주문, 리뷰 상태
class AppState extends ChangeNotifier {
  AppState(this.api);

  final DdipApi api;

  User? user;
  List<Address> addresses = [];
  List<Order> orders = [];
  List<Review> myReviews = [];
  final Set<int> favoriteStoreIds = {1};

  bool get isLoggedIn => user != null;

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

  // ---------- 인증 ----------
  Future<void> login(String email, String password) async {
    user = await api.login(email, password);
    await refreshAll();
  }

  Future<void> signUp({
    required String email,
    required String password,
    required String nickname,
    required String phone,
  }) async {
    user = await api.signUp(email: email, password: password, nickname: nickname, phone: phone);
    await refreshAll();
  }

  void logout() {
    user = null;
    notifyListeners();
  }

  Future<void> refreshAll() async {
    addresses = await api.getAddresses();
    orders = await api.getOrders();
    myReviews = await api.getMyReviews();
    notifyListeners();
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

  Future<Address> addAddress({required String label, required String address, required String detail, String? jibun}) async {
    final created = await api.addAddress(label: label, address: address, detail: detail, jibun: jibun);
    addresses = await api.getAddresses();
    notifyListeners();
    return created;
  }

  // ---------- 찜 ----------
  bool isFavorite(int storeId) => favoriteStoreIds.contains(storeId);

  void toggleFavorite(int storeId) {
    if (!favoriteStoreIds.remove(storeId)) favoriteStoreIds.add(storeId);
    notifyListeners();
  }

  // ---------- 주문 ----------
  Future<Order> placeOrder({
    required String orderKey,
    required Store store,
    required List<CartItem> items,
    required Address address,
    required String paymentMethod,
    String? requestStore,
    String? requestRider,
  }) async {
    final order = await api.createOrder(
      orderKey: orderKey,
      store: store,
      items: items,
      address: address,
      paymentMethod: paymentMethod,
      requestStore: requestStore,
      requestRider: requestRider,
    );
    orders = await api.getOrders();
    notifyListeners();
    return order;
  }

  Future<Order> cancelOrder(int orderId) async {
    final canceled = await api.cancelOrder(orderId);
    orders = await api.getOrders();
    notifyListeners();
    return canceled;
  }

  // ---------- 주문 상태 시뮬레이션 (서버 SSE 대신) ----------
  final Map<int, Timer> _simulations = {};

  static const _flow = [
    OrderStatus.pending,
    OrderStatus.accepted,
    OrderStatus.cooking,
    OrderStatus.delivering,
    OrderStatus.arrived,
  ];

  /// 점주 접수 → 조리 → 로봇 출발 → 도착을 몇 초 간격으로 흉내 냄
  /// 실제 연동 시: GET /api/customer/orders/{id}/stream (SSE)로 교체
  void startTracking(int orderId) {
    if (_simulations.containsKey(orderId)) return;
    final mock = api;
    if (mock is! MockDdipApi) return;
    _simulations[orderId] = Timer.periodic(const Duration(seconds: 6), (timer) {
      final order = orderById(orderId);
      if (order == null || order.status.isFinished || order.status == OrderStatus.arrived) {
        timer.cancel();
        _simulations.remove(orderId);
        return;
      }
      final index = _flow.indexOf(order.status);
      final next = _flow[(index + 1).clamp(0, _flow.length - 1)];
      _replaceOrder(mock.advanceOrder(orderId, next));
    });
  }

  void stopTracking(int orderId) {
    _simulations.remove(orderId)?.cancel();
  }

  /// 로봇 보관함 열기 → 수령 완료 (Sprint 2: PIN 인증)
  void completePickup(int orderId) {
    final mock = api;
    if (mock is MockDdipApi) _replaceOrder(mock.advanceOrder(orderId, OrderStatus.delivered));
  }

  void _replaceOrder(Order updated) {
    orders = [for (final o in orders) o.orderId == updated.orderId ? updated : o];
    notifyListeners();
  }

  // ---------- 리뷰 ----------
  Future<void> writeReview({required Order order, required int rating, required String body}) async {
    await api.writeReview(order: order, rating: rating, body: body, nickname: user?.nickname ?? '띱러버');
    myReviews = await api.getMyReviews();
    orders = await api.getOrders();
    notifyListeners();
  }

  @override
  void dispose() {
    for (final t in _simulations.values) {
      t.cancel();
    }
    super.dispose();
  }
}
