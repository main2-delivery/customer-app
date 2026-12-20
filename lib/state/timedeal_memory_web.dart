import 'package:web/web.dart' as web;

/// 기억해 둔 타임딜 (타임딜 번호 + 그 타임딜로 담은 가게 번호)
class TimeDealMemory {
  const TimeDealMemory(this.dealId, this.storeId);

  final int dealId;
  final int storeId;
}

const _key = 'ddip_timedeal';

/// "타임딜번호:가게번호"로 저장 (탭을 닫으면 사라짐)
void saveTimeDealMemory(int dealId, int storeId) {
  web.window.sessionStorage.setItem(_key, '$dealId:$storeId');
}

/// 저장한 타임딜 꺼내기 (없거나 형식이 이상하면 null)
TimeDealMemory? loadTimeDealMemory() {
  final value = web.window.sessionStorage.getItem(_key);
  if (value == null) return null;
  final parts = value.split(':');
  if (parts.length != 2) return null;
  final dealId = int.tryParse(parts[0]);
  final storeId = int.tryParse(parts[1]);
  if (dealId == null || storeId == null) return null;
  return TimeDealMemory(dealId, storeId);
}

void clearTimeDealMemory() {
  web.window.sessionStorage.removeItem(_key);
}
