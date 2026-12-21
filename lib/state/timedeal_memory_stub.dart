/// 기억해 둔 타임딜 (타임딜 번호 + 그 타임딜로 담은 가게 번호)
class TimeDealMemory {
  const TimeDealMemory(this.dealId, this.storeId);

  final int dealId;
  final int storeId;
}

/// 웹이 아니면 앱이 꺼지지 않는 한 메모리에 남아 있어서 따로 저장하지 않음
void saveTimeDealMemory(int dealId, int storeId) {}

TimeDealMemory? loadTimeDealMemory() => null;

void clearTimeDealMemory() {}
