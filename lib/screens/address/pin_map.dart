import 'dart:async';

import 'package:kakao_maps_flutter/kakao_maps_flutter.dart' show CameraUpdate, KakaoMap, LatLng;
import 'package:material_ui/material_ui.dart';

import '../../core/theme.dart';
import '../../data/map_config.dart';

/// 화면 밖에서 지도를 움직이고 싶을 때 쓰는 리모컨 (예: "현재 위치" 버튼)
class PinMapController {
  Future<void> Function(double lat, double lng)? _moveTo;

  Future<void> moveTo(double lat, double lng) async => _moveTo?.call(lat, lng);
}

/// 핀이 화면 가운데에 고정된 카카오맵.
/// 손으로 지도를 움직이면 핀은 그대로 있고 지도만 움직이며,
/// 움직임이 멈추면 그때의 가운데 좌표를 [onMoveEnd]로 알려줌 (배민 "지도에서 위치 확인"과 같은 방식)
class PinMap extends StatefulWidget {
  const PinMap({
    super.key,
    required this.lat,
    required this.lng,
    required this.onMoveEnd,
    this.controller,
  });

  /// 처음 지도 가운데 좌표
  final double lat;
  final double lng;

  /// 지도 움직임이 끝났을 때 가운데 좌표 (위도, 경도)
  final void Function(double lat, double lng) onMoveEnd;

  final PinMapController? controller;

  @override
  State<PinMap> createState() => _PinMapState();
}

class _PinMapState extends State<PinMap> {
  // 지도 조작용 컨트롤러. 패키지 타입 이름 대신 dynamic 으로 받음 (동작 확인 후 타입을 붙여도 됨)
  dynamic _map;
  StreamSubscription<dynamic>? _moveEndSub;

  @override
  void initState() {
    super.initState();
    widget.controller?._moveTo = _moveTo;
  }

  @override
  void dispose() {
    _moveEndSub?.cancel();
    widget.controller?._moveTo = null;
    super.dispose();
  }

  void _onMapCreated(dynamic controller) {
    _map = controller;
    // 지도 움직임이 끝날 때마다 가운데 좌표를 위로 알려줌
    _moveEndSub = controller.onCameraMoveEndStream.listen((dynamic event) {
      widget.onMoveEnd((event.latitude as num).toDouble(), (event.longitude as num).toDouble());
    }, onError: (Object e) => debugPrint('[PinMap] 움직임 끝 알림 오류: $e')) as StreamSubscription<dynamic>;

    // 처음 열었을 때는 움직임 끝 알림이 안 오고, 지도에 카메라 명령을 한 번 내린 뒤부터 오는 경우가
    // 있어서, 지도가 준비되면 같은 자리로 카메라를 한 번 맞춰 둠 (위치는 그대로라 화면은 안 바뀜)
    Future<void>.delayed(const Duration(milliseconds: 300), () {
      if (mounted) _moveTo(widget.lat, widget.lng);
    });
  }

  Future<void> _moveTo(double lat, double lng) async {
    await _map?.moveCamera(
      // fromLatLng은 확대를 17로 고정해버려서, 위치만 옮기고 확대는 그대로 두도록 직접 만든다 (zoomLevel 기본값 -1 = 변경 없음)
      cameraUpdate: CameraUpdate(position: LatLng(latitude: lat, longitude: lng), type: 0),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        KakaoMap(
          onMapCreated: _onMapCreated,
          initialPosition: LatLng(latitude: widget.lat, longitude: widget.lng),
          initialLevel: MapConfig.initialLevel,
        ),
        // 핀: 손길(터치)은 지도로 보내고, 핀 끝이 화면 정중앙을 가리키게 위로 올려 둠
        const IgnorePointer(
          child: Center(
            child: Padding(
              padding: EdgeInsets.only(bottom: 44),
              child: Icon(Icons.location_on, size: 44, color: AppColors.primary),
            ),
          ),
        ),
      ],
    );
  }
}
