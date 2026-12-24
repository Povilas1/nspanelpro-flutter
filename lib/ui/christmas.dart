import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';

import 'sky.dart';

/// Painted Christmas pictures for the idle screen. In each one something is
/// lit by the room's own lamps: windows, lanterns, candles, bulbs.
///
/// A picture is painted once and stays a still layer until a lamp or the
/// daylight changes. Only the small bulbs blink, every [_blink], in a layer of
/// their own; nothing runs in between.
class Christmas extends StatefulWidget {
  const Christmas({super.key, required this.picture, required this.light, required this.lamps});

  /// How many pictures there are.
  static final count = _pictures.length;

  /// Any number; it wraps around.
  final int picture;
  final SkyLight light;

  /// The colour of each lamp, null for one that is off.
  final List<Color?> lamps;

  @override
  State<Christmas> createState() => _ChristmasState();
}

class _ChristmasState extends State<Christmas> {
  static const _blink = Duration(seconds: 2);
  final _phase = ValueNotifier(0);
  late final Timer _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(_blink, (_) => _phase.value++);
  }

  @override
  void dispose() {
    _timer.cancel();
    _phase.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final picture = _pictures[widget.picture % _pictures.length];
    return Stack(
      fit: StackFit.expand,
      children: [
        RepaintBoundary(
          child: CustomPaint(painter: _Still(picture, widget.light, List.of(widget.lamps)), isComplex: true),
        ),
        RepaintBoundary(child: CustomPaint(painter: _Bulbs(picture.bulbs, _phase))),
      ],
    );
  }
}

/// Pictures are drawn on a 480 wide square that sits at the bottom of the
/// screen; [area] is the whole screen in the same units, so a tall one has
/// more sky.
Rect _enter(Canvas canvas, Size size) {
  final k = size.shortestSide / 480;
  canvas.clipRect(Offset.zero & size);
  canvas.translate((size.width - 480 * k) / 2, size.height - 480 * k);
  canvas.scale(k);
  final side = (size.width / k - 480) / 2;
  return Rect.fromLTRB(-side, 480 - size.height / k, 480 + side, 480);
}

class _Still extends CustomPainter {
  const _Still(this.picture, this.light, this.lamps);
  final _Picture picture;
  final SkyLight light;
  final List<Color?> lamps;

  @override
  bool shouldRepaint(_Still old) =>
      old.picture != picture ||
      old.light != light ||
      old.lamps.length != lamps.length ||
      Iterable.generate(lamps.length).any((i) => old.lamps[i] != lamps[i]);

  @override
  void paint(Canvas canvas, Size size) {
    final area = _enter(canvas, size);
    picture.paint(_Brush(canvas, area, light), lamps);
  }
}

typedef _Bulb = (double x, double y, double r);

class _Bulbs extends CustomPainter {
  _Bulbs(this.bulbs, this.phase) : super(repaint: phase);
  final List<_Bulb> bulbs;
  final ValueNotifier<int> phase;

  static const colors = [Color(0xFFFF5F57), Color(0xFFFFD15C), Color(0xFF62E08F), Color(0xFF74BBFF), Color(0xFFFF9BD0)];

  @override
  bool shouldRepaint(_Bulbs old) => old.bulbs != bulbs;

  @override
  void paint(Canvas canvas, Size size) {
    _enter(canvas, size);
    final paint = Paint();
    for (final (i, (x, y, r)) in bulbs.indexed) {
      final color = colors[i % colors.length];
      if ((i + phase.value) % 3 == 0) {
        canvas.drawCircle(Offset(x, y), r * .8, paint..color = Color.lerp(color, Colors.black, .45)!);
      } else {
        canvas.drawCircle(Offset(x, y), r * 2.2, paint..color = color.withValues(alpha: .22));
        canvas.drawCircle(Offset(x, y), r, paint..color = color);
      }
    }
  }
}

abstract class _Picture {
  const _Picture();
  void paint(_Brush b, List<Color?> lamps);
  List<_Bulb> get bulbs;
}

final _pictures = <_Picture>[_House(), _Forest(), _Fireplace(), _Village(), _Reindeer(), _Globe()];

typedef _Tones = ({List<Color> sky, Color far, Color near, List<Color> snow, Color fir, Color cap});

const _tones = <SkyLight, _Tones>{
  SkyLight.day: (
    sky: [Color(0xFF2F6CA8), Color(0xFF6FA6D3), Color(0xFFCFE3F1)],
    far: Color(0xFFA9C1DC),
    near: Color(0xFFC9D8EA),
    snow: [Color(0xFFF7FAFF), Color(0xFFB9C8E2)],
    fir: Color(0xFF2F5A55),
    cap: Color(0xFFF7FAFF),
  ),
  SkyLight.dusk: (
    sky: [Color(0xFF1B2656), Color(0xFF6A5A96), Color(0xFFF2AE94)],
    far: Color(0xFF7D83B5),
    near: Color(0xFFA3A9D2),
    snow: [Color(0xFFE3E4F8), Color(0xFF8E97C6)],
    fir: Color(0xFF23335C),
    cap: Color(0xFFEFF1FF),
  ),
  SkyLight.night: (
    sky: [Color(0xFF0A1230), Color(0xFF26336C), Color(0xFF80699E)],
    far: Color(0xFF4A538A),
    near: Color(0xFF6A74AB),
    snow: [Color(0xFFC3CAEC), Color(0xFF6671AC)],
    fir: Color(0xFF1A2750),
    cap: Color(0xFFD5DBF5),
  ),
};

