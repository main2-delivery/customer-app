import 'package:flutter/foundation.dart';

import '../models.dart';
import 'payment_launcher.dart';

/// 토스페이먼츠 결제위젯 설정 (DUDU-71)
///
/// 클라이언트 키(test_ck_... 또는 test_gck_...)는 깃에 올리지 않고 dart_defines.json에 넣어 실행할 때 넘김
///   {"TOSS_CLIENT_KEY": "test_ck_..."}
/// 서버의 시크릿 키와 같은 쌍이어야 함: API 개별 연동 키(test_ck_ + test_sk_, 결제창) 또는 결제위젯 연동 키(test_gck_ + test_gsk_)
///
/// 지금은 웹(크롬)만 지원: web/payment.html 이 토스 JS SDK로 결제창을 그림
class PaymentConfig {
  PaymentConfig._();

  static const String clientKey = String.fromEnvironment('TOSS_CLIENT_KEY');

  /// 결제창을 띄울 수 있는지 (웹 + 키 있음)
  static bool get enabled => kIsWeb && clientKey.isNotEmpty;

  /// 결제 페이지 주소. 결과는 토스가 successUrl / failUrl(web/payment_return.html)로 돌려보내고,
  /// 그 페이지가 결과를 sessionStorage에 넘긴 뒤 앱 첫 화면으로 이동
  /// - success: ?payment=success&appOrderId=..&paymentKey=..&orderId=..&amount=..
  /// - fail   : ?payment=fail&appOrderId=..&code=..&message=..&orderId=..
  static Uri paymentPageUrl(CheckoutResult checkout) {
    final origin = Uri.base.origin;
    return Uri.parse('$origin/payment.html').replace(queryParameters: {
      'clientKey': clientKey,
      'orderId': checkout.pgOrderId!,
      'orderName': checkout.orderName ?? '띱 주문',
      'amount': '${checkout.amount}',
      'successUrl': '$origin/payment_return.html?payment=success&appOrderId=${checkout.orderId}',
      'failUrl': '$origin/payment_return.html?payment=fail&appOrderId=${checkout.orderId}',
    });
  }
}

/// 토스 결제창에서 앱으로 돌아왔을 때 주소에 붙은 값
class PaymentReturn {
  const PaymentReturn({
    required this.success,
    this.appOrderId,
    this.paymentKey,
    this.pgOrderId,
    this.amount,
    this.code,
    this.message,
  });

  final bool success;
  final int? appOrderId; // 우리 주문 번호 (결과 화면에서 추적 화면으로 갈 때)
  final String? paymentKey;
  final String? pgOrderId;
  final int? amount;
  final String? code; // 실패 코드 (예: PAY_PROCESS_CANCELED = 고객이 결제창을 닫음)
  final String? message;

  /// 고객이 결제창을 직접 닫았는지
  bool get canceledByUser => code == 'PAY_PROCESS_CANCELED' || code == 'USER_CANCEL';

  /// 결제창에서 막 돌아왔으면 결과를 한 번만 꺼냄 (웹에서만, 꺼내면 지워짐)
  static PaymentReturn? take() {
    if (!kIsWeb) return null;
    final raw = takePaymentReturnQuery();
    if (raw == null || raw.isEmpty) return null;
    final q = Uri.splitQueryString(raw.startsWith('?') ? raw.substring(1) : raw);
    final kind = q['payment'];
    if (kind != 'success' && kind != 'fail') return null;
    return PaymentReturn(
      success: kind == 'success',
      appOrderId: int.tryParse(q['appOrderId'] ?? ''),
      paymentKey: q['paymentKey'],
      pgOrderId: q['orderId'],
      amount: int.tryParse(q['amount'] ?? ''),
      code: q['code'],
      message: q['message'],
    );
  }
}
