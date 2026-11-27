import 'package:material_ui/material_ui.dart';

import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';
import '../../state/app_scope.dart';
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
      color: selected ? AppColors.primaryLight : AppColors.section,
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
                onTap: () => showToast(context, '주소 수정은 백엔드 연동 후 지원돼요'),
                child: Text('수정', style: AppText.small),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Text('|', style: AppText.small.copyWith(color: AppColors.border)),
              ),
              InkWell(
                onTap: () => app.deleteAddress(address.addressId),
                child: Text('삭제', style: AppText.small),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
