import 'package:material_ui/material_ui.dart';

import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';
import '../../state/app_scope.dart';
import '../store/store_card.dart';

/// USR-03_주변가게검색_결과
class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key, this.initialCategoryId});

  final int? initialCategoryId;

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  late final _keyword = TextEditingController(text: _initialKeyword());
  String _sort = 'distance';
  Future<List<Store>>? _stores;

  String _initialKeyword() {
    final id = widget.initialCategoryId;
    if (id == null) return '';
    for (final c in AppScope.of(context).app.categories) {
      if (c.categoryId == id) return c.name;
    }
    return '';
  }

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

  Future<List<Store>> _fetch() => AppScope.of(context).api.getStores(keyword: _keyword.text, sort: _sort);

  void _reload() => setState(() => _stores = _fetch());

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: FutureBuilder<List<Store>>(
          future: _stores,
          builder: (context, snapshot) {
            final stores = snapshot.data;
            return ListView(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
              children: [
                const Text('주변 맛집', style: AppText.title),
                const SizedBox(height: 16),
                AppInput(
                  hint: '가게 이름, 메뉴, 카테고리',
                  controller: _keyword,
                  prefixIcon: Icons.search,
                  onSubmitted: (_) => _reload(),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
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
                    if (stores != null) Text('내 주변 가게 ${stores.length}곳', style: AppText.caption),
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
                  const EmptyView(emoji: '🔍', message: '검색 결과가 없어요.\n다른 키워드로 찾아보세요.')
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
