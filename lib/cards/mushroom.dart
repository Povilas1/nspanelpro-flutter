import 'dart:async';

import 'package:flutter/material.dart';
import 'package:material_design_icons_flutter/material_design_icons_flutter.dart';

import '../config/dashboard.dart';
import '../ha/live_template.dart';
import '../ha/states.dart';
import '../l10n/strings.dart';
import '../ui/hold.dart';
import '../ui/mushroom.dart';
import '../ui/sheet.dart';
import '../ui/theme.dart';
import '../util/color.dart';
import '../util/fmt.dart';
import '../util/icons.dart';
import 'echo.dart';
import 'env.dart';
import 'light_capabilities.dart';
import 'light_controls.dart';
import 'light_sheet.dart';
import 'light_tap.dart';
import 'switch_sheet.dart';

/// `tap_action` and `hold_action` as far as these cards go: `toggle`,
/// `more-info`, `none`. Any other action is not something the panel can do,
/// and does nothing rather than something else.
VoidCallback? _action(
  CardConfig c,
  String key,
  String standard, {
  required VoidCallback toggle,
  required VoidCallback details,
}) {
  final a = c[key];
  return switch (a is Map ? a['action']?.toString() ?? standard : standard) {
    'toggle' => toggle,
    'more-info' => details,
    _ => null,
  };
}

// ---- light -----------------------------------------------------------------

/// `custom:mushroom-light-card`: tap toggles, the slider sets the brightness,
/// a hold opens the page with everything.
class MushroomLight extends StatefulWidget {
  const MushroomLight({super.key, required this.config, required this.env});
  final CardConfig config;
  final PanelEnv env;

  @override
  State<MushroomLight> createState() => _MushroomLightState();
}

