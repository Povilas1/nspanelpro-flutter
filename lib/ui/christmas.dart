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

  /// The picture without its blinking bulbs.
  static void paint(
    Canvas canvas,
    Size size, {
    required int picture,
    required SkyLight light,
    required List<Color?> lamps,
  }) => _Still(_pictures[picture % count], light, lamps).paint(canvas, size);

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

final _pictures = <_Picture>[
  _House(),
  _Forest(),
  _Fireplace(),
  _Village(),
  _Reindeer(),
  _Globe(),
  _Baubles(),
  _Igloos(),
  _Train(),
  _Balloons(),
  _Window(),
  _Market(),
];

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

/// Glass balls on a branch; every lamp is one of them.
class _Baubles extends _Picture {
  static double _branch(double x) => 205 - x * .09 + 8 * sin(x / 90);

  @override
  final bulbs = [for (var i = 0; i < 12; i++) (14.0 + i * 41, _branch(14.0 + i * 41) + (i.isEven ? 9 : -4), 4.4)];

  @override
  void paint(_Brush b, List<Color?> lamps) {
    final c = b.c, area = b.area;
    c.drawRect(
      area,
      b.fade(area.top, 480, const [Color(0xFF4A2A0C), Color(0xFF9A6420), Color(0xFFD9A450)], const [0, .55, 1]),
    );
    for (var i = 0; i < 26; i++) {
      final at = Offset(area.left + b.random.nextDouble() * area.width, 190 + b.random.nextDouble() * 280);
      c.drawCircle(
        at,
        6 + b.random.nextDouble() * 24,
        _Brush.fill(const Color(0xFFFFE3A6).withValues(alpha: .05 + b.random.nextDouble() * .12)),
      );
    }
    const balls = [Color(0xFFB3202E), Color(0xFF1D5C8A), Color(0xFF2C7A4B), Color(0xFF7A2F7F)];
    final n = lamps.length, r = min(50.0, 190 / max(n, 1));
    for (final (i, x) in _row(n, 240, min(148, 440 / max(n, 1))).indexed) {
      final lamp = lamps[i], y = (i.isOdd ? 314.0 : 288.0) + 50 - r, at = Offset(x, y), color = balls[i % balls.length];
      c.drawLine(Offset(x, _branch(x)), Offset(x, y - r - 8), _Brush.line(const Color(0xFFFFE9BF), 1.6));
      if (lamp != null) b.glow(at, r * 1.9, lamp, .95);
      final ball = Rect.fromCircle(center: at, radius: r);
      c.drawCircle(
        at,
        r,
        Paint()
          ..shader = RadialGradient(
            center: const Alignment(-.35, -.4),
            radius: 1.1,
            colors: lamp == null
                ? [Color.lerp(color, Colors.white, .25)!, color, Color.lerp(color, Colors.black, .5)!]
                : [Colors.white, Color.lerp(lamp, Colors.white, .45)!, Color.lerp(lamp, color, .45)!],
            stops: const [0, .4, 1],
          ).createShader(ball),
      );
      c.save();
      c.clipPath(Path()..addOval(ball));
      final trim = _Brush.line((lamp == null ? const Color(0xFFE9C987) : color).withValues(alpha: .85), r * .07);
      for (final dy in [-.24, .24]) {
        c.drawLine(at.translate(-r, r * dy), at.translate(r, r * dy), trim);
      }
      final zigzag = Path()..moveTo(x - r, y + r * .14);
      for (var j = 1; j <= 10; j++) {
        zigzag.lineTo(x - r + r * .2 * j, y + r * (j.isOdd ? -.14 : .14));
      }
      c.drawPath(zigzag, trim);
      c.restore();
      c.drawOval(
        Rect.fromCenter(center: at.translate(-r * .4, -r * .52), width: r * .42, height: r * .24),
        _Brush.fill(Colors.white.withValues(alpha: .6)),
      );
      c.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset(x, y - r - 3), width: r * .36, height: 10),
          const Radius.circular(3),
        ),
        _Brush.fill(const Color(0xFFE9C987)),
      );
    }
    final wood = Path()..moveTo(area.left, _branch(area.left));
    for (var x = area.left; x <= area.right + 8; x += 8) {
      wood.lineTo(x, _branch(x));
    }
    c.drawPath(wood, _Brush.line(const Color(0xFF4A2F1E), 7));
    const greens = [Color(0xFF14432C), Color(0xFF1F6B45), Color(0xFF2F8757)];
    for (var layer = 0; layer < 3; layer++) {
      final needle = _Brush.line(greens[layer], 2.6);
      for (var x = area.left - 20; x < area.right + 20; x += 5) {
        for (final side in [-1, 1]) {
          final l = 15 + b.random.nextDouble() * 12, lean = 8 + b.random.nextDouble() * 9, y = _branch(x);
          c.drawLine(Offset(x, y), Offset(x + lean, y + side * l), needle);
        }
      }
    }
  }
}

