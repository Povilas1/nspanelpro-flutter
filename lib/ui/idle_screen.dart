import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';

import '../cards/env.dart';
import '../config/idle.dart';
import '../ha/idle_feed.dart';
import '../ha/states.dart';
import '../l10n/strings.dart';
import '../util/fmt.dart';
import '../util/icons.dart';
import 'sky.dart';
import 'theme.dart';

/// The time, the weather outside, the room, and the days ahead, over a [Sky].
/// It redraws when the minute or one of its values changes and is still
/// otherwise. White on a dark sky in both themes.
class IdleScreen extends StatefulWidget {
  const IdleScreen({super.key, required this.config, required this.env, required this.feed});
  final IdleConfig config;
  final PanelEnv env;
  final IdleFeed feed;

  @override
  State<IdleScreen> createState() => _IdleScreenState();
}

class _IdleScreenState extends State<IdleScreen> {
  static const _sun = 'sun.sun';
  IdleConfig get c => widget.config;
  Timer? _minute;
  late final Listenable _values = Listenable.merge([
    widget.feed,
    for (final id in [c.weather, c.outdoor, c.indoor, c.humidity, _sun])
      if (id.isNotEmpty) widget.env.states.listen(id),
  ]);

  @override
  void initState() {
    super.initState();
    widget.feed.start();
    _values.addListener(_changed);
    _arm();
  }

  @override
  void dispose() {
    _minute?.cancel();
    _values.removeListener(_changed);
    widget.feed.stop();
    super.dispose();
  }

  void _changed() => setState(_arm);

  /// To the start of the next minute, anew each time, so it cannot drift.
  void _arm() {
    _minute?.cancel();
    final now = widget.feed.now;
    if (now == null) return;
    _minute = Timer(Duration(milliseconds: 60020 - now.millisecondsSinceEpoch % 60000), _changed);
  }

  num? _sensor(String id) {
    if (id.isEmpty) return null;
    return widget.env.states.get(id)?.numeric;
  }

  @override
  Widget build(BuildContext context) {
    final lang = langFromCode(c.language);
    final t = lang == null ? L.of(context) : Strings.of(lang);
    final now = widget.feed.now;
    final weather = c.weather.isEmpty ? null : widget.env.states.get(c.weather);
    final known = weather != null && !weather.isBroken;
    final condition = known ? weather.state : '';
    final outdoor = _sensor(c.outdoor) ?? (known ? weather.numAttr('temperature') : null);
    final room = [
      if (_sensor(c.indoor) case final v?) '${t.number(fmt(v, 1))}°',
      if (_sensor(c.humidity) case final v?) '${fmt(v, 0)} %',
    ].join('  ');
    final sun = widget.env.states.get(_sun)?.numAttr('elevation');

    return LayoutBuilder(
      builder: (context, box) {
        final k = min(box.maxWidth, box.maxHeight) / 480;
        final tall = box.maxHeight > box.maxWidth * 1.3;
        return Stack(
          fit: StackFit.expand,
          children: [
            RepaintBoundary(
              child: Sky(light: skyLight(sun, now?.hour ?? 12), condition: condition),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(26 * k, (tall ? 48 : 22) * k, 26 * k, 22 * k),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (now != null) ...[
                    Text(
                      '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}',
                      maxLines: 1,
                      style: _style((tall ? 132 : 112) * k, FontWeight.w300).copyWith(
                        height: 1,
                        letterSpacing: -3 * k,
                        fontFeatures: Ns.tabular,
                      ),
                    ),
                    SizedBox(height: 4 * k),
                    Text(
                      capitalise(t.longDate(now)),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: _style(20 * k, FontWeight.w400),
                    ),
                  ],
                  if (tall) SizedBox(height: 44 * k) else const Spacer(),
                  Row(
                    children: [
                      if (known) ...[
                        Icon(
                          mdi(weatherIcons[condition], mdi('mdi:weather-cloudy')),
                          size: 64 * k,
                          color: Colors.white,
                          shadows: _shadow,
                        ),
                        SizedBox(width: 14 * k),
                      ],
                      if (outdoor != null)
                        Text(
                          '${_whole(outdoor)}°',
                          style: _style(72 * k, FontWeight.w300).copyWith(height: 1, letterSpacing: -2 * k),
                        ),
                      SizedBox(width: 20 * k),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (known)
                              Text(
                                t.condition(condition),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: _style(22 * k, FontWeight.w500),
                              ),
                            if (room.isNotEmpty)
                              Row(
                                children: [
                                  Icon(
                                    mdi('mdi:home-outline'),
                                    size: 19 * k,
                                    color: Colors.white,
                                    shadows: _shadow,
                                  ),
                                  SizedBox(width: 6 * k),
                                  Flexible(
                                    child: Text(
                                      room,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: _style(18 * k, FontWeight.w400),
                                    ),
                                  ),
                                ],
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  if (tall) const Spacer() else SizedBox(height: 20 * k),
                  _days(t, now, k),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _days(Strings t, DateTime? now, double k) {
    final days = widget.feed.days.take(5).toList();
    if (now == null || days.isEmpty) return const SizedBox.shrink();
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: .32),
        borderRadius: BorderRadius.circular(Ns.radius * k),
      ),
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: 6 * k, vertical: 12 * k),
        child: Row(
          children: [
            for (final d in days)
              Expanded(
                child: Column(
                  children: [
                    Text(
                      d.day.day == now.day ? t.calToday : capitalise(t.dayShort(d.day)),
                      maxLines: 1,
                      style: _style(14 * k, FontWeight.w400, .8),
                    ),
                    SizedBox(height: 5 * k),
                    Icon(
                      mdi(weatherIcons[d.data['condition']], mdi('mdi:weather-cloudy')),
                      size: 28 * k,
                      color: Colors.white,
                    ),
                    SizedBox(height: 5 * k),
                    Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(text: _degrees(d.data['temperature'])),
                          TextSpan(
                            text: '  ${_degrees(d.data['templow'])}',
                            style: TextStyle(color: Colors.white.withValues(alpha: .6)),
                          ),
                        ],
                      ),
                      maxLines: 1,
                      style: _style(17 * k, FontWeight.w500),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  static const _shadow = [Shadow(offset: Offset(0, 1), blurRadius: 5, color: Color(0x59000000))];

  static TextStyle _style(double size, FontWeight weight, [double alpha = 1]) => TextStyle(
    color: Colors.white.withValues(alpha: alpha),
    fontSize: size,
    fontWeight: weight,
    shadows: _shadow,
  );

  /// `-0` is 0.
  static String _whole(num n) => '${n.round()}';
  static String _degrees(dynamic n) => n is num ? '${_whole(n)}°' : '';
}
