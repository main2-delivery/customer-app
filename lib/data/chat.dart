/// 채팅 상담 말풍선 하나 (서버 Redis 에 보관된 대화)
class ChatMessage {
  const ChatMessage({required this.text, required this.mine, required this.sources, required this.time});

  final String text;
  final bool mine; // true = 내가 보낸 말 (오른쪽), false = 상담센터 (왼쪽)
  final List<String> sources; // 상담센터 답의 관련 안내 (정책 이름, "내 주문 정보")
  final DateTime time; // 보낸 시각 (폰 시간대로 보여 줌)

  factory ChatMessage.fromJson(Map<String, dynamic> json) => ChatMessage(
        text: json['text'] as String? ?? '',
        mine: json['mine'] as bool? ?? false,
        sources: (json['sources'] as List<dynamic>? ?? const []).cast<String>(),
        // 서버는 1970년부터 지난 밀리초로 줌 → 서버 시간대와 상관없이 폰 시간으로
        time: DateTime.fromMillisecondsSinceEpoch((json['time'] as num?)?.toInt() ?? 0),
      );
}

/// 상담 화면 전체 (모든 채팅 API 가 이걸 돌려줌 → 화면은 받은 그대로 그림)
/// - 8분 무응답: 종료 예고 말풍선 + 푸시 / 10분: 종료 / 종료 30분 뒤: 새 상담
class ChatSessionState {
  const ChatSessionState({required this.messages, required this.started, required this.ended});

  final List<ChatMessage> messages;
  final bool started; // 버튼을 누르거나 질문을 보냈는지 (처음 버튼 두 개 숨김)
  final bool ended; // 상담이 끝났는지 (입력 막고 [새 상담 시작])

  factory ChatSessionState.fromJson(Map<String, dynamic> json) => ChatSessionState(
        messages: [
          for (final m in (json['messages'] as List<dynamic>? ?? const []).cast<Map<String, dynamic>>())
            ChatMessage.fromJson(m),
        ],
        started: json['started'] as bool? ?? false,
        ended: json['ended'] as bool? ?? false,
      );
}

/// 자주 묻는 질문 하나 (GET /api/customer/chat/faq). 챗봇이 읽는 정책 문서 조각과 같은 내용
class FaqItem {
  const FaqItem({required this.id, required this.category, required this.question, required this.answer});

  final String id; // 정책 조각 번호 (예: 02_coupon#2)
  final String category; // 분류 (예: 쿠폰)
  final String question; // 질문
  final String answer; // 답 (여러 줄)

  /// 챗봇 답의 "관련 안내" 이름과 같은 모양 (예: "쿠폰 > 쿠폰이 적용되지 않아요")
  String get label => '$category > $question';

  factory FaqItem.fromJson(Map<String, dynamic> json) => FaqItem(
        id: json['id'] as String? ?? '',
        category: json['category'] as String? ?? '',
        question: json['question'] as String? ?? '',
        answer: json['answer'] as String? ?? '',
      );
}