/// What the pictures are made of.
class _Brush {
  _Brush(this.c, this.area, this.light) : t = _tones[light]!;
  final Canvas c;
  final Rect area;
  final SkyLight light;
  final _Tones t;
  final random = Random(4); // the same dots every time

  static Paint fill(Color color) => Paint()..color = color;
  static Paint line(Color color, double width) => Paint()
    ..color = color
    ..strokeWidth = width
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round;

  Paint fade(double from, double to, List<Color> colors, [List<double>? stops]) => Paint()
    ..shader = LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: colors,
      stops: stops,
    ).createShader(Rect.fromLTRB(area.left, from, area.right, to));

  void sky() {
    c.drawRect(area, fade(area.top, 330, t.sky, const [0, .5, 1]));
    if (light == SkyLight.day) return;
    _specks(70, 190, .4, 1.2, .55);
  }

  /// White dots down to [bottom], none where the time and the temperatures
  /// are: beside a figure they read as commas.
  void _specks(int count, double bottom, double least, double more, double alpha) {
    final text = Rect.fromLTWH(area.left, area.top, 310, area.height > area.width * 1.3 ? 250 : 165);
    for (var i = 0; i < count; i++) {
      final at = Offset(
        area.left + random.nextDouble() * area.width,
        area.top + random.nextDouble() * (bottom - area.top),
      );
      final r = least + random.nextDouble() * more, a = alpha * (.5 + random.nextDouble());
      if (!text.contains(at)) c.drawCircle(at, r, fill(Colors.white.withValues(alpha: min(a, 1))));
    }
  }

  /// The moon, or the sun by day.
  void moon(double x, double y, double r) {
    var disc = Path()..addOval(Rect.fromCircle(center: Offset(x, y), radius: r));
    if (light == SkyLight.day) {
      glow(Offset(x, y), r * 3, const Color(0xFFFFF3D6), .5);
    } else {
      final bite = Path()..addOval(Rect.fromCircle(center: Offset(x - r * .46, y - r * .3), radius: r * .9));
      disc = Path.combine(PathOperation.difference, disc, bite);
    }
    c.drawPath(disc, fill(const Color(0xFFFFF3D6)));
  }

  Path _ridge(double y, double swell, double width, double shift) {
    final p = Path()..moveTo(area.left, 480);
    for (var x = area.left; x <= area.right + 6; x += 6) {
      p.lineTo(x, y + swell * sin(x / width + shift));
    }
    return p
      ..lineTo(area.right + 6, 480)
      ..close();
  }

  void hills() {
    c.drawPath(_ridge(262, 22, 88, .4), fill(t.far));
    c.drawPath(_ridge(292, 16, 70, 2.4), fill(t.near));
  }

  void snow(double y, [double swell = 9]) => c.drawPath(_ridge(y, swell, 110, 1.1), fade(y - 12, 480, t.snow));

  void flakes([int count = 80]) => _specks(count, 410, .8, 1.8, .7);

  void fir(double x, double y, double h, {Color? color, bool star = false, bool snowy = true}) {
    c.drawRect(Rect.fromLTRB(x - h * .04, y - h * .06, x + h * .04, y + h * .02), fill(const Color(0xFF3A2A2A)));
    for (var i = 2; i >= 0; i--) {
      final w = h * (.20 + .09 * i), top = y - h + h * .24 * i, foot = top + h * .47;
      c.drawPath(
        Path()
          ..moveTo(x, top)
          ..lineTo(x - w, foot)
          ..quadraticBezierTo(x, foot + h * .05, x + w, foot)
          ..close(),
        fill(Color.lerp(color ?? t.fir, Colors.black, .10 * i)!),
      );
      if (!snowy) continue;
      c.drawPath(
        Path()
          ..moveTo(x, top)
          ..lineTo(x - w * .42, top + h * .2)
          ..lineTo(x - w * .16, top + h * .155)
          ..lineTo(x + w * .06, top + h * .21)
          ..lineTo(x + w * .22, top + h * .15)
          ..lineTo(x + w * .42, top + h * .2)
          ..close(),
        fill(t.cap.withValues(alpha: .92)),
      );
    }
    if (star) this.star(x, y - h - 2, h * .075);
  }

  void star(double x, double y, double r) {
    glow(Offset(x, y), r * 2.4, const Color(0xFFFFD15C));
    final p = Path();
    for (var i = 0; i < 10; i++) {
      final a = i * pi / 5 - pi / 2, d = i.isEven ? r : r * .45;
      i == 0 ? p.moveTo(x + cos(a) * d, y + sin(a) * d) : p.lineTo(x + cos(a) * d, y + sin(a) * d);
    }
    c.drawPath(p..close(), fill(const Color(0xFFFFE08A)));
  }

  void glow(Offset at, double r, Color color, [double alpha = .6]) => c.drawCircle(
    at,
    r,
    Paint()
      ..shader = RadialGradient(
        colors: [
          color.withValues(alpha: alpha),
          color.withValues(alpha: 0),
        ],
      ).createShader(Rect.fromCircle(center: at, radius: r)),
  );

  /// A window that shines, and lights the snow below it, when [lamp] is on.
  void window(Rect w, Color? lamp, {double? ground, double frame = 2.4}) {
    if (lamp != null) {
      glow(w.center, w.longestSide * 1.35, lamp, .55);
      if (ground != null) {
        final reach = w.width * .9, spread = w.width * .4;
        c.drawPath(
          Path()
            ..moveTo(w.left, ground)
            ..lineTo(w.right, ground)
            ..lineTo(w.right + spread, ground + reach)
            ..lineTo(w.left - spread, ground + reach)
            ..close(),
          Paint()
            ..shader = LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [lamp.withValues(alpha: .7), lamp.withValues(alpha: 0)],
            ).createShader(Rect.fromLTWH(w.left, ground, w.width, reach)),
        );
      }
    }
    c.drawRect(w, fill(lamp == null ? const Color(0xFF1F2747) : Color.lerp(lamp, Colors.white, .35)!));
    final bars = line(t.cap, frame);
    c.drawRect(w, bars);
    c.drawLine(w.topCenter, w.bottomCenter, bars);
    c.drawLine(w.centerLeft, w.centerRight, bars);
  }

  /// A house front: walls [walls], a gable with snow on it, smoke.
  void house(Rect walls, double peak, Color color) {
    final l = walls.left, r = walls.right, t0 = walls.top, x = walls.center.dx;
    final over = walls.width * .08, edge = walls.width * .11, chimney = walls.width * .09;
    final cx = x + walls.width * .27;
    c.drawRect(
      Rect.fromLTWH(cx - chimney / 2, peak + 2, chimney, t0 - peak),
      fill(Color.lerp(color, Colors.black, .3)!),
    );
    c.drawRect(Rect.fromLTWH(cx - chimney / 2 - 3, peak - 2, chimney + 6, 7), fill(t.cap));
    for (var i = 0; i < 4; i++) {
      glow(Offset(cx + 4 + i * 6, peak - 14 - i * 16), 11.0 + i * 4, Colors.white, .34 - .06 * i);
    }
    c.drawRect(walls, fill(color));
    c.drawPath(
      Path()
        ..moveTo(l - over, t0 + 4)
        ..lineTo(x, peak)
        ..lineTo(r + over, t0 + 4)
        ..close(),
      fill(t.cap),
    );
    c.drawPath(
      Path()
        ..moveTo(l + edge / 2, t0 + 4)
        ..lineTo(x, peak + edge * .8)
        ..lineTo(r - edge / 2, t0 + 4)
        ..close(),
      fill(color),
    );
  }

  void wreath(double x, double y, double r) {
    c.drawCircle(Offset(x, y), r, line(const Color(0xFF2E7D4F), r * .55));
    c.drawCircle(Offset(x, y), r, line(const Color(0xFF4FA36F), r * .18));
    final bow = fill(const Color(0xFFE5484D)), at = Offset(x, y + r);
    c.drawPath(
      Path()
        ..moveTo(at.dx, at.dy)
        ..lineTo(at.dx - r * .7, at.dy - r * .4)
        ..lineTo(at.dx - r * .7, at.dy + r * .4)
        ..close()
        ..moveTo(at.dx, at.dy)
        ..lineTo(at.dx + r * .7, at.dy - r * .4)
        ..lineTo(at.dx + r * .7, at.dy + r * .4)
        ..close(),
      bow,
    );
    c.drawCircle(at, r * .2, bow);
  }

  void snowman(double x, double y, double h) {
    final body = fill(Color.lerp(t.cap, Colors.white, .5)!), coal = fill(const Color(0xFF262B3F));
    final low = Offset(x, y - h * .24), head = Offset(x, y - h * .64);
    c.drawLine(Offset(x - h * .16, y - h * .4), Offset(x - h * .42, y - h * .58), line(const Color(0xFF4A3533), 2.5));
    c.drawLine(Offset(x + h * .16, y - h * .4), Offset(x + h * .42, y - h * .54), line(const Color(0xFF4A3533), 2.5));
    c.drawCircle(low, h * .27, body);
    c.drawCircle(head, h * .185, body);
    c.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset(x, y - h * .475), width: h * .36, height: h * .09),
        const Radius.circular(4),
      ),
      fill(const Color(0xFFE5484D)),
    );
    c.drawRect(Rect.fromLTWH(x + h * .05, y - h * .47, h * .09, h * .2), fill(const Color(0xFFE5484D)));
    for (final dx in [-.065, .065]) {
      c.drawCircle(head.translate(h * dx, -h * .04), h * .024, coal);
    }
    c.drawPath(
      Path()
        ..moveTo(x, head.dy - h * .01)
        ..lineTo(x + h * .15, head.dy + h * .035)
        ..lineTo(x, head.dy + h * .045)
        ..close(),
      fill(const Color(0xFFFF9A4D)),
    );
    c.drawCircle(low.translate(0, -h * .02), h * .024, coal);
    c.drawCircle(low.translate(0, h * .08), h * .024, coal);
    c.drawRect(Rect.fromLTWH(x - h * .19, y - h * .82, h * .38, h * .04), coal);
    c.drawRect(Rect.fromLTWH(x - h * .12, y - h * 1.0, h * .24, h * .2), coal);
  }
}

