import 'package:material_ui/material_ui.dart';

/// 피그마 '한입배달' 변수 기준 색상 (앱 이름은 띱)
class AppColors {
  static const primary = Color(0xFFFF6B35);
  static const primaryLight = Color(0xFFFFF1EB); // 주황 연한 배경 (선택된 칩, 배달 주소 카드)
  static const textPrimary = Color(0xFF191F28);
  static const textSecondary = Color(0xFF6B7684);
  static const textTertiary = Color(0xFFB0B8C1);
  static const background = Color(0xFFFFFFFF);
  static const warmBackground = Color(0xFFFFF7F2); // 홈처럼 주황 헤더가 있는 화면의 바탕
  static const primarySoft = Color(0xFFFFB08F); // 어두운 배경 위 주황 글자
  static const section = Color(0xFFF7F8FA); // 회색 카드·입력칸 배경
  static const border = Color(0xFFE5E8EB);
  static const success = Color(0xFF12B886);
  static const successLight = Color(0xFFE6F8F1);
  static const danger = Color(0xFFF04452);
  static const dangerLight = Color(0xFFFFEBEE);
  static const star = Color(0xFFFFC233);
  static const mapBlock = Color(0xFFEFF1F4);
  static const mapPark = Color(0xFFDDEFD9);
  static const mapWater = Color(0xFFD6ECF7);
}

/// 피그마 텍스트 스타일 (Noto Sans KR)
class AppText {
  static const _family = 'Noto Sans KR';

  static const headline = TextStyle(
      fontFamily: _family, fontSize: 24, fontWeight: FontWeight.w700, height: 1.35, color: AppColors.textPrimary);
  static const title = TextStyle(
      fontFamily: _family, fontSize: 20, fontWeight: FontWeight.w700, height: 1.4, color: AppColors.textPrimary);
  static const subtitle = TextStyle(
      fontFamily: _family, fontSize: 17, fontWeight: FontWeight.w600, height: 1.4, color: AppColors.textPrimary);
  static const price = TextStyle(
      fontFamily: _family, fontSize: 17, fontWeight: FontWeight.w700, height: 1.4, color: AppColors.textPrimary);
  static const body = TextStyle(
      fontFamily: _family, fontSize: 15, fontWeight: FontWeight.w400, height: 1.45, color: AppColors.textPrimary);
  static const bodyBold = TextStyle(
      fontFamily: _family, fontSize: 15, fontWeight: FontWeight.w600, height: 1.45, color: AppColors.textPrimary);
  static const caption = TextStyle(
      fontFamily: _family, fontSize: 13.5, fontWeight: FontWeight.w400, height: 1.45, color: AppColors.textSecondary);
  static const small = TextStyle(
      fontFamily: _family, fontSize: 12.5, fontWeight: FontWeight.w400, height: 1.4, color: AppColors.textSecondary);
  static const button = TextStyle(
      fontFamily: _family, fontSize: 16, fontWeight: FontWeight.w700, height: 1.4, color: Colors.white);
}

/// 피그마 Card Shadow: #191F28 6% / y 4 / blur 16
const List<BoxShadow> cardShadow = [
  BoxShadow(color: Color(0x0F191F28), offset: Offset(0, 4), blurRadius: 16),
];

/// 헤더 위에 떠 있는 카드용 조금 더 진한 그림자
const List<BoxShadow> cardShadowStrong = [
  BoxShadow(color: Color(0x14191F28), offset: Offset(0, 8), blurRadius: 24),
];

ThemeData buildAppTheme() {
  return ThemeData(
    useMaterial3: true,
    fontFamily: 'Noto Sans KR',
    // 리디자인: 화면 바탕은 따뜻한 연주황, 내용은 흰 카드
    scaffoldBackgroundColor: AppColors.warmBackground,
    colorScheme: ColorScheme.fromSeed(
      seedColor: AppColors.primary,
      primary: AppColors.primary,
      surface: AppColors.background,
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: AppColors.warmBackground,
      foregroundColor: AppColors.textPrimary,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleSpacing: 0,
      titleTextStyle: AppText.subtitle,
    ),
    // 앱 전체 기본 아이콘·로딩 색
    progressIndicatorTheme: const ProgressIndicatorThemeData(color: AppColors.primary),
    dividerTheme: const DividerThemeData(color: AppColors.border, thickness: 1, space: 1),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: AppColors.background,
      surfaceTintColor: Colors.transparent,
      showDragHandle: true,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    ),
    dialogTheme: const DialogThemeData(
      backgroundColor: AppColors.background,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(20))),
    ),
    snackBarTheme: const SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: AppColors.textPrimary,
    ),
  );
}
