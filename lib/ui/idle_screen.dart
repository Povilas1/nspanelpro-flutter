import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';

import '../cards/env.dart';
import '../cards/light_controls.dart';
import '../config/idle.dart';
import '../ha/idle_feed.dart';
import '../ha/states.dart';
import '../l10n/strings.dart';
import '../util/fmt.dart';
import '../util/icons.dart';
import 'christmas.dart';
import 'idle_light.dart';
import 'sky.dart';
import 'theme.dart';

/// The time, the weather outside, the room, and the days ahead, over a [Sky],
/// or the time and temperatures over a [Christmas] picture. It redraws when the
/// minute or one of its values changes. White on a dark sky in both themes.
///
/// With [IdleConfig.lights] there is a row of light buttons along the bottom.
/// A touch between or on them stays here; one anywhere else is [onWake].
class IdleScreen extends StatefulWidget {
  const IdleScreen({super.key, required this.config, required this.env, required this.feed, required this.onWake});
  final IdleConfig config;
  final PanelEnv env;
  final IdleFeed feed;
  final ValueChanged<PointerDownEvent> onWake;

  @override
  State<IdleScreen> createState() => _IdleScreenState();
}

class _IdleScreenState extends State<IdleScreen> with WidgetsBindingObserver {
  static const _sun = 'sun.sun';

  /// This panel's own order of the pictures, a new one each time it starts.
  static final _seed = Random().nextInt(1 << 30);
  IdleConfig get c => widget.config;
  Timer? _minute;

  /// Since the screen was last put before somebody's eyes. For the first
  /// second a touch was meant for what was there before, or for a dark
  /// display, and switches no light.
  final _seen = Stopwatch()..start();
  bool _ready() => _seen.elapsedMilliseconds >= 1000;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _seen.reset();
  }

  late final Listenable _values = Listenable.merge([
    widget.feed,
    for (final id in [
      c.weather,
      c.outdoor,
      c.indoor,
      c.humidity,
      _sun,
      if (c.pictures.isNotEmpty)
        for (final l in c.lights) l['entity'].toString(),
    ])
      if (id.isNotEmpty) widget.env.states.listen(id),
  ]);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.feed.start();
    _values.addListener(_changed);
    _arm();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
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

    final light = skyLight(sun, now?.hour ?? 12);
    final christmas = c.christmasAt(now);

    return LayoutBuilder(
      builder: (context, box) {
        final k = min(box.maxWidth, box.maxHeight) / 480;
        final tall = box.maxHeight > box.maxWidth * 1.3;
        final lights = c.lights.isNotEmpty;
        final row = (christmas ? 72 : 100) * k;
        final icon = mdi(weatherIcons[condition], mdi('mdi:weather-cloudy'));
        return Stack(
          fit: StackFit.expand,
          children: [
            Listener(
              behavior: HitTestBehavior.opaque,
              onPointerDown: widget.onWake,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  RepaintBoundary(
                    child: christmas
                        ? Christmas(
                            picture: c.pictureAt(now, seed: _seed, count: Christmas.count),
                            light: light,
                            lamps: _lamps(),
                          )
                        : Sky(light: light, condition: condition),
                  ),
                  Padding(
                    padding: EdgeInsets.fromLTRB(26 * k, (tall ? 48 : 22) * k, 26 * k, lights ? row + 36 * k : 22 * k),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (now != null)
                          ..._clock(
                            t,
                            now,
                            k,
                            tall
                                ? 132
                                : christmas
                                ? 84
                                : lights
                                ? 96
                                : 112,
                          ),
                        if (christmas) ...[
                          SizedBox(height: 6 * k),
                          Row(
                            children: [
                              if (outdoor != null) ..._small(icon, '${_whole(outdoor)}°', k),
                              if (room.isNotEmpty) ..._small(mdi('mdi:home-outline'), room, k),
                            ],
                          ),
                        ] else ...[
                          if (tall) SizedBox(height: 44 * k) else const Spacer(),
                          _weather(t, known ? condition : null, icon, outdoor, room, k),
                          if (tall) const Spacer() else SizedBox(height: (lights ? 12 : 20) * k),
                          if (lights) _line(t, now, k) else _days(t, now, k),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
            if (lights)
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                height: row + 28 * k,
                // the gaps are its own too: a near miss does not open the menu
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {},
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(20 * k, 8 * k, 20 * k, 20 * k),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (final (i, l) in c.lights.indexed) ...[
                          if (i > 0) SizedBox(width: 10 * k),
                          Expanded(
                            child: IdleLight(
                              key: ValueKey(l['entity']),
                              config: l,
                              env: widget.env,
                              ready: _ready,
                              scale: k,
                              pill: christmas,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  /// The colour each light shines in, null for one that is off. Without
  /// lights the picture has one lamp, and that is on.
  List<Color?> _lamps() => c.lights.isEmpty
      ? const [Ns.amber]
      : [
          for (final l in c.lights)
            if (LightControls(l, widget.env) case final light)
              light.current?.isOn ?? false ? light.accent(light.current) : null,
        ];

  List<Widget> _clock(Strings t, DateTime now, double k, double size) => [
    Text(
      '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}',
      maxLines: 1,
      style: _style(size * k, FontWeight.w300).copyWith(height: 1, letterSpacing: -3 * k, fontFeatures: Ns.tabular),
    ),
    SizedBox(height: 4 * k),
    Text(
      capitalise(t.longDate(now)),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: _style(20 * k, FontWeight.w400),
    ),
  ];

  List<Widget> _small(IconData icon, String text, double k) => [
    Icon(icon, size: 20 * k, color: Colors.white, shadows: _shadow),
    SizedBox(width: 5 * k),
    Text(text, maxLines: 1, style: _style(18 * k, FontWeight.w500)),
    SizedBox(width: 16 * k),
  ];

  /// [condition] is null when the weather is not known.
  Widget _weather(Strings t, String? condition, IconData icon, num? outdoor, String room, double k) => Row(
    children: [
      if (condition != null) ...[
        Icon(icon, size: 64 * k, color: Colors.white, shadows: _shadow),
        SizedBox(width: 14 * k),
      ],
      if (outdoor != null)
        Text('${_whole(outdoor)}°', style: _style(72 * k, FontWeight.w300).copyWith(height: 1, letterSpacing: -2 * k)),
      SizedBox(width: 20 * k),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (condition != null)
              Text(
                t.condition(condition),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: _style(22 * k, FontWeight.w500),
              ),
            if (room.isNotEmpty)
              Row(
                children: [
                  Icon(mdi('mdi:home-outline'), size: 19 * k, color: Colors.white, shadows: _shadow),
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
  );

  /// The next four days in one line, to leave room for the lights.
  Widget _line(Strings t, DateTime? now, double k) => Row(
    mainAxisAlignment: MainAxisAlignment.spaceBetween,
    children: [
      if (now != null)
        for (final d in widget.feed.days.where((d) => d.day.day != now.day).take(4))
          Row(
            children: [
              Text(capitalise(t.dayShort(d.day)), style: _style(15 * k, FontWeight.w400, .8)),
              SizedBox(width: 5 * k),
              Icon(
                mdi(weatherIcons[d.data['condition']], mdi('mdi:weather-cloudy')),
                size: 20 * k,
                color: Colors.white,
              ),
              SizedBox(width: 5 * k),
              Text(_degrees(d.data['temperature']), style: _style(16 * k, FontWeight.w500)),
            ],
          ),
    ],
  );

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