/// Igloos under the northern lights; every lamp is an igloo.
class _Igloos extends _Picture {
  @override
  final bulbs = _string(-8, 398, 373, 6, 3, 20, 2.6);

  @override
  void paint(_Brush b, List<Color?> lamps) {
    final c = b.c, area = b.area;
    c.drawRect(area, b.fade(area.top, 330, const [Color(0xFF03121F), Color(0xFF0A3142), Color(0xFF1C6066)]));
    b._specks(80, 230, .4, 1.2, .6);
    for (final (y, h, shift, color) in const [
      (150.0, 150.0, .2, Color(0xFF49F2A5)),
      (205.0, 130.0, 1.9, Color(0xFF3FD8C4)),
      (120.0, 110.0, 3.4, Color(0xFFA77BF0)),
    ]) {
      double foot(double x) => y + 26 * sin(x / 75 + shift) + 12 * sin(x / 31 + shift * 2);
      for (var x = area.left; x < area.right; x += 5) {
        final tall = h * (.7 + .3 * sin(x / 23 + shift * 3)), strip = Rect.fromLTWH(x, foot(x) - tall, 5.4, tall);
        c.drawRect(
          strip,
          Paint()
            ..shader = LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [color.withValues(alpha: 0), color.withValues(alpha: .34), color.withValues(alpha: 0)],
              stops: const [0, .82, 1],
            ).createShader(strip),
        );
      }
    }
    _peaks(b, 312, const Color(0xFF134152), const Color(0xFF7FB9C0));
    c.drawPath(b._ridge(318, 7, 120, 2.2), b.fade(306, 480, const [Color(0xFFB9E3E4), Color(0xFF3F7F8C)]));
    final n = lamps.length, step = min(138.0, 452 / max(n, 1)), r = step * .42;
    for (final (i, x) in _row(n, n < 4 ? 226 : 240, step).indexed) {
      _igloo(b, x, i.isOdd ? 360 : 350, r, lamps[i]);
    }
    if (n < 4) {
      _penguin(b, 452, 372, 46);
      _penguin(b, 424, 380, 32);
    }
  }

  void _igloo(_Brush b, double x, double y, double r, Color? lamp) {
    final c = b.c;
    final wall = lamp == null ? const Color(0xFF8DBBC6) : Color.lerp(lamp, Colors.white, .55)!;
    final seam = _Brush.line(
      lamp == null ? const Color(0xFF5E93A3) : Color.lerp(lamp, const Color(0xFFB06A2A), .35)!,
      1.8,
    );
    if (lamp != null) {
      b.glow(Offset(x, y - r * .4), r * 2, lamp, .75);
      c.save();
      c.translate(x, y + 3);
      c.scale(1, .25);
      b.glow(Offset.zero, r * 1.7, lamp, .8);
      c.restore();
    }
    final dome = Path()
      ..moveTo(x - r, y)
      ..arcTo(Rect.fromLTRB(x - r, y - r, x + r, y + r), pi, pi, false)
      ..close();
    c.drawPath(dome, _Brush.fill(wall));
    c.save();
    c.clipPath(dome);
    for (var row = 1; row < 4; row++) {
      final top = y - r * .27 * row;
      c.drawLine(Offset(x - r, top), Offset(x + r, top), seam);
      for (var j = -4; j <= 4; j++) {
        final at = x + (j + (row.isOdd ? .5 : 0)) * r * .36;
        c.drawLine(Offset(at, top), Offset(at, top + r * .27), seam);
      }
    }
    c.drawArc(
      Rect.fromLTRB(x - r, y - r, x + r, y + r),
      pi * 1.1,
      pi * .8,
      false,
      _Brush.line(Colors.white.withValues(alpha: .75), r * .12),
    );
    c.restore();
    Path arch(double w, double h) => Path()
      ..moveTo(x - w, y + 3)
      ..lineTo(x - w, y - h * .4)
      ..quadraticBezierTo(x - w, y - h, x, y - h)
      ..quadraticBezierTo(x + w, y - h, x + w, y - h * .4)
      ..lineTo(x + w, y + 3)
      ..close();
    c.drawPath(arch(r * .38, r * .58), _Brush.fill(Color.lerp(wall, Colors.white, .35)!));
    c.drawPath(
      arch(r * .25, r * .44),
      _Brush.fill(lamp == null ? const Color(0xFF17394A) : Color.lerp(lamp, const Color(0xFFFF8A2B), .35)!),
    );
  }

  void _penguin(_Brush b, double x, double y, double h) {
    final c = b.c;
    Rect oval(double dx, double dy, double w, double t) =>
        Rect.fromCenter(center: Offset(x + dx * h, y - dy * h), width: w * h, height: t * h);
    c.drawOval(oval(-.12, .03, .22, .09), _Brush.fill(const Color(0xFFF2A03D)));
    c.drawOval(oval(.12, .03, .22, .09), _Brush.fill(const Color(0xFFF2A03D)));
    c.drawOval(oval(0, .42, .62, .82), _Brush.fill(const Color(0xFF1B2433)));
    c.drawOval(oval(0, .36, .42, .62), _Brush.fill(Colors.white));
    c.drawOval(oval(0, .8, .42, .4), _Brush.fill(const Color(0xFF1B2433)));
    c.drawOval(oval(0, .76, .28, .22), _Brush.fill(Colors.white));
    for (final dx in [-.06, .06]) {
      c.drawCircle(Offset(x + dx * h, y - .8 * h), h * .026, _Brush.fill(const Color(0xFF1B2433)));
    }
    c.drawOval(oval(0, .72, .12, .07), _Brush.fill(const Color(0xFFF2A03D)));
    c.drawPath(
      Path()
        ..moveTo(x - .2 * h, y - .9 * h)
        ..lineTo(x + .16 * h, y - 1.2 * h)
        ..lineTo(x + .2 * h, y - .9 * h)
        ..close(),
      _Brush.fill(const Color(0xFFE5484D)),
    );
    c.drawLine(Offset(x - .2 * h, y - .9 * h), Offset(x + .2 * h, y - .9 * h), _Brush.line(Colors.white, h * .08));
    c.drawCircle(Offset(x + .17 * h, y - 1.2 * h), h * .06, _Brush.fill(Colors.white));
  }
}

