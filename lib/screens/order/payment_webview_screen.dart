import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../core/theme.dart';
import '../../data/payment/payment_config.dart';

/// 폰 앱 결제창: 배포된 웹의 결제 페이지(web/payment.html)를 앱 안 웹뷰로 염
///
/// - 결제 페이지·토스 SDK는 웹과 똑같이 씀 (결제 로직을 두 벌 만들지 않음)
/// - 토스가 successUrl / failUrl(payment_return.html)로 보내는 순간 가로채서 결과를 돌려줌
///   → 이후 승인은 웹과 같은 PaymentResultScreen 이 서버에 요청
/// - 카드사·간편결제 앱 호출(intent://, ispmobile:// 등)은 그 앱을 열어 줌
class PaymentWebViewScreen extends StatefulWidget {
  const PaymentWebViewScreen({super.key, required this.url});

  final Uri url;

  @override
  State<PaymentWebViewScreen> createState() => _PaymentWebViewScreenState();
}

class _PaymentWebViewScreenState extends State<PaymentWebViewScreen> {
  late final WebViewController _controller;
  bool _loading = true;
  bool _done = false; // 결과를 한 번만 돌려주기

  @override
  void initState() {
    super.initState();
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted) // 토스 SDK가 JS
      ..setNavigationDelegate(NavigationDelegate(
        onNavigationRequest: _onNavigation,
        onPageStarted: (_) => setState(() => _loading = true),
        onPageFinished: (_) => setState(() => _loading = false),
      ))
      ..loadRequest(widget.url);
  }

  NavigationDecision _onNavigation(NavigationRequest request) {
    final uri = Uri.tryParse(request.url);
    if (uri == null) return NavigationDecision.prevent;

    // 1) 결제 결과 페이지로 가려는 순간 → 결과를 꺼내서 닫음
    if (uri.path.endsWith('/payment_return.html')) {
      _finish(PaymentReturn.fromQuery(uri.query));
      return NavigationDecision.prevent;
    }
    // 2) 보통 웹 페이지 (토스 결제창·카드사 인증 화면) → 그대로
    if (uri.scheme == 'http' || uri.scheme == 'https' || uri.scheme == 'about' || uri.scheme == 'data') {
      return NavigationDecision.navigate;
    }
    // 3) 카드사·간편결제 앱 호출 → 그 앱 열기
    _openExternalApp(request.url);
    return NavigationDecision.prevent;
  }

  /// intent://...#Intent;scheme=ispmobile;package=kvp.jjy.MispAndroid320;end 같은 주소를
  /// ispmobile://... 로 바꿔서 열고, 앱이 없으면 플레이스토어 설치 화면으로
  Future<void> _openExternalApp(String url) async {
    var target = url;
    String? package;
    if (url.startsWith('intent://')) {
      final hash = url.indexOf('#Intent;');
      final body = hash < 0 ? url.substring('intent://'.length) : url.substring('intent://'.length, hash);
      final params = <String, String>{};
      if (hash >= 0) {
        for (final part in url.substring(hash + '#Intent;'.length).split(';')) {
          final eq = part.indexOf('=');
          if (eq > 0) params[part.substring(0, eq)] = part.substring(eq + 1);
        }
      }
      package = params['package'];
      final scheme = params['scheme'];
      target = scheme == null ? url : '$scheme://$body';
    }
    try {
      final opened = await launchUrl(Uri.parse(target), mode: LaunchMode.externalApplication);
      if (opened) return;
    } catch (_) {
      // 앱이 없으면 아래에서 설치 화면으로
    }
    if (package != null) {
      try {
        await launchUrl(Uri.parse('market://details?id=$package'), mode: LaunchMode.externalApplication);
        return;
      } catch (_) {}
    }
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('결제 앱을 열 수 없어요. 다른 결제 수단을 골라 주세요.')));
    }
  }

  void _finish(PaymentReturn? result) {
    if (_done) return;
    _done = true;
    Navigator.of(context).pop(result ?? PaymentReturn.canceled());
  }

  // 뒤로가기: 결제창 안에서 뒤로 갈 수 있으면 뒤로, 아니면 결제 그만두기
  Future<void> _onBack() async {
    if (await _controller.canGoBack()) {
      await _controller.goBack();
      return;
    }
    if (!mounted) return;
    final quit = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('결제를 그만둘까요?', style: AppText.subtitle),
        content: Text('장바구니는 그대로 있어요.', style: AppText.caption),
        actions: [
          TextButton(onPressed: () => Navigator.of(dialogContext).pop(false), child: const Text('계속 결제')),
          TextButton(onPressed: () => Navigator.of(dialogContext).pop(true), child: const Text('그만두기')),
        ],
      ),
    );
    if (quit == true) _finish(PaymentReturn.canceled());
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _onBack();
      },
      child: Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppBar(
          title: const Text('결제'),
          leading: IconButton(icon: const Icon(Icons.close), onPressed: _onBack),
          bottom: _loading
              ? const PreferredSize(preferredSize: Size.fromHeight(2), child: LinearProgressIndicator(minHeight: 2))
              : null,
        ),
        body: SafeArea(child: WebViewWidget(controller: _controller)),
      ),
    );
  }
}
