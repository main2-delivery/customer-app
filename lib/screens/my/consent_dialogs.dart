import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/api.dart';
import '../../data/models.dart';
import '../../state/app_scope.dart';

/// 수신 동의·철회 한 건 (처리 결과 안내용)
class ConsentChange {
  const ConsentChange({required this.label, required this.agreed, required this.at});

  final String label; // "혜택 알림", "야간 혜택 알림"
  final bool agreed;
  final DateTime at;
}

/// 이전 설정과 새 설정을 비교해서 혜택·야간 동의가 바뀐 것만 골라냄
List<ConsentChange> consentChanges(NotificationSettings before, NotificationSettings after) {
  final now = DateTime.now();
  return [
    if (before.marketingPush != after.marketingPush)
      ConsentChange(label: '혜택 알림', agreed: after.marketingPush, at: after.marketingPushAt ?? now),
    if (before.nightPush != after.nightPush)
      ConsentChange(label: '야간 혜택 알림 (21시~08시)', agreed: after.nightPush, at: after.nightPushAt ?? now),
  ];
}

/// 수신 동의·철회 처리 결과 안내 (정보통신망법: 전송자, 처리 일자, 처리 내용을 알려야 함)
Future<void> showConsentResult(BuildContext context, List<ConsentChange> changes) {
  if (changes.isEmpty) return Future.value();
  return showDialog<void>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('수신 동의 처리 결과', style: AppText.subtitle),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final c in changes) ...[
            Text('${c.label} 수신에 ${c.agreed ? '동의' : '동의 철회'}했어요.', style: AppText.bodyBold),
            const SizedBox(height: 6),
          ],
          const SizedBox(height: 6),
          _ResultRow(title: '전송자', value: '띱(DDIP)'),
          _ResultRow(title: '처리 일자', value: dateTimeDot(changes.first.at)),
          _ResultRow(
            title: '처리 내용',
            value: changes.map((c) => '${c.label} ${c.agreed ? '수신 동의' : '수신 거부'}').join('\n'),
          ),
          const SizedBox(height: 8),
          Text('마이 > 설정에서 언제든 바꿀 수 있어요.', style: AppText.small),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(dialogContext).pop(), child: const Text('확인')),
      ],
    ),
  );
}

class _ResultRow extends StatelessWidget {
  const _ResultRow({required this.title, required this.value});

  final String title;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(width: 72, child: Text(title, style: AppText.caption)),
          Expanded(child: Text(value, style: AppText.caption.copyWith(color: AppColors.textPrimary))),
        ],
      ),
    );
  }
}

/// 혜택 알림 동의가 필요할 때 (예: 쿠폰 오픈 알림 신청) 동의를 묻고, 동의하면 서버에 저장 + 처리 결과 안내
/// 동의까지 끝나면 true
Future<bool> requestMarketingConsent(BuildContext context, {String reason = '쿠폰·이벤트 소식을 알림으로 받으려면'}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('혜택 알림을 받아 볼까요?', style: AppText.subtitle),
      content: Text(
        '$reason 혜택 알림 수신 동의가 필요해요.\n'
        '선착순 쿠폰·타임딜 같은 혜택 소식을 보내 드려요. (광고성 정보)\n\n'
        '밤 9시~아침 8시에는 따로 동의하지 않으면 보내지 않아요.',
        style: AppText.body,
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(dialogContext).pop(false), child: const Text('다음에')),
        TextButton(onPressed: () => Navigator.of(dialogContext).pop(true), child: const Text('동의하기')),
      ],
    ),
  );
  if (ok != true || !context.mounted) return false;
  try {
    final api = AppScope.of(context).api;
    final before = await api.getNotificationSettings();
    final after = await api.updateNotificationSettings(marketingPush: true);
    if (!context.mounted) return true;
    await showConsentResult(context, consentChanges(before, after));
    return true;
  } on ApiException catch (e) {
    if (context.mounted) showToast(context, e.message);
    return false;
  } catch (_) {
    if (context.mounted) showToast(context, '잠시 후 다시 시도해 주세요.');
    return false;
  }
}
