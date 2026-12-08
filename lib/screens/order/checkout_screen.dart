import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/api.dart';
import '../../data/payment/payment_config.dart';
import '../../data/payment/payment_launcher.dart';
import '../../state/app_scope.dart';
import '../address/address_sheet.dart';
import 'order_tracking_screen.dart';

/// USR-06_주문서 / USR-06_결제_로딩 (DUDU-47, 71)
/// 결제하기 → 서버가 결제대기 주문 생성(금액 확정) → 토스 결제창(web/payment.html)
/// → 결과는 앱 시작 화면에서 받아 승인 (PaymentResultScreen). 목 모드는 결제창 없이 바로 추적 화면
class CheckoutScreen extends StatefulWidget {
  const CheckoutScreen({super.key});

  @override
  State<CheckoutScreen> createState() => _CheckoutScreenState();
}

class _CheckoutScreenState extends State<CheckoutScreen> {
  /// 주문서에 들어올 때 한 번 만들고, 재시도할 때도 같은 값을 보냄 (DUDU-33 중복 주문 방지)
  final String _orderKey = _newOrderKey();
  final _requestStore = TextEditingController();
  final _requestRider = TextEditingController();
  String _paymentMethod = 'CARD';
  bool _paying = false;

  static String _newOrderKey() {
    final r = Random.secure();
    return List.generate(16, (_) => r.nextInt(16).toRadixString(16)).join();
  }

  @override
  void dispose() {
    _requestStore.dispose();
    _requestRider.dispose();
    super.dispose();
  }