/// [n] places next to each other around [x].
List<double> _row(int n, double x, double step) => [for (var i = 0; i < n; i++) x + (i - (n - 1) / 2) * step];

/// Bulbs wound around a fir as [_Brush.fir] draws it.
List<_Bulb> _onFir(double x, double y, double h, double r) => [
  for (final (level, n) in const [(.34, 2), (.46, 3), (.62, 4), (.80, 5)])
    for (var i = 0; i < n; i++)
      (
        x + (i - (n - 1) / 2) * h * .125 + (level * 100 % 3 - 1) * h * .012,
        y - h + h * level + sin(i * 1.7) * h * .02,
        r,
      ),
];

/// Bulbs along a string that hangs in [swags] bows.
List<_Bulb> _string(double x0, double x1, double y, double sag, int swags, int n, double r) => [
  for (var i = 0; i <= n; i++) (x0 + (x1 - x0) * i / n, y + sag * sin(pi * (i / n * swags % 1)).abs(), r),
];

/// A cottage; every lamp is one of its windows.
class _House extends _Picture {
  static const _walls = Rect.fromLTRB(136, 256, 348, 352);
  static const _peak = 176.0;

  @override
  final bulbs = [
    ..._string(_walls.left - 10, _walls.right + 10, _walls.top + 6, 9, 4, 16, 3),
    ..._onFir(414, 372, 142, 3.2),
  ];

