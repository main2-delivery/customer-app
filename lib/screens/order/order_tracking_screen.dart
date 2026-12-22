import 'package:flutter/foundation.dart' show ValueListenable, kIsWeb;
import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/api.dart';
import '../../data/map_config.dart';
import '../../data/models.dart';
import '../../state/app_scope.dart';
import '../../state/app_state.dart';
import '../common/fake_map.dart';
import '../review/review_write_screen.dart';
import 'order_cancel_done_screen.dart';
import 'order_detail_screen.dart';
import 'tracking_kakao_map.dart';

/// 띱 배달 로봇 그림 (이모지는 웹·기기마다 다르게 보이거나 안 떠서 그림 파일로)
const _robotImage = 'assets/images/robot/robot.png';

/// USR-07 주문 추적 (결제완료 · 주문접수 · 조리중 · 배달중 · 로봇도착 · 배달완료, 접힘/펼침)
/// USR-09_주문취소_확인모달
///
/// 지금은 AppState가 몇 초마다 상태를 바꿔 주는 시뮬레이션.
/// 백엔드 연동 시 GET /tracking 으로 현재 상태를 받고, /stream (SSE) 이벤트로 갱신한다. (DUDU-35, 48)
class OrderTrackingScreen extends StatefulWidget {
  const OrderTrackingScreen({super.key, required this.orderId});

  final int orderId;

  @override
  State<OrderTrackingScreen> createState() => _OrderTrackingScreenState();
}

