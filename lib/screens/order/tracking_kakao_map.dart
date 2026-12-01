import 'dart:math' as math;

import 'package:kakao_maps_flutter/kakao_maps_flutter.dart'
    show CameraUpdate, KakaoMap, KakaoMapController, LatLng, LatLngBounds, MarkerOption;
import 'package:material_ui/material_ui.dart';

import '../../data/map_config.dart';
import '../../data/models.dart';

/// 주문 추적 화면의 실제 카카오맵.
/// 가게·우리 집에 마커를 찍고, 두 곳이 한 화면에 다 보이게 맞춤.
/// (로봇 위치는 Sprint 2 배차가 붙으면 추가)
class TrackingKakaoMap extends StatelessWidget {
  const TrackingKakaoMap({super.key, required this.points, required this.storeName});

  final TrackingPoints points;
  final String storeName;

  LatLng get _store => LatLng(latitude: points.storeLat, longitude: points.storeLng);
  LatLng get _home => LatLng(latitude: points.destLat, longitude: points.destLng);

  Future<void> _onMapCreated(KakaoMapController map) async {
    try {
      // 마커 그림(스타일)을 따로 안 정하면 카카오 기본 마커가 찍힘. text는 마우스를 올리면 보이는 이름
      await map.addMarker(markerOption: MarkerOption(id: 'store', latLng: _store, text: storeName));
      await map.addMarker(markerOption: MarkerOption(id: 'home', latLng: _home, text: '우리 집'));

      // 두 곳을 감싸는 사각형으로 카메라 맞추기
      final bounds = LatLngBounds(
        southwest: LatLng(
          latitude: math.min(points.storeLat, points.destLat),
          longitude: math.min(points.storeLng, points.destLng),
        ),
        northeast: LatLng(
          latitude: math.max(points.storeLat, points.destLat),
          longitude: math.max(points.storeLng, points.destLng),
        ),
      );
      await map.moveCamera(cameraUpdate: CameraUpdate.fromBounds(bounds, padding: 60));
    } catch (e) {
      // 마커·카메라가 실패해도 지도 자체는 보이게 둠
      debugPrint('[TrackingKakaoMap] 마커/카메라 설정 실패: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return KakaoMap(
      onMapCreated: _onMapCreated,
      // 처음엔 두 곳의 가운데에서 시작 (마커를 찍은 뒤 두 곳이 다 보이게 다시 맞춤)
      initialPosition: LatLng(
        latitude: (points.storeLat + points.destLat) / 2,
        longitude: (points.storeLng + points.destLng) / 2,
      ),
      initialLevel: MapConfig.initialLevel,
    );
  }
}
