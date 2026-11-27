import 'package:material_ui/material_ui.dart';

import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';
import '../../state/app_scope.dart';
import 'address_confirm_screen.dart';

/// USR-02_주소검색_결과
class AddressSearchScreen extends StatefulWidget {
  const AddressSearchScreen({super.key});

  @override
  State<AddressSearchScreen> createState() => _AddressSearchScreenState();
}

class _AddressSearchScreenState extends State<AddressSearchScreen> {
  final _keyword = TextEditingController(text: '월드컵북로 21');
  List<AddressSearchResult>? _results;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_results == null) _search();
  }

  @override
  void dispose() {
    _keyword.dispose();
    super.dispose();
  }

  Future<void> _search() async {
    final results = await AppScope.of(context).api.searchAddress(_keyword.text);
    if (mounted) setState(() => _results = results);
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
            hint: '도로명, 건물명 또는 지번',
            controller: _keyword,
            prefixIcon: Icons.search,
            onSubmitted: (_) => _search(),
          ),
          const SizedBox(height: 20),
          if (results != null) ...[
            Text('검색 결과 ${results.length}건', style: AppText.caption),
            const SizedBox(height: 12),
            for (final r in results) ...[
              CardBox(
                onTap: () => Navigator.of(context).pushReplacement(
                  MaterialPageRoute(builder: (_) => AddressConfirmScreen(result: r)),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(r.roadAddress, style: AppText.body),
                          const SizedBox(height: 6),
                          Text('${r.buildingName}  ·  ${r.zipCode}', style: AppText.small),
                        ],
                      ),
                    ),
                    const Icon(Icons.chevron_right, color: AppColors.textSecondary),
                  ],
                ),
              ),
              const SizedBox(height: 12),
            ],
          ],
          const SizedBox(height: 28),
          Text('도로명, 건물명 또는 지번으로 검색해보세요.', style: AppText.small),
        ],
      ),
    );
  }
}
