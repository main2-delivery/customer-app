/// 웹이 아닌 환경 (폰 앱은 아직 결제창 미지원)
void openPaymentPage(Uri url) => throw UnsupportedError('결제창은 지금 웹에서만 지원해요.');

/// 웹이 아니면 넘겨받은 결제 결과가 없음
String? takePaymentReturnQuery() => null;
