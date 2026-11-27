import 'package:material_ui/material_ui.dart';

import '../core/theme.dart';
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
      bottomNavigationBar: NavigationBarTheme(
        data: NavigationBarThemeData(
          backgroundColor: AppColors.background,
          indicatorColor: Colors.transparent,
          surfaceTintColor: Colors.transparent,
          labelTextStyle: WidgetStateProperty.resolveWith(
            (states) => AppText.small.copyWith(
              color: states.contains(WidgetState.selected) ? AppColors.primary : AppColors.textTertiary,
            ),
          ),
          iconTheme: WidgetStateProperty.resolveWith(
            (states) => IconThemeData(
              color: states.contains(WidgetState.selected) ? AppColors.primary : AppColors.textTertiary,
            ),
          ),
        ),
        child: NavigationBar(
          height: 64,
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
    );
  }
}