class _OrderTrackingScreenState extends State<OrderTrackingScreen> {
  late final AppState _app;
  bool _started = false;
  TrackingPoints? _points; // 가게·집 좌표 + 배달 단계·배정 로봇 (DUDU-81)
  late final ValueNotifier<TrackingRobot?> _liveRobot; // SSE robot-location (1초마다, 마커·로봇 카드만 갱신)
  OrderStatus? _loadedStatus; // 추적 정보를 마지막으로 받은 주문 상태

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _app = AppScope.of(context).app;
      _liveRobot = _app.liveRobot(widget.orderId); // 구독 전에 받을 자리부터 만듦
      _liveRobot.addListener(_onLiveRobot);
      _app.addListener(_onAppChanged);
      _app.startTracking(widget.orderId); // 화면에 들어오면 구독
      _started = true;
      _loadPoints(); // 로봇 정보는 지도 키가 없어도 시트에 보여 줌
    }
  }

  // 주문 상태가 바뀌면(배달 출발·완료 등) 추적 정보를 한 번 다시 받음
  void _onAppChanged() {
    final status = _app.orderById(widget.orderId)?.status;
    if (status != null && status != _loadedStatus) {
      _loadedStatus = status;
      _loadPoints();
    }
  }

  // 로봇 배정은 주문 상태가 COOKED 그대로라, 첫 위치가 오면 배달 단계·로봇 이름을 받으려고 한 번 다시 받음
  // (그 뒤로는 1초마다 오는 위치로 마커·로봇 카드만 갱신, 화면 전체는 다시 안 그림)
  // 로봇 단계가 바뀌면(가게로 → 집으로) 그 단계 경로를 받으려고 한 번 더 (단계마다 한 번만)
  void _onLiveRobot() {
    final live = _liveRobot.value;
    if (live == null) return;
    if (_points?.robot == null) {
      _loadPoints();
    } else if (live.phase != 'ARRIVED' && live.phase != _points?.routePhase && live.phase != _routeAskedFor) {
      _routeAskedFor = live.phase;
      _loadPoints();
    }
  }

  String? _routeAskedFor;
  final ValueNotifier<int> _recenter = ValueNotifier(0); // ◎ 버튼 → 지도 카메라 다시 맞춤

  void _showMapLog() {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('지도 기록', style: AppText.subtitle),
        content: SizedBox(
          width: double.maxFinite,
          child: ValueListenableBuilder<List<String>>(
            valueListenable: trackingMapLog,
            builder: (context, lines, _) => SingleChildScrollView(
              child: SelectableText(
                [
                  '추적 정보: 배달=${_points?.deliveryStatus} 로봇=${_points?.robot?.name}/${_points?.robot?.phase} '
                      '경로=${_points?.routePhase}/${_points?.route.length ?? 0}점',
                  '실시간 로봇: ${_liveRobot.value == null ? '아직 없음' : '${_liveRobot.value!.phase} ${_liveRobot.value!.remainingSeconds}초'}',
                  '지도 준비: ${MapConfig.ready}',
                  '',
                  ...lines,
                ].join('\n'),
                style: AppText.small,
              ),
            ),
          ),
        ),
        actions: [TextButton(onPressed: () => Navigator.of(dialogContext).pop(), child: const Text('닫기'))],
      ),
    );
  } // 경로를 다시 받아 본 단계 (서버에 경로가 없어도 계속 요청하지 않게)

  bool _loadingPoints = false; // 1초마다 오는 위치 때문에 같은 요청이 겹치지 않게

  Future<void> _loadPoints() async {
    if (!mounted || _loadingPoints) return;
    _loadingPoints = true;
    final api = AppScope.of(context).api;
    try {
      final points = await api.getTrackingPoints(widget.orderId);
      if (mounted) setState(() => _points = points);
    } catch (e) {
      debugPrint('[OrderTracking] 지도 좌표를 못 받아서 가짜 지도로 보여 줌: $e');
    } finally {
      _loadingPoints = false;
    }
  }

  @override
  void dispose() {
    _liveRobot.removeListener(_onLiveRobot);
    _app.removeListener(_onAppChanged);
    _app.stopTracking(widget.orderId); // 화면을 나가면 연결 정리 (로봇 위치 자리도 정리)
    super.dispose();
  }

  Future<void> _cancel(Order order) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => Dialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 28),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('주문을 취소할까요?', style: AppText.title),
              const SizedBox(height: 12),
              Text('결제 금액은 자동으로 환불돼요.\n취소 후에는 되돌릴 수 없어요.', style: AppText.caption),
              const SizedBox(height: 28),
              Row(
                children: [
                  Expanded(
                    child: PrimaryButton(
                      label: '돌아가기',
                      secondary: true,
                      onPressed: () => Navigator.of(dialogContext).pop(false),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: PrimaryButton(label: '주문 취소', onPressed: () => Navigator.of(dialogContext).pop(true)),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    if (ok != true || !mounted) return;
    try {
      final canceled = await _app.cancelOrder(order.orderId);
      if (!mounted) return;
      Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => OrderCancelDoneScreen(order: canceled)));
    } on ApiException catch (e) {
      // 그사이 점주가 접수했으면 409 → 안내만
      if (mounted) showToast(context, e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _app,
      builder: (context, _) {
        final order = _app.orderById(widget.orderId);
        if (order == null) {
          return const Scaffold(body: Center(child: CircularProgressIndicator()));
        }
        return Scaffold(
          body: Stack(
            children: [
              Positioned.fill(child: _map(context, order)),
              // 상단 버튼
              SafeArea(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          _CircleButton(icon: Icons.arrow_back_ios_new, onTap: () => Navigator.of(context).maybePop()),
                          const Spacer(),
                          // 누르면 가게·집·로봇이 다 보이게 다시 맞춤, 길게 누르면 지도 기록 (APK 원인 확인용)
                          _CircleButton(
                            icon: Icons.my_location,
                            onTap: () => _recenter.value++,
                            onLongPress: _showMapLog,
                          ),
                        ],
                      ),
                      if (order.status == OrderStatus.cooked && (_points?.robotToStore ?? false)) ...[
                        const SizedBox(height: 10),
                        CardBox(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                          child: Row(
                            children: [
                              Image.asset(_robotImage, width: 26, height: 26),
                              const SizedBox(width: 10),
                              Expanded(child: Text('${_points!.robot!.name} 로봇이 음식을 가지러 가게로 가고 있어요',
                                  style: AppText.caption.copyWith(color: AppColors.textPrimary))),
                            ],
                          ),
                        ),
                      ],
                      if (order.status == OrderStatus.delivering) ...[
                        const SizedBox(height: 10),
                        CardBox(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                          child: Row(
                            children: [
                              Image.asset(_robotImage, width: 26, height: 26),
                              const SizedBox(width: 10),
                              Expanded(child: Text('로봇이 음식을 싣고 출발했어요', style: AppText.caption.copyWith(
                                  color: AppColors.textPrimary))),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              DraggableScrollableSheet(
                initialChildSize: 0.45,
                minChildSize: 0.4,
                maxChildSize: 0.8,
                snap: true,
                builder: (context, controller) => _TrackingSheet(
                  order: order,
                  tracking: _points,
                  liveRobot: _liveRobot,
                  controller: controller,
                  onCancel: () => _cancel(order),
                  onPickup: () => _app.completePickup(order.orderId),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  // 키·좌표가 있으면 실제 카카오맵, 없으면 기존 가짜 지도
  Widget _map(BuildContext context, Order order) {
    final points = _points;
    if (points == null || !MapConfig.ready) return _TrackingMap(order: order);
    // 웹에서는 지도 위에 겹친 버튼의 터치가 지도로 먹힐 수 있어서,
    // 위쪽 버튼 줄과 아래 시트 자리는 비우고 그 사이에만 지도를 둠
    final media = MediaQuery.of(context);
    final top = media.padding.top + 60;
    final bottom = media.size.height * 0.45; // 시트 처음 높이 (initialChildSize)
    if (!kIsWeb) {
      // 앱은 지도를 화면 꽉 채우고(빈 바탕이 안 보이게), 카메라만 버튼·시트 사이에 맞춤
      return TrackingKakaoMap(
        points: points,
        storeName: order.storeName,
        liveRobot: _liveRobot,
        topCover: top,
        bottomCover: bottom,
        recenter: _recenter,
      );
    }
    return Padding(
      padding: EdgeInsets.only(top: top, bottom: bottom),
      child: TrackingKakaoMap(points: points, storeName: order.storeName, liveRobot: _liveRobot, recenter: _recenter),
    );
  }
}

class _CircleButton extends StatelessWidget {
  const _CircleButton({required this.icon, required this.onTap, this.onLongPress});

  final IconData icon;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      shape: const CircleBorder(),
      elevation: 2,
      shadowColor: const Color(0x33191F28),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        onLongPress: onLongPress,
        child: Padding(padding: const EdgeInsets.all(10), child: Icon(icon, size: 18)),
      ),
    );
  }
}

class _TrackingMap extends StatelessWidget {
  const _TrackingMap({required this.order});

  final Order order;

  static const _store = Alignment(-0.45, -0.55);
  static const _corner = Alignment(0.45, -0.1);
  static const _home = Alignment(0.45, 0.05);

  @override
  Widget build(BuildContext context) {
    final status = order.status;
    final robotPosition = switch (status) {
      OrderStatus.delivering => const Alignment(0.1, -0.12),
      OrderStatus.arrived || OrderStatus.delivered => const Alignment(0.3, 0.0),
      _ => const Alignment(-0.1, -0.45),
    };
    final showRobot = status == OrderStatus.cooking ||
        status == OrderStatus.delivering ||
        status == OrderStatus.arrived ||
        status == OrderStatus.delivered;

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).size.height * 0.35),
      child: FakeMap(
        route: const [_store, Alignment(-0.45, -0.1), _corner, _home],
        routeDashed: status == OrderStatus.delivering || status == OrderStatus.delivered,
        markers: [
          MapMarker(
            position: _store,
            child: _Pin(
              label: order.storeName,
              child: _Glow(
                active: status == OrderStatus.pending || status == OrderStatus.accepted,
                child: CircleAvatar(
                  radius: 24,
                  backgroundColor: Colors.white,
                  child: Text(order.storeEmoji, style: const TextStyle(fontSize: 22)),
                ),
              ),
            ),
          ),
          MapMarker(
            position: _home,
            child: _Pin(
              label: '우리 집',
              child: const CircleAvatar(
                radius: 18,
                backgroundColor: AppColors.primary,
                child: Icon(Icons.home_outlined, color: Colors.white, size: 20),
              ),
            ),
          ),
          if (showRobot)
            MapMarker(
              position: robotPosition,
              child: _Glow(
                active: status == OrderStatus.delivering || status == OrderStatus.arrived,
                child: status == OrderStatus.delivered
                    ? const CircleAvatar(
                        radius: 26,
                        backgroundColor: Colors.white,
                        child: Icon(Icons.check, color: AppColors.success, size: 28),
                      )
                    : CircleAvatar(
                        radius: 22,
                        backgroundColor: Colors.white,
                        child: Image.asset(_robotImage, width: 30, height: 30),
                      ),
              ),
            ),
        ],
      ),
    );
  }
}

class _Pin extends StatelessWidget {
  const _Pin({required this.label, required this.child});

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        child,
        const SizedBox(height: 4),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(999),
            boxShadow: cardShadow,
          ),
          child: Text(label, style: AppText.small.copyWith(color: AppColors.textPrimary, fontWeight: FontWeight.w600)),
        ),
      ],
    );
  }
}

class _Glow extends StatelessWidget {
  const _Glow({required this.active, required this.child});

  final bool active;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!active) return child;
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: AppColors.primary.withValues(alpha: 0.15),
      ),
      child: child,
    );
  }
}

