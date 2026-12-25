import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/api.dart';
import '../../data/models.dart';
import '../../state/app_scope.dart';
import '../my/consent_dialogs.dart';
import '../my/coupon_box_screen.dart';
import 'coupon_waiting_room.dart';

/// 선착순 쿠폰 이벤트 상세 (홈 배너를 누르면 들어옴, DUDU-41)
/// - 시작 전: 오픈까지 남은 시간 + "오픈 알림 받기" (시작 5분 전·시작할 때 푸시)
/// - 진행 중: 남은 수량 + "쿠폰 받기"
class CouponEventScreen extends StatefulWidget {
  const CouponEventScreen({super.key, required this.event, this.rush = false});

  final CouponEvent event;

  /// 시연 러시로 연 화면: 들어오자마자 "쿠폰 받기"를 누르고, 대기 화면에 서버 실제 숫자를 보여 줌
  final bool rush;

  @override
  State<CouponEventScreen> createState() => _CouponEventScreenState();
}

class _CouponEventScreenState extends State<CouponEventScreen> {
  late CouponEvent _event = widget.event;
  bool _busy = false;
  Timer? _ticker; // 시작 전이면 1초마다 남은 시간 다시 그림
  Timer? _live; // 시연 러시: 내 결과가 나온 뒤에도 남은 수량을 실시간으로 (뒤 사람들이 계속 가져감)
  bool _refreshingAtOpen = false;