/// Pointed mountains with snow on them, standing at [foot].
void _peaks(_Brush b, double foot, Color rock, Color snow) {
  for (final (x, w, h) in const [
    (20.0, 120.0, 92.0),
    (250.0, 130.0, 84.0),
    (130.0, 150.0, 124.0),
    (470.0, 140.0, 104.0),
    (365.0, 165.0, 138.0),
  ]) {
    b.c.drawPath(
      Path()
        ..moveTo(x - w, foot + 14)
        ..lineTo(x, foot - h)
        ..lineTo(x + w, foot + 14)
        ..close(),
      _Brush.fill(Color.lerp(rock, Colors.black, (h % 7) * .02)!),
    );
    final k = h * .36 / (h + 14);
    b.c.drawPath(
      Path()
        ..moveTo(x, foot - h)
        ..lineTo(x - w * k, foot - h + h * .36)
        ..lineTo(x - w * k * .45, foot - h + h * .27)
        ..lineTo(x - w * k * .1, foot - h + h * .42)
        ..lineTo(x + w * k * .35, foot - h + h * .26)
        ..lineTo(x + w * k, foot - h + h * .36)
        ..close(),
      _Brush.fill(snow),
    );
  }
}

/// A steam train on a viaduct; every lamp is a carriage.
class _Train extends _Picture {
  static const _rail = 306.0;

  @override
  final bulbs = _string(-6, 486, 314, 9, 6, 30, 3);