class _TrackingSheet extends StatelessWidget {
  const _TrackingSheet({
    required this.order,
    required this.tracking,
    required this.liveRobot,
    required this.controller,
    required this.onCancel,
    required this.onPickup,
  });

  final Order order;
  final TrackingPoints? tracking; // 배달 단계·배정 로봇 (없으면 주문 상태로만 표시)
  final ValueListenable<TrackingRobot?> liveRobot; // 1초마다 오는 실시간 위치
  final ScrollController controller;
  final VoidCallback onCancel;
  final VoidCallback onPickup;

  TrackingRobot? get _robot => tracking?.robot;

  // 로봇 카드 문구. 실시간 위치(남은 시간)가 있으면 그걸, 없으면 처음 받은 남은 거리
  String _robotStatusText(TrackingRobot? live) {
    final toStore = (live?.phase ?? _robot?.phase) == 'TO_STORE';
    final seconds = live?.remainingSeconds;
    if (seconds != null) {
      // 시연은 20배속이라 남은 시간이 1분 안쪽인 경우가 많아 초 단위로도 보여 줌 (EWMA 보정이 반영된 값)
      final arrive = seconds <= 0
          ? '곧 도착해요'
          : seconds < 60
              ? '도착까지 약 $seconds초'
              : '도착까지 약 ${(seconds / 60).ceil()}분';
      return toStore ? '가게로 가는 중 · $arrive' : arrive;
    }
    final meters = _robot?.remainingMeters ?? order.remainingMeters;
    if (meters == null) return toStore ? '가게로 가는 중' : '배달 중';
    return toStore ? '가게까지 ${distance(meters)}' : '남은 거리 ${distance(meters)}';
  }

