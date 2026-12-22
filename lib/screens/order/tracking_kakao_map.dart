import 'dart:async';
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
import 'package:flutter/foundation.dart' show ValueListenable, kIsWeb;
import 'package:flutter/services.dart' show rootBundle;
import 'package:material_ui/material_ui.dart';

import '../../data/map_config.dart';
import '../../data/models.dart';

/// 주문 추적 화면의 실제 카카오맵 (웹·안드로이드·iOS)
/// - 가게·우리 집 핀, 로봇(띱 로봇 그림), 로봇이 가는 길(티맵 경로를 점으로)을 찍음 (DUDU-81, #53)
/// - 로봇 위치는 SSE robot-location으로 1초마다 (liveRobot). 바뀌면 로봇 마커만 옮김
///
/// 안드로이드 카카오 SDK는 그림을 등록하지 않은 마커를 "글자만" 그리고,
/// 이 플러그인은 안드로이드에서 영역 맞추기(fromBounds)를 지원하지 않아서
/// 모든 마커에 그림 스타일을 등록하고, 카메라는 가운데·확대 수준을 직접 계산함
/// 지도에서 일어난 일 (최근 40줄). 앱(APK)은 adb 없이 원인을 보려고 화면에서 확인
/// → 추적 화면 오른쪽 위 ◎ 버튼을 길게 누르면 보임
final ValueNotifier<List<String>> trackingMapLog = ValueNotifier(const []);

void _log(String message) {
  final now = DateTime.now();
  final t = '${now.minute.toString().padLeft(2, '0')}:${now.second.toString().padLeft(2, '0')}';
  debugPrint('[TrackingKakaoMap] $message');
  final list = [...trackingMapLog.value, '$t $message'];
  trackingMapLog.value = list.length > 40 ? list.sublist(list.length - 40) : list;
}

class TrackingKakaoMap extends StatefulWidget {
  const TrackingKakaoMap({
    super.key,
    required this.points,
    required this.storeName,
    this.liveRobot,
    this.bottomCover = 0,
    this.topCover = 0,
    this.recenter,
  });

  final TrackingPoints points;
  final String storeName;
  final ValueListenable<TrackingRobot?>? liveRobot;

  /// 지도 위를 덮는 아래 시트·위 버튼 높이 (px). 그 사이에 가게·집·로봇이 보이게 카메라를 맞춤
  final double bottomCover;
  final double topCover;

  /// 값이 바뀌면 카메라를 다시 맞춤 (◎ 버튼)
  final ValueListenable<int>? recenter;

  @override
  State<TrackingKakaoMap> createState() => _TrackingKakaoMapState();
}

class _TrackingKakaoMapState extends State<TrackingKakaoMap> {
  static const _robotMarkerId = 'robot';
  static const _robotStyle = 'ddip_robot';
  static const _storeStyle = 'ddip_store';
  static const _homeStyle = 'ddip_home';
  static const _dotStoreStyle = 'ddip_dot_store'; // 가게로 가는 길 (파랑)
  static const _dotCustomerStyle = 'ddip_dot_customer'; // 집으로 가는 길 (주황)
  // 경로: 플러그인에 선 그리기가 없어서 작은 점을 촘촘히 겹쳐 찍어 선처럼 보이게 함
  static const _maxDots = 400; // 점 최대 개수
  static const _minDotGapM = 4.0; // 점 사이 최소 간격 (m). 이보다 좁으면 너무 많아짐

  // 화면에서 보일 크기 (논리 픽셀 = iPhone 16·갤럭시 S 기준 dp). 그림은 고해상도로 두고 실행할 때 줄임
  static const _iconWidths = {
    _robotStyle: 46.0,
    _storeStyle: 34.0,
    _homeStyle: 34.0,
    _dotStoreStyle: 7.0,
    _dotCustomerStyle: 7.0,
  };

  final Set<String> _styles = {}; // 등록에 성공한 그림 스타일
  bool _syncing = false; // 로봇 마커를 지우고 다시 찍는 중 (1초마다 겹쳐 호출되지 않게)

  KakaoMapController? _map;
  TrackingRobot? _shownRobot; // 지금 지도에 찍혀 있는 로봇
  List<String> _dotIds = []; // 지금 찍혀 있는 경로 점
  String? _shownRouteKey; // 지금 찍혀 있는 경로 (단계 + 점 개수 + 첫 점)
  Size _size = Size.zero;

  TrackingPoints get _points => widget.points;

  // 지금 찍을 로봇: 도착(ARRIVED)은 GET /tracking 기준, 이동 중이면 실시간 위치 우선
  TrackingRobot? get _robot {
    final fixed = _points.robot;
    if (fixed == null || fixed.phase == 'ARRIVED') return fixed;
    return widget.liveRobot?.value ?? fixed;
  }