  @override
  void paint(_Brush b, List<Color?> lamps) {
    final c = b.c, area = b.area;
    b
      ..sky()
      ..moon(424, 66, 24);
    _peaks(b, 330, Color.lerp(b.t.far, b.t.fir, .35)!, b.t.cap);
    c.drawPath(b._ridge(336, 8, 90, .6), b.fade(326, 480, b.t.snow));
    for (var x = 14.0; x < 480; x += 41) {
      b.fir(x, 350, 38 + (x * 7 % 23));
    }
    // the viaduct
    final stone = Color.lerp(const Color(0xFF8B7F88), b.t.fir, b.light == SkyLight.day ? .1 : .42)!;
    final arches = Path()..addRect(Rect.fromLTRB(area.left, _rail, area.right, 480));
    var holes = Path();
    for (var x = -40.0; x < 520; x += 80) {
      holes.addPath(
        Path()
          ..moveTo(x + 10, 480)
          ..lineTo(x + 10, 366)
          ..arcTo(Rect.fromLTRB(x + 10, 336, x + 70, 396), pi, pi, false)
          ..lineTo(x + 70, 480)
          ..close(),
        Offset.zero,
      );
    }
    c.drawPath(Path.combine(PathOperation.difference, arches, holes), _Brush.fill(stone));
    c.drawRect(Rect.fromLTRB(area.left, _rail, area.right, _rail + 7), _Brush.fill(b.t.cap));
    c.drawPath(b._ridge(384, 4, 60, .2), b.fade(378, 480, b.t.snow));

    // the engine, heading right
    const red = Color(0xFFB8323A), dark = Color(0xFF23232F), gold = Color(0xFFE9B44C);
    for (final (x, y, r) in const [
      (424.0, 208.0, 13.0),
      (398.0, 194.0, 18.0),
      (362.0, 186.0, 23.0),
      (318.0, 184.0, 27.0),
    ]) {
      b.glow(Offset(x, y), r * 1.6, Colors.white, .5);
    }
    c.drawRect(const Rect.fromLTRB(424, 226, 436, 252), _Brush.fill(dark));
    c.drawRect(const Rect.fromLTRB(420, 222, 440, 230), _Brush.fill(gold));
    c.drawRRect(
      RRect.fromRectAndRadius(const Rect.fromLTRB(384, 248, 452, 288), const Radius.circular(9)),
      _Brush.fill(red),
    );
    c.drawRect(const Rect.fromLTRB(400, 248, 405, 288), _Brush.fill(gold));
    c.drawOval(const Rect.fromLTRB(404, 239, 420, 256), _Brush.fill(gold));
    c.drawRect(const Rect.fromLTRB(352, 228, 392, 290), _Brush.fill(red));
    c.drawRect(const Rect.fromLTRB(347, 222, 397, 231), _Brush.fill(b.t.cap));
    c.drawRect(const Rect.fromLTRB(360, 238, 384, 258), _Brush.fill(const Color(0xFFFFD98F)));
    c.drawRect(const Rect.fromLTRB(350, 286, 458, 294), _Brush.fill(dark));
    c.drawPath(
      Path()
        ..moveTo(456, 286)
        ..lineTo(474, 304)
        ..lineTo(456, 304)
        ..close(),
      _Brush.fill(gold),
    );
    b.wreath(446, 266, 9);
    b.glow(const Offset(460, 250), 26, const Color(0xFFFFF0B8), .9);
    c.drawCircle(const Offset(456, 250), 5, _Brush.fill(const Color(0xFFFFF0B8)));
    void wheel(double x, double r) {
      c.drawCircle(Offset(x, _rail - r), r, _Brush.fill(dark));
      c.drawCircle(Offset(x, _rail - r), r * .55, _Brush.line(gold, 2));
    }

    for (final (x, r) in const [(366.0, 12.0), (394.0, 12.0), (422.0, 9.0), (443.0, 9.0)]) {
      wheel(x, r);
    }
    // the carriages behind it, the first lamp the first from the left
    final n = max(lamps.length, 1), w = min(112.0, 338 / n);
    const paints = [Color(0xFF2C6E52), Color(0xFF2F5D8A), Color(0xFF8A5A2C), Color(0xFF6B3A72)];
    for (final (i, lamp) in lamps.indexed) {
      final right = 340 - (lamps.length - 1 - i) * w, car = Rect.fromLTRB(right - w + 8, 238, right, 290);
      c.drawLine(Offset(right, 286), Offset(right + 12, 286), _Brush.line(dark, 4));
      c.drawRRect(RRect.fromRectAndRadius(car, const Radius.circular(6)), _Brush.fill(paints[i % paints.length]));
      c.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTRB(car.left - 3, 230, car.right + 3, 241), const Radius.circular(5)),
        _Brush.fill(b.t.cap),
      );
      c.drawRect(Rect.fromLTRB(car.left, 274, car.right, 278), _Brush.fill(gold));
      final panes = w > 90 ? 3 : 2, each = car.width / panes;
      if (lamp != null) b.glow(car.center.translate(0, -4), car.width * .8, lamp, .6);
      for (var j = 0; j < panes; j++) {
        final pane = Rect.fromCenter(center: Offset(car.left + each * (j + .5), 256), width: each * .66, height: 24);
        c.drawRRect(
          RRect.fromRectAndRadius(pane, const Radius.circular(4)),
          _Brush.fill(lamp == null ? const Color(0xFF1B2340) : Color.lerp(lamp, Colors.white, .4)!),
        );
      }
      wheel(car.left + 16, 8);
      wheel(car.right - 16, 8);
    }
    b.flakes(60);
  }
}