  (String, String?) get _headline {
    final ready = order.estimatedReadyAt == null ? null : ampmTime(order.estimatedReadyAt!);
    return switch (order.status) {
      OrderStatus.pending => ('가게에서 주문을 확인하고 있어요', '주문 확인 후 도착 시간을 알려드릴게요'),
      OrderStatus.accepted => ('주문이 접수되었어요', ready == null ? null : '조리 완료 예정 $ready'),
      OrderStatus.cooking => ('맛있게 조리하고 있어요', ready == null ? null : '조리 완료 예정 $ready'),
      OrderStatus.cooked => switch (_robot) {
          // 로봇 배정됨 (주문 상태는 COOKED 그대로, 배달 단계 ASSIGNED)
          final robot? => (
              '로봇이 가게로 가고 있어요',
              robot.remainingMeters == null
                  ? '${robot.name} · 음식을 싣고 바로 출발해요'
                  : '${robot.name} · 가게까지 ${distance(robot.remainingMeters!)}',
            ),
          null when tracking?.waitingRobot ?? false => ('조리가 끝났어요', '가까운 로봇을 배정하고 있어요'),
          null => ('조리가 끝났어요', '곧 로봇이 음식을 싣고 출발해요'),
        },
      OrderStatus.delivering => ('로봇이 음식을 싣고 출발했어요', null),
      OrderStatus.arrived => ('로봇이 문 앞에 도착했어요!', '5분 안에 음식을 꺼내주세요'),
      OrderStatus.delivered => ('맛있게 드세요 🍽️', '따뜻한 한 끼, 띱과 함께'),
      OrderStatus.canceled => ('주문이 취소되었어요', '결제 금액은 자동으로 환불돼요'),
      OrderStatus.rejected => (
          '가게 사정으로 주문이 취소되었어요',
          order.cancelReason == null ? '결제 금액은 자동으로 환불돼요' : '사유: ${order.cancelReason} · 결제 금액은 자동으로 환불돼요',
        ),
    };
  }