class _MushroomLightState extends State<MushroomLight>
    with EchoMixin, LightTap {
  CardConfig get c => widget.config;

  @override
  LightControls get controls => LightControls(c, widget.env);

  @override
  void didUpdateWidget(MushroomLight old) {
    super.didUpdateWidget(old);
    if (old.config['entity'] != c['entity']) forgetTap();
  }

  /// White lights that can be warm or cool get those on the page, inside
  /// what the lamp can do; the others keep the three levels.
  CardConfig _sheetConfig(Strings tr) {
    final s = controls.current;
    if (c['presets'] is List || !controls.capabilities.temperature) return c;
    final lo = s?.numAttr('min_color_temp_kelvin') ?? 2700;
    final hi = s?.numAttr('max_color_temp_kelvin') ?? 6500;
    CardConfig at(String name, double k) => {
      'name': name,
      'icon': 'mdi:thermometer',
      'color_temp_kelvin': k.clamp(lo, hi).round(),
    };
    return {
      ...c,
      'presets': [
        at(tr.lightWarm, 3000),
        at(tr.lightNeutral, 4000),
        at(tr.lightCool, 5000),
      ],
    };
  }

  void _details() {
    if (!controls.capabilities.available) return;
    final config = _sheetConfig(L.of(context));
    showControlSheetBuilder(
      context,
      (_) => LightSheet(
        config: config,
        env: widget.env,
        resolveValue: display,
        onLevelChanged: (v) {
          if (mounted) holdLocal(v, echoMs);
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tr = L.of(context);
    return ValueListenableBuilder<HaState?>(
      valueListenable: widget.env.states.listen(controls.entity),
      builder: (_, s, _) {
        final caps = LightCapabilities(s);
        final broken = !caps.available;
        final (:on, :level) = shownLight(s);
        final color = parseHex(c.str('icon_color')) ?? Ns.gold;
        final slider =
            c.boolOr('show_brightness_control', false) &&
            caps.brightness &&
            (on || !c.boolOr('collapsible_controls', false));
        // switched off elsewhere under a finger: no drag end will come
        if (!slider) dragging = false;
        return MushroomCard(
          icon: mdi(c.str('icon') ?? s?.attr<String>('icon'), MdiIcons.lightbulb),
          color: on && !broken ? color : null,
          name: c.titleOr(friendlyName(s, controls.entity)),
          state: broken
              ? tr.unavailable
              : !on
              ? tr.off
              : caps.brightness
              ? '${(level * 100).round()}%'
              : tr.on,
          broken: broken,
          vertical: c.str('layout') == 'vertical',
          controls: !slider
              ? null
              : MushroomSlider(
                  value: level,
                  // off is grey, not a faint version of on
                  color: on ? color : Mush.disabled,
                  // the slider dims, a tap switches off
                  min: .01,
                  onInput: (v) {
                    dragging = true;
                    setLocal(v);
                  },
                  onCommit: (v) {
                    dragging = false;
                    holdLocal(v, echoMs);
                    controls.commit(v);
                  },
                  onCancel: () {
                    dragging = false;
                    setLocal(controls.entityValue(controls.current));
                  },
                ),
          onTap: _action(c, 'tap_action', 'toggle', toggle: toggleLight, details: _details),
          onHold: _action(c, 'hold_action', 'more-info', toggle: toggleLight, details: _details),
        );
      },
    );
  }
}

// ---- entity ----------------------------------------------------------------

/// `custom:mushroom-entity-card`: any entity by its state; a tap opens its
/// page unless the card says `toggle`. That is a gate as often as it is a
/// lamp, so it does what Home Assistant does and no more: `turn_on` or
/// `turn_off` by the state it has, and a hold that switches takes as long as
/// it does in a browser.
class MushroomEntity extends StatelessWidget {
  const MushroomEntity({super.key, required this.config, required this.env});
  final CardConfig config;
  final PanelEnv env;

  static const holdToSwitch = Duration(milliseconds: 500);
  static const _switched = {'switch', 'input_boolean', 'light', 'fan'};
  static const _resting = {'off', 'closed', 'locked', 'not_home', 'idle', 'standby', 'unknown', 'unavailable'};

  String get entity => config.str('entity') ?? '';

  void _toggle() => toggle(env, entity);

  static void toggle(PanelEnv env, String entity) {
    final s = env.states.get(entity), domain = entity.split('.').first;
    if (s == null || s.state == 'unavailable' || !_switched.contains(domain)) return;
    env.conn.callService(domain, s.isOn ? 'turn_off' : 'turn_on', {'entity_id': entity});
  }

  @override
  Widget build(BuildContext context) {
    final tr = L.of(context), c = config;
    void details() => showControlSheetBuilder(
      context,
      (_) => SwitchSheet(config: c, env: env),
    );
    final hold = c['hold_action'];
    return ValueListenableBuilder<HaState?>(
      valueListenable: env.states.listen(entity),
      builder: (_, s, _) {
        final broken = s == null || s.state == 'unavailable';
        final n = s?.numeric;
        return MushroomCard(
          icon: mdi(c.str('icon') ?? s?.attr<String>('icon') ?? classIcon(s, entity)),
          color: broken || _resting.contains(s.state)
              ? null
              : parseHex(c.str('icon_color')) ?? Mush.blue,
          name: c.titleOr(friendlyName(s, entity)),
          state: broken
              ? tr.unavailable
              : n == null
              ? tr.state(s.state)
              : '${fmt(n)} ${s.unit}'.trim(),
          broken: broken,
          vertical: c.str('layout') == 'vertical',
          holdFor: hold is Map && hold['action'] == 'toggle' ? holdToSwitch : holdTime,
          onTap: _action(c, 'tap_action', 'more-info', toggle: _toggle, details: details),
          onHold: _action(c, 'hold_action', 'more-info', toggle: _toggle, details: details),
        );
      },
    );
  }
}

// ---- template --------------------------------------------------------------

/// `custom:mushroom-template-card`: `primary`, `secondary`, `icon` and
/// `icon_color` in Home Assistant's templates, which it renders and sends
/// again when they change. A tap does what the card's `tap_action` says and
/// nothing without one. With an `entity` the card is grey while that is gone.
class MushroomTemplate extends StatefulWidget {
  const MushroomTemplate({super.key, required this.config, required this.env});
  final CardConfig config;
  final PanelEnv env;

  @override
  State<MushroomTemplate> createState() => _MushroomTemplateState();
}

class _MushroomTemplateState extends State<MushroomTemplate> {
  static const _fields = ['primary', 'secondary', 'icon', 'icon_color'];
  final _live = <String, LiveTemplate>{};

  CardConfig get c => widget.config;
  String get entity => c.str('entity') ?? '';

  @override
  void initState() {
    super.initState();
    _follow();
  }

  @override
  void didUpdateWidget(MushroomTemplate old) {
    super.didUpdateWidget(old);
    if ([..._fields, 'entity'].any((f) => old.config[f] != c[f])) {
      _drop();
      _follow();
    }
  }

  @override
  void dispose() {
    _drop();
    super.dispose();
  }

  void _follow() {
    for (final f in _fields) {
      final text = c.str(f) ?? '';
      if (!LiveTemplate.isTemplate(text)) continue;
      _live[f] = LiveTemplate(widget.env.conn, text, {'entity': entity, 'config': c});
    }
  }

  void _drop() {
    for (final t in _live.values) {
      t.dispose();
    }
    _live.clear();
  }

  String _text(String field) => _live[field]?.value ?? (_live.containsKey(field) ? '' : c.str(field) ?? '');

  @override
  Widget build(BuildContext context) {
    void toggle() => MushroomEntity.toggle(widget.env, entity);
    void details() => showControlSheetBuilder(
      context,
      (_) => SwitchSheet(config: {...c, 'name': _text('primary')}, env: widget.env),
    );
    return ListenableBuilder(
      listenable: Listenable.merge([
        ..._live.values,
        if (entity.isNotEmpty) widget.env.states.listen(entity),
      ]),
      builder: (context, _) {
        final s = entity.isEmpty ? null : widget.env.states.get(entity);
        final broken = entity.isNotEmpty && (s == null || s.state == 'unavailable');
        return MushroomCard(
          icon: mdi(_text('icon')),
          color: broken ? null : Mush.named(_text('icon_color')),
          name: _text('primary'),
          state: broken ? L.of(context).unavailable : _text('secondary'),
          broken: broken,
          vertical: c.str('layout') == 'vertical',
          onTap: _action(c, 'tap_action', 'none', toggle: toggle, details: details),
          onHold: _action(c, 'hold_action', 'none', toggle: toggle, details: details),
        );
      },
    );
  }
}

// ---- climate ---------------------------------------------------------------

const _modeIcons = {
  'off': 'mdi:power',
  'heat': 'mdi:fire',
  'cool': 'mdi:snowflake',
  'heat_cool': 'mdi:sun-snowflake-variant',
  'auto': 'mdi:thermostat-auto',
  'dry': 'mdi:water-percent',
  'fan_only': 'mdi:fan',
};

Color? _modeColor(String? mode) => switch (mode) {
  'cool' => Mush.blue,
  'heat' => Mush.deepOrange,
  'heat_cool' || 'auto' => Mush.green,
  'dry' => Mush.orange,
  'fan_only' => Mush.teal,
  _ => null,
};

/// What a thermostat's card and its page both do. A value that was asked for
/// is shown at once and kept until HA has it, or [_wait] has passed. It has
/// nothing to dispose: its timers are short, and the last taps on plus are to
/// be sent even when the card goes away under them.
class _Climate extends ChangeNotifier {
  _Climate(this.c, this.env);
  final CardConfig c;
  final PanelEnv env;

  /// An air conditioner behind an infrared or serial bridge takes its time.
  static const _wait = Duration(seconds: 4);

  /// Taps on plus and minus are gathered into one command.
  static const _settle = Duration(milliseconds: 700);

  String get entity => c.str('entity') ?? '';
  HaState? get _state => env.states.get(entity);

  String? _mode, _fan;
  double? _target;
  Timer? _modeTimer, _fanTimer, _targetTimer, _sendTimer;

  String modeOf(HaState? s) {
    if (_mode == s?.state) _mode = null;
    return _mode ?? s?.state ?? 'off';
  }

  String? fanOf(HaState? s) {
    final real = s?.attr<String>('fan_mode');
    if (_fan == real) _fan = null;
    return _fan ?? real;
  }

  /// Null when it has no single setpoint now.
  double? targetOf(HaState? s) {
    final real = s?.numAttr('temperature');
    if (_target == real && _sendTimer == null) _target = null;
    return _target ?? real;
  }

  double step(HaState? s) {
    final v = c.numOr('step', s?.numAttr('target_temp_step') ?? .5);
    return v > 0 ? v : .5;
  }

  ({double min, double max}) range(HaState? s) {
    final min = s?.numAttr('min_temp') ?? 7;
    final max = s?.numAttr('max_temp') ?? 35;
    return (min: min, max: max > min ? max : min + 1);
  }

  bool can(String mode) {
    final all = _state?.attributes['hvac_modes'];
    return all is List && all.contains(mode);
  }

  /// The modes the card was given, else all the device has; never `off`.
  List<String> modes(HaState? s) {
    final all = (s?.attributes['hvac_modes'] as List? ?? const [])
        .whereType<String>()
        .toList();
    final own = c.listOr('hvac_modes').map((m) => '$m');
    return [
      for (final m in own.isEmpty ? all : own.where(all.contains))
        if (m != 'off') m,
    ];
  }

  Future<void> _call(String service, Map<String, dynamic> data) =>
      env.conn.callService('climate', service, {'entity_id': entity, ...data});

  void setMode(String mode) {
    if (mode == 'off' && _sendTimer != null) {
      // off is the last word: a setpoint sent after it starts some units again
      _sendTimer!.cancel();
      _sendTimer = null;
      _target = null;
    }
    _mode = mode;
    _modeTimer?.cancel();
    _modeTimer = Timer(_wait, () => _forget(() => _mode = null));
    _call('set_hvac_mode', {'hvac_mode': mode});
    notifyListeners();
  }

  /// On is the one mode the card was given. HA's own `climate.toggle` would
  /// pick one by itself, heating included. With more to choose from it is not
  /// the panel's guess either: false, and nothing was sent.
  bool toggle() {
    final s = _state;
    if (s == null || s.isBroken) return true;
    if (modeOf(s) != 'off') {
      setMode('off');
      return true;
    }
    final on = modes(s);
    if (on.length != 1) return false;
    setMode(on.single);
    return true;
  }

  /// A mode's own button: that mode, or off when it is running already.
  void press(String mode) => setMode(modeOf(_state) == mode ? 'off' : mode);

  void nextFan() {
    final s = _state;
    final all = (s?.attributes['fan_modes'] as List? ?? const [])
        .whereType<String>()
        .toList();
    if (all.isEmpty) return;
    final to = all[(all.indexOf(fanOf(s) ?? '') + 1) % all.length];
    _fan = to;
    _fanTimer?.cancel();
    _fanTimer = Timer(_wait, () => _forget(() => _fan = null));
    _call('set_fan_mode', {'fan_mode': to});
    notifyListeners();
  }

  /// To [t], rounded to what the thermostat takes. [now] skips the wait for
  /// more taps.
  void setTarget(double t, {bool now = false}) {
    final s = _state, r = range(s), by = step(s);
    _target = ((t / by).round() * by).clamp(r.min, r.max);
    _sendTimer?.cancel();
    _targetTimer?.cancel();
    if (now) {
      _send();
    } else {
      _sendTimer = Timer(_settle, _send);
    }
    notifyListeners();
  }

  /// Under a finger: shown, not sent.
  void previewTarget(double t) {
    final by = step(_state);
    _sendTimer?.cancel();
    _sendTimer = null;
    _targetTimer?.cancel();
    _targetTimer = Timer(_wait, () => _forget(() => _target = null));
    _target = (t / by).round() * by;
    notifyListeners();
  }

  void _send() {
    _sendTimer?.cancel();
    _sendTimer = null;
    _targetTimer = Timer(_wait, () => _forget(() => _target = null));
    _call('set_temperature', {'temperature': _target});
  }

  void _forget(VoidCallback what) {
    what();
    notifyListeners();
  }

  String stateText(HaState? s, Strings tr) {
    final mode = modeOf(s);
    final now = s?.numAttr('current_temperature');
    final label = tr.hvacMode(mode) ?? tr.state(mode);
    return now == null
        ? label
        : '$label - ${fmt(now, 1)} ${s?.attr<String>('temperature_unit') ?? '°C'}';
  }
}

/// `custom:mushroom-climate-card`: minus, setpoint, plus, and a power button;
/// a card with two modes has a button for each instead, lit while it runs.
class MushroomClimate extends StatefulWidget {
  const MushroomClimate({super.key, required this.config, required this.env});
  final CardConfig config;
  final PanelEnv env;

  @override
  State<MushroomClimate> createState() => _MushroomClimateState();
}

class _MushroomClimateState extends State<MushroomClimate> {
  late _Climate _climate = _Climate(widget.config, widget.env);

  @override
  void didUpdateWidget(MushroomClimate old) {
    super.didUpdateWidget(old);
    if (!identical(old.config, widget.config) || !identical(old.env, widget.env)) {
      _climate = _Climate(widget.config, widget.env);
    }
  }

  void _details() => showControlSheetBuilder(
    context,
    (_) => _ClimateSheet(_climate),
  );

  void _toggle() {
    if (!_climate.toggle()) _details();
  }

  @override
  Widget build(BuildContext context) {
    final tr = L.of(context), c = widget.config, climate = _climate;
    final states = widget.env.states.listen(climate.entity);
    return ListenableBuilder(
      listenable: Listenable.merge([states, climate]),
      builder: (_, _) {
        final s = states.value;
        final broken = s == null || s.isBroken;
        final mode = climate.modeOf(s);
        final color = _modeColor(mode);
        final own = climate.modes(s);
        final collapsed = mode == 'off' && c.boolOr('collapsible_controls', false);
        return MushroomCard(
          icon: mdi(c.str('icon') ?? s?.attr<String>('icon'), MdiIcons.thermostat),
          color: broken ? null : color,
          name: c.titleOr(friendlyName(s, climate.entity)),
          state: broken ? tr.unavailable : climate.stateText(s, tr),
          broken: broken,
          vertical: c.str('layout') == 'vertical',
          controls: broken || collapsed
              ? null
              : Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (c.boolOr('show_temperature_control', false)) ...[
                      Expanded(child: _stepper(s, tight: own.length == 2)),
                      const SizedBox(width: 8),
                    ] else
                      const Spacer(),
                    if (own.length == 2)
                      for (final (i, m) in own.indexed) ...[
                        if (i > 0) const SizedBox(width: 6),
                        MushroomButton(
                          icon: mdi(_modeIcons[m]),
                          label: tr.hvacMode(m) ?? tr.state(m),
                          color: m == mode ? _modeColor(m) : null,
                          width: 46,
                          onTap: () => climate.press(m),
                        ),
                      ]
                    else
                      MushroomButton(
                        icon: MdiIcons.power,
                        label: mode == 'off' ? tr.turnOn : tr.turnOff,
                        color: color,
                        width: 52,
                        onTap: _toggle,
                      ),
                  ],
                ),
          onTap: _action(c, 'tap_action', 'toggle', toggle: _toggle, details: _details),
          onHold: _action(c, 'hold_action', 'more-info', toggle: _toggle, details: _details),
        );
      },
    );
  }

  Widget _stepper(HaState s, {required bool tight}) {
    final t = _climate.targetOf(s), by = _climate.step(s);
    Widget half(IconData icon, String label, double d, Alignment at) => Expanded(
      child: MushroomPress(
        label: label,
        onTap: t == null ? null : () => _climate.setTarget(t + d),
        child: Align(
          alignment: at,
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: tight ? 5 : 12),
            child: Icon(icon, size: 24, color: Ns.text),
          ),
        ),
      ),
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Mush.control,
        borderRadius: BorderRadius.circular(Mush.radius),
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          // each half is the button, not only the sign in it
          Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              half(Icons.remove, 'decrease', -by, Alignment.centerLeft),
              half(Icons.add, 'increase', by, Alignment.centerRight),
            ],
          ),
          IgnorePointer(
            child: Center(
              child: Text(
                t == null ? '—' : t.toStringAsFixed(1),
                style: TextStyle(
                  color: Ns.text,
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  fontFeatures: Ns.tabular,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ClimateSheet extends StatelessWidget {
  const _ClimateSheet(this.climate);
  final _Climate climate;

  @override
  Widget build(BuildContext context) {
    final tr = L.of(context);
    final states = climate.env.states.listen(climate.entity);
    return ListenableBuilder(
      listenable: Listenable.merge([states, climate]),
      builder: (_, _) {
        final s = states.value;
        final mode = climate.modeOf(s), fan = climate.fanOf(s);
        final r = climate.range(s), t = climate.targetOf(s);
        double degrees(double v) => r.min + v * (r.max - r.min);
        // the card's own modes first, then what else the device can do
        final own = climate.modes(s);
        final all = [
          ...own,
          for (final m in const ['heat', 'heat_cool', 'auto', 'dry', 'fan_only'])
            if (!own.contains(m) && climate.can(m)) m,
        ];
        SheetAction act(String m) => SheetAction(
          label: tr.hvacMode(m) ?? tr.state(m),
          icon: mdi(_modeIcons[m]),
          primary: m == mode,
          close: false,
          run: () => climate.setMode(m),
        );
        return ControlSheet(
          title: climate.c.titleOr(friendlyName(s, climate.entity)),
          state: s == null || s.isBroken ? tr.unavailable : climate.stateText(s, tr),
          value: t == null ? 0 : ((t - r.min) / (r.max - r.min)).clamp(0.0, 1.0),
          accent: _modeColor(mode) ?? Ns.muted,
          fromTop: false,
          enabled: s != null && !s.isBroken,
          step: climate.step(s) / (r.max - r.min) * 100,
          format: (v) => t == null
              ? '—'
              : '${((degrees(v) / climate.step(s)).round() * climate.step(s)).toStringAsFixed(1)}°',
          actions: [
            for (final m in all.take(fan == null ? 3 : 2)) act(m),
            if (fan != null)
              SheetAction(
                label: tr.climateFan(fan),
                icon: MdiIcons.fan,
                close: false,
                run: climate.nextFan,
              ),
            act('off'),
          ],
          onInput: t == null ? null : (v) => climate.previewTarget(degrees(v)),
          onCommit: t == null ? null : (v) => climate.setTarget(degrees(v), now: true),
        );
      },
    );
  }
}

// ---- cover -----------------------------------------------------------------

enum _CoverRow { buttons, position, tilt }

const _setPosition = 4, _setTilt = 128;

/// `custom:mushroom-cover-card`: down, stop, up, and a button that turns the
/// row into the position slider and then into the tilt slider.
class MushroomCover extends StatefulWidget {
  const MushroomCover({super.key, required this.config, required this.env});
  final CardConfig config;
  final PanelEnv env;

  @override
  State<MushroomCover> createState() => _MushroomCoverState();
}

class _MushroomCoverState extends State<MushroomCover> with EchoMixin {
  CardConfig get c => widget.config;
  _Cover get cover => _Cover(c, widget.env);
  _CoverRow? _row;

  List<_CoverRow> _rows(HaState? s) => [
    if (c.boolOr('show_buttons_control', false)) _CoverRow.buttons,
    if (c.boolOr('show_position_control', false) && (s?.supports(_setPosition) ?? false))
      _CoverRow.position,
    if (c.boolOr('show_tilt_position_control', false) && (s?.supports(_setTilt) ?? false))
      _CoverRow.tilt,
  ];

  void _toggle() => cover.call(cover.moving ? 'stop_cover' : 'toggle');

  void _details() => showControlSheetBuilder(
    context,
    (_) => _CoverSheet(config: c, env: widget.env),
  );

  @override
  Widget build(BuildContext context) {
    final tr = L.of(context);
    return ValueListenableBuilder<HaState?>(
      valueListenable: widget.env.states.listen(cover.entity),
      builder: (_, s, _) {
        final broken = _Cover.broken(s);
        final rows = _rows(s);
        final row = rows.contains(_row) ? _row : rows.firstOrNull;
        final tilt = row == _CoverRow.tilt;
        if (broken) dragging = false;
        // a slider that was moved speaks for itself; the state is the position
        final real = cover.value(s, tilt: tilt);
        final v = display(real);
        final position = tilt ? cover.value(s, tilt: false) : v;
        return MushroomCard(
          icon: mdi(
            c.str('icon') ?? s?.attr<String>('icon'),
            position > 0 ? MdiIcons.windowShutterOpen : MdiIcons.windowShutter,
          ),
          color: broken || s!.state == 'closed' || s.state == 'unknown' ? null : Mush.blue,
          name: c.titleOr(friendlyName(s, cover.entity)),
          state: broken
              ? tr.unavailable
              : tilt
              ? '${tr.coverTilt} - ${(v * 100).round()}%'
              : cover.stateText(s!, position, tr),
          broken: broken,
          vertical: c.str('layout') == 'vertical',
          controls: row == null
              ? null
              : Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (row == _CoverRow.buttons)
                      ..._buttons(tr)
                    else
                      Expanded(
                        child: MushroomSlider(
                          key: ValueKey(row),
                          value: v,
                          color: Mush.blue,
                          onInput: (v) {
                            dragging = true;
                            setLocal(v);
                          },
                          onCommit: (v) {
                            dragging = false;
                            holdLocal(v, _Cover.echoMs);
                            cover.commit(v, tilt: tilt);
                          },
                          onCancel: () {
                            dragging = false;
                            setLocal(real);
                          },
                        ),
                      ),
                    if (rows.length > 1) ...[
                      const SizedBox(width: 8),
                      _next(rows, row, tr),
                    ],
                  ],
                ),
          onTap: _action(c, 'tap_action', 'toggle', toggle: _toggle, details: _details),
          onHold: _action(c, 'hold_action', 'more-info', toggle: _toggle, details: _details),
        );
      },
    );
  }

  List<Widget> _buttons(Strings tr) {
    Widget b(IconData i, String label, String service) => Expanded(
      child: MushroomButton(icon: i, label: label, onTap: () => cover.call(service)),
    );
    const gap = SizedBox(width: 8);
    return [
      b(MdiIcons.arrowDown, tr.coverClose, 'close_cover'),
      gap,
      b(MdiIcons.pause, tr.coverStop, 'stop_cover'),
      gap,
      b(MdiIcons.arrowUp, tr.coverOpen, 'open_cover'),
    ];
  }

  Widget _next(List<_CoverRow> rows, _CoverRow row, Strings tr) {
    final to = rows[(rows.indexOf(row) + 1) % rows.length];
    final (icon, label) = switch (to) {
      _CoverRow.buttons => (MdiIcons.gestureTapButton, tr.coverOpen),
      _CoverRow.position => (MdiIcons.gestureSwipeHorizontal, tr.coverPosition),
      _CoverRow.tilt => (MdiIcons.rotateRight, tr.coverTilt),
    };
    return MushroomButton(
      icon: icon,
      label: label,
      width: 47,
      onTap: () {
        dragging = false;
        // the value held for one slider is not the other's
        forgetLocal();
        setState(() => _row = to);
      },
    );
  }
}

class _Cover {
  const _Cover(this.c, this.env);
  final CardConfig c;
  final PanelEnv env;

  /// Blinds report a new position when they have got there or on the way.
  static const echoMs = 3000;

  /// `unknown` is a blind that has not said yet where it is; it still moves.
  static bool broken(HaState? s) => s == null || s.state == 'unavailable';

  String get entity => c.str('entity') ?? '';
  HaState? get _state => env.states.get(entity);
  bool get moving => _state?.state == 'opening' || _state?.state == 'closing';

  /// How open it is, 0..1.
  double value(HaState? s, {required bool tilt}) {
    final p = s?.numAttr(tilt ? 'current_tilt_position' : 'current_position');
    if (p != null) return (p / 100).clamp(0.0, 1.0);
    return s?.state == 'open' ? 1 : 0;
  }

  Future<void> call(String service, [Map<String, dynamic>? data]) =>
      env.conn.callService('cover', service, {'entity_id': entity, ...?data});

  void commit(double v, {required bool tilt}) {
    final pct = (v * 100).round();
    if (tilt) {
      call('set_cover_tilt_position', {'tilt_position': pct});
    } else if (_state?.supports(_setPosition) ?? false) {
      call('set_cover_position', {'position': pct});
    } else {
      call(pct > 50 ? 'open_cover' : 'close_cover');
    }
  }

  String stateText(HaState s, double v, Strings tr) {
    final label = tr.state(s.state);
    return s.numAttr('current_position') == null || s.state == 'closed'
        ? label
        : '$label - ${(v * 100).round()}%';
  }
}

class _CoverSheet extends StatefulWidget {
  const _CoverSheet({required this.config, required this.env});
  final CardConfig config;
  final PanelEnv env;

  @override
  State<_CoverSheet> createState() => _CoverSheetState();
}

class _CoverSheetState extends State<_CoverSheet> with EchoMixin {
  _Cover get cover => _Cover(widget.config, widget.env);
  bool _tilt = false;

  @override
  Widget build(BuildContext context) {
    final tr = L.of(context);
    return ValueListenableBuilder<HaState?>(
      valueListenable: widget.env.states.listen(cover.entity),
      builder: (_, s, _) {
        final broken = _Cover.broken(s);
        SheetAction act(String label, IconData icon, String service) => SheetAction(
          label: label,
          icon: icon,
          close: false,
          run: () {
            // where it was sent before is not where it goes now
            forgetLocal();
            cover.call(service);
          },
        );
        return ControlSheet(
          title: widget.config.titleOr(friendlyName(s, cover.entity)),
          state: broken
              ? tr.unavailable
              : _tilt
              ? tr.coverTilt
              : cover.stateText(s!, cover.value(s, tilt: false), tr),
          value: display(cover.value(s, tilt: _tilt)),
          accent: Mush.blue,
          fromTop: !_tilt,
          enabled: !broken,
          step: 5,
          actions: [
            act(tr.coverOpen, MdiIcons.arrowUp, 'open_cover'),
            act(tr.coverStop, MdiIcons.pause, 'stop_cover'),
            act(tr.coverClose, MdiIcons.arrowDown, 'close_cover'),
            if (s?.supports(_setTilt) ?? false)
              SheetAction(
                label: _tilt ? tr.coverPosition : tr.coverTilt,
                icon: _tilt ? MdiIcons.arrowUpDown : MdiIcons.rotateRight,
                close: false,
                run: () {
                  forgetLocal();
                  setState(() => _tilt = !_tilt);
                },
              ),
          ],
          onInput: (v) => holdLocal(v, _Cover.echoMs),
          onCommit: (v) {
            holdLocal(v, _Cover.echoMs);
            cover.commit(v, tilt: _tilt);
          },
        );
      },
    );
  }
}
