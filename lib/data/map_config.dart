import 'package:flutter/foundation.dart';

/// 카카오맵 키 설정
///
/// 키는 깃에 올리지 않고 실행할 때 넘김. 프로젝트 맨 위에 dart_defines.json 파일을 만들고
///   {"KAKAO_NATIVE_KEY": "네이티브 앱 키", "KAKAO_JS_KEY": "JavaScript 키"}
/// 를 적은 뒤:
///   flutter run -d chrome --web-port 5050 --dart-define-from-file=dart_defines.json
///
/// - 웹(크롬): JavaScript 키. 카카오 개발자 콘솔 > 플랫폼 키 > JavaScript SDK 도메인에
///   http://localhost:5050 을 등록해야 함 (포트를 고정해야 주소가 안 바뀜)
/// - 폰(Android·iOS): 네이티브 앱 키
/// - 키가 없으면 지도 대신 기존 가짜 지도(FakeMap)가 나와서 다른 팀원 실행에는 영향 없음
class MapConfig {
  MapConfig._();

  static const String nativeKey = String.fromEnvironment('KAKAO_NATIVE_KEY');
  static const String javaScriptKey = String.fromEnvironment('KAKAO_JS_KEY');

  /// 지금 실행 환경에 맞는 키를 받았는지
  static bool get hasKey => kIsWeb ? javaScriptKey.isNotEmpty : nativeKey.isNotEmpty;

  /// 지도 준비(초기화)에 성공했는지. main 에서 성공했을 때만 true 로 바뀌고,
  /// 실패하면 false 로 남아서 화면은 가짜 지도(FakeMap)로 대신 나옴
  static bool ready = false;

  /// 처음 보이는 지도 확대 수준
  /// - 웹: 숫자가 작을수록 가까이 보임 (1이 가장 가까움, 3이면 골목 단위)
  /// - 폰: 숫자가 클수록 가까이 보임 (17이면 골목 단위). 폰에서는 실제로 보고 다시 맞출 예정
  static int get initialLevel => kIsWeb ? 3 : 17;
}
