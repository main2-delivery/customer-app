import 'dart:math';

import 'package:flutter/foundation.dart' show kIsWeb;

import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/api.dart';
import '../../data/models.dart';
import '../../data/payment/payment_config.dart';
import '../../data/payment/payment_launcher.dart';
import '../../state/app_scope.dart';
import '../address/address_sheet.dart';
import '../my/coupon_box_screen.dart';
import 'order_tracking_screen.dart';
import 'payment_result_screen.dart';
import 'payment_webview_screen.dart';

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

  // 쿠폰 (DUDU-41): 쓸 수 있는 내 쿠폰 + 고른 쿠폰. 할인액은 화면용, 최종 금액은 서버가 다시 계산
  List<MyCoupon> _coupons = const [];
  int? _selectedCouponId;
  bool _couponsStarted = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_couponsStarted) {
      _couponsStarted = true;
      _loadCoupons();
    }
  }

  Future<void> _loadCoupons() async {
    try {
      final coupons = await AppScope.of(context).api.getMyCoupons();
      if (!mounted) return;
      setState(() {
        _coupons = coupons.where((c) => c.usable).toList();
        if (!_coupons.any((c) => c.couponId == _selectedCouponId)) _selectedCouponId = null;
      });
    } catch (_) {
      // 쿠폰을 못 불러와도 주문은 할 수 있음 (쿠폰 없이)
    }
  }

  /// 지금 장바구니 금액에 실제로 적용되는 쿠폰 (최소 주문금액 미달이면 null)
  MyCoupon? _appliedCoupon(int menuAmount) {
    for (final c in _coupons) {
      if (c.couponId == _selectedCouponId) return c.canApply(menuAmount) ? c : null;
    }
    return null;
  }

  Future<void> _pickCoupon(int menuAmount) async {
    const none = -1;
    final picked = await showModalBottomSheet<int>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (sheetContext) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.of(sheetContext).size.height * 0.7),
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
            children: [
              const Text('쿠폰 선택', style: AppText.subtitle),
              const SizedBox(height: 16),
              for (final c in _coupons) ...[
                CouponCard(
                  coupon: c,
                  selected: c.couponId == _selectedCouponId,
                  disabledReason: c.canApply(menuAmount)
                      ? null
                      : '${won(c.minOrderAmount - menuAmount)} 더 담으면 쓸 수 있어요',
                  onTap: () => Navigator.of(sheetContext).pop(c.couponId),
                ),
                const SizedBox(height: 10),
              ],
              TextButton(
                onPressed: () => Navigator.of(sheetContext).pop(none),
                child: Text('쿠폰 사용 안 함', style: AppText.caption),
              ),
            ],
          ),
        ),
      ),
    );
    if (picked == null || !mounted) return;
    setState(() => _selectedCouponId = picked == none ? null : picked);
  }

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
        // 타임딜 주문에는 쿠폰을 같이 쓸 수 없음 (DUDU-113 후속, 서버도 막음)
        couponId: cart.timeDealDiscount > 0 ? null : _appliedCoupon(cart.menuAmount)?.couponId, // 할인은 서버가 계산 (DUDU-41)
        // 타임딜로 담은 대상 메뉴가 있을 때만. 반값·선착순 판정은 서버 (DUDU-113)
        timeDealId: cart.timeDealDiscount > 0 ? cart.timeDeal?.dealId : null,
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
                '결제 키(TOSS_CLIENT_KEY)를 넣고 실행해야 결제할 수 있어요.\n(dart_defines.json 확인)',
                style: AppText.caption,
              ),
              actions: [TextButton(onPressed: () => Navigator.of(dialogContext).pop(), child: const Text('확인'))],
            ),
          );
          return;
        }
        final url = PaymentConfig.paymentPageUrl(checkout);
        if (kIsWeb) {
          openPaymentPage(url); // 웹: 같은 탭에서 이동 (앱을 떠남)
          return;
        }
        // 폰 앱: 앱 안 웹뷰로 결제 → 결과를 받으면 웹과 같은 결제 확인 화면에서 서버 승인
        final navigator = Navigator.of(context);
        final result = await navigator.push<PaymentReturn>(
          MaterialPageRoute(builder: (_) => PaymentWebViewScreen(url: url)),
        );
        if (!mounted) return;
        setState(() => _paying = false);
        navigator.push(MaterialPageRoute(
          builder: (_) => PaymentResultScreen(result: result ?? PaymentReturn.canceled()),
        ));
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
      // 쿠폰을 그사이 다른 곳에서 썼거나 만료됨 → 쿠폰 목록을 다시 받고 선택 해제
      final couponError = e.code?.startsWith('COUPON_') ?? false;
      if (couponError) {
        _selectedCouponId = null;
        await _loadCoupons();
      }
      // 타임딜 마감·이미 참여 → 타임딜 빼고 정가로 다시 결제할 수 있게 (DUDU-113)
      final timeDealError = e.code?.startsWith('TIMEDEAL_') ?? false;
      if (timeDealError) cart.clearTimeDeal();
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
          title: Text(
              e.code == 'ORDER_DELIVERY_FEE_CHANGED'
                  ? '배달팁이 바뀌었어요'
                  : couponError
                      ? '쿠폰을 쓸 수 없어요'
                      : timeDealError
                          ? '타임딜 할인을 받을 수 없어요'
                          : '주문하지 못했어요',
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
    // 타임딜 할인이 있으면 쿠폰은 못 씀 (DUDU-113 후속, 서버와 같은 규칙)
    final timeDealOn = cart.timeDealDiscount > 0;
    final coupon = timeDealOn ? null : _appliedCoupon(cart.menuAmount);
    final discount = coupon?.discountFor(cart.menuAmount) ?? 0;
    // 타임딜 반값 1개 (메뉴 금액을 넘지 않게)
    final timeDealDiscount = min(cart.timeDealDiscount, cart.menuAmount);
    final total = cart.totalAmount - discount - timeDealDiscount;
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
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(color: AppColors.primaryLight, borderRadius: BorderRadius.circular(12)),
                      child: const Icon(Icons.location_on_outlined, color: AppColors.primary),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('배달 주소', style: AppText.small.copyWith(color: AppColors.primary, fontWeight: FontWeight.w700)),
                          const SizedBox(height: 2),
                          Text(address == null ? '배달 주소를 추가해주세요' : '${address.label} · ${address.address}',
                              style: AppText.bodyBold),
                          if (address != null && address.addressDetail.isNotEmpty) ...[
                            const SizedBox(height: 2),
                            Text(address.addressDetail, style: AppText.caption),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    OutlinedButton(
                      onPressed: _paying ? null : () => showAddressSheet(context),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.textPrimary,
                        side: const BorderSide(color: AppColors.border),
                        minimumSize: const Size(52, 36),
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                      child: Text('변경', style: AppText.caption.copyWith(color: AppColors.textPrimary, fontWeight: FontWeight.w600)),
                    ),
                  ],
                ),
              );
            },
          ),
          const SizedBox(height: 24),
          const Text('요청사항', style: AppText.subtitle),
          const SizedBox(height: 10),
          AppInput(hint: '가게  ·  수저는 빼주세요.', controller: _requestStore),
          const SizedBox(height: 10),
          AppInput(hint: '배달  ·  로봇 도착하면 문자 주세요.', controller: _requestRider),
          const SizedBox(height: 24),
          const Text('주문 메뉴', style: AppText.subtitle),
          const SizedBox(height: 10),
          SectionBox(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(store?.storeName ?? '', style: AppText.bodyBold),
                const Padding(padding: EdgeInsets.symmetric(vertical: 10), child: Divider()),
                for (final item in cart.items)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      children: [
                        Expanded(child: Text(item.menu.menuName, style: AppText.body)),
                        Text('${item.quantity}개', style: AppText.caption),
                        const SizedBox(width: 12),
                        Text(won(item.itemAmount), style: AppText.bodyBold),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          const Text('결제 수단', style: AppText.subtitle),
          const SizedBox(height: 10),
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
          const Text('쿠폰', style: AppText.subtitle),
          const SizedBox(height: 10),
          SectionBox(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
            onTap: _paying || _coupons.isEmpty || timeDealOn ? null : () => _pickCoupon(cart.menuAmount),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    timeDealOn
                        ? '타임딜 주문은 쿠폰을 쓸 수 없어요'
                        : coupon != null
                        ? '${coupon.name}  -${won(discount)}'
                        : _coupons.isEmpty
                            ? '사용 가능한 쿠폰이 없어요'
                            : '사용 가능한 쿠폰 ${_coupons.length}장',
                    style: coupon != null
                        ? AppText.bodyBold.copyWith(color: AppColors.primary)
                        : AppText.body.copyWith(color: AppColors.textSecondary),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (_coupons.isNotEmpty && !timeDealOn) const Icon(Icons.chevron_right, color: AppColors.textSecondary),
              ],
            ),
          ),
          const SizedBox(height: 24),
          const Text('결제 금액', style: AppText.subtitle),
          const SizedBox(height: 10),
          SectionBox(
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 12),
            child: Column(
              children: [
                AmountRow(label: '주문 금액', value: won(cart.menuAmount)),
                AmountRow(label: '배달비', value: won(cart.deliveryFee)),
                DeliveryFeeNote(level: cart.surgeLevel, baseFee: cart.baseDeliveryFee),
                if (discount > 0) AmountRow(label: '쿠폰 할인', value: '-${won(discount)}'),
                if (timeDealDiscount > 0) AmountRow(label: '타임딜 할인 (1개)', value: '-${won(timeDealDiscount)}'),
                const Padding(padding: EdgeInsets.symmetric(vertical: 6), child: Divider()),
                AmountRow(label: '총 결제 금액', value: won(total), emphasize: true),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Text('화면의 금액은 예상 금액이며, 최종 금액은 서버에서 다시 계산돼요.', style: AppText.small),
        ],
      ),
      bottomNavigationBar: BottomCta(
        caption: _paying ? '안전하게 결제하고 있어요. 잠시만 기다려주세요.' : '주문 내용을 확인했으며 결제에 동의합니다.',
        child: PrimaryButton(
          label: '${won(total)} 결제하기',
          loading: _paying,
          loadingLabel: '결제 처리 중',
          onPressed: cart.orderable && scope.app.defaultAddress != null ? _pay : null,
        ),
      ),
    );
  }
}
