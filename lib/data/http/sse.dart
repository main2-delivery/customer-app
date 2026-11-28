import 'dart:async';
import 'dart:convert';

/// SSE 이벤트 하나 (event: 이름 / data: 내용)
class SseEvent {
  const SseEvent(this.name, this.data);

  final String name;
  final String data;
}

/// text/event-stream 바이트 → 이벤트
/// - "event:" "data:" 줄을 모았다가 빈 줄에서 이벤트 하나로 냄
/// - ":" 로 시작하는 줄은 하트비트(주석)라 무시
Stream<SseEvent> parseSse(Stream<List<int>> bytes) async* {
  var name = 'message';
  final data = StringBuffer();
  await for (final line in bytes.transform(utf8.decoder).transform(const LineSplitter())) {
    if (line.isEmpty) {
      if (data.isNotEmpty) yield SseEvent(name, data.toString());
      name = 'message';
      data.clear();
      continue;
    }
    if (line.startsWith(':')) continue;
    final colon = line.indexOf(':');
    final field = colon < 0 ? line : line.substring(0, colon);
    var value = colon < 0 ? '' : line.substring(colon + 1);
    if (value.startsWith(' ')) value = value.substring(1);
    if (field == 'event') {
      name = value;
    } else if (field == 'data') {
      if (data.isNotEmpty) data.write('\n');
      data.write(value);
    }
  }
  if (data.isNotEmpty) yield SseEvent(name, data.toString());
}
