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
import 'package:material_ui/material_ui.dart';

import '../../core/theme.dart';
import '../../data/map_config.dart';
import '../../data/models.dart';

/// 주문 추적 화면의 실제 카카오맵.
/// 가게·우리 집에 마커를 찍고, 로봇이 배정되면 로봇 마커도 찍음 (DUDU-81).
/// 로봇 위치가 바뀌면 지도를 다시 그리지 않고 로봇 마커만 옮김 (지운 뒤 새 위치에 다시 찍기).
class TrackingKakaoMap extends StatefulWidget {
  const TrackingKakaoMap({super.key, required this.points, required this.storeName});

  final TrackingPoints points;
  final String storeName;

  @override
  State<TrackingKakaoMap> createState() => _TrackingKakaoMapState();
}

class _TrackingKakaoMapState extends State<TrackingKakaoMap> {
  static const _robotMarkerId = 'robot';
  static const _robotStyleId = 'ddip_robot';

  bool _robotStyleReady = false; // 로봇 그림 스타일 등록 성공 (실패하면 기본 마커로)

  KakaoMapController? _map;
  TrackingRobot? _shownRobot; // 지금 지도에 찍혀 있는 로봇

  TrackingPoints get _points => widget.points;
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
    // 추적 정보를 다시 받았을 때 로봇만 갱신 (가게·집은 그대로)
    if (!(_points.robot?.sameSpot(_shownRobot) ?? _shownRobot == null)) {
      _syncRobot();
    }
  }

  // 로봇 마커를 지금 추적 정보에 맞춤: 없어졌으면 지우고, 생겼거나 움직였으면 새 위치에 다시 찍음
  Future<void> _syncRobot() async {
    final map = _map;
    if (map == null) return;
    final robot = _points.robot;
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
    }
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

  // 96x96 로봇 아이콘 PNG (2배 크기로 그려서 지도에서 48px 정도로 보이게)
  static Future<Uint8List> _robotIconPng() async {
    const size = 96.0;
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    const center = Offset(size / 2, size / 2);
    canvas.drawCircle(center, size / 2 - 2, Paint()..color = const Color(0x33191F28)); // 그림자
    canvas.drawCircle(center, size / 2 - 6, Paint()..color = Colors.white);
    canvas.drawCircle(
      center,
      size / 2 - 6,
      Paint()
        ..color = AppColors.primary
        ..style = PaintingStyle.stroke
        ..strokeWidth = 6,
    );
    const icon = Icons.smart_toy; // 로봇 얼굴 아이콘 (이모지는 웹에서 글꼴이 늦게 떠 빈칸이 될 수 있어 아이콘 글꼴 사용)
    final painter = TextPainter(
      text: TextSpan(
        text: String.fromCharCode(icon.codePoint),
        style: TextStyle(fontSize: 52, fontFamily: icon.fontFamily, package: icon.fontPackage, color: AppColors.primary),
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
    final lats = [_points.storeLat, _points.destLat, if (_points.robot != null) _points.robot!.lat];
    final lngs = [_points.storeLng, _points.destLng, if (_points.robot != null) _points.robot!.lng];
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