  // 지도에 찍혀 있어야 할 로봇: 이동 중일 때만. 도착(ARRIVED)·배정 전이면 없음
  TrackingRobot? get _wantedRobot {
    final robot = _robot;
    return (robot != null && robot.phase != 'ARRIVED') ? robot : null;
  }

  // 찍혀 있는 로봇과 찍혀야 할 로봇이 다를 때만 다시 맞춤 (같으면 안 부름 → 무한 반복 방지)
  bool get _needsSync => !(_wantedRobot?.sameSpot(_shownRobot) ?? _shownRobot == null);

  String? get _routeKey {
    final r = _points.route;
    if (r.length < 2) return null;
    return '${_points.routePhase}:${r.length}:${r.first.$1}:${r.first.$2}';
  }

  @override
  void initState() {
    super.initState();
    widget.liveRobot?.addListener(_onLiveRobot);
    widget.recenter?.addListener(_onRecenter);
    trackingMapLog.value = const [];
    _log('지도 만들기 (${kIsWeb ? '웹' : '앱'}) 로봇=${_points.robot?.phase ?? '없음'} 경로점=${_points.route.length}');
  }

  @override
  void dispose() {
    widget.liveRobot?.removeListener(_onLiveRobot);
    widget.recenter?.removeListener(_onRecenter);
    super.dispose();
  }

  void _onRecenter() => _step('카메라', _fitCamera);

  void _onLiveRobot() {
    if (_needsSync) _syncRobot();
  }

  LatLng get _store => LatLng(latitude: _points.storeLat, longitude: _points.storeLng);
  LatLng get _home => LatLng(latitude: _points.destLat, longitude: _points.destLng);

  Future<void> _onMapCreated(KakaoMapController map) async {
    _map = map;
    // 하나가 실패해도 나머지는 되게 단계마다 따로 잡음
    // ★ 앱: 플러그인은 마커를 'default_label_layer_id' 층에 찍는데, 안드로이드에서는 그 층을 만들어 주지 않음
    //   → 모든 마커가 "layer is null"(E002)로 실패해서 핀·로봇이 하나도 안 보였음. 먼저 층을 만듦 (웹은 필요 없음)
    if (!kIsWeb) {
      await _step('마커 층 만들기', () => map.addMarkerLayer(layerId: KakaoMapController.defaultLabelLayerId, zOrder: 10000));
    }
    await _step('그림 등록', _registerStyles);
    _log('그림 등록됨: ${_styles.isEmpty ? '없음' : _styles.join(', ')}');
    await _step('가게·집 핀', () async {
      await map.addMarker(markerOption: _pin('store', _store, widget.storeName, _storeStyle));
      await map.addMarker(markerOption: _pin('home', _home, '우리 집', _homeStyle));
    });
    await _step('경로', _drawRoute);
    await _step('로봇', _syncRobot);
    await _step('카메라', _fitCamera);
  }

  Future<void> _step(String name, Future<void> Function() run) async {
    try {
      // 플러그인이 네이티브 응답을 안 주면 영원히 기다리지 않게
      await run().timeout(const Duration(seconds: 5));
      _log('$name 완료');
    } catch (e) {
      _log('$name 실패: $e');
    }
  }

  MarkerOption _pin(String id, LatLng at, String text, String style) => MarkerOption(
        id: id,
        latLng: at,
        text: text,
        styleId: _styles.contains(style) ? style : null,
        rank: 10,
      );

