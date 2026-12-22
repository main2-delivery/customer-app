import 'package:material_ui/material_ui.dart';

import '../data/api.dart';
import '../screens/chat/chat_screen.dart';
import '../screens/coupon/coupon_event_screen.dart';
import '../screens/order/order_detail_screen.dart';
import '../screens/order/order_tracking_screen.dart';
import '../screens/timedeal/timedeal_screen.dart';

/// 푸시·알림센터에서 누르면 갈 곳 (서버 data 의 type + targetId)
/// - ORDER: 주문 추적 화면 (targetId = 주문 번호)
/// - REVIEW: 주문 상세 화면 → 리뷰 쓰기 버튼 (targetId = 주문 번호)
/// - COUPON: 선착순 쿠폰 화면 (targetId = 쿠폰 이벤트 번호)
/// - TIMEDEAL: 타임딜 가게 목록 화면 (targetId = 타임딜 번호)
/// - CHAT: 채팅 상담 화면 (종료 예고 푸시, targetId = 0)
class PushTarget {
  const PushTarget(this.type, this.targetId);

  final String type;
  final int targetId;

  /// 푸시 data → 갈 곳. 예전 서버(orderId 만 보냄)도 주문 알림으로 처리
  static PushTarget? fromData(Map<String, dynamic>? data) {
    if (data == null) return null;
    final type = (data['type'] ?? 'ORDER').toString();
    final id = int.tryParse((data['targetId'] ?? data['orderId'] ?? '').toString());
    if (id == null) return null;
    return PushTarget(type, id);
  }
}

/// 갈 곳으로 화면 이동. 쿠폰·타임딜이 이미 끝났으면 [onMessage]로 안내만 함
Future<void> openPushTarget(
  NavigatorState navigator,
  DdipApi api,
  PushTarget target, {
  required void Function(String message) onMessage,
}) async {
  switch (target.type) {
    case 'CHAT':
      navigator.push(MaterialPageRoute(builder: (_) => const ChatScreen()));
      return;
    case 'REVIEW':
      navigator.push(MaterialPageRoute(builder: (_) => OrderDetailScreen(orderId: target.targetId)));
      return;
    case 'TIMEDEAL':
      try {
        final deal = await api.getCurrentTimeDeal();
        if (deal == null || deal.dealId != target.targetId) {
          onMessage('이미 끝난 타임딜이에요');
          return;
        }
        navigator.push(MaterialPageRoute(builder: (_) => TimeDealScreen(deal: deal)));
      } catch (_) {
        onMessage('타임딜 정보를 불러오지 못했어요');
      }
      return;
    case 'COUPON':
      try {
        final events = await api.getCouponEvents();
        for (final event in events) {
          if (event.eventId == target.targetId) {
            navigator.push(MaterialPageRoute(builder: (_) => CouponEventScreen(event: event)));
            return;
          }
        }
        onMessage('이미 끝난 쿠폰 이벤트예요');
      } catch (_) {
        onMessage('쿠폰 정보를 불러오지 못했어요');
      }
      return;
    default: // ORDER
      navigator.push(MaterialPageRoute(builder: (_) => OrderTrackingScreen(orderId: target.targetId)));
  }
}
