import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import 'package:customer_app/data/api.dart';
import 'package:customer_app/data/http/sse.dart';
import 'package:customer_app/data/mock_data.dart';
import 'package:customer_app/data/models.dart';
import 'package:customer_app/main.dart';
import 'package:customer_app/state/app_scope.dart';
import 'package:customer_app/state/app_state.dart';
import 'package:customer_app/state/cart_controller.dart';

void main() {
  testWidgets('앱을 켜면 로그인 화면이 보인다', (tester) async {
    final api = MockDdipApi();
    final cart = CartController(api);
    await tester.pumpWidget(
      AppScope(api: api, app: AppState(api, cart: cart), cart: cart, child: const DdipApp()),
    );
    await tester.pumpAndSettle(); // 시작 화면이 로그인 여부(me) 확인 후 이동
    expect(find.text('로그인'), findsWidgets);
  });

  test('로그인하면 로그인 유지 확인(me)에 내 정보가 나온다', () async {
    final api = MockDdipApi();
    final app = AppState(api, cart: CartController(api));
    expect(await app.restoreSession(), isFalse); // 아직 로그인 전
    await app.login('ddipuser', 'ddip1234!');
    expect(app.user?.loginId, 'ddipuser');
    expect(await AppState(api).restoreSession(), isTrue); // 새로 켜도 유지 (서버 쿠키 역할)
    app.logout();
    expect(await api.me(), isNull);
  });

  // 목 API는 서버(DUDU-21) 규칙을 그대로 흉내 냄 → 컨트롤러가 서버 결과를 제대로 다루는지 확인
  group('장바구니 규칙 (DUDU-21)', () {
    final store1 = MockData.stores.firstWhere((s) => s.storeId == 1);
    final store2 = MockData.stores.firstWhere((s) => s.storeId == 2);
    final menu1 = MockData.menus.firstWhere((m) => m.menuId == 101);
    final soldOut = MockData.menus.firstWhere((m) => m.menuId == 104);
    final menu2 = MockData.menus.firstWhere((m) => m.menuId == 201);

    test('같은 메뉴를 다시 담으면 수량이 늘어난다', () async {
      final cart = CartController(MockDdipApi());
      await cart.add(store1, menu1, 1);
      await cart.add(store1, menu1, 2);
      expect(cart.items.length, 1);
      expect(cart.totalCount, 3);
    });

    test('다른 가게 메뉴는 확인 없이 담을 수 없다', () async {
      final cart = CartController(MockDdipApi());
      await cart.add(store1, menu1, 1);
      expect(await cart.add(store2, menu2, 1), AddToCartResult.storeMismatch);
      expect(cart.store?.storeId, 1);
    });

    test('clearExisting이면 비우고 담는다', () async {
      final cart = CartController(MockDdipApi());
      await cart.add(store1, menu1, 1);
      expect(await cart.add(store2, menu2, 1, clearExisting: true), AddToCartResult.added);
      expect(cart.store?.storeId, 2);
      expect(cart.items.single.menu.menuId, 201);
    });

    test('품절 메뉴는 담을 수 없다', () async {
      final cart = CartController(MockDdipApi());
      expect(await cart.add(store1, soldOut, 1), AddToCartResult.unavailable);
      expect(cart.isEmpty, isTrue);
    });

    test('99개를 넘게 담을 수 없다', () async {
      final cart = CartController(MockDdipApi());
      await cart.add(store1, menu1, 98);
      expect(await cart.add(store1, menu1, 2), AddToCartResult.quantityExceeded);
    });

    test('최소주문금액 미달이면 주문할 수 없다', () async {
      final cart = CartController(MockDdipApi());
      await cart.add(store1, MockData.menus.firstWhere((m) => m.menuId == 103), 1);
      expect(cart.orderable, isFalse);
      expect(cart.remainingToMinOrder, 3000);
    });

    test('앱을 새로 켜도 장바구니가 남아 있다 (서버 저장)', () async {
      final api = MockDdipApi();
      await CartController(api).add(store1, menu1, 2);
      final reopened = CartController(api); // 같은 서버, 새 화면 상태
      await reopened.refresh();
      expect(reopened.totalCount, 2);
      expect(reopened.store?.storeId, 1);
    });
  });

  test('같은 orderKey로 두 번 주문해도 1건 (DUDU-33)', () async {
    final api = MockDdipApi();
    final store = MockData.stores.first;
    final cart = CartController(api);
    await cart.add(store, MockData.menus.first, 1);
    final items = cart.items;
    final address = MockData.addresses.first;
    final first = await api.createOrder(orderKey: 'k1', store: store, items: items, address: address, paymentMethod: 'CARD');
    final second = await api.createOrder(orderKey: 'k1', store: store, items: items, address: address, paymentMethod: 'CARD');
    expect(second.orderId, first.orderId);
  });

  test('찜은 서버에 저장되고 여러 번 눌러도 1건 (DUDU-76)', () async {
    final api = MockDdipApi();
    final app = AppState(api);
    final store = MockData.stores.first;
    await app.toggleFavorite(store);
    expect(app.isFavorite(store.storeId), isTrue);
    await api.addFavorite(store.storeId); // 같은 찜을 또 보내도
    expect((await api.getFavorites()).length, 1); // 1건
    await app.toggleFavorite(store);
    expect(app.isFavorite(store.storeId), isFalse);
    expect(await api.getFavorites(), isEmpty);
  });

  group('SSE 파싱 (DUDU-35)', () {
    test('이벤트를 나누고 하트비트는 버린다', () async {
      const text = 'event:order-status\n'
          'data:{"orderId":1,"status":"PENDING"}\n'
          '\n'
          ':ping\n'
          '\n'
          'event:order-status\n'
          'data:{"orderId":1,"status":"ACCEPTED","reason":"재료 소진"}\n'
          '\n';
      final events = await parseSse(Stream.value(utf8.encode(text))).toList();
      expect(events.length, 2);
      expect(events.first.name, 'order-status');
      expect(jsonDecode(events.last.data)['status'], 'ACCEPTED');
    });

    test('한글이 바이트 중간에서 잘려 와도 깨지지 않는다', () async {
      final bytes = utf8.encode('event:order-status\ndata:{"reason":"고객 요청"}\n\n');
      final cut = bytes.indexOf(0xEA) + 1; // '고' 첫 바이트 바로 뒤에서 자름
      final events = await parseSse(Stream.fromIterable([bytes.sublist(0, cut), bytes.sublist(cut)])).toList();
      expect(jsonDecode(events.single.data)['reason'], '고객 요청');
    });
  });

  test('서버 상태 값을 앱 상태로 바꾼다', () {
    expect(OrderStatus.fromServer('COOKED'), OrderStatus.cooked);
    expect(OrderStatus.fromServer('REJECTED').isCanceledLike, isTrue);
    expect(OrderStatus.fromServer('PENDING').isCancelable, isTrue);
  });
}
