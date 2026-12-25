import 'dart:async';
import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/api.dart';
import '../../data/models.dart';

/// 선착순 쿠폰 접속 대기 화면 (올리브영·티켓팅 대기열 스타일)
/// - 대기열 모드([queue] 있음): 서버 Redis 줄에 선 상태. "나의 대기 순서"·"현재 대기 인원"은 서버 실제 값,
///   서버가 줄 앞에서부터 꺼내 처리하면 결과(받음/마감)가 옴
/// - 바로 발급 모드([task]): 서버 대기열이 꺼져 있을 때. 대기 순서는 연출이고 판정은 [task](발급 API)가 바로 끝냄
/// - 시연 러시([rush] 있음): 가상 사용자 처리 현황(남은 쿠폰·받은 사람·마감)도 같이 보여 줌.
///   대기열 모드면 내 차례가 끝나는 즉시 닫고, 바로 발급 모드면 가상 사용자 판정이 다 끝나야 닫힘
/// 실패(마감·이미 받음 등)는 화면을 닫은 뒤 ApiException 으로 돌려줌
class CouponWaitingRoom extends StatefulWidget {
  const CouponWaitingRoom._({required this.title, this.task, this.queue, this.queuePoll, this.rush});

  final String title;
  final Future<void> Function()? task;
  final CouponQueueStatus? queue; // 줄 서자마자 받은 첫 상태
  final Future<CouponQueueStatus> Function()? queuePoll;
  final Future<DemoRushStatus> Function()? rush;

  static const _minWait = Duration(milliseconds: 2800);

  static Future<void> run(
    BuildContext context, {
    required String title,
    Future<void> Function()? task,
    CouponQueueStatus? queue,
    Future<CouponQueueStatus> Function()? queuePoll,
    Future<DemoRushStatus> Function()? rush,
  }) async {
    final error = await showGeneralDialog<Object?>(
      context: context,
      barrierDismissible: false,
      barrierColor: Colors.black54,
      transitionDuration: const Duration(milliseconds: 200),
      pageBuilder: (_, __, ___) =>
          CouponWaitingRoom._(title: title, task: task, queue: queue, queuePoll: queuePoll, rush: rush),
    );
    if (error != null) throw error;
  }

  @override
  State<CouponWaitingRoom> createState() => _CouponWaitingRoomState();
}

class _CouponWaitingRoomState extends State<CouponWaitingRoom> with SingleTickerProviderStateMixin {
  static const _pollEvery = Duration(milliseconds: 300);
  static const _timeout = Duration(seconds: 60); // 서버가 멈춰도 화면이 영원히 안 남게 (5만 명 시연도 넉넉히)

  late final AnimationController _anim = AnimationController(vsync: this, duration: CouponWaitingRoom._minWait);
  late final int _fakeStart = 800 + Random().nextInt(3200); // 바로 발급 모드 연출용 대기 순서

  CouponQueueStatus? _queue; // 대기열 모드: 내 실제 상태
  int _firstPosition = 0; // 처음 받은 내 순서 (진행 원 계산용)
  DemoRushStatus? _rush; // 시연 러시 실제 상황
  final List<Timer> _timers = [];
  bool _finished = false;

  bool get _queueMode => widget.queue != null && widget.queuePoll != null;
  bool get _rushMode => widget.rush != null;

  @override
  void initState() {
    super.initState();
    _queue = widget.queue;
    _firstPosition = max(1, widget.queue?.position ?? 1);
    _anim.addListener(() => setState(() {}));
    _go();
  }

  Future<void> _go() async {
    Object? error;
    final rushDone = _rushMode ? _pollUntil(widget.rush!, (DemoRushStatus s) => s.done, (s) => _rush = s) : null;
    try {
      if (_queueMode) {
        final last = await _waitQueue();
        if (last != null && !last.issued) {
          error = ApiException(last.message ?? '쿠폰을 받지 못했어요.', code: last.result);
        } else if (last == null) {
          error = ApiException('대기가 너무 길어요. 잠시 후 쿠폰함을 확인해 주세요.');
        }
      } else {
        final anim = _rushMode ? Future<void>.value() : _anim.forward().orCancel.catchError((_) {});
        try {
          await widget.task?.call();
        } catch (e) {
          error = e;
        }
        await anim;
      }
    } catch (e) {
      error = e;
    }
    // 바로 발급 모드의 시연만 가상 사용자 판정이 끝날 때까지 기다림.
    // 대기열 모드는 내 차례가 처리되면 바로 닫음 (뒤에 남은 사람들을 기다릴 이유가 없음)
    if (rushDone != null && !_queueMode) await rushDone;
    if (!mounted) return;
    setState(() => _finished = true);
    await Future<void>.delayed(const Duration(milliseconds: 500)); // "입장!" 잠깐 보여 주기
    if (mounted) Navigator.of(context).pop(error);
  }

  // 대기열 모드: 서버가 내 차례를 처리할 때까지 순서를 계속 받음. 시간 초과면 null
  Future<CouponQueueStatus?> _waitQueue() async {
    if (_queue?.done ?? false) return _queue;
    CouponQueueStatus? last;
    await _pollUntil(widget.queuePoll!, (CouponQueueStatus s) => s.done, (s) {
      _queue = s;
      last = s;
    });
    return (last?.done ?? false) ? last : null;
  }

