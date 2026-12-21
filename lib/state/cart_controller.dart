import 'package:flutter/foundation.dart';

import '../data/api.dart';
import '../data/models.dart';
import 'timedeal_memory.dart';

enum AddToCartResult { added, storeMismatch, unavailable, quantityExceeded, failed }

/// 장바구니 상태 (DUDU-21, DUDU-47)
/// - 장바구니는 서버(Redis)에 있음 → 앱을 껐다 켜도, 다른 기기에서도 그대로
/// - 금액·최소주문·주문 가능 여부는 서버가 계산한 값을 그대로 보여 줌
/// - 규칙(가게당 1개, 같은 메뉴는 수량 증가, 최대 99개, 품절 불가)도 서버가 판단하고, 앱은 결과만 안내
class CartController extends ChangeNotifier {
  CartController(this.api);

  static const maxQuantity = 99;

  final DdipApi api;

  CartSnapshot _cart = CartSnapshot.empty;
  Store? _store;
  bool _loading = false;

  /// 마지막으로 실패한 이유 (화면에서 토스트로 보여 줄 때)
  String? lastError;

  // 타임딜 (DUDU-113): 타임딜 화면으로 들어간 가게에서 담았을 때만 기억 (검색·카테고리로 담으면 정가)
  TimeDeal? _timeDeal;
  int? _timeDealStoreId;

  TimeDeal? get timeDeal => _timeDeal;

  /// 반값이 될 메뉴 1개의 할인액 (화면용 예상값, 최종 금액은 서버가 계산)
  int get timeDealDiscount {
    final deal = _timeDeal;
    if (deal == null) return 0;
    for (final item in _cart.items) {
      final price = item.menu.price;
      if (price != null && deal.matchesMenu(item.menu)) return deal.discountOf(price);
    }
    return 0;
  }

  /// 이 항목에 붙는 타임딜 할인 (반값이 되는 메뉴가 든 항목만, 나머지는 0)
  int itemTimeDealDiscount(CartItem item) {
    final deal = _timeDeal;
    if (deal == null) return 0;
    for (final i in _cart.items) {
      final price = i.menu.price;
      if (price != null && deal.matchesMenu(i.menu)) {
        return i.cartItemId == item.cartItemId ? deal.discountOf(price) : 0;
      }
    }
    return 0;
  }

  /// 타임딜 할인을 뺀 메뉴 금액·총 금액 (장바구니 화면용, 최종 금액은 서버가 계산)
  int get menuAmountAfterTimeDeal => menuAmount - timeDealDiscount;
  int get totalAmountAfterTimeDeal => totalAmount - timeDealDiscount;

  /// 타임딜 할인을 못 받게 됐을 때 (마감·이미 참여) → 정가로 주문
  void clearTimeDeal() {
    _timeDeal = null;
    _timeDealStoreId = null;
    clearTimeDealMemory();
    notifyListeners();
  }

  Store? get store => _store;
  List<CartItem> get items => List.unmodifiable(_cart.items);
  bool get isEmpty => _cart.items.isEmpty;
  bool get loading => _loading;

  int get totalCount => _cart.items.fold(0, (sum, i) => sum + i.quantity);
  int get menuAmount => _cart.menuAmount;
  int get deliveryFee => isEmpty ? 0 : _cart.deliveryFee;
  int get baseDeliveryFee => isEmpty ? 0 : _cart.baseDeliveryFee; // 동적 배달팁 전 기본 금액 (DUDU-62)
  String get surgeLevel => isEmpty ? 'NORMAL' : _cart.surgeLevel;
  int get totalAmount => isEmpty ? 0 : _cart.totalAmount;
  int get minOrderAmount => _cart.minOrderAmount;
  int get remainingToMinOrder => (minOrderAmount - menuAmount).clamp(0, minOrderAmount);
  bool get meetsMinOrder => !isEmpty && remainingToMinOrder == 0;
  bool get hasUnavailable => _cart.items.any((i) => !i.menu.canOrder);
  bool get orderable => !isEmpty && _cart.orderable;

  /// 주문 버튼을 막는 이유 (없으면 null)
  String? get blockReason {
    if (isEmpty) return '장바구니가 비어 있어요';
    if (hasUnavailable) return '품절된 메뉴를 빼주세요';
    if (!meetsMinOrder) return '최소 주문 금액까지 $remainingToMinOrder원 남았어요';
    if (!_cart.orderable) return '지금은 주문할 수 없는 가게예요';
    return null;
  }

