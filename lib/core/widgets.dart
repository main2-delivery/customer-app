import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import 'theme.dart';

/// 뒤로 가기 + 제목 앱바
class SubAppBar extends StatelessWidget implements PreferredSizeWidget {
  const SubAppBar({super.key, required this.title, this.titleColor, this.actions});

  final String title;
  final Color? titleColor;
  final List<Widget>? actions;

  @override
  Size get preferredSize => const Size.fromHeight(56);

  @override
  Widget build(BuildContext context) {
    return AppBar(
      leading: IconButton(
        icon: const Icon(Icons.arrow_back_ios_new, size: 20),
        onPressed: () => Navigator.of(context).maybePop(),
      ),
      title: Text(title, style: AppText.subtitle.copyWith(color: titleColor, fontWeight: FontWeight.w700)),
      actions: actions,
    );
  }
}

/// 하단 주황 버튼 (피그마: 높이 54, 모서리 14)
class PrimaryButton extends StatelessWidget {
  const PrimaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.loading = false,
    this.secondary = false,
    this.loadingLabel,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool loading;
  final bool secondary;
  final String? loadingLabel;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null && !loading;
    final Color bg;
    final Color fg;
    if (secondary) {
      bg = AppColors.background;
      fg = AppColors.textPrimary;
    } else if (enabled || loading) {
      bg = AppColors.primary;
      fg = Colors.white;
    } else {
      bg = AppColors.border;
      fg = AppColors.textTertiary;
    }
    return SizedBox(
      width: double.infinity,
      height: 54,
      child: Material(
        color: bg,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: secondary ? const BorderSide(color: AppColors.border) : BorderSide.none,
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: enabled ? onPressed : null,
          child: Center(
            child: loading
                ? Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                      ),
                      const SizedBox(width: 10),
                      Text(loadingLabel ?? label, style: AppText.button.copyWith(color: fg)),
                    ],
                  )
                : Text(label, style: AppText.button.copyWith(color: fg)),
          ),
        ),
      ),
    );
  }
}

/// 화면 하단 고정 영역 (버튼 + 안내 문구)
class BottomCta extends StatelessWidget {
  const BottomCta({super.key, required this.child, this.caption});

  final Widget child;
  final String? caption;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
        boxShadow: [BoxShadow(color: Color(0x12191F28), offset: Offset(0, -4), blurRadius: 16)],
      ),
      child: SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (caption != null) ...[
              Text(caption!, style: AppText.small),
              const SizedBox(height: 10),
            ],
            child,
          ],
        ),
      ),
      ),
    );
  }
}

/// 둥근 영역. 리디자인 후 기본은 흰 카드(연주황 바탕 위), color를 주면 그 색 (그림자 없음)
class SectionBox extends StatelessWidget {
  const SectionBox({
    super.key,
    required this.child,
    this.color = AppColors.background,
    this.padding = const EdgeInsets.all(16),
    this.onTap,
    this.radius = 16,
  });

  final Widget child;
  final Color color;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final white = color == AppColors.background;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        boxShadow: white ? cardShadow : null,
      ),
      child: Material(
        color: color,
        borderRadius: BorderRadius.circular(radius),
        child: InkWell(
          borderRadius: BorderRadius.circular(radius),
          onTap: onTap,
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
  }
}

/// 흰 카드 + 그림자 (피그마 Card Shadow)
class CardBox extends StatelessWidget {
  const CardBox({super.key, required this.child, this.padding = const EdgeInsets.all(16), this.onTap});

  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(18),
        boxShadow: cardShadow,
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: onTap,
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
  }
}

/// 음식 사진. [imageUrl]이 있으면 실제 사진, 없거나 못 불러오면 이모지 자리 표시
class FoodImage extends StatelessWidget {
  const FoodImage({
    super.key,
    required this.emoji,
    this.imageUrl,
    this.width,
    this.height,
    this.radius = 12,
    this.grayscale = false,
  });

  final String emoji;
  final String? imageUrl;
  final double? width;
  final double? height;
  final double radius;
  final bool grayscale;

