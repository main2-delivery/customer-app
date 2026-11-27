import 'package:flutter/foundation.dart';

import '../data/models.dart';

enum AddToCartResult { added, storeMismatch, unavailable, quantityExceeded }

/// 장바구니 상태 (DUDU-21 규칙)
/// - 가게당 장바구니 1개: 다른 가게 메뉴는 clearExisting=true일 때만 비우고 담음
/// - 같은 메뉴는 수량만 증가, 메뉴당 최대 99개
/// - 품절·가격 미정 메뉴는 담을 수 없음
/// 지금은 앱 메모리에만 있고, 백엔드가 나오면 /api/customer/cart 와 동기화한다.
class CartController extends ChangeNotifier {
  static const maxQuantity = 99;

  Store? _store;
  final List<CartItem> _items = [];

  Store? get store => _store;
  List<CartItem> get items => List.unmodifiable(_items);
  bool get isEmpty => _items.isEmpty;

  int get totalCount => _items.fold(0, (sum, i) => sum + i.quantity);
  int get menuAmount => _items.fold(0, (sum, i) => sum + i.itemAmount);
  int get deliveryFee => _store?.deliveryFee ?? 0;
  int get totalAmount => isEmpty ? 0 : menuAmount + deliveryFee;
  int get minOrderAmount => _store?.minOrderAmount ?? 0;
  int get remainingToMinOrder => (minOrderAmount - menuAmount).clamp(0, minOrderAmount);
  bool get meetsMinOrder => !isEmpty && remainingToMinOrder == 0;
  bool get hasUnavailable => _items.any((i) => !i.menu.canOrder);
  bool get orderable => meetsMinOrder && !hasUnavailable && (_store?.isOpen ?? false);

  /// 주문 버튼을 막는 이유 (없으면 null)
  String? get blockReason {
    if (isEmpty) return '장바구니가 비어 있어요';
    if (!(_store?.isOpen ?? false)) return '지금은 주문할 수 없는 가게예요';
    if (hasUnavailable) return '품절된 메뉴를 빼주세요';
    if (!meetsMinOrder) return '최소 주문 금액까지 $remainingToMinOrder원 남았어요';
    return null;
  }

  AddToCartResult add(Store store, Menu menu, int quantity, {bool clearExisting = false}) {
    if (!menu.canOrder || !store.isOpen) return AddToCartResult.unavailable;
    if (_store != null && _store!.storeId != store.storeId) {
      if (!clearExisting) return AddToCartResult.storeMismatch;
      _items.clear();
    }
    final index = _items.indexWhere((i) => i.menu.menuId == menu.menuId);
    final current = index >= 0 ? _items[index].quantity : 0;
    if (current + quantity > maxQuantity) return AddToCartResult.quantityExceeded;

    _store = store;
    if (index >= 0) {
      _items[index] = _items[index].copyWith(quantity: current + quantity);
    } else {
      _items.add(CartItem(menu: menu, quantity: quantity));
    }
    notifyListeners();
    return AddToCartResult.added;
  }

  void changeQuantity(String cartItemId, int quantity) {
    final index = _items.indexWhere((i) => i.cartItemId == cartItemId);
    if (index < 0) return;
    _items[index] = _items[index].copyWith(quantity: quantity.clamp(1, maxQuantity));
    notifyListeners();
  }

  void remove(String cartItemId) {
    _items.removeWhere((i) => i.cartItemId == cartItemId);
    if (_items.isEmpty) _store = null;
    notifyListeners();
  }

  void clear() {
    _items.clear();
    _store = null;
    notifyListeners();
  }
}
