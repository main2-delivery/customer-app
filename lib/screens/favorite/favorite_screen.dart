import 'package:material_ui/material_ui.dart';

import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/mock_data.dart';
import '../../state/app_scope.dart';
import '../store/store_card.dart';

/// USR-03_찜한가게
class FavoriteScreen extends StatelessWidget {
  const FavoriteScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context).app;
    return Scaffold(
      body: SafeArea(
        child: ListenableBuilder(
          listenable: app,
          builder: (context, _) {
            final stores = MockData.stores.where((s) => app.isFavorite(s.storeId)).toList();
            return ListView(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
              children: [
                const Text('찜한 가게', style: AppText.title),
                const SizedBox(height: 8),
                Text('또 먹고 싶은 나의 맛집', style: AppText.caption),
                const SizedBox(height: 20),
                if (stores.isEmpty)
                  const EmptyView(emoji: '🤍', message: '아직 찜한 가게가 없어요.\n하트를 눌러 맛집을 모아보세요.')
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