  // 네이버 지도 사진 서버. 주소 뒤에 ?type=f240_240을 붙이면 240px 작은 사진을 줌
  // (메뉴 사진 기준 원본 약 851KB → 약 12KB). f320_320, f640_640, w240 같은 다른 값은 404라 240만 씀
  static const _thumbHost = 'ldb-phinf.pstatic.net';
  static const _thumbType = 'f240_240';
  // 화면에 그리는 크기가 이 값 이하인 칸만 작은 사진을 씀 (240px = 120 x 화면 2배 밀도)
  static const _thumbMaxSize = 120.0;

  // 가로·세로가 정해져 있고 둘 다 작은 칸인지 (메뉴판 76px 사진 등)
  bool get _isSmall {
    final w = width;
    final h = height;
    if (w == null || h == null || !w.isFinite || !h.isFinite) return false;
    return w <= _thumbMaxSize && h <= _thumbMaxSize;
  }

  // 작은 사진 주소: 네이버 지도 사진이고 다른 값(?)이 안 붙어 있을 때만 type을 붙임
  String _thumbUrl(String url) {
    final uri = Uri.tryParse(url);
    if (uri == null || uri.host != _thumbHost || uri.hasQuery) return url;
    return '$url?type=$_thumbType';
  }

  @override
  Widget build(BuildContext context) {
    final url = imageUrl?.trim() ?? '';
    if (url.isEmpty) return _placeholder();
    final src = _isSmall ? _thumbUrl(url) : url;
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: SizedBox(
        width: width,
        height: height,
        child: Stack(
          fit: StackFit.expand,
          children: [
            // 작은 사진을 못 받으면 원본으로 한 번 더 시도
            _network(context, src, src == url ? null : url),
            // 영업 종료 가게는 흐리게
            if (grayscale) const ColoredBox(color: Color(0x99FFFFFF)),
          ],
        ),
      ),
    );
  }

  // 사진 불러오기. 실패하면 retryUrl(원본)로 다시, 그것도 실패하면 이모지 자리 표시
  Widget _network(BuildContext context, String src, String? retryUrl) {
    Widget onError() => retryUrl != null ? _network(context, retryUrl, null) : _placeholder();

    if (kIsWeb) {
      // 웹: 브라우저가 알아서 캐시함
      // 가게 사진은 다른 사이트(네이버) 주소라 CORS로 막힐 수 있음 → 막히면 <img> 태그로 대신 띄움
      return Image.network(
        src,
        fit: BoxFit.cover,
        webHtmlElementStrategy: WebHtmlElementStrategy.prefer,
        loadingBuilder: (context, child, progress) => progress == null ? child : _placeholder(),
        errorBuilder: (context, error, stack) => onError(),
      );
    }

    // 폰 앱: 기기 저장소에 캐시해서 다음에 열 때 다시 안 받음
    // memCacheWidth: 메모리에는 화면에 그릴 크기만큼만 줄여서 올림 (원본 크기로 올리면 메모리 낭비)
    final w = width;
    final cacheWidth = (w != null && w.isFinite) ? (w * MediaQuery.devicePixelRatioOf(context)).round() : null;
    return CachedNetworkImage(
      imageUrl: src,
      fit: BoxFit.cover,
      memCacheWidth: cacheWidth,
      placeholder: (context, url) => _placeholder(),
      errorWidget: (context, url, error) => onError(),
    );
  }

  Widget _placeholder() {
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: Container(
        width: width,
        height: height,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: grayscale
                ? const [Color(0xFFEDEFF2), Color(0xFFDDE1E6)]
                : const [Color(0xFFFFE3D3), Color(0xFFF6C9A8)],
          ),
        ),
        alignment: Alignment.center,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final base = constraints.biggest.shortestSide;
            final size = base.isFinite ? base * 0.42 : 40.0;
            return Opacity(
              opacity: grayscale ? 0.4 : 1,
              child: Text(emoji, style: TextStyle(fontSize: size.clamp(16.0, 96.0))),
            );
          },
        ),
      ),
    );
  }
}

/// 작은 상태 뱃지 (영업 중, 배달 완료, 주문 취소 …)
class StatusBadge extends StatelessWidget {
  const StatusBadge(this.text, {super.key, required this.color, required this.background});

  const StatusBadge.success(this.text, {super.key})
      : color = AppColors.success,
        background = AppColors.successLight;

  const StatusBadge.danger(this.text, {super.key})
      : color = AppColors.danger,
        background = AppColors.dangerLight;

