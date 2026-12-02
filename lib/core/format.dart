/// 18000 → 18,000원
String won(int amount) => '${comma(amount)}원';

/// 18000 → 18,000
String comma(int value) {
  final negative = value < 0;
  final digits = value.abs().toString();
  final buffer = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) buffer.write(',');
    buffer.write(digits[i]);
  }
  return negative ? '-$buffer' : buffer.toString();
}

String _two(int v) => v.toString().padLeft(2, '0');

/// 2026.05.19
String dateDot(DateTime d) => '${d.year}.${_two(d.month)}.${_two(d.day)}';

/// 2026.05.19 12:30
String dateTimeDot(DateTime d) => '${dateDot(d)} ${_two(d.hour)}:${_two(d.minute)}';

/// 오후 1:05
String ampmTime(DateTime d) {
  final isPm = d.hour >= 12;
  final hour = d.hour % 12 == 0 ? 12 : d.hour % 12;
  return '${isPm ? '오후' : '오전'} $hour:${_two(d.minute)}';
}

/// 350 → 350m, 1200 → 1.2km
String distance(int meters) => meters < 1000 ? '${meters}m' : '${(meters / 1000).toStringAsFixed(1)}km';

/// 방금 전 / 5분 전 / 3시간 전 / 2026.05.19 (알림 목록)
String timeAgo(DateTime d) {
  final diff = DateTime.now().difference(d);
  if (diff.inMinutes < 1) return '방금 전';
  if (diff.inHours < 1) return '${diff.inMinutes}분 전';
  if (diff.inDays < 1) return '${diff.inHours}시간 전';
  return dateDot(d);
}
