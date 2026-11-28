import 'package:material_ui/material_ui.dart';

import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/api.dart';
import '../../data/models.dart';
import '../../state/app_scope.dart';
import '../common/fake_map.dart';

/// USR-02_핀확인_상세주소
class AddressConfirmScreen extends StatefulWidget {
  const AddressConfirmScreen({super.key, required this.result});

  final AddressSearchResult result;

  @override
  State<AddressConfirmScreen> createState() => _AddressConfirmScreenState();
}

class _AddressConfirmScreenState extends State<AddressConfirmScreen> {
  final _detail = TextEditingController();
  String _label = '집';
  bool _saving = false;

  @override
  void dispose() {
    _detail.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      await AppScope.of(context).app.addAddress(
            label: _label,
            address: widget.result.roadAddress,
            detail: _detail.text.trim(),
            jibun: widget.result.jibun,
            lat: widget.result.lat,
            lng: widget.result.lng,
          );
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      showToast(context, e.message);
      return;
    }
    if (!mounted) return;
    showToast(context, '주소를 저장했어요');
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: const SubAppBar(title: '주소 위치 확인'),
      body: ListView(
        children: [
          SizedBox(
            height: 240,
            child: FakeMap(
              markers: [
                MapMarker(
                  position: const Alignment(0, -0.1),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    decoration: const BoxDecoration(color: AppColors.primary, shape: BoxShape.circle),
                    child: Text('여기로\n배달', textAlign: TextAlign.center,
                        style: AppText.small.copyWith(color: Colors.white, fontSize: 10)),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(widget.result.roadAddress, style: AppText.title),
                const SizedBox(height: 6),
                Text(widget.result.jibun, style: AppText.caption),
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
          label: '이 위치로 주소 저장',
          loading: _saving,
          onPressed: _detail.text.trim().isEmpty ? null : _save,
        ),
      ),
    );
  }
}