  @override
  Widget build(BuildContext context) {
    final (title, subtitle) = _headline;
    final status = order.status;
    return Container(
      decoration: const BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        boxShadow: [BoxShadow(color: Color(0x14191F28), blurRadius: 20, offset: Offset(0, -4))],
      ),
      child: ListView(
        controller: controller,
        padding: const EdgeInsets.fromLTRB(20, 10, 20, 24),
        children: [
          Center(
            child: Container(
              width: 36,
              height: 4,
              decoration: BoxDecoration(color: AppColors.border, borderRadius: BorderRadius.circular(2)),
            ),
          ),
          const SizedBox(height: 20),
          Text(title, style: AppText.title.copyWith(fontSize: 22, fontWeight: FontWeight.w800)),
          const SizedBox(height: 6),
          if (status == OrderStatus.delivering && order.estimatedArrivalAt != null)
            Text('${ampmTime(order.estimatedArrivalAt!)} 도착 예정',
                style: AppText.headline.copyWith(color: AppColors.primary))
          else if (subtitle != null)
            Text(subtitle, style: AppText.body.copyWith(color: AppColors.textSecondary)),
          const SizedBox(height: 24),
          if (!status.isCanceledLike) _StepIndicator(step: status.step, done: status == OrderStatus.delivered),
          const SizedBox(height: 20),
          if (status == OrderStatus.delivering || (status == OrderStatus.cooked && _robot != null)) ...[
            SectionBox(
              color: AppColors.primaryLight,
              child: Row(
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    alignment: Alignment.center,
                    decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                    child: Image.asset(_robotImage, width: 36, height: 36),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(_robot?.name ?? order.robotName,
                            style: AppText.caption.copyWith(color: AppColors.textSecondary, fontWeight: FontWeight.w600)),
                        const SizedBox(height: 2),
                        // 1초마다 이 한 줄만 다시 그림. 남은 시간은 제목만큼 크게, 숫자는 주황
                        ValueListenableBuilder<TrackingRobot?>(
                          valueListenable: liveRobot,
                          builder: (context, live, _) => _BigStatusText(_robotStatusText(live)),
                        ),
                      ],
                    ),
                  ),
                  const Icon(Icons.battery_5_bar, color: AppColors.success),
                ],
              ),
            ),
            const SizedBox(height: 12),
          ],
          if (status != OrderStatus.delivered) ...[
            SectionBox(
              color: AppColors.section,
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(order.storeName, style: AppText.subtitle.copyWith(fontWeight: FontWeight.w700)),
                        const SizedBox(height: 4),
                        Text('${order.itemSummary}  ·  ${won(order.totalPrice)}', style: AppText.caption),
                      ],
                    ),
                  ),
                  Material(
                    color: Colors.white,
                    shape: const CircleBorder(),
                    child: IconButton(
                      icon: const Icon(Icons.call_outlined, size: 20),
                      onPressed: () => showToast(context, '가게 전화 ${order.storePhone}'),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
          ],
          // 시트를 올리면 보이는 영역 (펼침)
          if (status != OrderStatus.delivered) ...[
            SectionBox(
              color: AppColors.section,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('배달 주소', style: AppText.caption),
                  const SizedBox(height: 6),
                  Text('${order.deliveryAddress} · ${order.deliveryAddressDetail}', style: AppText.body),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(child: Text('주문번호 ${order.orderNo}', style: AppText.caption)),
                TextButton(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => OrderDetailScreen(orderId: order.orderId)),
                  ),
                  child: Text('주문 상세 보기 ›', style: AppText.caption.copyWith(color: AppColors.textPrimary, fontWeight: FontWeight.w600)),
                ),
              ],
            ),
          ],
          const SizedBox(height: 12),
          if (status == OrderStatus.arrived) ...[
            PrimaryButton(label: '보관함 열기', onPressed: onPickup),
            const SizedBox(height: 10),
            Text('5분 안에 음식을 꺼내주세요', style: AppText.caption, textAlign: TextAlign.center),
          ],
          if (status == OrderStatus.delivered)
            Row(
              children: [
                Expanded(
                  child: PrimaryButton(
                    label: AppScope.of(context).app.hasReview(order) ? '리뷰 작성 완료' : '리뷰 쓰기',
                    onPressed: AppScope.of(context).app.hasReview(order)
                        ? null
                        : () => Navigator.of(context).push(
                              MaterialPageRoute(builder: (_) => ReviewWriteScreen(order: order)),
                            ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: PrimaryButton(
                    label: '주문 상세',
                    secondary: true,
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => OrderDetailScreen(orderId: order.orderId)),
                    ),
                  ),
                ),
              ],
            ),
          // 접수 전에만 취소 가능 (접수 후에는 버튼 숨김)
          if (status.isCancelable)
            Center(
              child: TextButton(
                onPressed: onCancel,
                child: Text('주문 취소', style: AppText.caption),
              ),
            ),
        ],
      ),
    );
  }
}

