import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

import '../data/api.dart';

/// 푸시 알림 (FCM, DUDU-93)
///
/// - 안드로이드가 기본. 웹(크롬)은 수신 확인용 번외 (알림을 눌러 주문 화면으로 가는 건 안드로이드만)
/// - Firebase 값은 dart_defines.json 의 FIREBASE_* 로 넘김. 없으면 푸시만 꺼지고 앱은 그대로
/// - 로그인하면 기기 토큰을 서버에 등록, 로그아웃 전에 해제 (로그아웃한 기기로는 알림이 안 가게)
class PushService {
  PushService(this.api);

  final DdipApi api;

  static const _apiKey = String.fromEnvironment('FIREBASE_API_KEY');
  static const _appId = String.fromEnvironment('FIREBASE_APP_ID');
  static const _senderId = String.fromEnvironment('FIREBASE_SENDER_ID');
  static const _projectId = String.fromEnvironment('FIREBASE_PROJECT_ID');

  // 웹은 Firebase 에 따로 등록한 웹 앱 값 + 웹 푸시 인증서(VAPID) 키를 씀
  static const _webApiKey = String.fromEnvironment('FIREBASE_WEB_API_KEY');
  static const _webAppId = String.fromEnvironment('FIREBASE_WEB_APP_ID');
  static const _vapidKey = String.fromEnvironment('FIREBASE_VAPID_KEY');

  bool _ready = false;
  String? _token;
  StreamSubscription<String>? _tokenRefresh;

  bool get _supported {
    if (kIsWeb) return _webApiKey.isNotEmpty && _vapidKey.isNotEmpty;
    return defaultTargetPlatform == TargetPlatform.android && _apiKey.isNotEmpty;
  }

  /// 앱 시작 때 한 번: Firebase 연결
  Future<void> init() async {
    if (!_supported) return;
    try {
      await Firebase.initializeApp(
        options: FirebaseOptions(
          apiKey: kIsWeb ? _webApiKey : _apiKey,
          appId: kIsWeb ? _webAppId : _appId,
          messagingSenderId: _senderId,
          projectId: _projectId,
        ),
      );
      _ready = true;
    } catch (e) {
      debugPrint('Firebase 준비 실패(푸시만 꺼짐): $e');
    }
  }

  /// 로그인 직후·앱 시작 시 로그인 유지일 때: 알림 권한 요청 → 토큰을 서버에 등록
  Future<void> register() async {
    if (!_ready) return;
    try {
      final messaging = FirebaseMessaging.instance;
      await messaging.requestPermission();
      final token = await messaging.getToken(vapidKey: kIsWeb ? _vapidKey : null);
      if (token == null) return;
      _token = token;
      await api.registerDevice(token);

      // 토큰은 가끔 바뀜 → 바뀌면 새 토큰으로 다시 등록 (한 번만 구독)
      _tokenRefresh ??= messaging.onTokenRefresh.listen((newToken) {
        _token = newToken;
        api.registerDevice(newToken).catchError((Object e) => debugPrint('토큰 재등록 실패: $e'));
      });
    } catch (e) {
      debugPrint('푸시 기기 등록 실패: $e');
    }
  }

  /// 로그아웃 전에: 서버에서 이 기기 토큰 해제 (로그인 쿠키가 살아 있을 때 불러야 함)
  Future<void> unregister() async {
    final token = _token;
    if (!_ready || token == null) return;
    _token = null;
    try {
      await api.unregisterDevice(token);
    } catch (e) {
      debugPrint('푸시 기기 해제 실패: $e');
    }
  }

  /// 푸시를 눌러 앱이 열렸을 때 / 앱을 보고 있을 때 온 푸시 처리
  /// - [onOpen]: 푸시를 눌렀을 때 그 주문 번호로 화면 이동
  /// - [onForeground]: 앱을 보고 있을 때는 안드로이드가 알림을 안 띄워서 앱 안에서 보여 줌
  void listen({
    required void Function(int orderId) onOpen,
    required void Function(String title, String body, int? orderId) onForeground,
  }) {
    if (!_ready) return;

    // 앱이 꺼져 있다가 푸시를 눌러 켜진 경우
    FirebaseMessaging.instance.getInitialMessage().then((message) {
      final orderId = _orderId(message);
      if (orderId != null) onOpen(orderId);
    });

    // 앱이 뒤에 있다가 푸시를 눌러 앞으로 나온 경우
    FirebaseMessaging.onMessageOpenedApp.listen((message) {
      final orderId = _orderId(message);
      if (orderId != null) onOpen(orderId);
    });

    // 앱을 보고 있을 때 온 푸시
    FirebaseMessaging.onMessage.listen((message) {
      final notification = message.notification;
      if (notification == null) return;
      onForeground(notification.title ?? '', notification.body ?? '', _orderId(message));
    });
  }

  // 서버가 푸시 data 에 넣어 보낸 주문 번호
  int? _orderId(RemoteMessage? message) {
    final value = message?.data['orderId'];
    if (value == null) return null;
    return int.tryParse(value.toString());
  }
}
