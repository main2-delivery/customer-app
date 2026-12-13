import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:kakao_maps_flutter/kakao_maps_flutter.dart'
    show
        CameraUpdate,
        KakaoMap,
        KakaoMapController,
        LatLng,
        LatLngBounds,
        MarkerOption,
        MarkerPerLevelStyle,
        MarkerStyle,
        MarkerTextStyle;
import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:material_ui/material_ui.dart';

import '../../core/theme.dart';
import '../../data/map_config.dart';
import '../../data/models.dart';

/// 주문 추적 화면의 실제 카카오맵.
/// 가게·우리 집에 마커를 찍고, 로봇이 배정되면 로봇 마커도 찍음 (DUDU-81).
/// 로봇 위치가 바뀌면 지도를 다시 그리지 않고 로봇 마커만 옮김 (지운 뒤 새 위치에 다시 찍기).
/// 위치는 SSE robot-location으로 1초마다 들어옴 (liveRobot, DUDU-37·81). 없으면 GET /tracking 값
class TrackingKakaoMap extends StatefulWidget {
  const TrackingKakaoMap({super.key, required this.points, required this.storeName, this.liveRobot});

  final TrackingPoints points;
  final String storeName;
  final ValueListenable<TrackingRobot?>? liveRobot;

  @override
  State<TrackingKakaoMap> createState() => _TrackingKakaoMapState();
}

class _TrackingKakaoMapState extends State<TrackingKakaoMap> {
  static const _robotMarkerId = 'robot';
  static const _robotStyleId = 'ddip_robot';

  bool _robotStyleReady = false; // 로봇 그림 스타일 등록 성공 (실패하면 기본 마커로)
  bool _syncing = false; // 마커를 지우고 다시 찍는 중 (1초마다 겹쳐 호출되지 않게)

  KakaoMapController? _map;
  TrackingRobot? _shownRobot; // 지금 지도에 찍혀 있는 로봇

  TrackingPoints get _points => widget.points;

  // 지금 찍을 로봇: 도착(ARRIVED)은 GET /tracking 기준, 이동 중이면 실시간 위치 우선
  TrackingRobot? get _robot {
    final fixed = _points.robot;
    if (fixed == null || fixed.phase == 'ARRIVED') return fixed;
    return widget.liveRobot?.value ?? fixed;
  }

  @override
  void initState() {
    super.initState();
    widget.liveRobot?.addListener(_onLiveRobot);
  }

  @override
  void dispose() {
    widget.liveRobot?.removeListener(_onLiveRobot);
    super.dispose();
  }

  void _onLiveRobot() {
    if (!(_robot?.sameSpot(_shownRobot) ?? _shownRobot == null)) _syncRobot();
  }
  LatLng get _store => LatLng(latitude: _points.storeLat, longitude: _points.storeLng);
  LatLng get _home => LatLng(latitude: _points.destLat, longitude: _points.destLng);

  Future<void> _onMapCreated(KakaoMapController map) async {
    _map = map;
    try {
      // 마커 그림(스타일)을 따로 안 정하면 카카오 기본 마커가 찍힘. text는 마우스를 올리면 보이는 이름
      await map.addMarker(markerOption: MarkerOption(id: 'store', latLng: _store, text: widget.storeName));
      await map.addMarker(markerOption: MarkerOption(id: 'home', latLng: _home, text: '우리 집'));
      await _registerRobotStyle(map);
      await _syncRobot();
      await _fitCamera();
    } catch (e) {
      // 마커·카메라가 실패해도 지도 자체는 보이게 둠
      debugPrint('[TrackingKakaoMap] 마커/카메라 설정 실패: $e');
    }
  }

