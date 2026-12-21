/// 음성 주문 (STT 주문 자동화 에이전트)
/// 말한 문장을 서버가 분석해서 돌려준 장바구니 초안. 이름·가격은 서버(DB) 값
class VoiceOrderDraft {
  const VoiceOrderDraft({
    required this.status,
    required this.items,
    required this.menuAmount,
    required this.unmatched,
    this.choices = const [],
    this.storeId,
    this.storeName,
    this.question,
    this.source,
  });

  /// PROPOSAL: 담을 메뉴를 찾음 / NEED_ANSWER: 되물어볼 게 있음 / NOT_UNDERSTOOD: 못 알아들음
  final String status;
  final int? storeId;
  final String? storeName;
  final List<VoiceOrderItem> items;
  final int menuAmount; // 메뉴 합계 (배달팁·할인 제외)
  final List<String> unmatched; // 못 찾은 말
  final String? question; // NEED_ANSWER일 때 물어볼 말
  final String? source; // agent(LLM) / rule(규칙 매칭) — 화면엔 안 보여 줌
  final List<VoiceStoreChoice> choices; // NEED_ANSWER: 고를 가게 후보 (예: 근처 bhc 여러 지점, 가까운 순)

  bool get isProposal => status == 'PROPOSAL' && items.isNotEmpty;
  bool get needsAnswer => status == 'NEED_ANSWER';

  factory VoiceOrderDraft.fromJson(Map<String, dynamic> json) => VoiceOrderDraft(
        status: json['status'] as String? ?? 'NOT_UNDERSTOOD',
        storeId: (json['storeId'] as num?)?.toInt(),
        storeName: json['storeName'] as String?,
        items: [
          for (final item in (json['items'] as List<dynamic>? ?? const []).cast<Map<String, dynamic>>())
            VoiceOrderItem.fromJson(item),
        ],
        menuAmount: (json['menuAmount'] as num?)?.toInt() ?? 0,
        unmatched: (json['unmatched'] as List<dynamic>? ?? const []).cast<String>(),
        question: json['question'] as String?,
        source: json['source'] as String?,
        choices: [
          for (final c in (json['choices'] as List<dynamic>? ?? const []).cast<Map<String, dynamic>>())
            VoiceStoreChoice.fromJson(c),
        ],
      );
}

/// 되묻기 때 버튼으로 보여 줄 가게 후보
class VoiceStoreChoice {
  const VoiceStoreChoice({required this.storeId, required this.storeName, this.distanceM});

  final int storeId;
  final String storeName;
  final int? distanceM;

  /// 350m / 1.2km
  String? get distanceText {
    final d = distanceM;
    if (d == null) return null;
    return d < 1000 ? '${d}m' : '${(d / 1000).toStringAsFixed(1)}km';
  }

  factory VoiceStoreChoice.fromJson(Map<String, dynamic> json) => VoiceStoreChoice(
        storeId: (json['storeId'] as num).toInt(),
        storeName: json['storeName'] as String? ?? '',
        distanceM: (json['distanceM'] as num?)?.toInt(),
      );
}

class VoiceOrderItem {
  const VoiceOrderItem({
    required this.menuId,
    required this.menuName,
    required this.price,
    required this.quantity,
    required this.amount,
  });

  final int menuId;
  final String menuName;
  final int price;
  final int quantity;
  final int amount;

  factory VoiceOrderItem.fromJson(Map<String, dynamic> json) => VoiceOrderItem(
        menuId: (json['menuId'] as num).toInt(),
        menuName: json['menuName'] as String? ?? '',
        price: (json['price'] as num?)?.toInt() ?? 0,
        quantity: (json['quantity'] as num?)?.toInt() ?? 1,
        amount: (json['amount'] as num?)?.toInt() ?? 0,
      );
}