  Future<void> _pay() async {
    if (_paying) return; // 연타 방지
    final scope = AppScope.of(context);
    final cart = scope.cart;
    final address = scope.app.defaultAddress;
    if (address == null || cart.store == null) return;

    setState(() => _paying = true);
    try {
      final checkout = await scope.app.placeOrder(
        orderKey: _orderKey,
        store: cart.store!,
        items: cart.items,
        address: address,
        paymentMethod: _paymentMethod,
        requestStore: _requestStore.text.trim().isEmpty ? null : _requestStore.text.trim(),
        requestRider: _requestRider.text.trim().isEmpty ? null : _requestRider.text.trim(),
        expectedDeliveryFee: cart.deliveryFee, // 화면에 보인 배달팁 (다르면 서버가 409, DUDU-62)
      );
      if (!mounted) return;

      if (checkout.needsPayment) {
        // 결제대기 주문: 토스 결제창으로 (장바구니는 결제 승인 뒤에 서버가 비움)
        if (!PaymentConfig.enabled) {
          setState(() => _paying = false);
          await showDialog<void>(
            context: context,
            builder: (dialogContext) => AlertDialog(
              title: const Text('결제창을 열 수 없어요', style: AppText.subtitle),
              content: Text(
                '크롬(웹)에서 TOSS_CLIENT_KEY를 넣고 실행해야 결제할 수 있어요.\n(dart_defines.json 확인)',
                style: AppText.caption,
              ),
              actions: [TextButton(onPressed: () => Navigator.of(dialogContext).pop(), child: const Text('확인'))],
            ),
          );
          return;
        }
        openPaymentPage(PaymentConfig.paymentPageUrl(checkout)); // 같은 탭에서 이동 (앱을 떠남)
        return;
      }

      // 목 모드이거나, 같은 주문서에서 다시 눌렀는데 이미 결제된 주문 → 바로 추적 화면
      cart.reset();
      final navigator = Navigator.of(context);
      navigator.popUntil((route) => route.isFirst);
      navigator.push(MaterialPageRoute(builder: (_) => OrderTrackingScreen(orderId: checkout.orderId)));
    } on ApiException catch (e) {
      // 그사이 품절·가격 변경·최소금액 미달이 생겼을 수 있음 → 서버 장바구니로 다시 맞춤
      await cart.refresh();
      if (!mounted) return;
      setState(() => _paying = false);
      // 그사이 가게가 없어졌으면 서버가 장바구니를 비움 (장바구니 조회 시) → 맞는 안내로 바꿈
      final message = e.code == 'ORDER_STORE_NOT_FOUND'
          ? '가게 정보가 바뀌어서 장바구니를 비웠어요.\n다시 담아 주세요.'
          : e.message;
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          // 동적 배달팁이 바뀐 경우: 위에서 장바구니를 다시 불러와 화면엔 이미 새 금액이 보임 (DUDU-62)
          title: Text(e.code == 'ORDER_DELIVERY_FEE_CHANGED' ? '배달팁이 바뀌었어요' : '주문하지 못했어요',
              style: AppText.subtitle),
          content: Text(message, style: AppText.caption),
          actions: [TextButton(onPressed: () => Navigator.of(dialogContext).pop(), child: const Text('확인'))],
        ),
      );
      // 장바구니가 비었으면 주문서에 남을 이유가 없음 → 홈으로
      if (mounted && cart.isEmpty) {
        Navigator.of(context).popUntil((route) => route.isFirst);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final cart = scope.cart;
    final store = cart.store;
    return Scaffold(
      appBar: const SubAppBar(title: '주문 · 결제'),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
        children: [
          // 배달 주소
          ListenableBuilder(
            listenable: scope.app,
            builder: (context, _) {
              final address = scope.app.defaultAddress;
              return SectionBox(
                color: AppColors.primaryLight,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(child: Text('배달 주소', style: AppText.small.copyWith(color: AppColors.primary))),
                        InkWell(
                          onTap: _paying ? null : () => showAddressSheet(context),
                          child: Text('변경', style: AppText.small.copyWith(color: AppColors.primary)),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(address == null ? '배달 주소를 추가해주세요' : '${address.label} · ${address.address}',
                        style: AppText.bodyBold),
                    if (address != null) ...[
                      const SizedBox(height: 4),
                      Text(address.addressDetail, style: AppText.small),
                    ],
                  ],
                ),
              );
            },
          ),
          const SizedBox(height: 28),
          const Text('요청사항', style: AppText.subtitle),
          const SizedBox(height: 12),
          AppInput(hint: '가게  ·  수저는 빼주세요.', controller: _requestStore),
          const SizedBox(height: 10),
          AppInput(hint: '배달  ·  로봇 도착하면 문자 주세요.', controller: _requestRider),
          const SizedBox(height: 28),
          const Text('주문 메뉴', style: AppText.subtitle),
          const SizedBox(height: 8),
          Text(store?.storeName ?? '', style: AppText.caption),
          const SizedBox(height: 8),
          for (final item in cart.items)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                children: [
                  Expanded(child: Text('${item.menu.menuName}  ${item.quantity}개', style: AppText.body)),
                  Text(won(item.itemAmount), style: AppText.price),
                ],
              ),
            ),
          const SizedBox(height: 24),
          const Text('결제 수단', style: AppText.subtitle),
          const SizedBox(height: 12),
          Row(
            children: [
              ChoiceChipBox(
                label: '카드',
                leadingDot: true,
                expand: true,
                selected: _paymentMethod == 'CARD',
                onTap: () => setState(() => _paymentMethod = 'CARD'),
              ),
              const SizedBox(width: 8),
              ChoiceChipBox(
                label: '간편결제',
                leadingDot: true,
                expand: true,
                selected: _paymentMethod == 'EASY_PAY',
                onTap: () => setState(() => _paymentMethod = 'EASY_PAY'),
              ),
            ],
          ),
          const SizedBox(height: 24),
          AmountRow(label: '주문 금액', value: won(cart.menuAmount)),
          AmountRow(label: '배달비', value: won(cart.deliveryFee)),
          DeliveryFeeNote(level: cart.surgeLevel, baseFee: cart.baseDeliveryFee),
          const SizedBox(height: 4),
          AmountRow(label: '총 결제 금액', value: won(cart.totalAmount), emphasize: true),
          const SizedBox(height: 8),
          Text('화면의 금액은 예상 금액이며, 최종 금액은 서버에서 다시 계산돼요.', style: AppText.small),
        ],
      ),
      bottomNavigationBar: BottomCta(
        caption: _paying ? '안전하게 결제하고 있어요. 잠시만 기다려주세요.' : '주문 내용을 확인했으며 결제에 동의합니다.',
        child: PrimaryButton(
          label: '${won(cart.totalAmount)} 결제하기',
          loading: _paying,
          loadingLabel: '결제 처리 중',
          onPressed: cart.orderable && scope.app.defaultAddress != null ? _pay : null,
        ),
      ),
    );
  }
}
