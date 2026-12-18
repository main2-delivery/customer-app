import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';
import '../../state/app_scope.dart';
import '../../state/push_target.dart';

/// 알림센터 (DUDU-93)
///
/// - 주문 상태가 바뀔 때 서버가 남긴 알림을 최신순으로 보여 줌 (아래로 내리면 다음 20개)
/// - 안 읽은 알림은 주황 점 + 굵은 제목
/// - 누르면 읽음 처리하고 종류에 맞는 화면으로 이동 (주문 추적·리뷰·쿠폰·타임딜)
class NotificationScreen extends StatefulWidget {
  const NotificationScreen({super.key});

  @override
  State<NotificationScreen> createState() => _NotificationScreenState();
}

class _NotificationScreenState extends State<NotificationScreen> {
  final List<AppNotification> _items = [];
  int _page = 0;
  bool _hasNext = true;
  bool _loading = false;
  Object? _error;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      _loadMore();
    }
  }

  // 당겨서 새로고침: 처음부터 다시
  Future<void> _refresh() async {
    _items.clear();
    _page = 0;
    _hasNext = true;
    _error = null;
    await _loadMore();
  }

  Future<void> _loadMore() async {
    if (_loading || !_hasNext) return;
    final api = AppScope.of(context).api;
    setState(() => _loading = true);
    try {
      final result = await api.getNotifications(page: _page);
      if (!mounted) return;
      setState(() {
        _items.addAll(result.items);
        _page++;
        _hasNext = result.hasNext;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e;
        _loading = false;
      });
    }
  }

  // 목록 끝에 가까워지면 다음 페이지
  bool _onScroll(ScrollNotification n) {
    if (n.metrics.extentAfter < 400) _loadMore();
    return false;
  }

  // 누르면: 안 읽었으면 읽음 처리(실패해도 이동은 함) → 주문 추적 화면
  Future<void> _open(AppNotification item) async {
    if (!item.read) {
      final index = _items.indexOf(item);
      setState(() => _items[index] = item.copyWith(read: true));
      try {
        await AppScope.of(context).api.markNotificationRead(item.notificationId);
      } catch (_) {
        // 읽음 표시는 다음에 목록을 받을 때 서버 값으로 다시 맞춰짐
      }
    }
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    await openPushTarget(
      Navigator.of(context),
      AppScope.of(context).api,
      PushTarget(item.type, item.target),
      onMessage: (message) => messenger.showSnackBar(SnackBar(content: Text(message))),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: const SubAppBar(title: '알림'),
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: NotificationListener<ScrollNotification>(
          onNotification: _onScroll,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
            children: [
              if (_items.isEmpty && _error != null)
                EmptyView(
                  emoji: '⚠️',
                  message: '알림을 불러오지 못했어요.',
                  action: TextButton(onPressed: _refresh, child: const Text('다시 시도')),
                )
              else if (_items.isEmpty && _loading)
                const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator()))
              else if (_items.isEmpty)
                const EmptyView(emoji: '🔔', message: '아직 받은 알림이 없어요.\n주문하면 진행 상황을 알려드릴게요.')
              else ...[
                for (final item in _items) _NotificationTile(item: item, onTap: () => _open(item)),
                if (_loading)
                  const Padding(padding: EdgeInsets.all(16), child: Center(child: CircularProgressIndicator())),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _NotificationTile extends StatelessWidget {
  const _NotificationTile({required this.item, required this.onTap});

  final AppNotification item;
  final VoidCallback onTap;

  // 종류·주문 상태별 아이콘
  String get _emoji {
    switch (item.type) {
      case 'REVIEW':
        return '✍️';
      case 'COUPON':
        return '🎟️';
      case 'TIMEDEAL':
        return '⏰';
    }
    switch (item.status) {
      case 'ACCEPTED':
        return '🧾';
      case 'REJECTED':
        return '🙏';
      case 'COOKED':
        return '🍳';
      case 'DELIVERING':
        return '🛵';
      case 'DELIVERED':
        return '📦';
      default:
        return '🔔';
    }
  }

  @override
  Widget build(BuildContext context) {
    final unread = !item.read;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppColors.background,
          borderRadius: BorderRadius.circular(18),
          boxShadow: cardShadow,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 44,
              height: 44,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: unread ? AppColors.primaryLight : AppColors.section,
                shape: BoxShape.circle,
              ),
              child: Text(_emoji, style: const TextStyle(fontSize: 22)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.title,
                    style: unread ? AppText.bodyBold : AppText.body.copyWith(color: AppColors.textSecondary),
                  ),
                  const SizedBox(height: 4),
                  Text(item.body, style: AppText.caption),
                  const SizedBox(height: 6),
                  Text(timeAgo(item.createdAt), style: AppText.small.copyWith(color: AppColors.textTertiary)),
                ],
              ),
            ),
            if (unread)
              Container(
                width: 8,
                height: 8,
                margin: const EdgeInsets.only(top: 6, left: 8),
                decoration: const BoxDecoration(color: AppColors.primary, shape: BoxShape.circle),
              ),
          ],
        ),
      ),
    );
  }
}
