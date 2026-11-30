import 'package:kakao_maps_flutter/kakao_maps_flutter.dart' show KakaoMapsFlutter;
import 'package:material_ui/material_ui.dart';

import 'core/theme.dart';
import 'data/api.dart';
import 'data/api_config.dart';
import 'data/http_api.dart';
import 'data/map_config.dart';
import 'screens/auth/login_screen.dart';
import 'screens/auth/start_screen.dart';
import 'state/app_scope.dart';
import 'state/app_state.dart';
import 'state/cart_controller.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // 지도 키가 있을 때만 카카오맵을 준비함. 실패하거나 8초 안에 안 끝나도 앱은 시작되고,
  // 원인은 실행 창(콘솔)에 찍힘. 이때는 지도 대신 가짜 지도가 나옴
  if (MapConfig.hasKey) {
    try {
      await KakaoMapsFlutter.init(
        MapConfig.nativeKey.isEmpty ? null : MapConfig.nativeKey,
        webAPIKey: MapConfig.javaScriptKey.isEmpty ? null : MapConfig.javaScriptKey,
      ).timeout(const Duration(seconds: 8));
      MapConfig.ready = true;
    } catch (e) {
      debugPrint('카카오맵 준비 실패: $e');
    }
  }

  // 기본은 실제 서버. 서버 없이 화면만 볼 때: flutter run -d chrome --dart-define=USE_MOCK=true
  final DdipApi api = ApiConfig.useMock ? MockDdipApi() : HttpDdipApi();
  final cart = CartController(api);
  final app = AppState(api, cart: cart);

  // 재발급까지 실패하면(로그인 만료) 로그인 화면으로
  api.onUnauthorized = () {
    if (!app.isLoggedIn) return;
    app.clearSession();
    appNavigatorKey.currentState?.pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const LoginScreen(notice: '로그인이 만료되었어요. 다시 로그인해주세요.')),
      (_) => false,
    );
  };

  runApp(
    AppScope(
      api: api,
      app: app,
      cart: cart,
      child: const DdipApp(),
    ),
  );
}

/// 화면 밖(로그인 만료 처리)에서 화면을 바꾸기 위한 키
final appNavigatorKey = GlobalKey<NavigatorState>();

class DdipApp extends StatelessWidget {
  const DdipApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: '띱',
      navigatorKey: appNavigatorKey,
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
      home: const StartScreen(), // 쿠키로 로그인 유지 확인 → 홈 또는 로그인
    );
  }
}