  @override
  void paint(_Brush b, List<Color?> lamps) {
    b
      ..sky()
      ..moon(404, 74, 26)
      ..hills()
      ..fir(26, 316, 62)
      ..fir(66, 322, 48)
      ..snow(340)
      ..fir(38, 368, 104)
      ..house(_walls, _peak, const Color(0xFF6B3A40))
      ..wreath(_walls.center.dx, 226, 13);
    final n = lamps.length, step = min(66.0, 200 / max(n, 1));
    for (final (i, x) in _row(n, _walls.center.dx, step).indexed) {
      b.window(
        Rect.fromCenter(center: Offset(x, 307), width: step * .68, height: 44),
        lamps[i],
        ground: _walls.bottom,
      );
    }
    b
      ..fir(414, 372, 142, star: true)
      ..snowman(92, 384, 66)
      ..flakes();
  }
}

/// A decorated fir in the woods; every lamp is a lantern in the snow.
class _Forest extends _Picture {
  @override
  final bulbs = _onFir(352, 374, 250, 4.6);

  @override
  void paint(_Brush b, List<Color?> lamps) {
    b
      ..sky()
      ..hills();
    for (final (x, y, h) in const [
      (14.0, 322.0, 130.0),
      (62.0, 318.0, 96.0),
      (112.0, 324.0, 140.0),
      (166.0, 318.0, 104.0),
      (214.0, 322.0, 124.0),
      (262.0, 318.0, 90.0),
      (446.0, 322.0, 150.0),
    ]) {
      b.fir(x, y, h, color: Color.lerp(b.t.fir, b.t.near, .32));
    }
    b
      ..snow(338)
      ..fir(352, 374, 250, color: const Color(0xFF1F5B45), star: true);
    // presents
    for (final (x, w, h, color, ribbon) in const [
      (296.0, 36.0, 28.0, Color(0xFFD9434A), Color(0xFFFFE08A)),
      (412.0, 32.0, 36.0, Color(0xFF3F7DB8), Color(0xFFFFFFFF)),
      (444.0, 26.0, 22.0, Color(0xFFE9B44C), Color(0xFFB8323A)),
    ]) {
      final box = Rect.fromLTWH(x - w / 2, 384 - h, w, h);
      b.c.drawRect(box, _Brush.fill(color));
      b.c.drawRect(Rect.fromLTWH(x - 3, box.top, 6, h), _Brush.fill(ribbon));
      b.c.drawCircle(box.topCenter.translate(-5, -3), 4, _Brush.line(ribbon, 2.5));
      b.c.drawCircle(box.topCenter.translate(5, -3), 4, _Brush.line(ribbon, 2.5));
    }
    for (final (i, x) in _row(lamps.length, 136, 74).indexed) {
      _lantern(b, x, 378.0 - (i.isOdd ? 12 : 0), lamps[i]);
    }
    b.flakes();
  }