/// Hot air balloons over the mountains; every lamp is a balloon.
class _Balloons extends _Picture {
  @override
  final bulbs = [..._onFir(40, 384, 88, 2.5), ..._onFir(456, 384, 78, 2.3)];

  @override
  void paint(_Brush b, List<Color?> lamps) {
    final c = b.c, area = b.area;
    final sky = switch (b.light) {
      SkyLight.day => const [Color(0xFF3E7FB5), Color(0xFF93BEDC), Color(0xFFFBE3D3)],
      SkyLight.dusk => const [Color(0xFF3B2A63), Color(0xFFB05C8A), Color(0xFFFFC79A)],
      SkyLight.night => const [Color(0xFF1B1238), Color(0xFF5B2C6B), Color(0xFFC0668A)],
    };
    c.drawRect(area, b.fade(area.top, 340, sky));
    if (b.light != SkyLight.day) b._specks(60, 170, .4, 1.1, .55);
    _peaks(b, 366, Color.lerp(sky[1], const Color(0xFF2B2750), .45)!, Color.lerp(b.t.cap, sky[2], .25)!);
    c.drawPath(
      b._ridge(366, 7, 100, 1.7),
      b.fade(356, 480, [Color.lerp(b.t.snow.first, sky[2], .2)!, Color.lerp(b.t.snow.last, sky[1], .25)!]),
    );
    b
      ..fir(40, 384, 88, star: true)
      ..fir(456, 384, 78, star: true);
    const cloths = [
      (Color(0xFFD23B45), Color(0xFFFFF3E6)),
      (Color(0xFF2C7A57), Color(0xFFF3D27A)),
      (Color(0xFF2F5FA0), Color(0xFFFFF3E6)),
      (Color(0xFFD98F2B), Color(0xFFB8323A)),
    ];
    final n = lamps.length, step = min(132.0, 440 / max(n, 1)), r = step * .41;
    for (final (i, x) in _row(n, 246, step).indexed) {
      final y = i.isOdd ? 268.0 : 232.0, lamp = lamps[i];
      final (first, second) = cloths[i % cloths.length];
      final top = y - r, neck = y + r * 1.25, at = Offset(x, y);
      if (lamp != null) b.glow(at, r * 2, lamp, .7);
      final skin = Path()
        ..moveTo(x - r * .24, neck)
        ..cubicTo(x - r * .5, y + r * .8, x - r, y + r * .55, x - r, y)
        ..arcTo(Rect.fromCircle(center: at, radius: r), pi, pi, false)
        ..cubicTo(x + r, y + r * .55, x + r * .5, y + r * .8, x + r * .24, neck)
        ..close();
      Color cloth(Color color) =>
          lamp == null ? Color.lerp(color, const Color(0xFF1B1238), .42)! : Color.lerp(color, lamp, .22)!;
      c.save();
      c.clipPath(skin);
      c.drawRect(Rect.fromLTRB(x - r, top, x + r, neck), _Brush.fill(cloth(first)));
      for (final (inner, outer) in const [(.0, .2), (.52, .82)]) {
        for (final side in [-1.0, 1.0]) {
          c.drawPath(
            Path()
              ..moveTo(x, top)
              ..cubicTo(
                x + side * r * inner * 1.3,
                top + r * .3,
                x + side * r * inner * 1.2,
                y + r * .4,
                x + side * r * inner * .24,
                neck,
              )
              ..lineTo(x + side * r * outer * .24, neck)
              ..cubicTo(x + side * r * outer * 1.2, y + r * .4, x + side * r * outer * 1.3, top + r * .3, x, top)
              ..close(),
            _Brush.fill(cloth(second)),
          );
        }
      }
      if (lamp != null) b.glow(Offset(x, y + r * .7), r * 1.3, Color.lerp(lamp, Colors.white, .5)!, .85);
      c.restore();
      final rope = _Brush.line(const Color(0xFF3A2430), 1.4),
          basket = Rect.fromLTRB(x - r * .22, neck + r * .3, x + r * .22, neck + r * .62);
      c.drawLine(Offset(x - r * .24, neck), basket.topLeft, rope);
      c.drawLine(Offset(x + r * .24, neck), basket.topRight, rope);
      if (lamp != null)
        c.drawOval(
          Rect.fromCenter(center: Offset(x, neck + r * .12), width: r * .13, height: r * .26),
          _Brush.fill(const Color(0xFFFFE7A8)),
        );
      c.drawRRect(RRect.fromRectAndRadius(basket, const Radius.circular(3)), _Brush.fill(const Color(0xFF7A4B2B)));
      c.drawLine(basket.topLeft, basket.topRight, _Brush.line(const Color(0xFFB57A48), 3));
    }
    b.flakes(40);
  }
}

