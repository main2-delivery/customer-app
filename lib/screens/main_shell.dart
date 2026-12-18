import 'package:material_ui/material_ui.dart';

import '../core/format.dart';
import '../core/theme.dart';
import '../state/app_scope.dart';
import '../state/push_target.dart';
import 'cart/cart_screen.dart';
import 'favorite/favorite_screen.dart';
import 'home/home_screen.dart';
import 'my/my_screen.dart';
import 'order/order_list_screen.dart';
import 'search/search_screen.dart';

/// 하단 탭: 홈 · 검색 · 찜 · 주문내역 · 마이
class MainShell extends StatefulWidget {
  const MainShell({super.key, this.initialIndex = 0});

  final int initialIndex;

  /// 다른 화면에서 탭을 바꿀 때 사용 (예: 홈 카테고리 → 검색 탭)
  static void switchTab(BuildContext context, int index, {int? categoryId}) {
    context.findAncestorStateOfType<_MainShellState>()?._select(index, categoryId: categoryId);
  }

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  late int _index = widget.initialIndex;
  int? _searchCategoryId;
  int _searchVersion = 0; // 카테고리로 들어올 때 검색 화면을 새로 만들기 위한 값

  @override
  void initState() {
    super.initState();
    // 로그인 전에 누른 푸시가 있으면 홈이 뜬 직후 그 화면으로 (주문·리뷰·쿠폰·타임딜)
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final scope = AppScope.of(context);
      final target = scope.app.pendingTarget;
      if (target == null) return;
      scope.app.pendingTarget = null;
      final messenger = ScaffoldMessenger.of(context);
      openPushTarget(
        Navigator.of(context),
        scope.api,
        target,
        onMessage: (message) => messenger.showSnackBar(SnackBar(content: Text(message))),
      );
    });
  }

  void _select(int index, {int? categoryId}) {
    setState(() {
      _index = index;
      if (index == 1) {
        _searchCategoryId = categoryId;
        if (categoryId != null) _searchVersion++;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _index,
        children: [
          const HomeScreen(),
          SearchScreen(key: ValueKey(_searchVersion), initialCategoryId: _searchCategoryId),
          const FavoriteScreen(),
          const OrderListScreen(),
          const MyScreen(),
        ],
      ),
      bottomNavigationBar: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const _CartBar(), // 장바구니에 뭔가 있으면 어느 탭에서든 보임
          DecoratedBox(
            decoration: const BoxDecoration(
              boxShadow: [BoxShadow(color: Color(0x0F191F28), offset: Offset(0, -2), blurRadius: 12)],
            ),
            child: NavigationBarTheme(
        data: NavigationBarThemeData(
          backgroundColor: AppColors.background,
          indicatorColor: Colors.transparent,
          surfaceTintColor: Colors.transparent,
          labelTextStyle: WidgetStateProperty.resolveWith(
            (states) => AppText.small.copyWith(
              color: states.contains(WidgetState.selected) ? AppColors.primary : AppColors.textSecondary,
              fontWeight: states.contains(WidgetState.selected) ? FontWeight.w700 : FontWeight.w500,
            ),
          ),
          iconTheme: WidgetStateProperty.resolveWith(
            (states) => IconThemeData(
              color: states.contains(WidgetState.selected) ? AppColors.primary : AppColors.textSecondary,
              size: 26,
            ),
          ),
        ),
        child: NavigationBar(
          height: 68,
          selectedIndex: _index,
          onDestinationSelected: _select,
          destinations: const [
            NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home), label: '홈'),
            NavigationDestination(icon: Icon(Icons.search), label: '검색'),
            NavigationDestination(icon: Icon(Icons.favorite_border), selectedIcon: Icon(Icons.favorite), label: '찜'),
            NavigationDestination(
                icon: Icon(Icons.receipt_long_outlined), selectedIcon: Icon(Icons.receipt_long), label: '주문내역'),
            NavigationDestination(icon: Icon(Icons.person_outline), selectedIcon: Icon(Icons.person), label: '마이'),
          ],
        ),
          ),
          ),
        ],
      ),
    );
  }
}

/// 하단 탭 위 장바구니 바: "🛒 조개포차 오이도본점 · 2개   52,000원 장바구니 보기 ›"
class _CartBar extends StatelessWidget {
  const _CartBar();

  @override
  Widget build(BuildContext context) {
    final cart = AppScope.of(context).cart;
    return ListenableBuilder(
      listenable: cart,
      builder: (context, _) {
        final store = cart.store;
        if (cart.isEmpty || store == null) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          child: Material(
            color: AppColors.textPrimary,
            borderRadius: BorderRadius.circular(16),
            elevation: 4,
            shadowColor: const Color(0x40191F28),
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const CartScreen())),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                child: Row(
                  children: [
                    Container(
                      width: 30,
                      height: 30,
                      alignment: Alignment.center,
                      decoration: const BoxDecoration(color: AppColors.primary, shape: BoxShape.circle),
                      child: Text('${cart.totalCount}', style: AppText.caption.copyWith(color: Colors.white, fontWeight: FontWeight.w800)),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        store.storeName,
                        style: AppText.bodyBold.copyWith(color: Colors.white),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    Text(
                      '${won(cart.totalAmount)}  보기',
                      style: AppText.bodyBold.copyWith(color: AppColors.primarySoft),
                    ),
                    const Icon(Icons.chevron_right, size: 20, color: Colors.white),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