  @override
  void initState() {
    super.initState();
    _startTickerIfUpcoming();
    if (widget.rush) {
      // 가상 999명이 몰리는 중에 바로 줄 서기
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _issue();
      });
    }
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _live?.cancel();
    super.dispose();
  }

  void _startTickerIfUpcoming() {
    _ticker?.cancel();
    if (!_event.upcoming) return;
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      final startsAt = _event.startsAt;
      if (startsAt != null && !DateTime.now().isBefore(startsAt)) {
        _ticker?.cancel();
        _reloadAtOpen(); // 시작 시각이 되면 서버에서 다시 받아 "쿠폰 받기"로 바꿈
      } else {
        setState(() {});
      }
    });
  }

  // 서버 기준으로 열렸는지·남은 수량 다시 확인 (기기 시계가 조금 달라도 서버가 기준)
  Future<void> _reloadAtOpen() async {
    if (_refreshingAtOpen) return;
    _refreshingAtOpen = true;
    try {
      final events = await AppScope.of(context).api.getCouponEvents();
      CouponEvent? latest;
      for (final e in events) {
        if (e.eventId == _event.eventId) latest = e;
      }
      if (!mounted || latest == null) return;
      final found = latest; // 람다 안에서는 null 아님이 유지되지 않아서 지역 변수로 받음
      setState(() => _event = found);
      if (found.upcoming) {
        // 서버는 아직 시작 전 → 몇 초 뒤 다시
        Future.delayed(const Duration(seconds: 2), () {
          _refreshingAtOpen = false;
          if (mounted) _reloadAtOpen();
        });
        return;
      }
    } catch (_) {
      // 못 받으면 화면은 그대로, 사용자가 다시 들어오면 갱신됨
    }
    _refreshingAtOpen = false;
  }

  Future<void> _issue() async {
    final event = _event;
    if (_busy || event.issued || event.soldOut || !event.open) return;
    setState(() => _busy = true);
    try {
      final api = AppScope.of(context).api;
      // 1) 서버 대기열에 줄 서기 (서버가 줄 앞에서부터 꺼내 Redis Lua로 판정). 대기열이 꺼진 서버면 바로 발급으로
      CouponQueueStatus? entered;
      try {
        entered = await api.enterCouponQueue(event.eventId);
      } on ApiException catch (e) {
        if (e.code != 'COMMON_NOT_FOUND') rethrow;
      }
      if (!mounted) return;
      // 2) 접속 대기 화면: 대기열이면 내 실제 순서를 계속 받아 보여 주고, 아니면 발급 요청을 바로 보냄
      await CouponWaitingRoom.run(
        context,
        title: event.name,
        queue: entered,
        queuePoll: entered == null ? null : () => api.getCouponQueue(event.eventId),
        task: entered == null ? () => api.issueCoupon(event.eventId) : null,
        rush: widget.rush ? () => api.getDemoRush(event.eventId) : null,
      );
      if (!mounted) return;
      setState(() => _event = event.copyWith(issued: true, remaining: event.remaining - 1));
      if (widget.rush) _startLiveStock(); // 뒤 사람들이 가져가는 남은 수량을 실시간으로
      showToast(context, '쿠폰을 받았어요! 주문할 때 바로 쓸 수 있어요.');
    } on ApiException catch (e) {
      if (!mounted) return;
      // 서버가 알려 준 상태로 화면을 맞춤 (이미 받음 / 소진)
      if (e.code == 'COUPON_ALREADY_ISSUED') {
        setState(() => _event = event.copyWith(issued: true));
      } else if (e.code == 'COUPON_SOLD_OUT') {
        setState(() => _event = event.copyWith(remaining: 0));
      }
      if (widget.rush) _startLiveStock();
      showToast(context, e.message);
    } catch (_) {
      if (mounted) showToast(context, '쿠폰을 받지 못했어요. 잠시 후 다시 시도해 주세요.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  // 시연 러시: 0.5초마다 서버의 남은 수량을 받아 막대·숫자를 줄임 (가상 사용자 판정이 끝나거나 다 나가면 멈춤)
  void _startLiveStock() {
    _live?.cancel();
    final api = AppScope.of(context).api;
    var asking = false;
    _live = Timer.periodic(const Duration(milliseconds: 500), (_) async {
      if (asking || !mounted) return;
      asking = true;
      try {
        final s = await api.getDemoRush(_event.eventId);
        if (!mounted) return;
        final left = s.remaining;
        if (left != null) setState(() => _event = _event.copyWith(remaining: left));
        if (s.done || (left != null && left <= 0)) _live?.cancel();
      } catch (_) {
        // 다음에 다시
      } finally {
        asking = false;
      }
    });
  }

  // 오픈 알림 신청·취소
  Future<void> _toggleNotify({bool retried = false}) async {
    final event = _event;
    if (_busy || !event.upcoming) return;
    final turnOn = !event.notifyRequested;
    var askConsent = false;
    setState(() => _busy = true);
    try {
      final api = AppScope.of(context).api;
      if (turnOn) {
        await api.requestCouponNotify(event.eventId);
      } else {
        await api.cancelCouponNotify(event.eventId);
      }
      if (!mounted) return;
      setState(() => _event = event.copyWith(notifyRequested: turnOn));
      showToast(context, turnOn ? '오픈 5분 전과 오픈할 때 알려 드릴게요.' : '오픈 알림을 취소했어요.');
    } on ApiException catch (e) {
      // 혜택 알림(광고성) 동의를 안 했으면 → 동의 받고 한 번만 다시 신청
      if (e.code == 'COUPON_NOTIFY_CONSENT_REQUIRED' && !retried) {
        askConsent = true;
      } else if (mounted) {
        showToast(context, e.message);
      }
    } catch (_) {
      if (mounted) showToast(context, '잠시 후 다시 시도해 주세요.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    if (askConsent && mounted) {
      final agreed = await requestMarketingConsent(context, reason: '쿠폰 오픈 알림을 받으려면');
      if (agreed && mounted) await _toggleNotify(retried: true);
    }
  }

  void _openCouponBox() {
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => const CouponBoxScreen()));
  }

  @override
  Widget build(BuildContext context) {
    final event = _event;
    final String label;
    final VoidCallback? onPressed;
    final bool secondary;
    final String caption;
    if (event.issued) {
      label = '받은 쿠폰이에요 · 쿠폰함 보기';
      onPressed = _openCouponBox;
      secondary = true;
      caption = '마이 > 쿠폰함에서도 확인할 수 있어요.';
    } else if (event.upcoming) {
      label = event.notifyRequested ? '알림 신청됨 · 취소하기' : '🔔 오픈 알림 받기';
      onPressed = _toggleNotify;
      secondary = event.notifyRequested;
      caption = '오픈 5분 전과 오픈할 때 푸시로 알려 드려요.';
    } else if (event.soldOut) {
      label = '선착순 마감됐어요';
      onPressed = null;
      secondary = false;
      caption = '다음 선착순 쿠폰을 기다려 주세요.';
    } else {
      label = '${won(event.discountAmount)} 쿠폰 받기';
      onPressed = _issue;
      secondary = false;
      caption = '1인 1장 · 선착순이라 빨리 마감될 수 있어요.';
    }

    return Scaffold(
      appBar: const SubAppBar(title: '선착순 쿠폰'),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
        children: [
          _CouponHero(event: event),
          const SizedBox(height: 16),
          if (event.upcoming) _CountdownCard(event: event) else _StockCard(event: event),
          const SizedBox(height: 16),
          _InfoCard(event: event),
        ],
      ),
      bottomNavigationBar: BottomCta(
        caption: caption,
        child: PrimaryButton(
          label: label,
          loading: _busy,
          loadingLabel: '처리 중…',
          secondary: secondary,
          onPressed: onPressed,
        ),
      ),
    );
  }
}