/// A cat on the sill, looking out; every lamp is a paper star in the window.
class _Window extends _Picture {
  @override
  final bulbs = _string(48, 432, 180, 10, 4, 24, 3.6);

  @override
  void paint(_Brush b, List<Color?> lamps) {
    final c = b.c, area = b.area;
    c.drawRect(area, b.fade(area.top, 480, const [Color(0xFF2B2140), Color(0xFF57406E)]));
    for (var y = area.bottom - 14; y > area.top; y -= 34) {
      for (var x = area.left + (((area.bottom - y) ~/ 34).isOdd ? 10.0 : 30.0); x < area.right; x += 40) {
        c.drawCircle(Offset(x, y), 2, _Brush.fill(const Color(0x1FFFFFFF)));
      }
    }
    const pane = Rect.fromLTRB(66, 184, 414, 366);
    c.save();
    c.clipRect(pane);
    final out = _Brush(c, pane.inflate(20), b.light);
    out
      ..sky()
      ..c.drawPath(out._ridge(306, 12, 60, .8), _Brush.fill(out.t.near));
    for (final (x, y, h) in const [
      (92.0, 340.0, 70.0),
      (140.0, 334.0, 50.0),
      (206.0, 338.0, 62.0),
      (262.0, 334.0, 46.0),
      (392.0, 338.0, 76.0),
    ]) {
      out.fir(x, y, h);
    }
    out.snow(334, 5);
    for (var i = 0; i < 50; i++) {
      c.drawCircle(
        Offset(66 + b.random.nextDouble() * 348, 184 + b.random.nextDouble() * 170),
        .8 + b.random.nextDouble() * 1.8,
        _Brush.fill(Colors.white.withValues(alpha: .75)),
      );
    }
    c.restore();
    const wood = Color(0xFFF1E9DF);
    c.drawRect(pane, _Brush.line(wood, 12));
    c.drawLine(pane.topCenter, pane.bottomCenter, _Brush.line(wood, 7));
    // frost in the corners
    c.save();
    c.clipRect(pane.deflate(6));
    for (final (x, y) in const [(78.0, 360.0), (234.0, 360.0), (246.0, 360.0), (402.0, 360.0)]) {
      b.glow(Offset(x, y), 30, Colors.white, .5);
    }
    c.restore();
    // curtains
    for (final side in [-1.0, 1.0]) {
      final x = 240 + side * 226;
      c.drawPath(
        Path()
          ..moveTo(x + side * 40, 172)
          ..lineTo(x - side * 74, 172)
          ..quadraticBezierTo(x - side * 62, 262, x - side * 14, 306)
          ..quadraticBezierTo(x - side * 30, 340, x - side * 26, 388)
          ..lineTo(x + side * 40, 388)
          ..close(),
        _Brush.fill(const Color(0xFFA62F3B)),
      );
      for (final d in [44.0, 20.0, -2.0]) {
        c.drawPath(
          Path()
            ..moveTo(x - side * d, 176)
            ..quadraticBezierTo(x - side * d * .7, 262, x - side * 2, 306),
          _Brush.line(const Color(0xFF7F1F2B), 2.4),
        );
      }
      c.drawLine(Offset(x - side * 15, 306), Offset(x + side * 30, 306), _Brush.line(const Color(0xFFE9B44C), 6));
    }
    c.drawLine(Offset(area.left, 172), Offset(area.right, 172), _Brush.line(const Color(0xFFE9B44C), 6));
    c.drawRect(const Rect.fromLTRB(40, 364, 440, 380), _Brush.fill(wood));
    c.drawRect(const Rect.fromLTRB(40, 376, 440, 381), _Brush.fill(const Color(0xFFC9BBAA)));

    final n = lamps.length;
    for (final (i, x) in _row(n, 240, min(92, 300 / max(n, 1))).indexed) {
      final lamp = lamps[i], y = i.isOdd ? 236.0 : 252.0, r = n > 3 ? 24.0 : 29.0;
      c.drawLine(Offset(x, 184), Offset(x, y - r), _Brush.line(const Color(0xFF2B2140), 1.6));
      if (lamp != null) b.glow(Offset(x, y), r * 2.2, lamp, .85);
      final light = lamp == null ? const Color(0xFF8E86A6) : Color.lerp(lamp, Colors.white, .55)!;
      final shade = lamp == null ? const Color(0xFF6A6285) : Color.lerp(lamp, const Color(0xFFFF7A2B), .2)!;
      for (var j = 0; j < 8; j++) {
        final a = j * pi / 4 - pi / 2, tip = Offset(x + r * cos(a), y + r * sin(a));
        for (final side in [-1, 1]) {
          final d = a + side * pi / 8;
          c.drawPath(
            Path()
              ..moveTo(x, y)
              ..lineTo(tip.dx, tip.dy)
              ..lineTo(x + r * .46 * cos(d), y + r * .46 * sin(d))
              ..close(),
            _Brush.fill(side < 0 ? light : shade),
          );
        }
      }
    }
    _cat(b, 364, 366);
    // a mug, still warm
    b.glow(const Offset(122, 326), 15, Colors.white, .3);
    b.glow(const Offset(127, 308), 18, Colors.white, .2);
    c.drawArc(const Rect.fromLTRB(132, 342, 150, 360), -pi / 2, pi, false, _Brush.line(const Color(0xFFD9434A), 4.5));
    c.drawRRect(
      RRect.fromRectAndRadius(const Rect.fromLTRB(106, 336, 140, 365), const Radius.circular(5)),
      _Brush.fill(const Color(0xFFD9434A)),
    );
    c.drawRect(const Rect.fromLTRB(106, 347, 140, 352), _Brush.fill(wood));
  }

