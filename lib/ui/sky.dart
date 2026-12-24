import 'dart:math';

import 'package:flutter/material.dart';

enum SkyLight { day, dusk, night }

/// How high the sun stands, from `sun.sun`'s elevation, or by the hour
/// without one.
SkyLight skyLight(num? elevation, int hour) {
  if (elevation == null) return hour >= 8 && hour < 19 ? SkyLight.day : SkyLight.night;
  return elevation > 5
      ? SkyLight.day
      : elevation > -7
      ? SkyLight.dusk
      : SkyLight.night;
}

/// The wallpaper: hills under the sky there is outside. Painted once, then a
/// still layer until the weather or the light changes; no picture to load and
/// it fits any screen.
class Sky extends StatelessWidget {
  const Sky({super.key, required this.light, required this.condition});
  final SkyLight light;

  /// Home Assistant's id: `sunny`, `partlycloudy`, `rainy`, …
  final String condition;

  static void paint(Canvas canvas, Size size, {required SkyLight light, required String condition}) =>
      _SkyPainter(light, condition).paint(canvas, size);

  @override
  Widget build(BuildContext context) =>
      CustomPaint(painter: _SkyPainter(light, condition), isComplex: true, size: Size.infinite);
}

typedef _Palette = ({List<Color> sky, List<Color> hills, Color cloud});

const _clear = <SkyLight, _Palette>{
  SkyLight.day: (
    sky: [Color(0xFF1F5C99), Color(0xFF4A8CC4), Color(0xFFB4D3E6)],
    hills: [Color(0xFF7FA3B8), Color(0xFF4C7A83), Color(0xFF2B5254), Color(0xFF173638)],
    cloud: Color(0xFFFFFFFF),
  ),
  SkyLight.dusk: (
    sky: [Color(0xFF1B2547), Color(0xFF5E4673), Color(0xFFE08E68)],
    hills: [Color(0xFF6E4C6C), Color(0xFF46345A), Color(0xFF2A2342), Color(0xFF16152B)],
    cloud: Color(0xFFF0B49A),
  ),
  SkyLight.night: (
    sky: [Color(0xFF050A18), Color(0xFF0D1831), Color(0xFF223559)],
    hills: [Color(0xFF1B2B49), Color(0xFF121E36), Color(0xFF0B1426), Color(0xFF060B17)],
    cloud: Color(0xFF5A6E94),
  ),
};

const _grey = <SkyLight, _Palette>{
  SkyLight.day: (
    sky: [Color(0xFF465665), Color(0xFF6E7F8D), Color(0xFFAAB5BC)],
    hills: [Color(0xFF82919A), Color(0xFF5A6A73), Color(0xFF394850), Color(0xFF212D33)],
    cloud: Color(0xFFDCE3E8),
  ),
  SkyLight.dusk: (
    sky: [Color(0xFF20283A), Color(0xFF454A5F), Color(0xFF8E7F86)],
    hills: [Color(0xFF585868), Color(0xFF3B3D4F), Color(0xFF262938), Color(0xFF151823)],
    cloud: Color(0xFFA9A3AE),
  ),
  SkyLight.night: (
    sky: [Color(0xFF080C14), Color(0xFF131A26), Color(0xFF2A3444)],
    hills: [Color(0xFF212A38), Color(0xFF161D29), Color(0xFF0E131C), Color(0xFF080B11)],
    cloud: Color(0xFF55637A),
  ),
};

class _SkyPainter extends CustomPainter {
  const _SkyPainter(this.light, this.condition);
  final SkyLight light;
  final String condition;

  @override
  bool shouldRepaint(_SkyPainter old) => old.light != light || old.condition != condition;

