import 'package:http/http.dart' as http;

/// 앱(안드로이드·iOS·데스크톱)용: 기본 http.Client는 쿠키를 저장하지 않아서 직접 보관하고 실어 보냄
/// 모든 클라이언트(일반 요청·SSE)가 같은 보관함을 씀 (앱을 끄면 사라짐 → 다시 로그인)
final Map<String, String> _cookieJar = {};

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
    if (setCookie != null) _store(setCookie);
    return response;
  }

  /// http 패키지는 Set-Cookie 여러 개를 쉼표로 합쳐 줌 → "쉼표 + 이름=" 위치에서 나눔
  /// (Expires 날짜 안의 쉼표는 뒤에 "이름=" 이 오지 않아서 나뉘지 않음)
  void _store(String header) {
    for (final cookie in header.split(RegExp(r',(?=\s*[A-Za-z0-9_\-]+=)'))) {
      final parts = cookie.split(';');
      final pair = parts.first.trim();
      final eq = pair.indexOf('=');
      if (eq <= 0) continue;
      final name = pair.substring(0, eq);
      final value = pair.substring(eq + 1);
      final deleted = value.isEmpty || parts.any((p) => p.trim().toLowerCase() == 'max-age=0');
      if (deleted) {
        _cookieJar.remove(name); // 로그아웃: 서버가 Max-Age=0으로 지움
      } else {
        _cookieJar[name] = value;
      }
    }
  }

  @override
  void close() => _inner.close();
}
