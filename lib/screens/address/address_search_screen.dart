import 'dart:async';

import 'package:geolocator/geolocator.dart'
    show Geolocator, LocationAccuracy, LocationPermission, LocationSettings;
import 'package:material_ui/material_ui.dart';

import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/api.dart';
import '../../data/models.dart';
import '../../state/app_scope.dart';
import 'address_confirm_screen.dart';

/// USR-02_주소검색_결과
/// - 두 글자 이상 치면 잠깐 멈췄을 때 자동으로 검색 (배민처럼 일부만 쳐도 후보가 나옴)
/// - "현재 위치로 찾기"는 기기 위치 → 서버가 주소로 변환 → 확인 화면으로 이동
class AddressSearchScreen extends StatefulWidget {
  const AddressSearchScreen({super.key});

  @override
  State<AddressSearchScreen> createState() => _AddressSearchScreenState();
}

class _AddressSearchScreenState extends State<AddressSearchScreen> {
  final _keyword = TextEditingController();

  // 마지막 입력 후 잠깐 기다렸다가 검색하기 위한 타이머 (글자마다 서버를 부르지 않으려고)
  Timer? _timer;

  // 검색 요청 번호: 예전 요청의 응답이 늦게 와서 최신 결과를 덮어쓰는 것을 막음
  int _requestNo = 0;

  List<AddressSearchResult>? _results; // null 이면 아직 검색 전
  bool _searching = false; // 검색 중인지
  bool _locating = false; // 현재 위치 찾는 중인지

  @override
  void dispose() {
    _timer?.cancel();
    _keyword.dispose();
    super.dispose();
  }

  // 글자가 바뀔 때마다 불림: 0.5초 동안 더 안 치면 검색
  void _onChanged(String text) {
    _timer?.cancel();
    final word = text.trim();
    if (word.length < 2) {
      // 한 글자 이하면 검색하지 않고 결과도 비움 (이전 요청 응답은 무시)
      _requestNo++;
      setState(() {
        _results = null;
        _searching = false;
      });
      return;
    }
    _timer = Timer(const Duration(milliseconds: 500), () => _search(word));
  }

  // 키보드의 검색(엔터)을 누르면 기다리지 않고 바로 검색
  void _onSubmitted(String text) {
    _timer?.cancel();
    final word = text.trim();
    if (word.isNotEmpty) {
      _search(word);
    }
  }

  Future<void> _search(String word) async {
    final myNo = ++_requestNo; // 이번 요청의 번호
    setState(() => _searching = true);
    try {
      final results = await AppScope.of(context).api.searchAddress(word);
      // 화면이 닫혔거나, 그 사이 새 검색이 시작됐으면 이 결과는 버림
      if (!mounted || myNo != _requestNo) return;
      setState(() {
        _results = results;
        _searching = false;
      });
    } on ApiException catch (e) {
      if (!mounted || myNo != _requestNo) return;
      setState(() => _searching = false);
      showToast(context, e.message);
    } catch (_) {
      if (!mounted || myNo != _requestNo) return;
      setState(() => _searching = false);
      showToast(context, '검색 중 문제가 생겼어요. 잠시 후 다시 시도해 주세요');
    }
  }

  // 현재 위치로 찾기
  Future<void> _findByCurrentLocation() async {
    if (_locating) return;
    setState(() => _locating = true);
    try {
      // 1) 기기의 위치 서비스(GPS)가 켜져 있는지
      final enabled = await Geolocator.isLocationServiceEnabled();
      if (!enabled) {
        if (mounted) showToast(context, '기기의 위치 서비스를 켜 주세요');
        return;
      }

      // 2) 위치 권한 확인 (처음이면 허용 팝업이 뜸)
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied) {
        if (mounted) showToast(context, '위치 권한을 허용해야 현재 위치로 찾을 수 있어요');
        return;
      }
      if (permission == LocationPermission.deniedForever) {
        if (mounted) showToast(context, '설정에서 위치 권한을 허용해 주세요');
        return;
      }

      // 3) 현재 좌표 가져오기 (10초 안에 못 구하면 오류)
      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 10),
        ),
      );

      // 4) 서버에 좌표를 보내 주소로 바꿈
      if (!mounted) return;
      final result = await AppScope.of(context).api.reverseGeocode(position.latitude, position.longitude);

      // 5) 찾은 주소로 바로 확인 화면 이동
      if (!mounted) return;
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(builder: (_) => AddressConfirmScreen(result: result)),
      );
    } on ApiException catch (e) {
      if (mounted) showToast(context, e.message);
    } catch (_) {
      if (mounted) showToast(context, '현재 위치를 가져오지 못했어요');
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  // 결과 한 건: 이름이 있으면 이름을 크게, 도로명·지번 주소는 아래에
  Widget _resultCard(AddressSearchResult r) {
    final hasName = r.buildingName.isNotEmpty;
    final title = hasName ? r.buildingName : r.roadAddress;
    final subLines = <String>[];
    if (hasName) subLines.add(r.roadAddress);
    if (r.jibun.isNotEmpty && r.jibun != r.roadAddress) subLines.add('[지번] ${r.jibun}');

    return CardBox(
      onTap: () => Navigator.of(context).pushReplacement(
        MaterialPageRoute(builder: (_) => AddressConfirmScreen(result: r)),
      ),
      child: Row(
        children: [
          const Icon(Icons.location_on_outlined, size: 20, color: AppColors.textSecondary),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: AppText.bodyBold),
                for (final line in subLines) ...[
                  const SizedBox(height: 4),
                  Text(line, style: AppText.small),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  // "현재 위치로 찾기" 버튼
  Widget _locationButton() {
    return InkWell(
      onTap: _locating ? null : _findByCurrentLocation,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14),
        decoration: BoxDecoration(
          color: AppColors.primaryLight,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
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
              _locating ? '현재 위치 확인 중...' : '현재 위치로 찾기',
              style: AppText.bodyBold.copyWith(color: AppColors.primary),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final results = _results;
    return Scaffold(
      appBar: const SubAppBar(title: '배달 주소 검색'),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
        children: [
          AppInput(
            hint: '건물명, 도로명 또는 지번으로 검색',
            controller: _keyword,
            prefixIcon: Icons.search,
            onChanged: _onChanged,
            onSubmitted: _onSubmitted,
          ),
          const SizedBox(height: 12),
          _locationButton(),
          const SizedBox(height: 20),
          if (_searching)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 24),
              child: Center(child: CircularProgressIndicator(color: AppColors.primary)),
            )
          else if (results == null)
            Text('예) 관악구청, 서울대학교, 월드컵북로 21', style: AppText.small)
          else if (results.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 24),
              child: Center(child: Text('검색 결과가 없어요. 다른 검색어로 찾아보세요.', style: AppText.small)),
            )
          else ...[
            Text('검색 결과 ${results.length}건', style: AppText.caption),
            const SizedBox(height: 12),
            for (final r in results) ...[
              _resultCard(r),
              const SizedBox(height: 12),
            ],
          ],
        ],
      ),
    );
  }
}