  void _cat(_Brush b, double x, double y) {
    final c = b.c, fur = _Brush.fill(const Color(0xFF241A2E));
    c.drawPath(
      Path()
        ..moveTo(x + 22, y - 5)
        ..cubicTo(x + 62, y - 2, x + 64, y - 34, x + 46, y - 38),
      _Brush.line(const Color(0xFF241A2E), 9),
    );
    c.drawPath(
      Path()
        ..moveTo(x - 24, y)
        ..cubicTo(x - 34, y - 34, x - 18, y - 52, x - 12, y - 62)
        ..lineTo(x + 12, y - 62)
        ..cubicTo(x + 20, y - 50, x + 36, y - 30, x + 28, y)
        ..close(),
      fur,
    );
    c.drawOval(Rect.fromCenter(center: Offset(x, y - 74), width: 42, height: 36), fur);
    c.drawPath(
      Path()
        ..moveTo(x - 20, y - 78)
        ..lineTo(x - 18, y - 104)
        ..lineTo(x - 3, y - 89)
        ..lineTo(x + 3, y - 89)
        ..lineTo(x + 18, y - 104)
        ..lineTo(x + 20, y - 78)
        ..close(),
      fur,
    );
    c.drawLine(Offset(x - 13, y - 57), Offset(x + 13, y - 57), _Brush.line(const Color(0xFFE5484D), 5));
    c.drawCircle(Offset(x, y - 52), 4, _Brush.fill(const Color(0xFFFFD15C)));
  }
}

/// A Christmas market with a big wheel; every lamp is a stall.
class _Market extends _Picture {
  static const _hub = Offset(376, 196);
  static const _r = 84.0;

  @override
  final bulbs = [for (var i = 0; i < 24; i++) (_hub.dx + _r * cos(i * pi / 12), _hub.dy + _r * sin(i * pi / 12), 3.4)];

