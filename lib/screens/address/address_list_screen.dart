import 'package:material_ui/material_ui.dart';

import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/api.dart';
import '../../data/models.dart';
import '../../state/app_scope.dart';
import 'address_confirm_screen.dart';
import 'address_search_screen.dart';

/// USR-02_저장된주소_목록 (내 배달 주소)
class AddressListScreen extends StatelessWidget {
  const AddressListScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context).app;
    return Scaffold(
      appBar: const SubAppBar(title: '내 배달 주소'),
      body: ListenableBuilder(
        listenable: app,
        builder: (context, _) => ListView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          children: [
            const Text('어디로 배달해드릴까요?', style: AppText.title),
            const SizedBox(height: 24),
            if (app.addresses.isEmpty)
              const EmptyView(emoji: '📍', message: '저장된 주소가 없어요.\n새 주소를 추가해주세요.'),
            for (final a in app.addresses) ...[
              _AddressCard(address: a),
              const SizedBox(height: 14),
            ],
          ],
        ),
      ),
      bottomNavigationBar: BottomCta(
        child: PrimaryButton(
          label: '+ 새 주소 추가',
          onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const AddressSearchScreen())),
        ),
      ),
    );
  }
}

class _AddressCard extends StatelessWidget {
  const _AddressCard({required this.address});

  final Address address;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context).app;
    final selected = address.isDefault;
    return SectionBox(
      color: selected ? AppColors.primaryLight : AppColors.background,
      padding: const EdgeInsets.all(18),
      onTap: () => app.setDefaultAddress(address.addressId),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                selected ? Icons.radio_button_checked : Icons.radio_button_unchecked,
                size: 20,
                color: selected ? AppColors.primary : AppColors.textSecondary,
              ),
              const SizedBox(width: 8),
              Text(address.label, style: AppText.subtitle),
              const SizedBox(width: 12),
              if (selected)
                const StatusBadge('기본 주소', color: AppColors.primary, background: Colors.white),
            ],
          ),
          const SizedBox(height: 12),
          Text(address.address, style: AppText.body),
          const SizedBox(height: 2),
          Text(address.addressDetail, style: AppText.caption),
          const SizedBox(height: 12),
          Row(
            children: [
              InkWell(
                // 저장된 주소·상세주소·이름·위치를 채운 채로 위치 확인 화면을 엶
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => AddressConfirmScreen(
                      result: AddressSearchResult(
                        roadAddress: address.address,
                        buildingName: '',
                        zipCode: '',
                        jibun: address.jibun ?? '',
                        lat: address.lat,
                        lng: address.lng,
                      ),
                      editing: address,
                    ),
                  ),
                ),
                child: Text('수정', style: AppText.small),
              ),
              // 주소가 1개뿐이면 삭제를 보여주지 않음 (배달 주소는 항상 1개 이상)
              if (app.addresses.length > 1) ...[
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Text('|', style: AppText.small.copyWith(color: AppColors.border)),
                ),
                InkWell(
                  onTap: () async {
                    try {
                      await app.deleteAddress(address.addressId);
                    } on ApiException catch (e) {
                      // 서버가 막은 경우(마지막 1개 등) 안내 문구를 보여줌
                      if (context.mounted) showToast(context, e.message);
                    }
                  },
                  child: Text('삭제', style: AppText.small),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}