  const StatusBadge.neutral(this.text, {super.key})
      : color = AppColors.textSecondary,
        background = AppColors.section;

  const StatusBadge.primary(this.text, {super.key})
      : color = AppColors.primary,
        background = AppColors.primaryLight;

  final String text;
  final Color color;
  final Color background;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(999)),
      child: Text(text, style: AppText.small.copyWith(color: color, fontWeight: FontWeight.w600)),
    );
  }
}

/// 별점 표시 / 선택
class StarRow extends StatelessWidget {
  const StarRow({super.key, required this.rating, this.size = 18, this.onChanged});

  final double rating;
  final double size;
  final ValueChanged<int>? onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: List.generate(5, (i) {
        final filled = rating >= i + 1;
        final half = !filled && rating > i;
        final icon = Icon(
          filled ? Icons.star_rounded : (half ? Icons.star_half_rounded : Icons.star_outline_rounded),
          size: size,
          color: AppColors.star,
        );
        if (onChanged == null) return icon;
        return GestureDetector(onTap: () => onChanged!(i + 1), child: icon);
      }),
    );
  }
}

/// − 1 + 수량 조절 (1~99)
class QuantityStepper extends StatelessWidget {
  const QuantityStepper({
    super.key,
    required this.value,
    required this.onChanged,
    this.min = 1,
    this.max = 99,
    this.background = AppColors.section,
  });

  final int value;
  final ValueChanged<int> onChanged;
  final int min;
  final int max;
  final Color background;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(12),
        border: background == AppColors.background ? Border.all(color: AppColors.border) : null,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.remove, size: 18),
            onPressed: value > min ? () => onChanged(value - 1) : null,
          ),
          SizedBox(width: 24, child: Text('$value', textAlign: TextAlign.center, style: AppText.bodyBold)),
          IconButton(
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.add, size: 18),
            onPressed: value < max ? () => onChanged(value + 1) : null,
          ),
        ],
      ),
    );
  }
}

/// 회색 입력칸 (피그마: 배경 F7F8FA, 모서리 14, 에러 시 빨간 테두리)
class AppInput extends StatelessWidget {
  const AppInput({
    super.key,
    this.label,
    this.hint,
    this.controller,
    this.errorText,
    this.helperText,
    this.obscure = false,
    this.suffix,
    this.keyboardType,
    this.maxLines = 1,
    this.maxLength,
    this.onChanged,
    this.prefixIcon,
    this.onSubmitted,
  });

  final String? label;
  final String? hint;
  final TextEditingController? controller;
  final String? errorText;
  final String? helperText;
  final bool obscure;
  final Widget? suffix;
  final TextInputType? keyboardType;
  final int maxLines;
  final int? maxLength;
  final ValueChanged<String>? onChanged;
  final IconData? prefixIcon;
  final ValueChanged<String>? onSubmitted;

  @override
  Widget build(BuildContext context) {
    final hasError = errorText != null;
    OutlineInputBorder border(Color color) => OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: color, width: 1.2),
        );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (label != null) ...[
          Text(label!, style: AppText.bodyBold),
          const SizedBox(height: 8),
        ],
        TextField(
          controller: controller,
          obscureText: obscure,
          keyboardType: keyboardType,
          maxLines: maxLines,
          maxLength: maxLength,
          onChanged: onChanged,
          onSubmitted: onSubmitted,
          style: AppText.body.copyWith(color: hasError ? AppColors.danger : AppColors.textPrimary),
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: AppText.body.copyWith(color: AppColors.textTertiary),
            filled: true,
            fillColor: AppColors.background,
            isDense: true,
            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
            prefixIcon: prefixIcon == null ? null : Icon(prefixIcon, size: 20, color: AppColors.textSecondary),
            suffixIcon: suffix == null ? null : Padding(padding: const EdgeInsets.all(6), child: suffix),
            counterStyle: AppText.small,
            enabledBorder: hasError ? border(AppColors.danger) : border(AppColors.border),
            focusedBorder: hasError ? border(AppColors.danger) : border(AppColors.primary),
            border: border(AppColors.border),
          ),
        ),
        if (hasError || helperText != null) ...[
          const SizedBox(height: 6),
          Text(
            errorText ?? helperText!,
            style: AppText.small.copyWith(color: hasError ? AppColors.danger : AppColors.textSecondary),
          ),
        ],
      ],
    );
  }
}

