import 'package:web/web.dart' as web;

/// 같은 탭에서 결제 페이지(web/payment.html)로 이동
void openPaymentPage(Uri url) => web.window.location.assign(url.toString());

const _returnKey = 'ddip_payment_return';

/// web/payment_return.html 이 넘긴 결제 결과(?payment=...)를 한 번만 꺼내고 지움
/// → 새로고침해도 결제 확인 화면이 다시 안 뜸
String? takePaymentReturnQuery() {
  final storage = web.window.sessionStorage;
  final query = storage.getItem(_returnKey);
  if (query != null) storage.removeItem(_returnKey);
  return query;
}
