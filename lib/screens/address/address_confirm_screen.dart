import 'package:geolocator/geolocator.dart'
    show Geolocator, LocationAccuracy, LocationPermission, LocationSettings;
import 'package:material_ui/material_ui.dart';

import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/api.dart';
import '../../data/map_config.dart';
import '../../data/models.dart';
import '../../state/app_scope.dart';
import '../common/fake_map.dart';
import 'pin_map.dart';

/// USR-02_핀확인_상세주소
/// - 지도(핀은 가운데 고정)를 손으로 움직이면 멈춘 위치의 주소로 바뀜 (DUDU-78)
/// - 지도 키가 없는 실행에서는 기존 가짜 지도가 나옴
/// - editing 이 있으면 수정 화면: 저장된 이름·상세주소·위치로 열리고, 저장하면 새로 만들지 않고 그 주소를 고침 (DUDU-79)
class AddressConfirmScreen extends StatefulWidget {
  const AddressConfirmScreen({super.key, required this.result, this.editing});

  final AddressSearchResult result;
  final Address? editing;

  @override
  State<AddressConfirmScreen> createState() => _AddressConfirmScreenState();
}

class _AddressConfirmScreenState extends State<AddressConfirmScreen> {
  // 좌표를 못 받은 결과일 때 쓸 처음 지도 위치 (서울시청)
  static const _defaultLat = 37.5665;
  static const _defaultLng = 126.9780;

  final _detail = TextEditingController();
  final _mapController = PinMapController();
  String _label = '집';
  bool _saving = false;

  // 지금 핀이 가리키는 위치와 그 주소
  late String _roadAddress = widget.result.roadAddress;
  late String _jibun = widget.result.jibun;
  late double _lat = widget.result.lat ?? _defaultLat;
  late double _lng = widget.result.lng ?? _defaultLng;

  bool _loading = false; // 움직인 위치의 주소를 찾는 중인지
  String? _error; // 주소를 못 찾았을 때 안내 문구 (있으면 저장할 수 없음)
  bool _moved = false; // 처음 위치에서 움직였는지 (움직였으면 주소가 맞는지 확인 안내를 보여줌)
  bool _locating = false; // 내 위치 찾는 중인지

  // 주소 조회 요청 번호: 빠르게 여러 번 움직였을 때 늦게 온 예전 응답이 최신 주소를 덮지 않게 함
  int _requestNo = 0;

  @override
  void initState() {
    super.initState();
    // 수정이면 저장해 둔 이름과 상세주소를 그대로 채움
    final editing = widget.editing;
    if (editing != null) {
      _label = editing.label;
      _detail.text = editing.addressDetail;
    }
  }

  @override
  void dispose() {
    _detail.dispose();
    super.dispose();
  }

  // 지도 움직임이 멈췄을 때 불림: 그 가운데 좌표의 주소를 서버에 물어봄
  Future<void> _onMoveEnd(double lat, double lng) async {
    // 처음 위치 표시나 같은 자리 알림은 무시 (약 1m 안쪽)
    if ((lat - _lat).abs() < 0.00001 && (lng - _lng).abs() < 0.00001) return;

    final myNo = ++_requestNo;
    setState(() {
      _lat = lat;
      _lng = lng;
      _loading = true;
      _error = null;
      _moved = true;
    });
    try {
      final found = await AppScope.of(context).api.reverseGeocode(lat, lng);
      // 화면이 닫혔거나 그 사이 더 새로운 이동이 있으면 이 응답은 버림
      if (!mounted || myNo != _requestNo) return;
      setState(() {
        _roadAddress = found.roadAddress;
        _jibun = found.jibun;
        _loading = false;
      });
    } on ApiException catch (e) {
      if (!mounted || myNo != _requestNo) return;
      setState(() {
        _error = e.message;
        _loading = false;
      });
    } catch (_) {
      if (!mounted || myNo != _requestNo) return;
      setState(() {
        _error = '주소를 확인하지 못했어요. 잠시 후 다시 시도해 주세요';
        _loading = false;
      });
    }
  }

