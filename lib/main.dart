import 'package:kakao_maps_flutter/kakao_maps_flutter.dart' show KakaoMapsFlutter;
import 'package:material_ui/material_ui.dart';

import 'core/theme.dart';
import 'data/api.dart';
import 'data/api_config.dart';
import 'data/http/client_factory.dart' show loadSavedCookies;
import 'data/http_api.dart';
import 'data/map_config.dart';
import 'screens/auth/login_screen.dart';
import 'screens/auth/start_screen.dart';
import 'state/app_scope.dart';
import 'state/app_state.dart';
import 'state/cart_controller.dart';
import 'state/push_service.dart';
import 'state/push_target.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // 앱: 저장해 둔 로그인 쿠키를 먼저 불러와야 시작 화면의 로그인 확인(restoreSession)이 통과함
  await loadSavedCookies();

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

  // 푸시 알림 (안드로이드만, Firebase 값이 없으면 꺼짐)
  final push = PushService(api);
  await push.init();

  final app = AppState(api, cart: cart, push: push);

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

  // 푸시를 누르면 type 에 맞는 화면으로 (주문 추적·리뷰·쿠폰·타임딜) / 앱을 보고 있을 때 온 푸시는 화면 아래에 띄움
  push.listen(
    onOpen: (target) => _openTarget(app, api, target),
    onForeground: (title, body, target) {
      appMessengerKey.currentState?.showSnackBar(
        SnackBar(
          content: Text('$title\n$body'),
          duration: const Duration(seconds: 4),
          action: target == null
              ? null
              : SnackBarAction(label: '보기', onPressed: () => _openTarget(app, api, target)),
        ),
      );
    },
  );
}

void _openTarget(AppState app, DdipApi api, PushTarget target) {
  // 앱을 끈 상태에서 알림으로 켜면 로그인이 풀려 있음 → 기억해 두고 로그인 뒤 홈(MainShell)에서 엶
  if (!app.isLoggedIn) {
    app.pendingTarget = target;
    return;
  }
  final navigator = appNavigatorKey.currentState;
  if (navigator == null) return;
  openPushTarget(
    navigator,
    api,
    target,
    onMessage: (message) => appMessengerKey.currentState?.showSnackBar(SnackBar(content: Text(message))),
  );
}

/// 화면 밖(로그인 만료 처리)에서 화면을 바꾸기 위한 키
final appNavigatorKey = GlobalKey<NavigatorState>();

/// 화면 밖(앱을 보고 있을 때 온 푸시)에서 아래 알림 띄우기용 키
final appMessengerKey = GlobalKey<ScaffoldMessengerState>();

class DdipApp extends StatelessWidget {
  const DdipApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: '띱',
      navigatorKey: appNavigatorKey,
      scaffoldMessengerKey: appMessengerKey,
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
