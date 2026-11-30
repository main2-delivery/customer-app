// 플랫폼별 HTTP 클라이언트
// - 웹: 브라우저 fetch (SSE처럼 응답을 조금씩 받는 스트리밍이 됨)
// - 앱(안드로이드·iOS·데스크톱): dart:io 기반 기본 클라이언트
export 'client_io.dart' if (dart.library.js_interop) 'client_web.dart';
