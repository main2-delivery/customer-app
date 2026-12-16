import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';
import '../../state/app_scope.dart';
import '../../state/cart_controller.dart';

/// USR-04_메뉴상세_바텀시트
/// [timeDeal]: 타임딜 화면으로 들어온 가게일 때만 (DUDU-113)
Future<void> showMenuDetailSheet(BuildContext context, {required Store store, required Menu menu, TimeDeal? timeDeal}) {
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    builder: (_) => _MenuDetailSheet(store: store, menu: menu, timeDeal: timeDeal),
  );
}

class _MenuDetailSheet extends StatefulWidget {
  const _MenuDetailSheet({required this.store, required this.menu, this.timeDeal});

  final Store store;
  final Menu menu;
  final TimeDeal? timeDeal;

  @override
  State<_MenuDetailSheet> createState() => _MenuDetailSheetState();
}

class _MenuDetailSheetState extends State<_MenuDetailSheet> {
  int _quantity = 1;

  Future<void> _add() async {
    final cart = AppScope.of(context).cart;
    var result = await cart.add(widget.store, widget.menu, _quantity, timeDeal: widget.timeDeal);
    if (!mounted) return;

    // 다른 가게 메뉴가 담겨 있으면 비울지 확인 (DUDU-21: 409 + clearExisting)
    if (result == AddToCartResult.storeMismatch) {
      final clear = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('장바구니를 비울까요?', style: AppText.subtitle),
          content: Text(
            '장바구니에는 같은 가게 메뉴만 담을 수 있어요.\n'
            '${cart.store?.storeName ?? '다른 가게'} 메뉴를 비우고 담을까요?',
            style: AppText.caption,
          ),
          actions: [
            TextButton(onPressed: () => Navigator.of(dialogContext).pop(false), child: const Text('취소')),
            TextButton(onPressed: () => Navigator.of(dialogContext).pop(true), child: const Text('비우고 담기')),
          ],
        ),
      );
      if (clear != true || !mounted) return;
      result = await cart.add(widget.store, widget.menu, _quantity, clearExisting: true, timeDeal: widget.timeDeal);
    }

    if (!mounted) return;
    switch (result) {
      case AddToCartResult.added:
        Navigator.of(context).pop();
      case AddToCartResult.quantityExceeded:
        showToast(context, '메뉴당 최대 ${CartController.maxQuantity}개까지 담을 수 있어요');
      case AddToCartResult.unavailable:
        showToast(context, '지금은 담을 수 없는 메뉴예요');
      case AddToCartResult.failed:
        showToast(context, cart.lastError ?? '담지 못했어요. 잠시 후 다시 시도해주세요');
      case AddToCartResult.storeMismatch:
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final menu = widget.menu;
    final price = menu.price ?? 0;
    // 타임딜 메뉴이고 장바구니에 아직 반값 메뉴가 없으면 1개 값만 할인해서 보여 줌 (DUDU-113)
    final deal = widget.timeDeal;
    final dealDiscount = deal != null && deal.matchesMenu(menu) && AppScope.of(context).cart.timeDealDiscount == 0
        ? deal.discountOf(price)
        : 0;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            FoodImage(emoji: menu.emoji, imageUrl: menu.imageUrl, width: double.infinity, height: 200, radius: 20),
            const SizedBox(height: 20),
            if (menu.isRepresentative) ...[
              const StatusBadge.primary('인기 메뉴'),
              const SizedBox(height: 8),
            ],
            Text(menu.menuName, style: AppText.headline.copyWith(fontSize: 22, fontWeight: FontWeight.w800)),
            if (menu.description != null) ...[
              const SizedBox(height: 8),
              Text(menu.description!, style: AppText.body.copyWith(color: AppColors.textSecondary)),
            ],
            const SizedBox(height: 12),
            Text(won(price), style: AppText.price.copyWith(fontSize: 20, color: AppColors.primary)),
            // 타임딜 메뉴면 반값 안내 (여러 개 담아도 1개만 반값, DUDU-113)
            if (widget.timeDeal != null && widget.timeDeal!.matchesMenu(menu)) ...[
              const SizedBox(height: 6),
              Text(
                '타임딜 ${widget.timeDeal!.discountPercent}% · 1개만 ${won(price - widget.timeDeal!.discountOf(price))}',
                style: AppText.bodyBold.copyWith(color: AppColors.danger),
              ),
            ],
            const SizedBox(height: 20),
            Container(
              padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
              decoration: BoxDecoration(color: AppColors.section, borderRadius: BorderRadius.circular(16)),
              child: Row(
                children: [
                  const Expanded(child: Text('수량', style: AppText.bodyBold)),
                  QuantityStepper(
                    value: _quantity,
                    background: AppColors.background,
                    onChanged: (v) => setState(() => _quantity = v),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            PrimaryButton(label: '${won(price * _quantity - dealDiscount)} 담기', onPressed: _add),
          ],
        ),
      ),
    );
  }
}
