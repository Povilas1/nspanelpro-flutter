import 'dart:async';

import 'package:flutter/material.dart';
import 'package:material_design_icons_flutter/material_design_icons_flutter.dart';

import '../config/dashboard.dart';
import '../ha/states.dart';
import '../ui/sheet.dart';
import '../ui/temperature_bar.dart';
import '../util/icons.dart';
import 'echo.dart';
import '../l10n/strings.dart';
import 'env.dart';
import 'light_capabilities.dart';
import 'light_controls.dart';

/// The same capability-aware light dialog from either a light or switch card.
class LightSheet extends StatefulWidget {
  const LightSheet({
    super.key,
    required this.config,
    required this.env,
    this.onLevelChanged,
    this.resolveValue,
  });
  final CardConfig config;
  final PanelEnv env;
  final ValueChanged<double>? onLevelChanged;

  /// A light card retains its existing echo when opening its own dialog.
  final double Function(double)? resolveValue;

  @override
  State<LightSheet> createState() => _LightSheetState();
}

class _LightSheetState extends State<LightSheet> with EchoMixin {
  Strings get tr => L.of(context);

  LightControls get controls => LightControls(widget.config, widget.env);
  void _hold(double v) {
    // the card's first: when both run out, this page reads the card's
    widget.onLevelChanged?.call(v);
    holdLocal(v, widget.config.intOr('echo_ms', 1500));
  }

  void _preset(CardConfig p) {
    if (!controls.capabilities.allowsPreset(controls.current, p)) return;
    controls.applyPreset(p);
    final pct = p['brightness_pct'];
    if (pct is num && p['scene'] == null) _hold(pct / 100);
  }

  /// The temperature just asked for, until the light has it or the echo time
  /// is up.
  int? _kelvin;
  Timer? _kelvinTimer;

  void _temperature(int k) {
    _kelvinTimer?.cancel();
    _kelvinTimer = Timer(Duration(milliseconds: widget.config.intOr('echo_ms', 1500)), () {
      if (mounted) setState(() => _kelvin = null);
    });
    setState(() => _kelvin = k);
    controls.call('turn_on', {'color_temp_kelvin': k});
  }

  @override
  void dispose() {
    _kelvinTimer?.cancel();
    super.dispose();
  }

  /// Only for a light that has white temperatures itself; one that has colours
  /// alone would only imitate them.
  Widget? _bar(HaState? s, LightCapabilities caps) {
    if (!caps.brightness || !caps.modes.contains('color_temp')) return null;
    final lo = s?.numAttr('min_color_temp_kelvin') ?? 2700;
    final hi = s?.numAttr('max_color_temp_kelvin') ?? 6500;
    if (hi <= lo) return null;
    return TemperatureBar(
      value: _kelvin?.toDouble() ?? s?.numAttr('color_temp_kelvin'),
      min: lo,
      max: hi,
      onCommit: _temperature,
    );
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<HaState?>(
    valueListenable: widget.env.states.listen(controls.entity),
    builder: (_, s, _) {
      final caps = LightCapabilities(s);
      final on = s?.isOn ?? false;
      final presets = controls.presets(tr).take(3).toList();
      // only a white light has a temperature: one in a colour, or off, is at none
      final white = on && s?.attr<String>('color_mode') == 'color_temp';
      final at = LightControls.presetAt(
        presets,
        _kelvin ?? (white ? s?.numAttr('color_temp_kelvin') : null),
      );
      return ControlSheet(
        title: widget.config.titleOr(friendlyName(s, controls.entity)),
        state: !caps.available ? tr.unavailable : (on ? tr.on : tr.off),
        value: (widget.resolveValue ?? display)(controls.entityValue(s)),
        accent: controls.accent(s),
        fromTop: false,
        showLevel: caps.brightness,
        active: on,
        enabled: caps.available,
        step: widget.config.numOr('step', 5),
        second: _bar(s, caps),
        actions: [
          for (final p in presets)
            SheetAction(
              label: p.str('name') ?? '${p['brightness_pct']}%',
              icon: mdi(p.str('icon'), MdiIcons.lightbulbOnOutline),
              enabled: caps.allowsPreset(s, p),
              selected: identical(p, at),
              run: () => _preset(p),
            ),
          SheetAction(
            label: on ? tr.turnOff : tr.turnOn,
            icon: on ? MdiIcons.lightbulbOff : MdiIcons.lightbulbOn,
            primary: true,
            run: () => controls.call(on ? 'turn_off' : 'turn_on'),
          ),
        ],
        onInput: (v) {
          if (mounted) _hold(v);
        },
        onCommit: (v) {
          if (!mounted) return;
          _hold(v);
          controls.commit(v);
        },
      );
    },
  );
}