  // 조건이 맞을 때까지 일정 간격으로 조회 (한 번 실패해도 다음에 다시). 시간 초과면 그냥 끝냄
  Future<void> _pollUntil<T>(Future<T> Function() ask, bool Function(T) isDone, void Function(T) apply) {
    final done = Completer<void>();
    final deadline = DateTime.now().add(_timeout);
    var asking = false;
    final timer = Timer.periodic(_pollEvery, (_) async {
      if (asking || done.isCompleted) return;
      asking = true;
      try {
        final s = await ask();
        if (mounted) setState(() => apply(s));
        if (isDone(s) && !done.isCompleted) done.complete();
      } catch (_) {
        // 다음 조회에서 다시
      } finally {
        asking = false;
      }
      if (!done.isCompleted && DateTime.now().isAfter(deadline)) done.complete();
    });
    _timers.add(timer);
    return done.future.whenComplete(timer.cancel);
  }

  @override
  void dispose() {
    for (final t in _timers) {
      t.cancel();
    }
    _anim.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final double progress;
    final String bigLabel;
    final int bigNumber;
    final String bottomText;
    if (_queueMode) {
      final q = _queue;
      final pos = q?.position ?? 0;
      progress = q == null || q.done ? 1.0 : (1 - (pos - 1) / _firstPosition).clamp(0.0, 1.0).toDouble();
      bigLabel = '나의 대기 순서';
      bigNumber = pos;
      bottomText = q == null
          ? '줄을 서고 있어요'
          : q.done
              ? '쿠폰을 확인했어요'
              : pos <= 1
                  ? '곧 내 차례예요'
                  : '앞에 ${comma(pos - 1)}명 · 지금 ${comma(q.waiting)}명이 기다리고 있어요';
    } else if (_rushMode) {
      final r = _rush;
      progress = r == null || r.total == 0 ? 0.0 : r.processed / r.total;
      bigLabel = '대기 중인 요청';
      bigNumber = r?.waiting ?? 999;
      bottomText = '';
    } else {
      progress = Curves.easeOutCubic.transform(_anim.value);
      bigLabel = '나의 대기 순서';
      bigNumber = ((1 - progress) * _fakeStart).round();
      bottomText = _anim.isCompleted ? '쿠폰을 확인하고 있어요' : '앞에 ${comma(bigNumber)}명이 기다리고 있어요';
    }
    final done = _finished || (_queueMode && (_queue?.done ?? false)) || (!_queueMode && !_rushMode && _anim.isCompleted);

    return PopScope(
      canPop: false,
      child: Center(
        child: Material(
          color: AppColors.background,
          borderRadius: BorderRadius.circular(24),
          child: SizedBox(
            width: 320,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 28, 24, 28),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(widget.title, style: AppText.subtitle, textAlign: TextAlign.center),
                  const SizedBox(height: 4),
                  Text.rich(
                    TextSpan(children: [
                      TextSpan(
                          text: done ? '입장 중' : '접속 대기 중',
                          style: AppText.title.copyWith(color: AppColors.primary, fontWeight: FontWeight.w800)),
                      TextSpan(text: '입니다', style: AppText.title),
                    ]),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    _rushMode
                        ? '지금 ${comma((_rush?.total ?? 999) + 1)}명이 동시에 접속했어요'
                        : '새로고침하면 대기 순서가 뒤로 밀려요',
                    style: AppText.small,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 24),
                  SizedBox(
                    width: 200,
                    height: 200,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        SizedBox.expand(
                          child: CircularProgressIndicator(
                            value: progress,
                            strokeWidth: 10,
                            strokeCap: StrokeCap.round,
                            backgroundColor: AppColors.section,
                            color: AppColors.primary,
                          ),
                        ),
                        Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(bigLabel, style: AppText.caption),
                            const SizedBox(height: 6),
                            Text(
                              done ? '입장!' : comma(bigNumber),
                              style: AppText.headline.copyWith(fontSize: 36, fontWeight: FontWeight.w800),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                  if (bottomText.isNotEmpty)
                    Text(bottomText, style: AppText.caption, textAlign: TextAlign.center),
                  if (_rushMode) ...[
                    const SizedBox(height: 12),
                    _RushNumbers(status: _rush),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// 시연 러시: 서버 실제 숫자 3개
class _RushNumbers extends StatelessWidget {
  const _RushNumbers({required this.status});

  final DemoRushStatus? status;

  @override
  Widget build(BuildContext context) {
    final s = status;
    Widget cell(String label, String value, {Color? color}) => Expanded(
          child: Column(
            children: [
              Text(value, style: AppText.bodyBold.copyWith(color: color ?? AppColors.textPrimary)),
              const SizedBox(height: 2),
              Text(label, style: AppText.small),
            ],
          ),
        );
    return Row(
      children: [
        cell('남은 쿠폰', s?.remaining == null ? '-' : '${comma(s!.remaining!)}장', color: AppColors.primary),
        cell('받은 사람', s == null ? '-' : '${comma(s.issued)}명'),
        cell('마감 안내', s == null ? '-' : '${comma(s.soldOut)}명', color: AppColors.danger),
      ],
    );
  }
}