  bool get _bright =>
      const {'', 'sunny', 'clear-night', 'partlycloudy', 'windy', 'windy-variant'}.contains(condition);

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final p = (_bright ? _clear : _grey)[light]!;
    final random = Random(7); // the same stars and trees every time
    canvas.clipRect(Offset.zero & size);
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: p.sky,
          stops: const [0, .42, .8],
        ).createShader(Offset.zero & size),
    );
    if (_bright && light == SkyLight.night) _stars(canvas, size, random);
    if (_bright) _sunOrMoon(canvas, size, p);
    if (condition == 'partlycloudy') _clouds(canvas, size, p, const [(.62, .30, .8), (.12, .40, .6)], .45);
    if (!_bright) {
      _clouds(canvas, size, p, const [(.10, .05, 1.3), (.72, .10, 1.5), (.38, .24, 1.1), (.95, .33, 1.0)], .20);
    }
    for (var i = 0; i < p.hills.length; i++) {
      _hill(canvas, size, i, p.hills[i], random);
      if (condition == 'fog') {
        final bank = Offset(0, h * .3) & Size(w, h * .7);
        canvas.drawRect(
          bank,
          Paint()
            ..shader = LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [p.cloud.withValues(alpha: 0), p.cloud.withValues(alpha: .16), p.cloud.withValues(alpha: .05)],
              stops: const [0, .55, 1],
            ).createShader(bank),
        );
      }
    }
    if (condition.contains('rain') || condition == 'pouring' || condition == 'hail') {
      _rain(canvas, size, random, condition == 'pouring' ? 150 : 80);
    }
    if (condition.contains('snow')) _snow(canvas, size, random);
  }

  void _stars(Canvas canvas, Size size, Random r) {
    final paint = Paint();
    for (var i = 0; i < 90; i++) {
      paint.color = Colors.white.withValues(alpha: .2 + r.nextDouble() * .6);
      canvas.drawCircle(
        Offset(r.nextDouble() * size.width, r.nextDouble() * size.height * .6),
        .5 + r.nextDouble() * .9,
        paint,
      );
    }
  }

  void _sunOrMoon(Canvas canvas, Size size, _Palette p) {
    final r = size.shortestSide * .075;
    final (c, color) = switch (light) {
      SkyLight.day => (Offset(size.width * .82, size.height * .17), const Color(0xFFFFF1C9)),
      SkyLight.dusk => (Offset(size.width * .88, size.height * .55), const Color(0xFFFFD9A8)),
      SkyLight.night => (Offset(size.width * .82, size.height * .17), const Color(0xFFE9EDF7)),
    };
    canvas.drawCircle(
      c,
      r * 4,
      Paint()
        ..shader = RadialGradient(
          colors: [color.withValues(alpha: light == SkyLight.night ? .16 : .42), color.withValues(alpha: 0)],
        ).createShader(Rect.fromCircle(center: c, radius: r * 4)),
    );
    final disc = Path()..addOval(Rect.fromCircle(center: c, radius: r));
    canvas.drawPath(
      light == SkyLight.night
          ? Path.combine(
              PathOperation.difference,
              disc,
              Path()..addOval(Rect.fromCircle(center: c.translate(-r * .55, -r * .25), radius: r * .92)),
            )
          : disc,
      Paint()..color = color,
    );
  }

  /// One shape per cloud, so its bumps do not show through each other, that
  /// fades towards its foot.
  void _clouds(Canvas canvas, Size size, _Palette p, List<(double, double, double)> at, double alpha) {
    for (final (x, y, k) in at) {
      final u = size.shortestSide * .09 * k;
      final c = Offset(x * size.width, y * size.height);
      var shape = Path()
        ..addRRect(RRect.fromRectAndRadius(
          Rect.fromCenter(center: c.translate(0, u * .55), width: u * 5.2, height: u * 1.1),
          Radius.circular(u * .55),
        ));
      for (final (dx, dy, r) in const [(-1.2, 0.1, .85), (0.0, -.35, 1.2), (1.3, .05, .9)]) {
        shape = Path.combine(
          PathOperation.union,
          shape,
          Path()..addOval(Rect.fromCircle(center: c.translate(dx * u, dy * u), radius: r * u)),
        );
      }
      canvas.drawPath(
        shape,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [p.cloud.withValues(alpha: alpha), p.cloud.withValues(alpha: 0)],
          ).createShader(shape.getBounds()),
      );
    }
  }

  void _hill(Canvas canvas, Size size, int i, Color color, Random r) {
    final w = size.width, h = size.height;
    const base = [.60, .67, .76, .87], swell = [.050, .045, .040, .030], waves = [1.3, 1.7, 1.2, 1.9];
    double top(double x) =>
        h *
        (base[i] +
            swell[i] * sin(x / w * pi * waves[i] + i * 2.1) +
            swell[i] * .35 * sin(x / w * pi * waves[i] * 2.7 + i));
    final shape = Path()..moveTo(0, h);
    for (var x = 0.0; x <= w; x += 8) {
      shape.lineTo(x, top(x));
    }
    shape
      ..lineTo(w, top(w))
      ..lineTo(w, h)
      ..close();
    // firs along the two nearest ridges, in clumps
    if (i >= 2) {
      final tall = size.shortestSide * (i == 2 ? .045 : .075);
      for (var x = -tall; x < w + tall; x += tall * (.28 + r.nextDouble() * .5)) {
        if (sin(x / w * 9 + i * 1.4) < -.15) continue;
        final t = tall * (.6 + r.nextDouble() * .6), y = top(x.clamp(0, w)) + 3;
        shape
          ..moveTo(x - t * .2, y)
          ..lineTo(x, y - t)
          ..lineTo(x + t * .2, y)
          ..close();
      }
    }
    canvas.drawPath(shape, Paint()..color = color);
  }

  void _rain(Canvas canvas, Size size, Random r, int drops) {
    final paint = Paint()
      ..color = Colors.white.withValues(alpha: light == SkyLight.night ? .13 : .22)
      ..strokeWidth = 1.2
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < drops; i++) {
      final a = Offset(r.nextDouble() * size.width, r.nextDouble() * size.height);
      final l = 9 + r.nextDouble() * 10;
      canvas.drawLine(a, a.translate(-l * .28, l), paint);
    }
  }

  void _snow(Canvas canvas, Size size, Random r) {
    final paint = Paint();
    for (var i = 0; i < 110; i++) {
      paint.color = Colors.white.withValues(alpha: .25 + r.nextDouble() * .45);
      canvas.drawCircle(
        Offset(r.nextDouble() * size.width, r.nextDouble() * size.height),
        .9 + r.nextDouble() * 1.9,
        paint,
      );
    }
  }
}