  @override
  void paint(_Brush b, List<Color?> lamps) {
    final c = b.c;
    b.sky();
    // the old town behind
    final wall = Color.lerp(b.t.far, b.t.fir, .45)!;
    for (final (x, w, h, spire) in const [
      (-4.0, 46.0, 58.0, 0.0),
      (42.0, 34.0, 80.0, 34.0),
      (76.0, 52.0, 50.0, 0.0),
      (128.0, 40.0, 70.0, 0.0),
      (168.0, 28.0, 92.0, 46.0),
      (196.0, 54.0, 56.0, 0.0),
      (250.0, 44.0, 66.0, 0.0),
      (436.0, 52.0, 62.0, 0.0),
    ]) {
      final top = 330 - h, up = spire > 0 ? spire : 18.0;
      c.drawRect(Rect.fromLTRB(x, top, x + w, 350), _Brush.fill(wall));
      c.drawPath(
        Path()
          ..moveTo(x - 3, top)
          ..lineTo(x + w / 2, top - up)
          ..lineTo(x + w + 3, top)
          ..close(),
        _Brush.fill(spire > 0 ? Color.lerp(wall, Colors.black, .3)! : b.t.cap),
      );
      c.drawRect(Rect.fromLTWH(x + w / 2 - 3, top + 14, 6, 9), _Brush.fill(const Color(0xFFFFD98F)));
    }
    // the wheel
    const steel = Color(0xFFE9DFF0);
    for (final dx in [-46.0, 46.0]) {
      c.drawLine(_hub, Offset(_hub.dx + dx, 350), _Brush.line(const Color(0xFFB8323A), 6));
    }
    for (var i = 0; i < 12; i++) {
      final a = i * pi / 6;
      c.drawLine(_hub, _hub.translate(_r * cos(a), _r * sin(a)), _Brush.line(steel.withValues(alpha: .55), 1.6));
    }
    c.drawCircle(_hub, _r, _Brush.line(steel, 4));
    c.drawCircle(_hub, _r * .62, _Brush.line(steel.withValues(alpha: .6), 1.8));
    const cabins = [Color(0xFFD9434A), Color(0xFFE9B44C), Color(0xFF3F8F63), Color(0xFF3F7DB8)];
    for (var i = 0; i < 12; i++) {
      final at = _hub.translate(_r * cos(i * pi / 6 + .13), _r * sin(i * pi / 6 + .13) + 8);
      c.drawPath(
        Path()
          ..moveTo(at.dx - 8, at.dy)
          ..arcTo(Rect.fromCenter(center: at, width: 16, height: 18), 0, pi, false)
          ..close(),
        _Brush.fill(cabins[i % cabins.length]),
      );
    }
    b.star(_hub.dx, _hub.dy, 13);
    b.snow(346, 5);

    final n = lamps.length, step = min(150.0, 456 / max(n, 1)), w = step - 14;
    for (final (i, x) in _row(n, 240, step).indexed) {
      final lamp = lamps[i], foot = i.isOdd ? 384.0 : 378.0, l = x - w / 2, r = x + w / 2, top = foot - 88;
      if (lamp != null) b.glow(Offset(x, foot - 46), w * .85, lamp, .75);
      c.drawRect(
        Rect.fromLTRB(l + 6, top + 20, r - 6, foot),
        _Brush.fill(lamp == null ? const Color(0xFF231C33) : Color.lerp(lamp, Colors.white, .3)!),
      );
      // what is for sale
      for (var j = 0; j < 4; j++) {
        final at = Offset(l + 6 + (w - 12) * (j + .5) / 4, foot - 36);
        final color = lamp == null ? Color.lerp(cabins[(i + j) % 4], Colors.black, .5)! : cabins[(i + j) % 4];
        j.isEven
            ? c.drawCircle(at, 7, _Brush.fill(color))
            : c.drawRect(Rect.fromCenter(center: at, width: 11, height: 14), _Brush.fill(color));
      }
      c.drawRect(Rect.fromLTRB(l, foot - 30, r, foot), _Brush.fill(const Color(0xFF7A4B2B)));
      for (var y = foot - 20; y < foot; y += 10) {
        c.drawLine(Offset(l, y), Offset(r, y), _Brush.line(const Color(0xFF5E3820), 1.6));
      }
      c.drawRect(Rect.fromLTRB(l - 2, foot - 33, r + 2, foot - 28), _Brush.fill(const Color(0xFFA56C40)));
      // the awning
      const stripes = 8;
      final each = (w + 10) / stripes;
      for (var j = 0; j < stripes; j++) {
        final x0 = l - 5 + each * j, color = j.isEven ? cabins[i % cabins.length] : const Color(0xFFFFF6EA);
        c.drawPath(
          Path()
            ..moveTo(x0 + (x - x0) * .16, top)
            ..lineTo(x0 + each + (x - x0 - each) * .16, top)
            ..lineTo(x0 + each, top + 24)
            ..arcTo(Rect.fromLTWH(x0, top + 24 - each / 2, each, each), 0, pi, false)
            ..close(),
          _Brush.fill(lamp == null ? Color.lerp(color, b.t.fir, .35)! : color),
        );
      }
      final ridge = w * .42 + 5;
      c.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTRB(x - ridge, top - 7, x + ridge, top + 4), const Radius.circular(6)),
        _Brush.fill(b.t.cap),
      );
    }
    b.flakes(60);
  }
}
