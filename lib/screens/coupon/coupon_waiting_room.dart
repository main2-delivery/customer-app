import 'dart:async';
import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/models.dart';

/// 선착순 쿠폰 접속 대기 화면 (올리브영·티켓팅 대기열 스타일)
/// - 평소: 대기 순서는 연출이고, 실제 판정은 뒤에서 [task](쿠폰 발급 API)가 Redis Lua로 바로 끝냄
/// - 시연 러시([poll] 있음): 서버에 가상 사용자 999명이 몰리는 중. 숫자는 전부 서버 실제 값
///   (대기 중인 요청 · 남은 쿠폰 · 받은 사람) → 999명 판정이 다 끝나야 닫힘
/// [task] 결과(에러 포함)는 화면을 닫은 뒤 그대로 돌려줌
class CouponWaitingRoom extends StatefulWidget {
  const CouponWaitingRoom._({required this.task, required this.title, this.poll});

  final Future<void> Function() task;
  final String title;
  final Future<DemoRushStatus> Function()? poll;

  static const _minWait = Duration(milliseconds: 2800);

  static Future<void> run(
    BuildContext context, {
    required String title,
    required Future<void> Function() task,
    Future<DemoRushStatus> Function()? poll,
  }) async {
    final error = await showGeneralDialog<Object?>(
      context: context,
      barrierDismissible: false,
      barrierColor: Colors.black54,
      transitionDuration: const Duration(milliseconds: 200),
      pageBuilder: (_, __, ___) => CouponWaitingRoom._(task: task, title: title, poll: poll),
    );
    if (error != null) throw error;
  }

  @override
  State<CouponWaitingRoom> createState() => _CouponWaitingRoomState();
}

class _CouponWaitingRoomState extends State<CouponWaitingRoom> with SingleTickerProviderStateMixin {
  static const _pollEvery = Duration(milliseconds: 200);
  static const _rushTimeout = Duration(seconds: 20); // 서버가 멈춰도 화면이 영원히 안 남게

  late final AnimationController _anim = AnimationController(vsync: this, duration: CouponWaitingRoom._minWait);
  late final int _start = 800 + Random().nextInt(3200); // 평소 모드 처음 대기 순서 (800 ~ 3999)

  DemoRushStatus? _rush; // 시연 러시 실제 상황
  Timer? _pollTimer;
  bool _finished = false;

  bool get _rushMode => widget.poll != null;

  @override
  void initState() {
    super.initState();
    _anim.addListener(() => setState(() {}));
    _go();
  }

  Future<void> _go() async {
    Object? error;
    final waiting = _rushMode ? _waitRush() : _anim.forward().orCancel.catchError((_) {});
    try {
      await widget.task();
    } catch (e) {
      error = e;
    }
    await waiting; // 서버가 먼저 끝나도 대기 화면은 끝까지
    if (!mounted) return;
    setState(() => _finished = true);
    await Future<void>.delayed(const Duration(milliseconds: 500)); // "입장!" 잠깐 보여 주기
    if (mounted) Navigator.of(context).pop(error);
  }

  // 0.2초마다 서버 진행 상황을 받아 그림. 999명 판정이 끝나면 끝
  Future<void> _waitRush() {
    final done = Completer<void>();
    final deadline = DateTime.now().add(_rushTimeout);
    var asking = false;
    _pollTimer = Timer.periodic(_pollEvery, (_) async {
      if (asking || done.isCompleted) return;
      asking = true;
      try {
        final status = await widget.poll!();
        if (mounted) setState(() => _rush = status);
        if (status.done) done.complete();
      } catch (_) {
        // 한 번 못 받아도 다음 조회에서 다시
      } finally {
        asking = false;
      }
      if (!done.isCompleted && DateTime.now().isAfter(deadline)) done.complete();
    });
    return done.future.whenComplete(() => _pollTimer?.cancel());
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    _anim.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final double progress;
    final int left;
    if (_rushMode) {
      final r = _rush;
      progress = r == null || r.total == 0 ? 0 : r.processed / r.total;
      left = r?.waiting ?? 999;
    } else {
      // 앞쪽은 빨리, 끝에 갈수록 천천히 줄어듦 (실제 대기열처럼)
      progress = Curves.easeOutCubic.transform(_anim.value);
      left = ((1 - progress) * _start).round();
    }
    final done = _finished || (!_rushMode && _anim.isCompleted);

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
                    _rushMode ? '지금 ${comma((_rush?.total ?? 999) + 1)}명이 동시에 접속했어요' : '새로고침하면 대기 순서가 뒤로 밀려요',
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
                            Text(_rushMode ? '대기 중인 요청' : '나의 대기 순서', style: AppText.caption),
                            const SizedBox(height: 6),
                            Text(
                              done ? '입장!' : comma(left),
                              style: AppText.headline.copyWith(fontSize: 36, fontWeight: FontWeight.w800),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                  if (_rushMode) _RushNumbers(status: _rush) else
                    Text(
                      done ? '쿠폰을 확인하고 있어요' : '앞에 ${comma(left)}명이 기다리고 있어요',
                      style: AppText.caption,
                      textAlign: TextAlign.center,
                    ),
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
