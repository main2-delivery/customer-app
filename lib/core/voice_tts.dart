import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_tts/flutter_tts.dart';

/// 음성 주문 답을 소리로 읽어 주기 (기기 TTS: 안드로이드 기본 음성 / 웹 브라우저 speechSynthesis)
/// 시트가 닫혀도 "담았어요" 같은 마지막 말이 끊기지 않게 앱 전체에서 하나만 씀
class VoiceTts {
  VoiceTts._();

  static final FlutterTts _tts = FlutterTts();
  static bool _ready = false;

  static Future<void> _init() async {
    if (_ready) return;
    _ready = true;
    try {
      await _tts.setLanguage('ko-KR');
      await _tts.setSpeechRate(0.5); // 0.5 = 보통 빠르기
      await _tts.setPitch(1.0);
      await _tts.setVolume(1.0);
    } catch (e) {
      debugPrint('[tts] init 실패: $e');
    }
  }

  /// 읽기 (이전에 읽던 말은 끊고 새로 읽음). 실패해도 화면 동작에는 영향 없음
  static Future<void> speak(String? text) async {
    final t = text?.trim();
    if (t == null || t.isEmpty) return;
    await _init();
    try {
      await _tts.stop();
      await _tts.speak(t);
    } catch (e) {
      debugPrint('[tts] speak 실패: $e');
    }
  }

  /// 마이크를 켜기 전에 꼭 멈춤 (안 그러면 앱이 읽는 소리를 마이크가 다시 들음)
  static Future<void> stop() async {
    try {
      await _tts.stop();
    } catch (_) {}
  }
}
