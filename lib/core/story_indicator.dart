import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'theme.dart';
import 'widgets.dart';

/// Geometry uses an inradius, keeping the same centered circular photo inside every polygon.
/// For dense counts >64 a segmented circular approximation remains individually indexed.
class StoryGeometry {
  static double ringRadius(double size) => size * .245;
  static List<Offset> vertices(int count, double size) {
    if (count < 3) return [];
    final center = Offset(size / 2, size / 2), inradius = ringRadius(size);
    final radius = inradius / math.cos(math.pi / count);
    return List.generate(
      count,
      (i) =>
          center +
          Offset(
                math.cos(-math.pi / 2 + i * 2 * math.pi / count),
                math.sin(-math.pi / 2 + i * 2 * math.pi / count),
              ) *
              radius,
    );
  }

  static List<Path> segments(int count, double size) {
    if (count <= 0) return [];
    final center = Offset(size / 2, size / 2);
    final radius = ringRadius(size);
    if (count < 3 || count > 64) {
      final sweep = 2 * math.pi / count;
      final gap = count == 1 ? 0.0 : math.min(.15, sweep * .2);
      return List.generate(
        count,
        (i) => Path()
          ..addArc(
            Rect.fromCircle(center: center, radius: radius),
            -math.pi / 2 + i * sweep + gap / 2,
            sweep - gap,
          ),
      );
    }
    final points = vertices(count, size);
    return List.generate(count, (i) {
      final a = points[i], b = points[(i + 1) % count], d = b - a;
      final gap = math.min(4.0, d.distance * .16);
      final delta = d / d.distance * gap / 2;
      return Path()
        ..moveTo((a + delta).dx, (a + delta).dy)
        ..lineTo((b - delta).dx, (b - delta).dy);
    });
  }
}

class StoryIndicator extends StatelessWidget {
  final Map<String, dynamic>? user;
  final List<bool> viewed;
  final double size;
  final VoidCallback? onTap;
  const StoryIndicator({
    super.key,
    required this.user,
    required this.viewed,
    this.size = 96,
    this.onTap,
  });
  @override
  Widget build(BuildContext context) {
    final radius = size * .20;
    final unseen = viewed.where((v) => !v).length;
    return Semantics(
      button: onTap != null,
      label:
          '${user?['name'] ?? 'Member'}: ${viewed.length} active stories, $unseen unviewed',
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(24),
        child: SizedBox(
          width: size,
          height: size,
          child: Stack(
            alignment: Alignment.center,
            children: [
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 300),
                child: CustomPaint(
                  key: ValueKey(viewed.length),
                  size: Size.square(size),
                  painter: StoryRingPainter(
                    viewed: List<bool>.of(viewed),
                    muted: Theme.of(context).colorScheme.outlineVariant,
                  ),
                ),
              ),
              Avatar(user, radius: radius),
            ],
          ),
        ),
      ),
    );
  }
}

class StoryRingPainter extends CustomPainter {
  final List<bool> viewed;
  final Color muted;
  StoryRingPainter({required this.viewed, required this.muted});
  @override
  void paint(Canvas canvas, Size size) {
    final paths = StoryGeometry.segments(viewed.length, size.shortestSide);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < paths.length; i++) {
      paint.shader = viewed[i]
          ? null
          : signatureGradient.createShader(Offset.zero & size);
      paint.color = viewed[i] ? muted : signaturePurple;
      canvas.drawPath(paths[i], paint);
    }
  }

  @override
  bool shouldRepaint(StoryRingPainter old) =>
      old.muted != muted ||
      old.viewed.length != viewed.length ||
      List.generate(
        viewed.length,
        (i) => old.viewed[i] != viewed[i],
      ).any((v) => v);
}
