import 'package:flutter/material.dart';
import 'package:material_design_icons_flutter/material_design_icons_flutter.dart';

import '../config/dashboard.dart';
import '../ha/states.dart';
import '../l10n/strings.dart';
import '../ui/mushroom.dart';
import '../ui/sheet.dart';
import '../ui/theme.dart';
import '../util/color.dart';
import '../util/icons.dart';
import 'env.dart';
import 'vacuum_page.dart';

/// What a `custom:mushroom-vacuum-card` says, and what the house says about
/// it. Beside Mushroom's own options the panel reads these; a browser ignores
/// them:
///
/// - `battery`, `status`, `problems` (a list): sensors of the vacuum
/// - `mode`: a select with `vacuum`, `vac_and_mop`, `mop`
/// - `map`: an image or camera entity
/// - `rooms`: `id` and `name` each; else the map entity's own `rooms`
/// - `upkeep`: `part`, `entity` (a sensor with the hours left), `reset` (a
///   button) each
/// - `language`: of this card only
class Vacuum {
  Vacuum(this.config, this.env);
  final CardConfig config;
  final PanelEnv env;

  String get entity => config.str('entity') ?? '';
  String get map => config.str('map') ?? '';
  String get modeSelect => config.str('mode') ?? '';
  List<String> get _problems => [for (final p in config.listOr('problems')) '$p'];
  List<CardConfig> get upkeep => config.maps('upkeep');

  /// Everything but the map, which is followed only while it is shown.
  Listenable listen({bool page = false}) => Listenable.merge([
    for (final id in [
      entity,
      config.str('battery') ?? '',
      config.str('status') ?? '',
      ..._problems,
      if (page) ...[modeSelect, for (final u in upkeep) u.str('entity') ?? ''],
    ])
      if (id.isNotEmpty) env.states.listen(id),
  ]);

  Strings strings(BuildContext context) {
    final own = langFromCode(config.str('language'));
    return own == null ? L.of(context) : Strings.of(own);
  }

  HaState? _get(String key) {
    final id = config.str(key) ?? '';
    return id.isEmpty ? null : env.states.get(id);
  }

  HaState? get vacuum => env.states.get(entity);
  String get state => vacuum?.state ?? 'unavailable';
  bool get available => vacuum != null && !vacuum!.isBroken;
  bool get cleaning => state == 'cleaning';
  bool get paused => state == 'paused';
  bool get docked => state == 'docked';

  int? get battery => (_get('battery')?.numeric ?? vacuum?.numAttr('battery_level'))?.round();

  /// The code of what is wrong; null when nothing is.
  String? get problem {
    for (final id in _problems) {
      final s = env.states.get(id);
      if (s != null && !s.isBroken && !const {'none', 'ok', 'off', ''}.contains(s.state)) return s.state;
    }
    return null;
  }

  /// `Charging · 72%`, or what is wrong.
  String line(Strings tr) {
    if (!available) return tr.vacuumUnavailable;
    if (problem case final p?) return tr.vacuumProblem(p);
    final b = battery;
    final doing = tr.vacuumState(state, _get('status')?.state, full: (b ?? 0) >= 100);
    return b == null ? doing : '$doing · $b%';
  }

  Color get accent => !available
      ? Ns.muted
      : problem != null || state == 'error'
      ? Ns.danger
      : paused
      ? Ns.amber
      : Ns.mint;

  /// Hours left on a part; null when its sensor does not say.
  num? hours(CardConfig part) => env.states.get(part.str('entity') ?? '')?.numeric;
  bool isDue(CardConfig part) => (hours(part) ?? 1) <= 0;
  List<CardConfig> get due => upkeep.where(isDue).toList();
}

/// `custom:mushroom-vacuum-card`: what the vacuum is doing. A tap opens its
/// page; nothing on the card itself sends it anywhere.
class MushroomVacuum extends StatelessWidget {
  const MushroomVacuum({super.key, required this.config, required this.env});
  final CardConfig config;
  final PanelEnv env;

  @override
  Widget build(BuildContext context) {
    final v = Vacuum(config, env), tr = v.strings(context);
    void open() => showControlSheetBuilder(context, (_) => VacuumPage(config: config, env: env));
    return ListenableBuilder(
      listenable: v.listen(),
      builder: (_, _) => MushroomCard(
        icon: mdi(config.str('icon'), MdiIcons.robotVacuum),
        // at home it is as quiet as a lamp that is off
        color: v.docked && v.problem == null || !v.available
            ? null
            : v.problem == null
            ? parseHex(config.str('icon_color')) ?? v.accent
            : v.accent,
        name: config.titleOr(friendlyName(v.vacuum, v.entity)),
        state: v.line(tr),
        broken: !v.available,
        vertical: config.str('layout') == 'vertical',
        onTap: open,
        onHold: open,
      ),
    );
  }
}
