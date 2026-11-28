import 'package:flutter/foundation.dart';

/// 서버 주소·실행 모드 설정
///
/// 실행 예:
///   flutter run -d chrome                                   → 실제 서버 (localhost:8081), 고객 1번
///   flutter run -d chrome --dart-define=USE_MOCK=true       → 서버 없이 목 데이터
///   flutter run -d chrome --dart-define=TEST_USER_ID=2      → 고객 2번으로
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

  /// JWT(DUDU-32) 전까지 서버 공통 필터가 이 헤더로 사용자를 정함
  static const String testUserId = String.fromEnvironment('TEST_USER_ID', defaultValue: '1');
}
