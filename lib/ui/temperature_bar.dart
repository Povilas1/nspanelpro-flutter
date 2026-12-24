import 'package:flutter/material.dart';

import 'theme.dart';

/// A white light's colour temperature, warm on the left and cool on the
/// right. One command when the finger lifts, none on the way.
class TemperatureBar extends StatefulWidget {
  const TemperatureBar({
    super.key,
    required this.value,
    required this.min,
    required this.max,
    required this.onCommit,
  });

  /// In kelvin; null while the light has none, such as when it is off.
  final double? value;
  final double min, max;
  final ValueChanged<int> onCommit;

  @override
  State<TemperatureBar> createState() => _TemperatureBarState();
}

class _TemperatureBarState extends State<TemperatureBar> {
  static const _step = 50, _thumb = 52.0, _inset = 5.0;

  /// The thumb goes down with a border that is visible on white too.
  static const _ink = Color(0xFF111111);
  static const _warm = Color(0xFFFF9F45), _middle = Color(0xFFFFEBD2), _cool = Color(0xFF9DC3FF);

  /// Under the finger; null when there is none.
  double? _drag;
  bool _cancelled = false;

  double _at(double x, double width) {
    const edge = _inset + _thumb / 2;
    final t = ((x - edge) / (width - 2 * edge)).clamp(0.0, 1.0);
    final k = widget.min + t * (widget.max - widget.min);
    return ((k / _step).round() * _step).toDouble().clamp(widget.min, widget.max);
  }

  void _commit(double k) => widget.onCommit(k.round());

  @override
  Widget build(BuildContext context) {
    final k = _drag ?? widget.value;
    return LayoutBuilder(
      builder: (_, box) {
        final width = box.maxWidth;
        final t = k == null
            ? null
            : ((k - widget.min) / (widget.max - widget.min)).clamp(0.0, 1.0);
        return Semantics(
          slider: true,
          label: 'colour temperature',
          value: k == null ? null : '${k.round()} K',
          child: Listener(
            onPointerDown: (_) => _cancelled = false,
            onPointerCancel: (_) => _cancelled = true,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapUp: (d) => _commit(_at(d.localPosition.dx, width)),
              onHorizontalDragStart: (d) => setState(() => _drag = _at(d.localPosition.dx, width)),
              onHorizontalDragUpdate: (d) => setState(() => _drag = _at(d.localPosition.dx, width)),
              onHorizontalDragCancel: () => setState(() => _drag = null),
              onHorizontalDragEnd: (_) {
                final to = _drag;
                setState(() => _drag = null);
                if (to != null && !_cancelled) _commit(to);
              },
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(31),
                  gradient: const LinearGradient(colors: [_warm, _middle, _cool]),
                ),
                child: Stack(
                  children: [
                    if (k != null) ...[
                      Positioned(
                        left: _inset + t! * (width - 2 * _inset - _thumb),
                        top: _inset,
                        bottom: _inset,
                        width: _thumb,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: Colors.white,
                            border: Border.all(color: _ink, width: 4),
                          ),
                        ),
                      ),
                      // on the side the thumb is not
                      Positioned.fill(
                        left: t > .5 ? 18 : 0,
                        right: t > .5 ? 0 : 18,
                        child: Align(
                          alignment: t > .5 ? Alignment.centerLeft : Alignment.centerRight,
                          child: Text(
                            '${(k / _step).round() * _step} K',
                            style: const TextStyle(
                              color: _ink,
                              fontSize: 20,
                              fontWeight: FontWeight.w700,
                              fontFeatures: Ns.tabular,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
