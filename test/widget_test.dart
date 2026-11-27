import 'package:flutter_test/flutter_test.dart';

import 'package:customer_app/data/api.dart';
import 'package:customer_app/data/mock_data.dart';
import 'package:customer_app/main.dart';
import 'package:customer_app/state/app_scope.dart';
import 'package:customer_app/state/app_state.dart';
import 'package:customer_app/state/cart_controller.dart';

void main() {
  testWidgets('앱을 켜면 로그인 화면이 보인다', (tester) async {
    final api = MockDdipApi();
    await tester.pumpWidget(
      AppScope(api: api, app: AppState(api), cart: CartController(), child: const DdipApp()),
    );
    expect(find.text('로그인'), findsWidgets);
  });

  group('장바구니 규칙 (DUDU-21)', () {
    final store1 = MockData.stores.firstWhere((s) => s.storeId == 1);
    final store2 = MockData.stores.firstWhere((s) => s.storeId == 2);
    final menu1 = MockData.menus.firstWhere((m) => m.menuId == 101);
    final soldOut = MockData.menus.firstWhere((m) => m.menuId == 104);
    final menu2 = MockData.menus.firstWhere((m) => m.menuId == 201);

    test('같은 메뉴를 다시 담으면 수량이 늘어난다', () {
      final cart = CartController();
      cart.add(store1, menu1, 1);
      cart.add(store1, menu1, 2);
      expect(cart.items.length, 1);
      expect(cart.totalCount, 3);
    });

    test('다른 가게 메뉴는 확인 없이 담을 수 없다', () {
      final cart = CartController()..add(store1, menu1, 1);
      expect(cart.add(store2, menu2, 1), AddToCartResult.storeMismatch);
      expect(cart.store?.storeId, 1);
    });

    test('clearExisting이면 비우고 담는다', () {
      final cart = CartController()..add(store1, menu1, 1);
      expect(cart.add(store2, menu2, 1, clearExisting: true), AddToCartResult.added);
      expect(cart.store?.storeId, 2);
      expect(cart.items.single.menu.menuId, 201);
    });

    test('품절 메뉴는 담을 수 없다', () {
      final cart = CartController();
      expect(cart.add(store1, soldOut, 1), AddToCartResult.unavailable);
      expect(cart.isEmpty, isTrue);
    });

    test('99개를 넘게 담을 수 없다', () {
      final cart = CartController()..add(store1, menu1, 98);
      expect(cart.add(store1, menu1, 2), AddToCartResult.quantityExceeded);
    });

    test('최소주문금액 미달이면 주문할 수 없다', () {
      final cart = CartController()..add(store1, MockData.menus.firstWhere((m) => m.menuId == 103), 1);
      expect(cart.orderable, isFalse);
      expect(cart.remainingToMinOrder, 3000);
    });
  });

  test('같은 orderKey로 두 번 주문해도 1건 (DUDU-33)', () async {
    final api = MockDdipApi();
    final store = MockData.stores.first;
    final cart = CartController()..add(store, MockData.menus.first, 1);
    final address = MockData.addresses.first;
    final first = await api.createOrder(
        orderKey: 'k1', store: store, items: cart.items, address: address, paymentMethod: 'CARD');
    final second = await api.createOrder(
        orderKey: 'k1', store: store, items: cart.items, address: address, paymentMethod: 'CARD');
    expect(second.orderId, first.orderId);
  });
}