/// 접수 대기 · 조리 중 · 조리 완료 · 배달 중 · 도착 5단계 ('접수' 단계는 뺌)
class _StepIndicator extends StatelessWidget {
  const _StepIndicator({required this.step, required this.done});

  final int step;
  final bool done;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        SizedBox(
          height: 18,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final width = constraints.maxWidth;
              final segment = width / (orderSteps.length - 1);
              return Stack(
                alignment: Alignment.centerLeft,
                children: [
                  Container(height: 4, decoration: BoxDecoration(color: AppColors.border, borderRadius: BorderRadius.circular(2))),
                  Container(height: 4, width: segment * step, decoration: BoxDecoration(color: AppColors.primary, borderRadius: BorderRadius.circular(2))),
                  for (var i = 0; i < orderSteps.length; i++)
                    Positioned(
                      left: (segment * i - (i == step ? 9 : 5)).clamp(0, width - 18).toDouble(),
                      child: Container(
                        width: i == step ? 18 : 10,
                        height: i == step ? 18 : 10,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: i <= step ? AppColors.primary : AppColors.border,
                          border: i == step && !done
                              ? Border.all(color: AppColors.primary.withValues(alpha: 0.25), width: 3)
                              : null,
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ),
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            for (var i = 0; i < orderSteps.length; i++)
              Text(
                orderSteps[i],
                style: AppText.small.copyWith(
                  color: i <= step ? AppColors.primary : AppColors.textTertiary,
                  fontWeight: i == step ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
          ],
        ),
      ],
    );
  }
}

/// 로봇 카드의 남은 시간 ("도착까지 약 22초"): 제목 크기, 숫자만 주황색
class _BigStatusText extends StatelessWidget {
  const _BigStatusText(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final style = AppText.title.copyWith(fontSize: 21, fontWeight: FontWeight.w800, height: 1.25);
    final spans = <TextSpan>[];
    text.splitMapJoin(
      RegExp(r'[0-9.,]+(초|분|m|km)?'),
      onMatch: (m) {
        spans.add(TextSpan(text: m[0], style: const TextStyle(color: AppColors.primary)));
        return '';
      },
      onNonMatch: (t) {
        spans.add(TextSpan(text: t));
        return '';
      },
    );
    return Text.rich(TextSpan(children: spans), style: style, maxLines: 2);
  }
}
