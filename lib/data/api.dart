import 'dart:math';

import 'mock_data.dart';
import 'models.dart';

/// 서버 API 인터페이스
/// 지금은 MockDdipApi를 쓰고, 백엔드가 나오면 HTTP로 구현한 클래스로 바꿔 끼우면 된다.
/// (main.dart에서 한 줄만 바꾸면 됨)
abstract class DdipApi {
  // 인증
  Future<User> login(String email, String password);
  Future<bool> isEmailTaken(String email);
  Future<User> signUp({required String email, required String password, required String nickname, required String phone});

  // 가게·메뉴
  Future<List<StoreCategory>> getCategories();
  Future<List<Store>> getStores({int? categoryId, String? keyword, String sort = 'distance'});
  Future<List<Menu>> getMenus(int storeId);
  Future<List<Review>> getStoreReviews(int storeId);

  // 주소
  Future<List<Address>> getAddresses();
  Future<List<AddressSearchResult>> searchAddress(String keyword);
  Future<Address> addAddress({required String label, required String address, required String detail, String? jibun});
  Future<void> deleteAddress(int addressId);
  Future<void> setDefaultAddress(int addressId);

  // 주문
  Future<Order> createOrder({
    required String orderKey,
    required Store store,
    required List<CartItem> items,
    required Address address,
    required String paymentMethod,
    String? requestStore,
    String? requestRider,
  });
  Future<List<Order>> getOrders();
  Future<Order> cancelOrder(int orderId);

  // 리뷰
  Future<List<Review>> getMyReviews();
  Future<Review> writeReview({required Order order, required int rating, required String body, required String nickname});
}

class MockDdipApi implements DdipApi {
  final _addresses = List<Address>.of(MockData.addresses);
  final _orders = List<Order>.of(MockData.orders);
  final _myReviews = List<Review>.of(MockData.myReviews);
  final _takenEmails = {'hello@ddip.kr'};
  final _random = Random();

  Future<void> _delay([int ms = 300]) => Future.delayed(Duration(milliseconds: ms));

  @override
  Future<User> login(String email, String password) async {
    await _delay(500);
    if (email.trim().isEmpty || password.isEmpty) {
      throw ApiException('이메일과 비밀번호를 입력해주세요.');
    }
    return User(userId: 1, email: email.trim(), nickname: '띱러버', phone: '010-1234-5678');
  }

  @override
  Future<bool> isEmailTaken(String email) async {
    await _delay();
    return _takenEmails.contains(email.trim().toLowerCase());
  }

  @override
  Future<User> signUp({
    required String email,
    required String password,
    required String nickname,
    required String phone,
  }) async {
    await _delay(500);
    _takenEmails.add(email.trim().toLowerCase());
    return User(userId: 2, email: email.trim(), nickname: nickname, phone: phone);
  }

  @override
  Future<List<StoreCategory>> getCategories() async => MockData.categories;

  @override
  Future<List<Store>> getStores({int? categoryId, String? keyword, String sort = 'distance'}) async {
    await _delay();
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
  Future<List<Menu>> getMenus(int storeId) async {
    await _delay();
    return MockData.menus.where((m) => m.storeId == storeId).toList();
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
  Future<Address> addAddress({required String label, required String address, required String detail, String? jibun}) async {
    await _delay();
    final isFirst = _addresses.isEmpty;
    final created = Address(
      addressId: DateTime.now().millisecondsSinceEpoch,
      label: label,
      address: address,
      addressDetail: detail,
      jibun: jibun,
      isDefault: isFirst,
    );
    _addresses.add(created);
    return created;
  }

  @override
  Future<void> deleteAddress(int addressId) async {
    await _delay(150);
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
  Future<Order> createOrder({
    required String orderKey,
    required Store store,
    required List<CartItem> items,
    required Address address,
    required String paymentMethod,
    String? requestStore,
    String? requestRider,
  }) async {
    await _delay(1500);

    // 같은 orderKey로 다시 오면 기존 주문 반환 (DUDU-33 멱등성)
    for (final o in _orders) {
      if (o.orderKey == orderKey) return o;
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
    );
    _orders.insert(0, order);
    return order;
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
}

class ApiException implements Exception {
  ApiException(this.message, {this.code});

  final String message;
  final String? code;

  @override
  String toString() => message;
}