  /// 서버 장바구니 다시 읽기 (로그인 직후, 주문 실패 후 등)
  Future<void> refresh() async {
    _loading = true;
    notifyListeners();
    try {
      await _apply(await api.getCart());
      await _restoreTimeDeal();
      lastError = null;
    } on ApiException catch (e) {
      lastError = e.message;
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  /// [timeDeal]: 타임딜 화면으로 들어간 가게에서 담을 때만 넘김 (DUDU-113)
  Future<AddToCartResult> add(Store store, Menu menu, int quantity, {bool clearExisting = false, TimeDeal? timeDeal}) async {
    if (!menu.canOrder || !store.isOpen) return AddToCartResult.unavailable;
    try {
      final snapshot = await api.addCartItem(store: store, menu: menu, quantity: quantity, clearExisting: clearExisting);
      _store = store;
      if (timeDeal != null) {
        _timeDeal = timeDeal;
        _timeDealStoreId = store.storeId;
        saveTimeDealMemory(timeDeal.dealId, store.storeId); // 결제 페이지에 다녀와도 유지되게
      }
      await _apply(snapshot);
      lastError = null;
      return AddToCartResult.added;
    } on ApiException catch (e) {
      lastError = e.message;
      return switch (e.code) {
        'CART_STORE_MISMATCH' => AddToCartResult.storeMismatch,
        'CART_QUANTITY_EXCEEDED' => AddToCartResult.quantityExceeded,
        'CART_MENU_UNAVAILABLE' || 'CART_STORE_CLOSED' || 'CART_MENU_NOT_FOUND' => AddToCartResult.unavailable,
        _ => AddToCartResult.failed,
      };
    }
  }

  Future<void> changeQuantity(String cartItemId, int quantity) =>
      _run(() => api.changeCartQuantity(cartItemId, quantity.clamp(1, maxQuantity)));

  Future<void> remove(String cartItemId) => _run(() => api.removeCartItem(cartItemId));

  /// 서버 장바구니까지 비움 (전체 삭제 버튼)
  Future<void> clear() => _run(() async {
        await api.clearCart();
        return CartSnapshot.empty;
      });

  /// 화면 상태만 비움 (로그아웃, 주문 직후 — 서버는 주문이 저장되면 스스로 비움)
  void reset() {
    _cart = CartSnapshot.empty;
    _store = null;
    _timeDeal = null;
    _timeDealStoreId = null;
    clearTimeDealMemory();
    lastError = null;
    notifyListeners();
  }

  /// 앱이 새로 켜졌을 때(웹 결제 페이지에 다녀온 경우 등) 기억해 둔 타임딜을 되살림
  /// 같은 가게 장바구니이고, 그 타임딜이 아직 진행 중일 때만 (최종 판정은 주문·결제 때 서버가 함)
  Future<void> _restoreTimeDeal() async {
    if (_timeDeal != null) return;
    final memory = loadTimeDealMemory();
    if (memory == null) return;
    if (_cart.storeId != memory.storeId) {
      clearTimeDealMemory();
      return;
    }
    try {
      final deal = await api.getCurrentTimeDeal();
      if (deal == null || deal.dealId != memory.dealId || deal.status != 'OPEN') {
        clearTimeDealMemory(); // 끝났거나 마감 → 정가
        return;
      }
      _timeDeal = deal;
      _timeDealStoreId = memory.storeId;
    } catch (_) {
      // 못 받으면 이번엔 정가로 보이고, 다음 새로고침 때 다시 시도
    }
  }

  Future<void> _run(Future<CartSnapshot> Function() action) async {
    try {
      await _apply(await action());
      lastError = null;
    } on ApiException catch (e) {
      lastError = e.message;
      await refresh(); // 실패하면 서버 상태로 다시 맞춤
    }
  }

  Future<void> _apply(CartSnapshot snapshot) async {
    _cart = snapshot;
    final storeId = snapshot.storeId;
    // 장바구니가 비었거나 다른 가게로 바뀌면 타임딜도 끝 (DUDU-113)
    if (storeId == null || storeId != _timeDealStoreId) {
      _timeDeal = null;
      _timeDealStoreId = null;
    }
    // 장바구니가 비었으면 기억해 둔 타임딜도 지움 (다른 가게로 바뀐 경우는 _restoreTimeDeal 에서 지움)
    if (storeId == null) {
      clearTimeDealMemory();
    }
    if (storeId == null) {
      _store = null;
    } else if (_store?.storeId != storeId) {
      // 다른 기기에서 담았거나 앱을 새로 켠 경우: 가게 정보를 다시 가져옴
      try {
        _store = await api.getStore(storeId);
      } on ApiException {
        _store = _fallbackStore(snapshot);
      }
    }
    notifyListeners();
  }

  Store _fallbackStore(CartSnapshot c) => Store(
        storeId: c.storeId!,
        categoryId: 0,
        storeName: c.storeName ?? '',
        storePhone: '',
        address: '',
        rating: 0,
        reviewCount: 0,
        distanceM: 0,
        minOrderAmount: c.minOrderAmount,
        deliveryFee: c.deliveryFee,
        openTime: '',
        closeTime: '',
        status: 'OPEN',
        emoji: '🍽️',
      );
}