  void _lantern(_Brush b, double x, double y, Color? lamp) {
    const metal = Color(0xFF2B2A3A);
    final glass = Rect.fromLTRB(x - 14, y - 48, x + 14, y - 8);
    if (lamp != null) {
      b.glow(glass.center, 62, lamp, .75);
      b.c.save();
      b.c.translate(x, y + 2);
      b.c.scale(1, .28);
      b.glow(Offset.zero, 60, lamp, .8);
      b.c.restore();
    }
    b.c.drawRect(glass, _Brush.fill(lamp == null ? const Color(0xFF3B4468) : Color.lerp(lamp, Colors.white, .3)!));
    b.c.drawRect(Rect.fromLTRB(x - 5, y - 26, x + 5, y - 8), _Brush.fill(const Color(0xFFF4ECDD)));
    if (lamp != null)
      b.c.drawOval(Rect.fromCenter(center: Offset(x, y - 33), width: 8, height: 14), _Brush.fill(Colors.white));
    b.c.drawRect(glass, _Brush.line(metal, 3));
    b.c.drawRect(Rect.fromLTRB(x - 18, y - 8, x + 18, y - 2), _Brush.fill(metal));
    b.c.drawPath(
      Path()
        ..moveTo(x - 19, y - 48)
        ..lineTo(x - 7, y - 61)
        ..lineTo(x + 7, y - 61)
        ..lineTo(x + 19, y - 48)
        ..close(),
      _Brush.fill(metal),
    );
    b.c.drawCircle(Offset(x, y - 66), 6, _Brush.line(metal, 2.5));
    b.c.drawPath(
      Path()
        ..moveTo(x - 19, y - 48)
        ..lineTo(x - 7, y - 61)
        ..lineTo(x + 7, y - 61)
        ..lineTo(x + 19, y - 48)
        ..quadraticBezierTo(x + 6, y - 55, x, y - 51)
        ..quadraticBezierTo(x - 8, y - 56, x - 19, y - 48)
        ..close(),
      _Brush.fill(b.t.cap),
    );
  }
}

/// Indoors by the fire; every lamp is a candle on the mantelpiece.
class _Fireplace extends _Picture {
  @override
  final bulbs = [..._string(56, 316, 240, 15, 3, 21, 3.4), ..._onFir(408, 376, 228, 4.4)];

