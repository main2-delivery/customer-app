import 'dart:convert';

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

/// 앱(안드로이드·iOS·데스크톱)용: 기본 http.Client는 쿠키를 저장하지 않아서 직접 보관하고 실어 보냄
/// 모든 클라이언트(일반 요청·SSE)가 같은 보관함을 씀
/// 로그인 쿠키(access·refresh 토큰)는 기기 보안 저장소(안드로이드 Keystore·iOS Keychain)에도 저장
/// → 앱이 꺼졌다 켜져도 로그인 유지 (refresh 토큰 14일 동안)
final Map<String, String> _cookieJar = {};

const _storage = FlutterSecureStorage();
const _storageKey = 'ddip_cookies';

/// 앱 시작 때 한 번: 저장해 둔 로그인 쿠키를 불러옴 (main에서 runApp 전에 호출)
Future<void> loadSavedCookies() async {
  try {
    final raw = await _storage.read(key: _storageKey);
    if (raw == null || raw.isEmpty) return;
    final saved = (jsonDecode(raw) as Map<String, dynamic>).map((k, v) => MapEntry(k, '$v'));
    _cookieJar
      ..clear()
      ..addAll(saved);
  } catch (e) {
    debugPrint('저장된 로그인 쿠키를 못 읽음 (다시 로그인): $e');
  }
}

// 바뀔 때마다 저장 (실패해도 이번 실행에는 메모리 보관함으로 계속 동작)
Future<void> _saveCookies() async {
  try {
    if (_cookieJar.isEmpty) {
      await _storage.delete(key: _storageKey);
    } else {
      await _storage.write(key: _storageKey, value: jsonEncode(_cookieJar));
    }
  } catch (e) {
    debugPrint('로그인 쿠키 저장 실패: $e');
  }
}

http.Client createHttpClient() => _CookieClient(http.Client());

class _CookieClient extends http.BaseClient {
  _CookieClient(this._inner);

  final http.Client _inner;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    if (_cookieJar.isNotEmpty) {
      request.headers['cookie'] = _cookieJar.entries.map((e) => '${e.key}=${e.value}').join('; ');
    }
    final response = await _inner.send(request);
    final setCookie = response.headers['set-cookie'];
    if (setCookie != null && _store(setCookie)) _saveCookies();
    return response;
  }

  /// http 패키지는 Set-Cookie 여러 개를 쉼표로 합쳐 줌 → "쉼표 + 이름=" 위치에서 나눔
  /// (Expires 날짜 안의 쉼표는 뒤에 "이름=" 이 오지 않아서 나뉘지 않음)
  /// 바뀐 게 있으면 true
  bool _store(String header) {
    var changed = false;
    for (final cookie in header.split(RegExp(r',(?=\s*[A-Za-z0-9_\-]+=)'))) {
      final parts = cookie.split(';');
      final pair = parts.first.trim();
      final eq = pair.indexOf('=');
      if (eq <= 0) continue;
      final name = pair.substring(0, eq);
      final value = pair.substring(eq + 1);
      final deleted = value.isEmpty || parts.any((p) => p.trim().toLowerCase() == 'max-age=0');
      if (deleted) {
        changed |= _cookieJar.remove(name) != null; // 로그아웃: 서버가 Max-Age=0으로 지움
      } else if (_cookieJar[name] != value) {
        _cookieJar[name] = value;
        changed = true;
      }
    }
    return changed;
  }

  @override
  void close() => _inner.close();
}