  // 내 위치로 지도를 옮김 (주소는 지도 이동이 끝나면 위 _onMoveEnd 로 바뀜)
  Future<void> _goToMyLocation() async {
    if (_locating) return;
    setState(() => _locating = true);
    try {
      final enabled = await Geolocator.isLocationServiceEnabled();
      if (!enabled) {
        if (mounted) showToast(context, '기기의 위치 서비스를 켜 주세요');
        return;
      }

      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied) {
        if (mounted) showToast(context, '위치 권한을 허용해야 현재 위치로 이동할 수 있어요');
        return;
      }
      if (permission == LocationPermission.deniedForever) {
        if (mounted) showToast(context, '설정에서 위치 권한을 허용해 주세요');
        return;
      }

      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 10),
        ),
      );
      await _mapController.moveTo(position.latitude, position.longitude);
      // 지도가 움직임 끝 알림을 주지 않는 경우에도 주소가 바뀌도록 직접 한 번 더 부름
      // (같은 자리면 _onMoveEnd 안에서 무시됨)
      await _onMoveEnd(position.latitude, position.longitude);
    } catch (_) {
      if (mounted) showToast(context, '현재 위치를 가져오지 못했어요');
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  bool get _canSave => _detail.text.trim().isNotEmpty && !_loading && _error == null && !_saving;

  Future<void> _save() async {
    setState(() => _saving = true);
    final app = AppScope.of(context).app;
    final editing = widget.editing;
    try {
      // 핀이 가리키는 위치의 주소와 좌표를 그대로 보냄 (좌표가 있으면 서버가 카카오를 다시 부르지 않음)
      if (editing == null) {
        await app.addAddress(
          label: _label,
          address: _roadAddress,
          detail: _detail.text.trim(),
          jibun: _jibun,
          lat: _lat,
          lng: _lng,
        );
      } else {
        // 수정: 새 주소를 만들지 않고 기존 주소를 고침 (기본 주소 여부는 그대로)
        await app.updateAddress(
          editing.addressId,
          label: _label,
          address: _roadAddress,
          detail: _detail.text.trim(),
          lat: _lat,
          lng: _lng,
        );
      }
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      showToast(context, e.message);
      return;
    }
    if (!mounted) return;
    showToast(context, editing == null ? '주소를 저장했어요' : '주소를 수정했어요');
    Navigator.of(context).pop();
  }

  // 지도 영역: 키가 있으면 실제 카카오맵, 없으면 기존 가짜 지도
  Widget _mapArea(double height) {
    if (!MapConfig.ready) {
      return SizedBox(
        height: height,
        child: FakeMap(
          markers: [
            MapMarker(
              position: const Alignment(0, -0.1),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: const BoxDecoration(color: AppColors.primary, shape: BoxShape.circle),
                child: Text('여기로\n배달', textAlign: TextAlign.center,
                    style: AppText.small.copyWith(color: Colors.white, fontWeight: FontWeight.w600)),
              ),
            ),
          ],
        ),
      );
    }
    return SizedBox(
      height: height,
      child: PinMap(
        lat: widget.result.lat ?? _defaultLat,
        lng: widget.result.lng ?? _defaultLng,
        controller: _mapController,
        onMoveEnd: _onMoveEnd,
      ),
    );
  }

  // "현재 위치로 이동" 버튼 (지도 위에 올리면 웹에서 터치가 지도로 먹힐 수 있어서 지도 아래에 둠)
  Widget _myLocationButton() {
    return InkWell(
      onTap: _locating ? null : _goToMyLocation,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
        child: Row(
          children: [
            if (_locating)
              const SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.primary),
              )
            else
              const Icon(Icons.my_location, size: 18, color: AppColors.primary),
            const SizedBox(width: 8),
            Text(
              _locating ? '현재 위치 확인 중...' : '현재 위치로 이동',
              style: AppText.bodyBold.copyWith(color: AppColors.primary),
            ),
          ],
        ),
      ),
    );
  }

  // 주소 문구: 찾는 중 / 못 찾음 / 정상
  Widget _addressBlock() {
    if (_loading) {
      return Row(
        children: [
          const SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.primary),
          ),
          const SizedBox(width: 10),
          Text('주소를 확인하고 있어요...', style: AppText.title),
        ],
      );
    }
    if (_error != null) {
      return Text(_error!, style: AppText.title.copyWith(color: AppColors.danger));
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(_roadAddress, style: AppText.title),
        // 수정 화면은 지번을 서버가 저장하지 않아 처음에는 비어 있음 (지도를 움직이면 채워짐)
        if (_jibun.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(_jibun, style: AppText.caption),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    // 지도 높이: 화면의 35% (너무 작거나 크지 않게 제한)
    final mapHeight = (MediaQuery.sizeOf(context).height * 0.35).clamp(220.0, 340.0);

    return Scaffold(
      appBar: SubAppBar(title: widget.editing == null ? '주소 위치 확인' : '주소 수정'),
      // 지도는 스크롤 영역 밖에 둠: 지도를 손으로 끌 때 화면이 같이 스크롤되지 않게
      body: Column(
        children: [
          _mapArea(mapHeight),
          if (MapConfig.ready) _myLocationButton(),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
              children: [
                _addressBlock(),
                if (_moved && !_loading && _error == null) ...[
                  const SizedBox(height: 12),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
                    decoration: BoxDecoration(
                      color: AppColors.dangerLight,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      '표시된 주소가 맞는지 확인해주세요.',
                      textAlign: TextAlign.center,
                      style: AppText.small.copyWith(color: AppColors.danger),
                    ),
                  ),
                ],
                const SizedBox(height: 24),
                AppInput(
                  label: '상세주소',
                  hint: '동·호수를 입력해주세요',
                  controller: _detail,
                  onChanged: (_) => setState(() {}),
                ),
                const SizedBox(height: 20),
                Text('주소 이름', style: AppText.caption.copyWith(color: AppColors.textPrimary)),
                const SizedBox(height: 8),
                Row(
                  children: [
                    for (final label in ['집', '회사', '기타']) ...[
                      ChoiceChipBox(
                        label: label,
                        selected: _label == label,
                        expand: true,
                        onTap: () => setState(() => _label = label),
                      ),
                      if (label != '기타') const SizedBox(width: 8),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: BottomCta(
        child: PrimaryButton(
          label: widget.editing == null ? '이 위치로 주소 저장' : '수정 내용 저장',
          loading: _saving,
          onPressed: _canSave ? _save : null,
        ),
      ),
    );
  }
}