/// 둥근 선택 칩 (거리순/별점순, 집/회사/기타, 카드/간편결제)
class ChoiceChipBox extends StatelessWidget {
  const ChoiceChipBox({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.leadingDot = false,
    this.expand = false,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final bool leadingDot;
  final bool expand;

  @override
  Widget build(BuildContext context) {
    final child = Material(
      color: selected ? AppColors.primary : AppColors.background,
      shape: StadiumBorder(side: BorderSide(color: selected ? AppColors.primary : AppColors.border)),
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 11),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (leadingDot) ...[
                Icon(
                  selected ? Icons.radio_button_checked : Icons.radio_button_unchecked,
                  size: 16,
                  color: selected ? Colors.white : AppColors.textTertiary,
                ),
                const SizedBox(width: 6),
              ],
              Text(
                label,
                style: AppText.caption.copyWith(
                  color: selected ? Colors.white : AppColors.textSecondary,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
    return expand ? Expanded(child: child) : child;
  }
}

/// 왼쪽 라벨 · 오른쪽 금액 한 줄
class AmountRow extends StatelessWidget {
  const AmountRow({super.key, required this.label, required this.value, this.emphasize = false});

  final String label;
  final String value;
  final bool emphasize;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: emphasize ? AppText.bodyBold : AppText.body.copyWith(color: AppColors.textSecondary),
            ),
          ),
          Text(value, style: AppText.price.copyWith(color: emphasize ? AppColors.primary : AppColors.textPrimary)),
        ],
      ),
    );
  }
}

void showToast(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message, style: AppText.caption.copyWith(color: Colors.white))));
}

/// 빈 화면 안내
class EmptyView extends StatelessWidget {
  const EmptyView({super.key, required this.emoji, required this.message, this.action});

  final String emoji;
  final String message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 88,
              height: 88,
              alignment: Alignment.center,
              decoration: const BoxDecoration(color: AppColors.primaryLight, shape: BoxShape.circle),
              child: Text(emoji, style: const TextStyle(fontSize: 40)),
            ),
            const SizedBox(height: 16),
            Text(message, textAlign: TextAlign.center, style: AppText.body.copyWith(color: AppColors.textSecondary)),
            if (action != null) ...[const SizedBox(height: 16), action!],
          ],
        ),
      ),
    );
  }
}

/// 동적 배달팁 배지 (DUDU-62). 기본 배달팁이면 아무것도 안 그림
class DeliveryFeeBadge extends StatelessWidget {
  const DeliveryFeeBadge({super.key, required this.level});

  final String level; // DISCOUNT / NORMAL / SURGE / NO_ROBOT

  @override
  Widget build(BuildContext context) {
    return switch (level) {
      'SURGE' => const StatusBadge.primary('배달팁 할증'),
      'NO_ROBOT' => const StatusBadge.danger('로봇 부족'),
      'DISCOUNT' => const StatusBadge.success('배달팁 할인'),
      _ => const SizedBox.shrink(),
    };
  }
}

/// 장바구니·주문서의 배달팁 안내 한 줄 (DUDU-62). 기본 배달팁이면 아무것도 안 그림
class DeliveryFeeNote extends StatelessWidget {
  const DeliveryFeeNote({super.key, required this.level, required this.baseFee});

  final String level;
  final int baseFee;

  @override
  Widget build(BuildContext context) {
    final base = '기본 ${_comma(baseFee)}원';
    final (text, color) = switch (level) {
      'SURGE' => ('주문이 몰려 배달팁이 올랐어요 ($base)', AppColors.primary),
      'NO_ROBOT' => ('근처 로봇이 부족해 배달팁이 올랐고, 배달이 늦어질 수 있어요 ($base)', AppColors.danger),
      'DISCOUNT' => ('로봇이 넉넉해서 배달팁을 할인했어요 ($base)', AppColors.success),
      _ => ('', AppColors.textSecondary),
    };
    if (text.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        children: [
          Icon(Icons.info_outline, size: 14, color: color),
          const SizedBox(width: 4),
          Expanded(child: Text(text, style: AppText.small.copyWith(color: color))),
        ],
      ),
    );
  }

  static String _comma(int n) => n.toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ',');
}
