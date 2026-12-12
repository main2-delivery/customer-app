import 'package:material_ui/material_ui.dart';

import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';
import '../../state/app_scope.dart';
import '../store/store_card.dart';

/// USR-03_주변가게검색_결과
///
/// - 평소엔 검색창을 숨기고 오른쪽 위 🔍 아이콘만 보임. 아이콘을 누르면 검색창이 열림
/// - 홈에서 카테고리를 누르고 들어오면 제목이 카테고리 이름으로 바뀌고 그 카테고리 가게만 보여 줌
class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key, this.initialCategoryId});

  final int? initialCategoryId;

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final _keyword = TextEditingController();
  late int? _categoryId = widget.initialCategoryId;
  bool _searching = false; // 검색창이 열려 있는지
  String _sort = 'distance';
  Future<List<Store>>? _stores;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _stores ??= _fetch();
  }

  @override
  void dispose() {
    _keyword.dispose();
    super.dispose();
  }

  // 카테고리는 서버에서 거르고(categoryId), 검색어는 받은 목록 안에서 거름
  Future<List<Store>> _fetch() =>
      AppScope.of(context).api.getStores(categoryId: _categoryId, keyword: _keyword.text, sort: _sort, size: 50);

  // setState 안에서 Future를 돌려주면 안 돼서 블록으로 (화살표는 대입한 Future를 그대로 돌려줌)
  void _reload() => setState(() {
        _stores = _fetch();
      });

  String? get _categoryName {
    final id = _categoryId;
    if (id == null) return null;
    for (final c in AppScope.of(context).app.categories) {
      if (c.categoryId == id) return c.name;
    }
    return null;
  }

  void _openSearch() => setState(() => _searching = true);

  // 검색창을 닫으면 검색어도 지우고 다시 불러옴
  void _closeSearch() {
    final hadKeyword = _keyword.text.isNotEmpty;
    _keyword.clear();
    setState(() => _searching = false);
    if (hadKeyword) _reload();
  }

  void _clearCategory() {
    _categoryId = null;
    _reload();
  }

  // 목록이 비었을 때 문구: 검색어가 있으면 검색 결과 없음, 카테고리만 골랐으면 다른 카테고리 안내
  Widget _emptyView(bool categorySelected) {
    if (_keyword.text.trim().isNotEmpty) {
      return const EmptyView(emoji: '🔍', message: '검색 결과가 없어요.\n다른 키워드로 찾아보세요.');
    }
    if (categorySelected) {
      return const EmptyView(emoji: '🏪', message: '이 주소로 배달 가능한 가게가 없어요.\n다른 카테고리를 골라 보세요.');
    }
    return const EmptyView(emoji: '🏪', message: '배달 가능한 가게가 없어요.\n배달 주소를 확인해 주세요.');
  }

  @override
  Widget build(BuildContext context) {
    final categoryName = _categoryName;
    return Scaffold(
      body: SafeArea(
        child: FutureBuilder<List<Store>>(
          future: _stores,
          builder: (context, snapshot) {
            final stores = snapshot.data;
            return ListView(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
              children: [
                // 제목 + 검색 아이콘 (아이콘을 누르면 검색창으로 바뀜)
                SizedBox(
                  height: 48,
                  child: _searching
                      ? Row(
                          children: [
                            Expanded(
                              child: AppInput(
                                hint: categoryName == null ? '가게 이름, 카테고리' : '$categoryName 가게 이름',
                                controller: _keyword,
                                prefixIcon: Icons.search,
                                onSubmitted: (_) => _reload(),
                              ),
                            ),
                            TextButton(onPressed: _closeSearch, child: const Text('닫기')),
                          ],
                        )
                      : Row(
                          children: [
                            Expanded(child: Text(categoryName ?? '주변 맛집', style: AppText.title.copyWith(fontSize: 21, fontWeight: FontWeight.w800))),
                            IconButton(
                              tooltip: '검색',
                              icon: const Icon(Icons.search, color: AppColors.textPrimary),
                              onPressed: _openSearch,
                            ),
                          ],
                        ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    // 카테고리로 들어왔으면 눌러서 전체 보기로
                    if (categoryName != null) ...[
                      ChoiceChipBox(label: '$categoryName ✕', selected: true, onTap: _clearCategory),
                      const SizedBox(width: 8),
                    ],
                    ChoiceChipBox(
                      label: '거리순',
                      selected: _sort == 'distance',
                      onTap: () {
                        _sort = 'distance';
                        _reload();
                      },
                    ),
                    const SizedBox(width: 8),
                    ChoiceChipBox(
                      label: '별점순',
                      selected: _sort == 'rating',
                      onTap: () {
                        _sort = 'rating';
                        _reload();
                      },
                    ),
                    const Spacer(),
                    if (stores != null) Text('${stores.length}곳', style: AppText.caption),
                  ],
                ),
                const SizedBox(height: 20),
                if (snapshot.hasError)
                  Padding(
                    padding: const EdgeInsets.all(32),
                    child: Text('${snapshot.error}', style: AppText.caption, textAlign: TextAlign.center),
                  )
                else if (stores == null)
                  const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator()))
                else if (stores.isEmpty)
                  _emptyView(categoryName != null)
                else
                  for (final s in stores) ...[
                    StoreCard(store: s, showFavorite: true),
                    const SizedBox(height: 16),
                  ],
              ],
            );
          },
        ),
      ),
    );
  }
}
