import 'package:flutter/foundation.dart';

import '../models.dart';
import 'payment_launcher.dart';

/// 토스페이먼츠 결제위젯 설정 (DUDU-71)
///
/// 클라이언트 키(test_ck_... 또는 test_gck_...)는 깃에 올리지 않고 dart_defines.json에 넣어 실행할 때 넘김
///   {"TOSS_CLIENT_KEY": "test_ck_..."}
/// 서버의 시크릿 키와 같은 쌍이어야 함: API 개별 연동 키(test_ck_ + test_sk_, 결제창) 또는 결제위젯 연동 키(test_gck_ + test_gsk_)
///
/// 웹: web/payment.html 이 토스 JS SDK로 결제창을 그림 (같은 탭에서 이동)
/// 폰 앱: 배포된 웹의 같은 payment.html 을 앱 안 웹뷰로 열고, 결과 주소를 가로챔 (PaymentWebViewScreen)
class PaymentConfig {
  PaymentConfig._();

  static const String clientKey = String.fromEnvironment('TOSS_CLIENT_KEY');

  /// 폰 앱이 결제 페이지를 받아 올 웹 주소 (dart_defines.json 의 PAYMENT_WEB_ORIGIN, 없으면 배포 주소)
  static const String _appWebOrigin =
      String.fromEnvironment('PAYMENT_WEB_ORIGIN', defaultValue: 'https://app.dips-delivery.site');

  /// 결제창을 띄울 수 있는지 (키 있음 + 웹·안드로이드·iOS)
  static bool get enabled =>
      clientKey.isNotEmpty &&
      (kIsWeb || defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS);

  /// 웹은 지금 주소, 폰 앱은 배포된 웹 주소
  static String get _origin => kIsWeb ? Uri.base.origin : _appWebOrigin;

  /// 결제 페이지 주소. 결과는 토스가 successUrl / failUrl(web/payment_return.html)로 돌려보내고,
  /// 그 페이지가 결과를 sessionStorage에 넘긴 뒤 앱 첫 화면으로 이동
  /// - success: ?payment=success&appOrderId=..&paymentKey=..&orderId=..&amount=..
  /// - fail   : ?payment=fail&appOrderId=..&code=..&message=..&orderId=..
  static Uri paymentPageUrl(CheckoutResult checkout) {
    final origin = _origin;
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

  /// 앱 결제창을 그냥 닫았을 때 (결제창의 '돌아가기'와 같게 처리)
  factory PaymentReturn.canceled() =>
      const PaymentReturn(success: false, code: 'PAY_PROCESS_CANCELED', message: '결제를 취소했어요');

  /// 고객이 결제창을 직접 닫았는지
  bool get canceledByUser => code == 'PAY_PROCESS_CANCELED' || code == 'USER_CANCEL';

  /// 결제창에서 막 돌아왔으면 결과를 한 번만 꺼냄 (웹에서만, 꺼내면 지워짐)
  static PaymentReturn? take() {
    if (!kIsWeb) return null;
    final raw = takePaymentReturnQuery();
    if (raw == null || raw.isEmpty) return null;
    return fromQuery(raw);
  }

  /// 앱 웹뷰에서 가로챈 결과 주소나 웹이 넘긴 값(?payment=...)을 읽음. 형식이 아니면 null
  static PaymentReturn? fromQuery(String raw) {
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
