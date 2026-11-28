import 'package:material_ui/material_ui.dart';

import 'core/theme.dart';
import 'data/api.dart';
import 'data/api_config.dart';
import 'data/http_api.dart';
import 'screens/auth/login_screen.dart';
import 'state/app_scope.dart';
import 'state/app_state.dart';
import 'state/cart_controller.dart';

void main() {
  // 기본은 실제 서버. 서버 없이 화면만 볼 때: flutter run -d chrome --dart-define=USE_MOCK=true
  final DdipApi api = ApiConfig.useMock ? MockDdipApi() : HttpDdipApi();
  final cart = CartController(api);

  runApp(
    AppScope(
      api: api,
      app: AppState(api, cart: cart),
      cart: cart,
      child: const DdipApp(),
    ),
  );
}

class DdipApp extends StatelessWidget {
  const DdipApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: '띱',
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(),
      // 웹(크롬)에서 볼 때도 휴대폰 폭으로 보이게
      builder: (context, child) => ColoredBox(
        color: const Color(0xFFF2F4F6),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: child,
          ),
        ),
      ),
      home: const LoginScreen(),
    );
  }
}
