import 'package:material_ui/material_ui.dart';

import 'core/theme.dart';
import 'data/api.dart';
import 'screens/auth/login_screen.dart';
import 'state/app_scope.dart';
import 'state/app_state.dart';
import 'state/cart_controller.dart';

void main() {
  // 백엔드가 나오면 MockDdipApi() 자리에 실제 HTTP 구현체만 바꿔 넣으면 된다.
  final DdipApi api = MockDdipApi();

  runApp(
    AppScope(
      api: api,
      app: AppState(api),
      cart: CartController(),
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
