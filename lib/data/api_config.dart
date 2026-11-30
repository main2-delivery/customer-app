import 'package:flutter/foundation.dart';

/// 서버 주소·실행 모드 설정
///
/// 실행 예:
///   flutter run -d chrome                                   → 실제 서버 (localhost:8081), 고객 1번
///   flutter run -d chrome --dart-define=USE_MOCK=true       → 서버 없이 목 데이터
///   flutter run -d chrome --dart-define=DEV_HEADER=true --dart-define=TEST_USER_ID=2
///       → 로그인 없이 헤더로 고객 2번 (서버 .env 에 DEV_HEADER_ENABLED=true 일 때만 동작)
///   flutter run --dart-define=API_BASE_URL=http://192.168.0.10:8081   → 실제 폰에서 PC 서버로
class ApiConfig {
  ApiConfig._();

  static const bool useMock = bool.fromEnvironment('USE_MOCK');

  static const String _baseUrlOverride = String.fromEnvironment('API_BASE_URL');

  /// 안드로이드 에뮬레이터에서 PC의 localhost는 10.0.2.2
  static String get baseUrl {
    if (_baseUrlOverride.isNotEmpty) return _baseUrlOverride;
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) return 'http://10.0.2.2:8081';
    return 'http://localhost:8081';
  }

  /// 기본은 로그인 쿠키로 사용자를 정함 (#32). 로컬 개발용으로만 테스트 헤더를 보낼 수 있음
  static const bool devHeader = bool.fromEnvironment('DEV_HEADER');
  static const String testUserId = String.fromEnvironment('TEST_USER_ID', defaultValue: '1');
}