  @override
  void didUpdateWidget(covariant TrackingKakaoMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.liveRobot != widget.liveRobot) {
      oldWidget.liveRobot?.removeListener(_onLiveRobot);
      widget.liveRobot?.addListener(_onLiveRobot);
    }
    // 추적 정보를 다시 받았을 때: 단계가 바뀌었으면 경로를 다시, 로봇은 위치가 다를 때만
    if (_map != null && _routeKey != _shownRouteKey) _step('경로', _drawRoute);
    if (_needsSync) _syncRobot();
  }

  // ---------------------------------------------------------------------------
  // 그림 스타일
  // ---------------------------------------------------------------------------

  Future<void> _registerStyles() async {
    final map = _map;
    if (map == null) return;
    const files = {
      _robotStyle: 'assets/images/robot/robot_marker.png',
      _storeStyle: 'assets/images/map/pin_store.png',
      _homeStyle: 'assets/images/map/pin_home.png',
      _dotStoreStyle: 'assets/images/map/route_dot_store.png',
      _dotCustomerStyle: 'assets/images/map/route_dot_customer.png',
    };
    for (final entry in files.entries) {
      try {
        final bytes = await _scaledPng(entry.value, _iconWidths[entry.key]!);
        final withText = entry.key == _robotStyle || entry.key == _storeStyle || entry.key == _homeStyle;
        await map.registerMarkerStyles(styles: [
          MarkerStyle(
            styleId: entry.key,
            perLevels: [
              MarkerPerLevelStyle.fromBytes(
                bytes: bytes,
                textStyle: withText
                    ? const MarkerTextStyle(
                        fontSize: 22,
                        fontColorArgb: 0xFF191F28,
                        strokeThickness: 4,
                        strokeColorArgb: 0xFFFFFFFF,
                      )
                    : null,
                level: 0,
              ),
            ],
          ),
        ]).timeout(const Duration(seconds: 3));
        _styles.add(entry.key);
      } catch (e) {
        _log('${entry.key} 그림 등록 실패 (기본 마커로): $e');
      }
    }
  }

  /// 그림을 화면 크기에 맞게 줄여서 PNG로
  /// - 앱: 카카오 안드로이드 SDK는 그림 픽셀을 그대로 그려서(밀도 보정 없음) dp × 화면 배율로 만듦
  /// - 웹: 그림 픽셀 = 화면 픽셀이라 dp 그대로
  Future<Uint8List> _scaledPng(String path, double logicalWidth) async {
    final data = await rootBundle.load(path);
    final original = data.buffer.asUint8List();
    final ratio = kIsWeb ? 1.0 : View.of(context).devicePixelRatio;
    final width = (logicalWidth * ratio).round();
    try {
      final codec = await ui.instantiateImageCodec(original, targetWidth: width);
      final frame = await codec.getNextFrame();
      final png = await frame.image.toByteData(format: ui.ImageByteFormat.png);
      return png == null ? original : png.buffer.asUint8List();
    } catch (e) {
      _log('그림 크기 줄이기 실패, 원본 사용: $path $e');
      return original;
    }
  }

  // ---------------------------------------------------------------------------
  // 경로 (티맵 길을 일정 간격의 점으로. 플러그인에 선 그리기가 없어서 작은 점 마커로 그림)
  // ---------------------------------------------------------------------------

  Future<void> _drawRoute() async {
    final map = _map;
    if (map == null) return;
    final key = _routeKey;
    if (_dotIds.isNotEmpty) {
      await map.removeMarkers(ids: _dotIds);
      _dotIds = [];
    }
    _shownRouteKey = key;
    if (key == null) return;

    final style = _points.routePhase == 'TO_STORE' ? _dotStoreStyle : _dotCustomerStyle;
    if (!_styles.contains(style)) return; // 점 그림이 없으면 글자 마커가 잔뜩 찍히니 안 그림
    final dots = _sample(_points.route);
    final options = <MarkerOption>[
      for (var i = 0; i < dots.length; i++)
        MarkerOption(
          id: 'route_$i',
          latLng: LatLng(latitude: dots[i].$1, longitude: dots[i].$2),
          styleId: style,
          rank: 1,
        ),
    ];
    await map.addMarkers(markerOptions: options);
    _dotIds = [for (final o in options) o.id];
    _log('경로 ${_points.routePhase} 점 ${options.length}개 (원래 ${_points.route.length}점)');
  }

  /// 경로를 따라 같은 간격으로 점을 뽑음 (최소 [_minDotGapM]m, 최대 [_maxDots]개)
  static List<(double, double)> _sample(List<(double, double)> path) {
    final seg = <double>[];
    var total = 0.0;
    for (var i = 1; i < path.length; i++) {
      final d = _meters(path[i - 1], path[i]);
      seg.add(d);
      total += d;
    }
    if (total <= 0) return [path.first, path.last];
    final step = math.max(_minDotGapM, total / _maxDots);
    final out = <(double, double)>[];
    var next = 0.0; // 다음 점을 찍을 누적 거리
    var walked = 0.0;
    for (var i = 1; i < path.length; i++) {
      final len = seg[i - 1];
      while (len > 0 && next <= walked + len) {
        final t = (next - walked) / len;
        final a = path[i - 1], b = path[i];
        out.add((a.$1 + (b.$1 - a.$1) * t, a.$2 + (b.$2 - a.$2) * t));
        next += step;
      }
      walked += len;
    }
    return out;
  }

  static double _meters((double, double) a, (double, double) b) {
    const r = 6371000.0;
    final lat = (a.$1 + b.$1) / 2 * math.pi / 180;
    final dx = (b.$2 - a.$2) * math.pi / 180 * math.cos(lat) * r;
    final dy = (b.$1 - a.$1) * math.pi / 180 * r;
    return math.sqrt(dx * dx + dy * dy);
  }

  // ---------------------------------------------------------------------------
  // 로봇
  // ---------------------------------------------------------------------------

  // 로봇 마커를 지금 추적 정보에 맞춤: 없어졌으면 지우고, 생겼거나 움직였으면 새 위치에 다시 찍음
  Future<void> _syncRobot() async {
    final map = _map;
    if (map == null || _syncing) return;
    _syncing = true;
    final robot = _wantedRobot;
    try {
      if (_shownRobot != null) {
        await map.removeMarker(id: _robotMarkerId).timeout(const Duration(seconds: 3));
      }
      if (robot != null) {
        await map.addMarker(
          markerOption: MarkerOption(
            id: _robotMarkerId,
            latLng: LatLng(latitude: robot.lat, longitude: robot.lng),
            text: robot.name,
            styleId: _styles.contains(_robotStyle) ? _robotStyle : null,
            rank: 100, // 경로 점·핀보다 위에
          ),
        ).timeout(const Duration(seconds: 3));
        if (_shownRobot == null) {
          _log('로봇 찍음 ${robot.name} ${robot.phase} (${robot.lat.toStringAsFixed(5)}, ${robot.lng.toStringAsFixed(5)}) 그림=${_styles.contains(_robotStyle)}');
        }
        _shownRobot = robot;
      } else {
        if (_shownRobot != null || _points.robot != null) _log('로봇 안 찍음: ${_robot?.phase ?? '배정 전'}');
        _shownRobot = null; // 배정 전이거나 도착함 → 로봇 마커 없음
      }
    } catch (e) {
      _log('로봇 마커 갱신 실패: $e');
    } finally {
      _syncing = false;
    }
    // 지우고 찍는 사이에 새 위치가 왔으면 한 번 더 맞춤
    if (mounted && _needsSync) _syncRobot();
  }

  // ---------------------------------------------------------------------------
  // 카메라: 가게·집·로봇·경로가 (위 버튼과 아래 시트 사이에) 다 보이게
  // ---------------------------------------------------------------------------

  Future<void> _fitCamera() async {
    final map = _map;
    if (map == null) return;
    final robot = _robot;
    final lats = [_points.storeLat, _points.destLat, if (robot != null) robot.lat, for (final p in _points.route) p.$1];
    final lngs = [_points.storeLng, _points.destLng, if (robot != null) robot.lng, for (final p in _points.route) p.$2];
    final south = lats.reduce(math.min), north = lats.reduce(math.max);
    final west = lngs.reduce(math.min), east = lngs.reduce(math.max);

    if (kIsWeb) {
      // 웹은 영역 맞추기를 지원 (지도 자체가 버튼·시트 사이에만 있음)
      await map.moveCamera(
        cameraUpdate: CameraUpdate.fromBounds(
          LatLngBounds(
            southwest: LatLng(latitude: south, longitude: west),
            northeast: LatLng(latitude: north, longitude: east),
          ),
          padding: 60,
        ),
      );
      return;
    }

    // 앱: 가운데 + 확대 수준을 직접 계산 (지도는 화면 전체, 위 버튼·아래 시트가 덮음)
    final size = _size == Size.zero ? MediaQuery.sizeOf(context) : _size;
    final visibleH = math.max(120.0, size.height - widget.topCover - widget.bottomCover) * 0.8; // 여백 20%
    final visibleW = size.width * 0.8;
    final midLat = (south + north) / 2;
    final cosLat = math.cos(midLat * math.pi / 180);
    final spanH = math.max((north - south) * 111320, 150.0); // 최소 150m
    final spanW = math.max((east - west) * 111320 * cosLat, 150.0);
    // 웹 메르카토르: 확대 수준 z 에서 1px = 156543 × cos(위도) / 2^z 미터
    double zoomFor(double meters, double px) => math.log(156543.03 * cosLat * px / meters) / math.ln2;
    final zoom = math.min(zoomFor(spanH, visibleH), zoomFor(spanW, visibleW)).floor().clamp(6, 19);
    final metersPerPx = 156543.03 * cosLat / math.pow(2, zoom);
    // 보이는 칸의 가운데가 지도 가운데보다 (아래 시트 - 위 버튼)/2 만큼 위 → 지도 가운데를 그만큼 아래(남쪽)로
    final shiftPx = (widget.bottomCover - widget.topCover) / 2;
    final centerLat = midLat - shiftPx * metersPerPx / 111320;
    await map.moveCamera(
      cameraUpdate: CameraUpdate(
        position: LatLng(latitude: centerLat, longitude: (west + east) / 2),
        zoomLevel: zoom,
        type: 0,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        _size = constraints.biggest;
        return KakaoMap(
          onMapCreated: _onMapCreated,
          // 처음엔 두 곳의 가운데에서 시작 (마커를 찍은 뒤 다 보이게 다시 맞춤)
          initialPosition: LatLng(
            latitude: (_points.storeLat + _points.destLat) / 2,
            longitude: (_points.storeLng + _points.destLng) / 2,
          ),
          initialLevel: MapConfig.initialLevel,
        );
      },
    );
  }
}