  @override
  void paint(_Brush b, List<Color?> lamps) {
    final c = b.c, area = b.area;
    c.drawRect(area, b.fade(area.top, 372, const [Color(0xFF16302E), Color(0xFF245048)]));
    for (var x = area.left - area.left % 40; x < area.right; x += 40) {
      c.drawLine(Offset(x, area.top), Offset(x, 372), _Brush.line(const Color(0x14FFFFFF), 1.5));
    }
    c.drawRect(
      Rect.fromLTRB(area.left, 372, area.right, 480),
      b.fade(372, 480, const [Color(0xFF6B4430), Color(0xFF3A241B)]),
    );
    c.drawRect(Rect.fromLTRB(area.left, 364, area.right, 373), _Brush.fill(const Color(0xFF16302E)));
    // the chimney breast
    c.drawRect(const Rect.fromLTRB(64, 236, 308, 374), _Brush.fill(const Color(0xFF8A4A3E)));
    for (var row = 0; row < 9; row++) {
      final y = 236.0 + row * 15.4;
      c.drawLine(Offset(64, y), Offset(308, y), _Brush.line(const Color(0x33000000), 1.5));
      for (var x = 64.0 + (row.isOdd ? 14 : 28); x < 308; x += 28) {
        c.drawLine(Offset(x, y), Offset(x, y + 15.4), _Brush.line(const Color(0x33000000), 1.5));
      }
    }
    final hearth = Path()
      ..moveTo(120, 374)
      ..lineTo(120, 304)
      ..quadraticBezierTo(186, 262, 252, 304)
      ..lineTo(252, 374)
      ..close();
    c.drawPath(hearth, _Brush.fill(const Color(0xFF1B1010)));
    c.save();
    c.clipPath(hearth);
    b.glow(const Offset(186, 362), 84, const Color(0xFFFF8A2B), .9);
    void flame(double x, double w, double h, Color color) => c.drawPath(
      Path()
        ..moveTo(x - w, 366)
        ..cubicTo(x - w * 1.3, 366 - h * .45, x - w * .1, 366 - h * .5, x + w * .12, 366 - h)
        ..cubicTo(x + w * .3, 366 - h * .55, x + w * 1.3, 366 - h * .4, x + w, 366)
        ..close(),
      _Brush.fill(color),
    );
    flame(162, 18, 46, const Color(0xFFF2622E));
    flame(210, 18, 42, const Color(0xFFF2622E));
    flame(186, 24, 66, const Color(0xFFFF8A2B));
    flame(186, 14, 42, const Color(0xFFFFC94D));
    flame(186, 7, 22, const Color(0xFFFFF0B8));
    c.drawLine(const Offset(148, 368), const Offset(224, 362), _Brush.line(const Color(0xFF4A2C20), 11));
    c.drawLine(const Offset(150, 361), const Offset(224, 369), _Brush.line(const Color(0xFF5F3A29), 10));
    c.restore();
    // the mantelpiece, its greenery, and what hangs from it
    for (final (x, color) in const [(88.0, Color(0xFFD9434A)), (284.0, Color(0xFF3F8F63))]) {
      c.drawPath(
        Path()
          ..moveTo(x - 10, 244)
          ..lineTo(x - 10, 286)
          ..quadraticBezierTo(x - 26, 294, x - 22, 304)
          ..quadraticBezierTo(x - 16, 312, x + 4, 304)
          ..quadraticBezierTo(x + 10, 300, x + 10, 290)
          ..lineTo(x + 10, 244)
          ..close(),
        _Brush.fill(color),
      );
      c.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTRB(x - 13, 242, x + 13, 256), const Radius.circular(5)),
        _Brush.fill(const Color(0xFFF7F3EA)),
      );
    }
    c.drawRRect(
      RRect.fromRectAndRadius(const Rect.fromLTRB(46, 224, 326, 240), const Radius.circular(4)),
      _Brush.fill(const Color(0xFFE9DFCF)),
    );
    c.drawRect(const Rect.fromLTRB(46, 235, 326, 240), _Brush.fill(const Color(0xFFBBAA94)));
    for (var i = 0; i <= 90; i++) {
      final x = 56 + 260 * i / 90, y = 240 + 15 * sin(pi * (i / 90 * 3 % 1)).abs();
      final a = i * 2.4;
      c.drawLine(
        Offset(x, y),
        Offset(x + 9 * cos(a), y + 6 * sin(a)),
        _Brush.line(i.isEven ? const Color(0xFF2E7D4F) : const Color(0xFF1F5B3B), 3),
      );
    }
    for (final (i, x) in _row(lamps.length, 186, 66).indexed) {
      final h = i.isOdd ? 44.0 : 34.0, top = 224 - h, lamp = lamps[i];
      if (lamp != null) b.glow(Offset(x, top - 14), 54, lamp, .8);
      c.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTRB(x - 10, top, x + 10, 220), const Radius.circular(3)),
        _Brush.fill(lamp == null ? const Color(0xFFC9BFAE) : const Color(0xFFFFF3DC)),
      );
      c.drawRect(Rect.fromLTRB(x - 16, 219, x + 16, 224), _Brush.fill(const Color(0xFFD0A04A)));
      c.drawLine(Offset(x, top), Offset(x, top - 6), _Brush.line(const Color(0xFF3A2A2A), 2));
      if (lamp != null) {
        final flame = Path()
          ..moveTo(x, top - 26)
          ..quadraticBezierTo(x + 9, top - 11, x, top - 3)
          ..quadraticBezierTo(x - 9, top - 11, x, top - 26);
        c.drawPath(flame, _Brush.fill(Color.lerp(lamp, Colors.white, .45)!));
      }
    }
    b.fir(408, 376, 228, color: const Color(0xFF1F6B4C), star: true, snowy: false);
  }
}

/// A village below a church; every lamp is a house.
class _Village extends _Picture {
  @override
  final bulbs = _onFir(452, 378, 96, 2.6);

  @override
  void paint(_Brush b, List<Color?> lamps) {
    b
      ..sky()
      ..moon(424, 70, 24)
      ..hills();
    // the church on the hill
    final wall = Color.lerp(const Color(0xFFE6DCD2), b.t.sky.first, b.light == SkyLight.day ? .05 : .38)!;
    final roof = Color.lerp(wall, Colors.black, .45)!;
    b.c.drawRect(const Rect.fromLTRB(338, 226, 392, 290), _Brush.fill(Color.lerp(wall, Colors.black, .08)!));
    b.c.drawPath(
      Path()
        ..moveTo(332, 228)
        ..lineTo(344, 204)
        ..lineTo(390, 204)
        ..lineTo(398, 228)
        ..close(),
      _Brush.fill(b.t.cap),
    );
    b.c.drawRect(const Rect.fromLTRB(312, 196, 342, 290), _Brush.fill(wall));
    b.c.drawPath(
      Path()
        ..moveTo(307, 198)
        ..lineTo(327, 144)
        ..lineTo(347, 198)
        ..close(),
      _Brush.fill(roof),
    );
    b.c.drawLine(const Offset(327, 144), const Offset(327, 130), _Brush.line(roof, 2.4));
    b.c.drawLine(const Offset(322, 135), const Offset(332, 135), _Brush.line(roof, 2.4));
    b.c.drawRRect(
      RRect.fromRectAndRadius(const Rect.fromLTRB(322, 210, 332, 228), const Radius.circular(5)),
      _Brush.fill(const Color(0xFFFFD98F)),
    );
    for (final x in [352.0, 370.0]) {
      b.c.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(x, 240, 8, 18), const Radius.circular(4)),
        _Brush.fill(const Color(0xFFFFD98F)),
      );
    }
    b
      ..fir(24, 308, 58)
      ..fir(276, 300, 46)
      ..fir(420, 304, 60)
      ..snow(326);
    const walls = [Color(0xFF7A3E42), Color(0xFF3F5F7D), Color(0xFF8A6A3C), Color(0xFF4F6B4A)];
    final n = lamps.length, w = min(104.0, 330 / max(n, 1));
    for (final (i, x) in _row(n, 212, w * 1.28).indexed) {
      final foot = i.isOdd ? 374.0 : 362.0;
      final front = Rect.fromLTRB(x - w / 2, foot - w * .58, x + w / 2, foot);
      b.house(front, front.top - w * .44, walls[i % walls.length]);
      b.c.drawRRect(
        RRect.fromRectAndCorners(
          Rect.fromLTRB(x - w * .1, foot - w * .36, x + w * .1, foot),
          topLeft: const Radius.circular(8),
          topRight: const Radius.circular(8),
        ),
        _Brush.fill(const Color(0xFF3A2426)),
      );
      for (final side in [-.29, .29]) {
        b.window(
          Rect.fromCenter(center: Offset(x + w * side, foot - w * .31), width: w * .23, height: w * .25),
          lamps[i],
          ground: foot,
          frame: 1.8,
        );
      }
    }
    b
      ..fir(452, 378, 96, star: true)
      ..flakes();
  }
}

