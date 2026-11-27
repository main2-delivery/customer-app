import 'package:material_ui/material_ui.dart';

import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../state/app_scope.dart';
import 'address_list_screen.dart';
import 'address_search_screen.dart';

/// USR-02_주소선택_바텀시트
Future<void> showAddressSheet(BuildContext context) {
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    builder: (sheetContext) => const _AddressSheet(),
  );
}

class _AddressSheet extends StatelessWidget {
  const _AddressSheet();

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context).app;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        child: ListenableBuilder(
          listenable: app,
          builder: (context, _) => Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Expanded(child: Text('배달받을 주소', style: AppText.subtitle)),
                  TextButton(
                    onPressed: () {
                      final navigator = Navigator.of(context);
                      navigator.pop();
                      navigator.push(MaterialPageRoute(builder: (_) => const AddressListScreen()));
                    },
                    child: Text('편집', style: AppText.caption),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              for (final a in app.addresses)
                InkWell(
                  onTap: () async {
                    await app.setDefaultAddress(a.addressId);
                    if (context.mounted) Navigator.of(context).pop();
                  },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          a.isDefault ? '${a.label}  ·  기본 주소' : a.label,
                          style: AppText.bodyBold.copyWith(color: a.isDefault ? AppColors.primary : AppColors.textPrimary),
                        ),
                        const SizedBox(height: 4),
                        Text('${a.address}\n${a.addressDetail}', style: AppText.caption),
                      ],
                    ),
                  ),
                ),
              const SizedBox(height: 24),
              SectionBox(
                color: AppColors.primaryLight,
                padding: const EdgeInsets.symmetric(vertical: 16),
                onTap: () {
                  final navigator = Navigator.of(context);
                  navigator.pop();
                  navigator.push(MaterialPageRoute(builder: (_) => const AddressSearchScreen()));
                },
                child: Center(
                  child: Text('+ 새 주소 추가', style: AppText.bodyBold.copyWith(color: AppColors.primary)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
