import 'dart:async';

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
/// - 검색어가 있으면 서버 검색 API(DUDU-40)로 가게 이름·메뉴 이름을 찾음 (초성·오타 보정)
/// - 입력하는 동안 검색창 아래에 자동완성 추천어를 보여 줌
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
  Future<_SearchView>? _result;

  // 자동완성 (DUDU-40)
  Timer? _suggestTimer;
  List<String> _suggestions = [];
  int _suggestSeq = 0; // 늦게 온 예전 응답이 새 목록을 덮지 않게

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _result ??= _fetch();
  }

  @override
  void dispose() {
    _suggestTimer?.cancel();
    _keyword.dispose();
    super.dispose();
  }

  // 검색어가 없으면 가게 목록(카테고리·정렬은 서버), 있으면 검색 API
  Future<_SearchView> _fetch() async {
    final api = AppScope.of(context).api;
    final keyword = _keyword.text.trim();
    if (keyword.isEmpty) {
      final stores = await api.getStores(categoryId: _categoryId, sort: _sort, size: 50);
      return _SearchView(stores: stores);
    }
    final result = await api.searchStores(keyword);
    var stores = result.stores;
    // 카테고리로 들어왔으면 그 카테고리 가게만 남김
    final categoryName = _categoryName;
    if (categoryName != null) {
      stores = stores.where((s) => s.categoryName == categoryName).toList();
    }
    // 검색 결과는 서버가 관련도(가게 이름 일치 → 가까운 순)로 줌. 별점순을 골랐으면 여기서 다시 정렬
    if (_sort == 'rating') {
      stores = List.of(stores)..sort((a, b) => b.rating.compareTo(a.rating));
    }
    return _SearchView(stores: stores, matchedMenus: result.matchedMenus, correctedQuery: result.correctedQuery);
  }

  // setState 안에서 Future를 돌려주면 안 돼서 블록으로 (화살표는 대입한 Future를 그대로 돌려줌)
  void _reload() => setState(() {
        _suggestions = [];
        _result = _fetch();
      });

  // 입력이 멈추고 0.25초 뒤에 자동완성 요청 (글자마다 요청하지 않게)
  void _onKeywordChanged(String text) {
    _suggestTimer?.cancel();
    final query = text.trim();
    if (query.isEmpty) {
      setState(() => _suggestions = []);
      return;
    }
    _suggestTimer = Timer(const Duration(milliseconds: 250), () async {
      final seq = ++_suggestSeq;
      try {
        final list = await AppScope.of(context).api.suggest(query);
        if (!mounted || seq != _suggestSeq) return;
        setState(() => _suggestions = list);
      } catch (_) {
        // 자동완성은 실패해도 검색에는 영향 없음
      }
    });
  }

  // 추천어를 누르면 그 단어로 바로 검색
  void _pickSuggestion(String word) {
    _suggestTimer?.cancel();
    _suggestSeq++;
    _keyword.text = word;
    FocusScope.of(context).unfocus();
    _reload();
  }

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
    _suggestTimer?.cancel();
    _suggestSeq++;
    _keyword.clear();
    setState(() {
      _searching = false;
      _suggestions = [];
    });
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
        child: FutureBuilder<_SearchView>(
          future: _result,
          builder: (context, snapshot) {
            final view = snapshot.data;
            final stores = view?.stores;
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
                                hint: categoryName == null ? '가게 이름, 메뉴 (초성도 돼요)' : '$categoryName 가게 이름, 메뉴',
                                controller: _keyword,
                                prefixIcon: Icons.search,
                                onChanged: _onKeywordChanged,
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
                // 자동완성 추천어 (입력 중일 때만)
                if (_searching && _suggestions.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  CardBox(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Column(
                      children: [
                        for (final word in _suggestions)
                          InkWell(
                            onTap: () => _pickSuggestion(word),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                              child: Row(
                                children: [
                                  const Icon(Icons.search, size: 18, color: AppColors.textTertiary),
                                  const SizedBox(width: 10),
                                  Expanded(child: Text(word, style: AppText.body)),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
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
                // 오타를 고쳐서 찾았으면 알려 줌 (예: 치킹 → 치킨)
                if (view?.correctedQuery != null) ...[
                  const SizedBox(height: 12),
                  Text("'${view!.correctedQuery}'(으)로 검색한 결과예요", style: AppText.caption.copyWith(color: AppColors.primary)),
                ],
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
                    // 검색어와 일치한 메뉴
                    if ((view!.matchedMenus[s.storeId] ?? const []).isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
                        child: Text(
                          '메뉴: ${view.matchedMenus[s.storeId]!.join(', ')}',
                          style: AppText.caption.copyWith(color: AppColors.textSecondary),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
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

/// 화면에 보여 줄 결과 (가게 목록 + 검색일 때 일치한 메뉴·고친 검색어)
class _SearchView {
  const _SearchView({required this.stores, this.matchedMenus = const {}, this.correctedQuery});

  final List<Store> stores;
  final Map<int, List<String>> matchedMenus;
  final String? correctedQuery;
}
