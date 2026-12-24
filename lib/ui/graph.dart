import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../cards/env.dart';
import '../ha/history.dart';
import '../ha/states.dart';
import '../l10n/strings.dart';
import '../util/fmt.dart';
import 'mushroom.dart';
import 'sheet.dart';
import 'theme.dart';

/// `23.2 °C` but `45%`, as Home Assistant writes them.
String withUnit(String value, String unit) => '$value${unit.isEmpty || unit == '%' ? '' : ' '}$unit';

/// A sensor's last hours over the whole screen. Home Assistant is asked when
/// the page opens and when another range is picked; in between only the state
/// of the moment moves.
class GraphPage extends StatefulWidget {
  const GraphPage({super.key, required this.entity, required this.title, required this.env});
  final String entity, title;
  final PanelEnv env;

  static const ranges = [(6, '6 h'), (24, '24 h'), (72, '3 d'), (168, '7 d')];

  @override
  State<GraphPage> createState() => _GraphPageState();
}

class _GraphPageState extends State<GraphPage> {
  static const _line = Mush.blue;
  int _hours = 24;

  /// What was last fetched; it stays until the next range is here.
  SensorHistory? _history;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final hours = _hours;
    SensorHistory? history;
    try {
      history = await SensorHistory.fetch(widget.env.conn, widget.entity, hours);
    } catch (e) {
      debugPrint('no history of ${widget.entity}: $e');
    }
    if (!mounted || hours != _hours) return;
    setState(() {
      _history = history;
      _failed = history == null;
    });
  }

  void _pick(int hours) {
    if (hours == _hours && !_failed) return;
    HapticFeedback.lightImpact();
    setState(() => _hours = hours);
    _load();
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<HaState?>(
    valueListenable: widget.env.states.listen(widget.entity),
    builder: (context, s, _) {
      final t = L.of(context);
      final now = s == null || s.isBroken ? null : s.numeric;
      final unit = s?.unit ?? '';
      final layout = _history == null ? null : GraphLayout.of(_history!, now, t);
      return SheetFrame(
        title: widget.title,
        accent: _line,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(height: 48, child: _values(t, now, unit, layout)),
            const SizedBox(height: 14),
            Expanded(
              child: layout == null
                  ? Center(
                      child: Text(
                        _failed || _history != null ? t.noHistory : t.loading,
                        style: TextStyle(color: Ns.muted, fontSize: 16),
                      ),
                    )
                  : RepaintBoundary(
                      child: CustomPaint(
                        painter: GraphPainter(layout, _line, MediaQuery.textScalerOf(context)),
                        size: Size.infinite,
                      ),
                    ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 56,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final (hours, label) in GraphPage.ranges) ...[
                    if (hours != GraphPage.ranges.first.$1) const SizedBox(width: 10),
                    Expanded(child: _range(hours, label)),
                  ],
                ],
              ),
            ),
          ],
        ),
      );
    },
  );

  /// The state now, and the highest and lowest of the hours shown.
  Widget _values(Strings t, num? now, String unit, GraphLayout? layout) {
    Widget text(String text, Color color, [Alignment at = Alignment.centerLeft]) => FittedBox(
      fit: BoxFit.scaleDown,
      alignment: at,
      child: Text(
        text,
        style: TextStyle(color: color, fontSize: 15, fontWeight: FontWeight.w600, fontFeatures: Ns.tabular),
      ),
    );
    TableRow extreme(String name, ({double value, DateTime at}) e) => TableRow(
      children: [
        text(name, Ns.muted),
        const SizedBox(width: 10),
        text(withUnit(t.number(fmt(e.value, 1)), unit), Ns.text, Alignment.centerRight),
        const SizedBox(width: 10),
        text(_history!.hours > 24 ? '${t.dayShort(e.at)} ${hourMinute(e.at)}' : hourMinute(e.at), Ns.muted),
      ],
    );
    return Row(
      children: [
        Expanded(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              now == null ? '—' : withUnit(t.number(fmt(now)), unit),
              style: TextStyle(
                color: Ns.text,
                fontSize: 44,
                height: 1,
                fontWeight: FontWeight.w700,
                letterSpacing: -1,
                fontFeatures: Ns.tabular,
              ),
            ),
          ),
        ),
        if (layout != null) ...[
          const SizedBox(width: 12),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Table(
              defaultColumnWidth: const IntrinsicColumnWidth(),
              children: [extreme('Max', layout.high), extreme('Min', layout.low)],
            ),
          ),
        ],
      ],
    );
  }

  Widget _range(int hours, String label) {
    final picked = hours == _hours;
    return Semantics(
      button: true,
      selected: picked,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _pick(hours),
        child: Container(
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: picked ? _line : Ns.surface2,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Text(
            label,
            style: TextStyle(
              color: picked ? Ns.on(_line) : Ns.text,
              fontSize: 17,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ),
    );
  }
}

/// The grid with what it says, the span between the lowest and the highest,
/// and the line. Painted once for each [layout].
class GraphPainter extends CustomPainter {
  GraphPainter(this.layout, this.color, this.scaler) : _light = Ns.light;
  final GraphLayout layout;
  final Color color;
  final TextScaler scaler;
  final bool _light;

  TextPainter _label(String text) => TextPainter(
    text: TextSpan(
      text: text,
      style: TextStyle(fontFamily: 'Roboto', color: Ns.muted, fontSize: 13, height: 1.2, fontFeatures: Ns.tabular),
    ),
    textDirection: TextDirection.ltr,
    textScaler: scaler,
  )..layout();

  @override
  void paint(Canvas canvas, Size size) {
    final values = [for (final v in layout.values) (v.f, _label(v.label))];
    final times = [for (final v in layout.times) (v.f, _label(v.label))];
    final line = values.first.$2.height;
    final gutter = values.map((v) => v.$2.width).reduce((a, b) => a > b ? a : b) + 10;
    // half a label sticks out over the top line; the times go underneath
    final plot = Rect.fromLTRB(gutter, line / 2, size.width - 4, size.height - line - 8);
    if (plot.width < 20 || plot.height < 20) return;
    double x(double f) => plot.left + f * plot.width;
    double y(double f) => plot.bottom - f * plot.height;

    final grid = Paint()
      ..color = Ns.over(.09)
      ..strokeWidth = 1;
    for (final (f, text) in values) {
      final at = y(f).roundToDouble() + .5;
      canvas.drawLine(Offset(plot.left, at), Offset(plot.right, at), grid);
      text.paint(canvas, Offset(gutter - 10 - text.width, at - text.height / 2));
    }
    var free = 0.0;
    for (final (f, text) in times) {
      final at = x(f).roundToDouble() + .5;
      canvas.drawLine(Offset(at, plot.top), Offset(at, plot.bottom), grid);
      final left = at - text.width / 2;
      if (left < free || left + text.width > size.width) continue;
      text.paint(canvas, Offset(left, plot.bottom + 8));
      free = left + text.width + 6;
    }

    final span = Paint()..color = color.withValues(alpha: .18);
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round;
    for (final l in layout.lines) {
      final high = Path()..moveTo(x(l.first.x), y(l.first.high));
      final mean = Path()..moveTo(x(l.first.x), y(l.first.y));
      for (final p in l.skip(1)) {
        high.lineTo(x(p.x), y(p.high));
        mean.lineTo(x(p.x), y(p.y));
      }
      for (final p in l.reversed) {
        high.lineTo(x(p.x), y(p.low));
      }
      canvas.drawPath(high..close(), span);
      canvas.drawPath(mean, stroke);
    }
    // where it is now, if it is anywhere
    final last = layout.lines.last.last;
    if (last.x < 1) return;
    canvas.drawCircle(Offset(x(last.x), y(last.y)), 6, Paint()..color = Ns.ground);
    canvas.drawCircle(Offset(x(last.x), y(last.y)), 4, Paint()..color = color);
  }

  @override
  bool shouldRepaint(GraphPainter old) =>
      !identical(old.layout, layout) || old.color != color || old.scaler != scaler || old._light != _light;
}
