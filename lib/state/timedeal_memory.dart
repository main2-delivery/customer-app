// 타임딜로 담았다는 기억을 새로고침에도 남김 (웹: 같은 탭 sessionStorage / 그 외: 저장 안 함)
// 웹 결제는 같은 탭에서 결제 페이지로 갔다가 돌아오면서 앱이 새로 켜져서, 메모리에만 두면 타임딜이 풀림
export 'timedeal_memory_stub.dart' if (dart.library.js_interop) 'timedeal_memory_web.dart';
