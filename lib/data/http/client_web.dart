import 'package:fetch_client/fetch_client.dart';
import 'package:http/http.dart' as http;

// 기본 BrowserClient는 응답을 다 받은 뒤에야 넘겨줘서 SSE가 안 됨 → fetch 기반 클라이언트 사용
// credentials: include → 다른 포트(localhost:8081)의 서버에도 로그인 쿠키를 실어 보냄 (#32)
/// 웹은 브라우저가 쿠키를 저장해서 할 일 없음
Future<void> loadSavedCookies() async {}

http.Client createHttpClient() => FetchClient(mode: RequestMode.cors, credentials: RequestCredentials.cors);