/// A reindeer before the moon; every lamp is a bulb on the string above it.
class _Reindeer extends _Picture {
  @override
  final bulbs = _onFir(52, 376, 150, 3.4);

  @override
  void paint(_Brush b, List<Color?> lamps) {
    b.sky();
    const moon = Offset(318, 240);
    b
      ..glow(moon, 190, const Color(0xFFFFF3D6), .45)
      ..c.drawCircle(moon, 92, _Brush.fill(const Color(0xFFFFF3D6)));
    for (final (dx, dy, r) in const [(-46.0, -18.0, 13.0), (24.0, -44.0, 9.0), (-12.0, 22.0, 15.0)]) {
      if (b.light == SkyLight.day) break;
      b.c.drawCircle(moon.translate(dx, dy), r, _Brush.fill(const Color(0xFFF2DFB4)));
    }
    b
      ..hills()
      ..fir(120, 326, 70)
      ..fir(436, 322, 118)
      ..fir(472, 330, 86)
      ..snow(348);
    _deer(b, 354, 362, .96);
    b.fir(52, 376, 150, star: true);
    // a string from the left edge to the right one
    final area = b.area;
    double hang(double x) => 172 + 26 * sin(pi * (x - area.left) / area.width);
    final wire = Path()..moveTo(area.left, hang(area.left));
    for (var x = area.left; x <= area.right; x += 8) {
      wire.lineTo(x, hang(x));
    }
    b.c.drawPath(wire, _Brush.line(const Color(0xFF1B2140), 2.5));
    for (final (i, x) in _row(lamps.length, 240, min(120, 400 / max(lamps.length, 1))).indexed) {
      final y = hang(x), lamp = lamps[i], at = Offset(x, y + 27);
      if (lamp != null) b.glow(at, 58, lamp, .85);
      b.c.drawPath(
        Path()
          ..moveTo(x - 6, y + 10)
          ..cubicTo(x - 22, y + 24, x - 14, y + 46, x, y + 46)
          ..cubicTo(x + 14, y + 46, x + 22, y + 24, x + 6, y + 10)
          ..close(),
        _Brush.fill(lamp == null ? const Color(0xFF4B5684) : Color.lerp(lamp, Colors.white, .4)!),
      );
      b.c.drawLine(Offset(x - 5, y + 26), Offset(x - 3, y + 36), _Brush.line(Colors.white.withValues(alpha: .7), 2.5));
      b.c.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTRB(x - 7, y, x + 7, y + 12), const Radius.circular(3)),
        _Brush.fill(const Color(0xFF1B2140)),
      );
    }
    b.flakes(60);
  }

  void _deer(_Brush b, double x, double y, double k) {
    const hide = Color(0xFF3B2430);
    final c = b.c;
    c.save();
    c.translate(x, y);
    c.scale(k);
    final leg = _Brush.line(hide, 6);
    for (final (x0, x1) in const [(-26.0, -28.0), (-17.0, -14.0), (20.0, 18.0), (28.0, 32.0)]) {
      c.drawLine(Offset(x0, -44), Offset(x1, 0), leg);
    }
    c.drawOval(const Rect.fromLTRB(-37, -72, 38, -36), _Brush.fill(hide));
    c.drawPath(
      Path()
        ..moveTo(-34, -50)
        ..lineTo(-52, -92)
        ..lineTo(-36, -98)
        ..lineTo(-12, -68)
        ..close(),
      _Brush.fill(hide),
    );
    c.drawPath(
      Path()
        ..moveTo(-34, -104)
        ..quadraticBezierTo(-52, -106, -72, -88)
        ..quadraticBezierTo(-76, -80, -66, -80)
        ..quadraticBezierTo(-50, -80, -38, -88)
        ..close(),
      _Brush.fill(hide),
    );
    c.drawOval(const Rect.fromLTRB(-36, -106, -20, -97), _Brush.fill(hide));
    final antler = _Brush.line(hide, 3.4);
    for (final s in [0.0, 9.0]) {
      c.drawPath(
        Path()
          ..moveTo(-42 + s * .4, -102)
          ..quadraticBezierTo(-52 + s * 2, -122, -40 + s * 2.4, -142)
          ..moveTo(-47 + s * 1.4, -118)
          ..lineTo(-62 + s * 1.8, -132)
          ..moveTo(-46 + s * 1.8, -128)
          ..lineTo(-34 + s * 2.6, -132),
        antler,
      );
    }
    c.drawCircle(const Offset(40, -62), 6, _Brush.fill(const Color(0xFFF3E9E2)));
    c.drawPath(
      Path()
        ..moveTo(-49, -84)
        ..lineTo(-26, -88)
        ..lineTo(-24, -80)
        ..lineTo(-46, -75)
        ..close(),
      _Brush.fill(const Color(0xFFE5484D)),
    );
    b.glow(const Offset(-73, -86), 13, const Color(0xFFFF5F57), .8);
    c.drawCircle(const Offset(-73, -86), 4.6, _Brush.fill(const Color(0xFFFF5F57)));
    c.restore();
  }
}