/// "오후 5:00" 또는 날짜가 다르면 "2026.12.18 17:00"
String couponTime(DateTime t) {
  final now = DateTime.now();
  final sameDay = t.year == now.year && t.month == now.month && t.day == now.day;
  return sameDay ? ampmTime(t) : dateTimeDot(t);
}

/// 받을 수 있는 시간 길이 ("10분 한정"). 시작·끝을 모르면 null
String? couponWindowLabel(CouponEvent event) {
  final s = event.startsAt;
  final e = event.endsAt;
  if (s == null || e == null) return null;
  final minutes = e.difference(s).inMinutes;
  if (minutes <= 0 || minutes > 180) return null; // 3시간 넘는 이벤트는 "한정" 표시 안 함
  return '$minutes분 한정';
}

// 쿠폰 모양 큰 카드: 할인 금액이 가장 크게
class _CouponHero extends StatelessWidget {
  const _CouponHero({required this.event});

  final CouponEvent event;

  @override
  Widget build(BuildContext context) {
    final dimmed = event.soldOut && !event.issued && !event.upcoming;
    final window = couponWindowLabel(event);
    final badge = event.upcoming && event.startsAt != null
        ? '${couponTime(event.startsAt!)} 오픈${window == null ? '' : ' · $window'}'
        : '선착순 ${comma(event.totalQuantity)}장';
    return Container(
      padding: const EdgeInsets.fromLTRB(22, 22, 22, 24),
      decoration: BoxDecoration(
        color: dimmed ? AppColors.textSecondary : AppColors.textPrimary,
        borderRadius: BorderRadius.circular(22),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Flexible(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(color: AppColors.primary, borderRadius: BorderRadius.circular(999)),
                  child: Text(badge,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.small.copyWith(color: Colors.white, fontWeight: FontWeight.w700)),
                ),
              ),
              const SizedBox(width: 8),
              Text(event.upcoming ? '⏰' : '🎟️', style: const TextStyle(fontSize: 28)),
            ],
          ),
          const SizedBox(height: 16),
          Text(event.name, style: AppText.body.copyWith(color: Colors.white70)),
          const SizedBox(height: 4),
          Text(
            '${won(event.discountAmount)} 할인',
            style: AppText.headline.copyWith(color: AppColors.primarySoft, fontSize: 32, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 6),
          Text('${won(event.minOrderAmount)} 이상 주문 시 사용 · 선착순 ${comma(event.totalQuantity)}장',
              style: AppText.caption.copyWith(color: AppColors.textTertiary)),
        ],
      ),
    );
  }
}

// 시작 전: 오픈까지 남은 시간
class _CountdownCard extends StatelessWidget {
  const _CountdownCard({required this.event});

  final CouponEvent event;