  @override
  void didUpdateWidget(covariant TrackingKakaoMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.liveRobot != widget.liveRobot) {
      oldWidget.liveRobot?.removeListener(_onLiveRobot);
      widget.liveRobot?.addListener(_onLiveRobot);
    }
    // 추적 정보를 다시 받았을 때 로봇만 갱신 (가게·집은 그대로)
    if (!(_robot?.sameSpot(_shownRobot) ?? _shownRobot == null)) {
      _syncRobot();
    }
  }

  // 로봇 마커를 지금 추적 정보에 맞춤: 없어졌으면 지우고, 생겼거나 움직였으면 새 위치에 다시 찍음
  Future<void> _syncRobot() async {
    final map = _map;
    if (map == null || _syncing) return;
    _syncing = true;
    final robot = _robot;
    try {
      if (_shownRobot != null) {
        await map.removeMarker(id: _robotMarkerId);
      }
      if (robot != null && robot.phase != 'ARRIVED') {
        await map.addMarker(
          markerOption: MarkerOption(
            id: _robotMarkerId,
            latLng: LatLng(latitude: robot.lat, longitude: robot.lng),
            text: robot.name,
            styleId: _robotStyleReady ? _robotStyleId : null, // 로봇 아이콘 (등록 실패 시 기본 핀)
          ),
        );
        _shownRobot = robot;
      } else {
        _shownRobot = null; // 배정 전이거나 도착함 → 로봇 마커 없음
      }
    } catch (e) {
      debugPrint('[TrackingKakaoMap] 로봇 마커 갱신 실패: $e');
    } finally {
      _syncing = false;
    }
    // 지우고 찍는 사이에 새 위치가 왔으면 한 번 더 맞춤
    if (mounted && !(_robot?.sameSpot(_shownRobot) ?? _shownRobot == null)) _syncRobot();
  }

  // 로봇 마커 그림 등록: 주황 테두리 흰 원 + 로봇 아이콘을 앱에서 직접 그려 PNG로 넘김 (이미지 파일 없이)
  Future<void> _registerRobotStyle(KakaoMapController map) async {
    try {
      final bytes = await _robotIconPng();
      await map.registerMarkerStyles(styles: [
        MarkerStyle(
          styleId: _robotStyleId,
          perLevels: [
            MarkerPerLevelStyle.fromBytes(
              bytes: bytes,
              textStyle: const MarkerTextStyle(
                fontSize: 22,
                fontColorArgb: 0xFF191F28,
                strokeThickness: 4,
                strokeColorArgb: 0xFFFFFFFF,
              ),
              level: 0,
            ),
          ],
        ),
      ]);
      _robotStyleReady = true;
    } catch (e) {
      debugPrint('[TrackingKakaoMap] 로봇 마커 그림 등록 실패, 기본 마커 사용: $e');
    }
  }

    // 로봇 아이콘 PNG. size 하나로 전체 크기 조절 (96 → 56, 폰에서 너무 크게 보여서 줄임)
  static Future<Uint8List> _robotIconPng() async {
    const size = 56.0;
    const border = size * 0.0625;                 // 테두리 두께 (원래 96에서 6 → 비율 유지)
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    const center = Offset(size / 2, size / 2);
    canvas.drawCircle(center, size / 2 - 1, Paint()..color = const Color(0x33191F28)); // 그림자
    canvas.drawCircle(center, size / 2 - border, Paint()..color = Colors.white);
    canvas.drawCircle(
      center,
      size / 2 - border,
      Paint()
        ..color = AppColors.primary
        ..style = PaintingStyle.stroke
        ..strokeWidth = border,
    );
    const icon = Icons.smart_toy; // 로봇 얼굴 아이콘 (이모지는 웹에서 글꼴이 늦게 떠 빈칸이 될 수 있어 아이콘 글꼴 사용)
    final painter = TextPainter(
      text: TextSpan(
        text: String.fromCharCode(icon.codePoint),
        style: TextStyle(fontSize: size * 0.54, fontFamily: icon.fontFamily, package: icon.fontPackage, color: AppColors.primary),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    painter.paint(canvas, center - Offset(painter.width / 2, painter.height / 2));
    final image = await recorder.endRecording().toImage(size.toInt(), size.toInt());
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    return data!.buffer.asUint8List();
  }

  // 가게·집(+로봇)이 한 화면에 다 보이게
  Future<void> _fitCamera() async {
    final map = _map;
    if (map == null) return;
    final robot = _robot;
    final lats = [_points.storeLat, _points.destLat, if (robot != null) robot.lat];
    final lngs = [_points.storeLng, _points.destLng, if (robot != null) robot.lng];
    final bounds = LatLngBounds(
      southwest: LatLng(latitude: lats.reduce(math.min), longitude: lngs.reduce(math.min)),
      northeast: LatLng(latitude: lats.reduce(math.max), longitude: lngs.reduce(math.max)),
    );
    await map.moveCamera(cameraUpdate: CameraUpdate.fromBounds(bounds, padding: 60));
  }

  @override
  Widget build(BuildContext context) {
    return KakaoMap(
      onMapCreated: _onMapCreated,
      // 처음엔 두 곳의 가운데에서 시작 (마커를 찍은 뒤 다 보이게 다시 맞춤)
      initialPosition: LatLng(
        latitude: (_points.storeLat + _points.destLat) / 2,
        longitude: (_points.storeLng + _points.destLng) / 2,
      ),
      initialLevel: MapConfig.initialLevel,
    );
  }
}