/// A snow globe on a table; every lamp is a window of the house in it.
class _Globe extends _Picture {
  static const _at = Offset(312, 248);
  static const _r = 112.0;

  @override
  final bulbs = [
    for (final (x, y, r) in const [
      (40.0, 210.0, 9.0),
      (92.0, 262.0, 12.0),
      (150.0, 196.0, 8.0),
      (30.0, 318.0, 11.0),
      (160.0, 312.0, 10.0),
      (466.0, 178.0, 10.0),
      (440.0, 60.0, 9.0),
      (376.0, 98.0, 8.0),
      (462.0, 300.0, 9.0),
      (104.0, 340.0, 8.0),
    ])
      (x, y, r),
  ];

  @override
  void paint(_Brush b, List<Color?> lamps) {
    final c = b.c, area = b.area;
    c.drawRect(area, b.fade(area.top, 372, const [Color(0xFF2A0F1C), Color(0xFF5E1F33)]));
    c.drawRect(
      Rect.fromLTRB(area.left, 366, area.right, 480),
      b.fade(366, 480, const [Color(0xFF7A4A30), Color(0xFF3B2218)]),
    );
    c.save();
    c.translate(16, 5); // clear of the date
    final ball = Rect.fromCircle(center: _at, radius: _r);
    c.save();
    c.clipPath(Path()..addOval(ball));
    c.drawRect(
      ball,
      b.fade(ball.top, ball.bottom, const [Color(0xFF17265C), Color(0xFF5D6FB5), Color(0xFFC9B6D8)], const [0, .6, 1]),
    );
    c.drawOval(
      Rect.fromCenter(center: _at.translate(0, 112), width: 300, height: 120),
      _Brush.fill(const Color(0xFFEDF0FF)),
    );
    const night = SkyLight.dusk;
    final inside = _Brush(c, area, night);
    inside
      ..fir(236, 316, 78)
      ..fir(394, 318, 92);
    const walls = Rect.fromLTRB(258, 258, 368, 312);
    inside.house(walls, 212, const Color(0xFF7A3E42));
    final n = lamps.length, step = min(34.0, 102 / max(n, 1));
    for (final (i, x) in _row(n, walls.center.dx, step).indexed) {
      inside.window(
        Rect.fromCenter(center: Offset(x, 286), width: step * .68, height: 26),
        lamps[i],
        ground: 312,
        frame: 1.8,
      );
    }
    for (var i = 0; i < 70; i++) {
      final a = b.random.nextDouble() * 2 * pi, d = sqrt(b.random.nextDouble()) * (_r - 4);
      c.drawCircle(
        _at.translate(cos(a) * d, sin(a) * d),
        .9 + b.random.nextDouble() * 1.7,
        _Brush.fill(Colors.white.withValues(alpha: .85)),
      );
    }
    c.drawArc(ball.deflate(12), pi * 1.05, pi * .34, false, _Brush.line(Colors.white.withValues(alpha: .4), 9));
    c.restore();
    c.drawOval(ball, _Brush.line(Colors.white.withValues(alpha: .5), 2.5));
    c.drawPath(
      Path()
        ..moveTo(234, 340)
        ..lineTo(390, 340)
        ..lineTo(406, 380)
        ..lineTo(218, 380)
        ..close(),
      _Brush.fill(const Color(0xFF3A1F1A)),
    );
    c.drawRRect(
      RRect.fromRectAndRadius(const Rect.fromLTRB(228, 334, 396, 345), const Radius.circular(5)),
      _Brush.fill(const Color(0xFFD0A04A)),
    );
    c.drawLine(const Offset(222, 372), const Offset(402, 372), _Brush.line(const Color(0xFFD0A04A), 3));
    c.restore();
  }
}
