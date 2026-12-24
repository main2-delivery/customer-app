import 'package:flutter/foundation.dart' show debugPrint, kIsWeb;
import 'package:flutter_tts/flutter_tts.dart';

/// 음성 주문 답을 소리로 읽어 주기 (기기 TTS: 안드로이드 기본 음성 / 웹 브라우저 speechSynthesis)
/// 시트가 닫혀도 "담았어요" 같은 마지막 말이 끊기지 않게 앱 전체에서 하나만 씀
class VoiceTts {
  VoiceTts._();

  static final FlutterTts _tts = FlutterTts();
  static bool _ready = false;

  // 덜 기계 같은 한국어 목소리 우선순위 (브라우저·기기마다 이름이 다름)
  // Edge: "Microsoft SunHi Online (Natural)" / 크롬: "Google 한국의" / 삼성·구글 기기: ko-kr-x-... 네트워크 음성
  static const _preferred = ['natural', 'online', 'google', 'network', 'neural', 'sunhi', 'yuna'];

  static Future<void> _init() async {
    if (_ready) return;
    _ready = true;
    try {
      await _tts.setLanguage('ko-KR');
      // 빠르기 기준이 플랫폼마다 다름: 웹은 1.0이 보통, 안드로이드는 0.5가 보통 (웹에서 0.5면 느리고 기계 같음)
      await _tts.setSpeechRate(kIsWeb ? 1.05 : 0.55);
      await _tts.setPitch(1.05);
      await _tts.setVolume(1.0);
      await _tts.awaitSpeakCompletion(true); // speak()가 다 읽을 때까지 기다림 → 다 읽고 마이크 켜기
      await _pickVoice();
    } catch (e) {
      debugPrint('[tts] init 실패: $e');
    }
  }

  static Future<void> _pickVoice() async {
    final voices = await _tts.getVoices;
    if (voices is! List) return;
    final korean = [
      for (final v in voices)
        if (v is Map && '${v['locale']}'.toLowerCase().replaceAll('_', '-').startsWith('ko')) v,
    ];
    if (korean.isEmpty) return;
    Map? best;
    var bestRank = _preferred.length;
    for (final v in korean) {
      final name = '${v['name']}'.toLowerCase();
      for (var i = 0; i < bestRank; i++) {
        if (name.contains(_preferred[i])) {
          best = v;
          bestRank = i;
          break;
        }
      }
    }
    best ??= korean.first;
    debugPrint('[tts] voice=${best['name']}');
    await _tts.setVoice({'name': '${best['name']}', 'locale': '${best['locale']}'});
  }

  /// 읽기 (이전에 읽던 말은 끊고 새로 읽음). 다 읽으면 끝나는 Future. 실패해도 화면 동작에는 영향 없음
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