  @override
  Widget build(BuildContext context) {
    final startsAt = event.startsAt!;
    var left = startsAt.difference(DateTime.now());
    if (left.isNegative) left = Duration.zero;
    final h = left.inHours;
    final m = left.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = left.inSeconds.remainder(60).toString().padLeft(2, '0');
    final clock = h > 0 ? '$h:$m:$s' : '$m:$s';
    return CardBox(
      child: Column(
        children: [
          Text('오픈까지', style: AppText.caption),
          const SizedBox(height: 4),
          Text(clock,
              style: AppText.headline.copyWith(
                  fontSize: 34, fontWeight: FontWeight.w800, color: AppColors.primary)),
          const SizedBox(height: 4),
          Text('${couponTime(startsAt)}에 열려요', style: AppText.small),
          if (event.notifyRequested) ...[
            const SizedBox(height: 10),
            const StatusBadge.success('🔔 오픈 알림 신청됨'),
          ],
        ],
      ),
    );
  }
}

// 진행 중: 남은 수량 막대
class _StockCard extends StatelessWidget {
  const _StockCard({required this.event});

  final CouponEvent event;

  @override
  Widget build(BuildContext context) {
    final total = event.totalQuantity <= 0 ? 1 : event.totalQuantity;
    final remaining = event.remaining.clamp(0, total);
    final ratio = remaining / total;
    final String status;
    if (event.issued) {
      status = '이미 받은 쿠폰이에요';
    } else if (event.soldOut) {
      status = '모두 소진됐어요';
    } else {
      status = '${comma(remaining)}장 남았어요';
    }
    return CardBox(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: Text('남은 수량', style: AppText.bodyBold)),
              Text(status,
                  style: AppText.bodyBold.copyWith(color: event.soldOut ? AppColors.danger : AppColors.primary)),
            ],
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              value: ratio,
              minHeight: 10,
              backgroundColor: AppColors.section,
              color: event.soldOut ? AppColors.textTertiary : AppColors.primary,
            ),
          ),
          const SizedBox(height: 8),
          Text('총 ${comma(event.totalQuantity)}장 중 ${comma(remaining)}장', style: AppText.small),
        ],
      ),
    );
  }
}

// 사용 조건 안내 (서버 규칙과 같음: 1인 1장, 주문 1건에 1장, 메뉴 금액만 할인, 취소·거절 시 돌려받음)
class _InfoCard extends StatelessWidget {
  const _InfoCard({required this.event});

  final CouponEvent event;

  @override
  Widget build(BuildContext context) {
    final s = event.startsAt;
    final e = event.endsAt;
    final String? period = (s != null && e != null)
        ? '${couponTime(s)} ~ ${couponTime(e)}'
        : (e != null ? '${couponTime(e)}까지' : null);
    return CardBox(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('쿠폰 안내', style: AppText.bodyBold),
          const SizedBox(height: 12),
          _InfoRow(title: '할인 금액', value: won(event.discountAmount)),
          _InfoRow(title: '최소 주문 금액', value: '메뉴 ${won(event.minOrderAmount)} 이상'),
          if (period != null) _InfoRow(title: '받을 수 있는 시간', value: period),
          _InfoRow(title: '사용 기한', value: '받은 뒤 쿠폰함에서 확인'),
          const SizedBox(height: 8),
          const Divider(height: 20),
          for (final note in const [
            '한 사람당 1장만 받을 수 있어요.',
            '주문 1건에 쿠폰 1장만 쓸 수 있어요.',
            '할인은 메뉴 금액에만 적용돼요. (배달팁 제외)',
            '타임딜 반값과는 같이 쓸 수 없어요.',
            '주문이 취소·거절되면 쿠폰을 돌려드려요.',
          ])
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text('· $note', style: AppText.small),
            ),
        ],
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.title, required this.value});

  final String title;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          SizedBox(width: 110, child: Text(title, style: AppText.caption)),
          Expanded(child: Text(value, style: AppText.body)),
        ],
      ),
    );
  }
}
