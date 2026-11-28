import 'package:fetch_client/fetch_client.dart';
import 'package:http/http.dart' as http;

// 기본 BrowserClient는 응답을 다 받은 뒤에야 넘겨줘서 SSE가 안 됨 → fetch 기반 클라이언트 사용
http.Client createHttpClient() => FetchClient(mode: RequestMode.cors);
