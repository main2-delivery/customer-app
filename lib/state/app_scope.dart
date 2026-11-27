import 'package:flutter/widgets.dart';

import '../data/api.dart';
import 'app_state.dart';
import 'cart_controller.dart';

/// 앱 전체에서 쓰는 상태를 위젯 트리에 내려 주는 곳 (외부 패키지 없이 InheritedWidget 사용)
///
/// 사용 예:
///   final scope = AppScope.of(context);
///   ListenableBuilder(listenable: scope.cart, builder: (context, _) => Text('${scope.cart.totalCount}'));
class AppScope extends InheritedWidget {
  const AppScope({
    super.key,
    required this.api,
    required this.app,
    required this.cart,
    required super.child,
  });

  final DdipApi api;
  final AppState app;
  final CartController cart;

  static AppScope of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<AppScope>();
    assert(scope != null, 'AppScope를 찾을 수 없어요. main.dart에서 감싸져 있는지 확인하세요.');
    return scope!;
  }

  @override
  bool updateShouldNotify(AppScope oldWidget) =>
      api != oldWidget.api || app != oldWidget.app || cart != oldWidget.cart;
}
