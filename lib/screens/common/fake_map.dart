import 'package:material_ui/material_ui.dart';

import '../../core/theme.dart';

/// 지도 SDK를 붙이기 전까지 쓰는 가짜 지도 (회색 블록 + 도로 + 공원 + 하천)
/// Sprint 2에 실제 지도(카카오/네이버/구글)로 바꾸면 된다.
class FakeMap extends StatelessWidget {
  const FakeMap({super.key, this.markers = const [], this.route = const [], this.routeDashed = false});

  final List<MapMarker> markers;

  /// 경로 점들 (Alignment 좌표: -1 ~ 1)
  final List<Alignment> route;
  final bool routeDashed;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = constraints.biggest;
        return ClipRect(
          child: Stack(
            children: [
              Positioned.fill(child: CustomPaint(painter: _MapPainter(route: route, dashed: routeDashed))),
              Positioned(left: 16, top: size.height * 0.42, child: Text('성산근린공원', style: AppText.small.copyWith(fontSize: 10))),
              Positioned(left: size.width * 0.4, top: size.height * 0.2, child: Text('성산동', style: AppText.small.copyWith(fontSize: 10))),
              Positioned(left: size.width * 0.38, top: size.height * 0.6, child: Text('월드컵북로', style: AppText.small.copyWith(fontSize: 10))),
              for (final m in markers)
                Align(
                  alignment: m.position,
                  child: m.child,
                ),
            ],
          ),
        );
      },
    );
  }
}

class MapMarker {
  const MapMarker({required this.position, required this.child});

  final Alignment position;
  final Widget child;
}

class _MapPainter extends CustomPainter {
  _MapPainter({required this.route, required this.dashed});

  final List<Alignment> route;
  final bool dashed;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = const Color(0xFFF8F9FA));

    // 건물 블록
    final block = Paint()..color = AppColors.mapBlock;
    const cell = 96.0;
    const gap = 22.0;
    for (double y = -20; y < size.height; y += cell) {
      for (double x = -30; x < size.width; x += cell) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(Rect.fromLTWH(x, y, cell - gap, cell - gap), const Radius.circular(10)),
          block,
        );
      }
    }

    // 공원
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(-10, size.height * 0.36, 60, cell - gap), const Radius.circular(10)),
      Paint()..color = AppColors.mapPark,
    );

    // 하천
    final water = Path()
      ..moveTo(0, size.height * 0.8)
      ..quadraticBezierTo(size.width * 0.4, size.height * 0.88, size.width, size.height * 0.98)
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(water, Paint()..color = AppColors.mapWater);

    // 경로
    if (route.length >= 2) {
      final paint = Paint()
        ..color = dashed ? const Color(0xFFB0B8C1) : const Color(0xFFFFA97F)
        ..strokeWidth = 3
        ..style = PaintingStyle.stroke;
      final points = [for (final a in route) a.alongSize(size)];
      for (var i = 0; i < points.length - 1; i++) {
        if (dashed) {
          _dashedLine(canvas, points[i], points[i + 1], paint);
        } else {
          canvas.drawLine(points[i], points[i + 1], paint);
        }
      }
    }
  }

  void _dashedLine(Canvas canvas, Offset a, Offset b, Paint paint) {
    const dash = 6.0;
    const space = 5.0;
    final total = (b - a).distance;
    final dir = (b - a) / total;
    var d = 0.0;
    while (d < total) {
      final start = a + dir * d;
      final end = a + dir * (d + dash).clamp(0, total).toDouble();
      canvas.drawLine(start, end, paint);
      d += dash + space;
    }
  }

  @override
  bool shouldRepaint(covariant _MapPainter oldDelegate) => oldDelegate.route != route || oldDelegate.dashed != dashed;
}
