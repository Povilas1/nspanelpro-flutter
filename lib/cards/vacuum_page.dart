import 'dart:async';

import 'package:flutter/material.dart';
import 'package:material_design_icons_flutter/material_design_icons_flutter.dart';

import '../config/dashboard.dart';
import '../ha/live_entity.dart';
import '../l10n/strings.dart';
import '../ui/mushroom.dart';
import '../ui/sheet.dart';
import '../ui/theme.dart';
import 'env.dart';
import 'vacuum_card.dart';
import 'vacuum_map.dart';

/// A vacuum over the whole screen: its map, the rooms to clean, how to clean
/// them, and the way home. The layout follows the vacuum page pictured in
/// github.com/vstonkus/nspanelpro-flutter.
class VacuumPage extends StatefulWidget {
  const VacuumPage({super.key, required this.config, required this.env});
  final CardConfig config;
  final PanelEnv env;

  @override
  State<VacuumPage> createState() => _VacuumPageState();
}

class _VacuumPageState extends State<VacuumPage> {
  late final v = Vacuum(widget.config, widget.env);
  late final _changes = v.listen(page: true);

  /// Only for the names of its rooms, when the card does not have them.
  late final _named = widget.config['rooms'] is List || v.map.isEmpty
      ? null
      : (LiveEntity(widget.env.conn, v.map)..addListener(() => setState(() {})));
  final _chosen = <int>{};

  /// A command under way, and the state it was given in.
  String? _sentIn;
  bool _failed = false;
  Timer? _settle;

  /// What was picked just now, until the vacuum says so itself.
  final _picked = <String, String>{};
  Timer? _unpick;

  @override
  void initState() {
    super.initState();
    _named;
    _changes.addListener(_moved);
  }

  @override
  void dispose() {
    _changes.removeListener(_moved);
    _named?.dispose();
    _settle?.cancel();
    _unpick?.cancel();
    super.dispose();
  }

  void _moved() {
    if (_sentIn != null && v.state != _sentIn) {
      _settle?.cancel();
      _sentIn = null;
    }
    setState(() {});
  }

  List<({int id, String name})> get _rooms {
    final own = widget.config['rooms'], map = _named?.value?.attributes['rooms'];
    final all = <(dynamic, dynamic)>[
      if (own is List)
        for (final r in own.whereType<Map>()) (r['id'], r['name']),
      if (own is! List && map is Map)
        for (final e in map.entries) (e.key, e.value is Map ? e.value['name'] : e.value),
    ];
    return [
      for (final (id, name) in all)
        if (int.tryParse('$id') case final n?) (id: n, name: '${name ?? n}'),
    ];
  }

  /// One command at a time: a vacuum answers in seconds, and a second tap
  /// meanwhile would undo the first.
  Future<void> _send(String service, [Map<String, dynamic>? data]) async {
    if (_sentIn != null) return;
    _settle?.cancel();
    setState(() {
      _sentIn = v.state;
      _failed = false;
    });
    final ok = await widget.env.conn.callService('vacuum', service, {'entity_id': v.entity, ...?data});
    if (!mounted) return;
    if (ok) {
      if (_sentIn == null) return;
      _settle = Timer(const Duration(seconds: 10), () => setState(() => _sentIn = null));
    } else {
      setState(() {
        _sentIn = null;
        _failed = true;
      });
      _settle = Timer(const Duration(seconds: 5), () => setState(() => _failed = false));
    }
  }

  void _clean() {
    if (_chosen.isEmpty) {
      _send('start');
      return;
    }
    // the documented way to clean rooms with a Roborock in Home Assistant
    _send('send_command', {
      'command': 'app_segment_clean',
      'params': [
        {'segments': _chosen.toList(), 'repeat': 1},
      ],
    });
    _chosen.clear();
  }

  void _pick(String key, String option, Future<bool> Function() send) {
    _unpick?.cancel();
    setState(() => _picked[key] = option);
    _unpick = Timer(const Duration(seconds: 5), () => setState(_picked.clear));
    send().then((ok) {
      if (!ok && mounted) setState(() => _picked.remove(key));
    });
  }

  @override
  Widget build(BuildContext context) {
    final tr = v.strings(context), due = v.due.isNotEmpty;
    return Material(
      color: Ns.ground,
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _PageHeader(
                leading: _Charge(level: (v.battery ?? 0) / 100, color: v.accent),
                title: widget.config.str('page_title') ?? tr.vacuum,
                line: _failed ? tr.vacuumFailed : v.line(tr),
                color: _failed ? Ns.danger : v.accent,
                action: v.upkeep.isEmpty
                    ? null
                    : MushroomPress(
                        label: tr.upkeep,
                        onTap: () => showControlSheetBuilder(context, (_) => UpkeepPage(config: widget.config, env: widget.env)),
                        child: _Round(
                          size: 56,
                          color: due ? Ns.gold.withValues(alpha: .22) : Ns.surface2,
                          child: Icon(MdiIcons.wrench, size: 28, color: due ? Ns.gold : Ns.muted),
                        ),
                      ),
              ),
              const SizedBox(height: 8),
              Expanded(child: _mapAndRooms(tr)),
              const SizedBox(height: 8),
              SizedBox(height: 54, child: _how(tr)),
              const SizedBox(height: 8),
              SizedBox(height: 60, child: _go(tr)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _mapAndRooms(Strings tr) {
    final rooms = _rooms, busy = v.cleaning || v.paused;
    final map = Container(
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(color: Ns.surface, borderRadius: BorderRadius.circular(18)),
      child: v.map.isEmpty ? null : RepaintBoundary(child: VacuumMap(entity: v.map, env: widget.env)),
    );
    if (rooms.isEmpty) return map;
    Widget room(({int id, String name}) r) {
      final on = _chosen.contains(r.id);
      return MushroomPress(
        label: r.name,
        onTap: busy || !v.available ? null : () => setState(() => on ? _chosen.remove(r.id) : _chosen.add(r.id)),
        child: Container(
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 4),
          decoration: BoxDecoration(color: on ? Ns.sky : Ns.surface2, borderRadius: BorderRadius.circular(12)),
          child: Text(
            r.name,
            maxLines: 2,
            textAlign: TextAlign.center,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: on ? Colors.black : Ns.text,
              fontSize: 14,
              height: 1.1,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      );
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(flex: 11, child: map),
        const SizedBox(width: 8),
        Expanded(
          flex: 11,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < rooms.length; i += 2) ...[
                if (i > 0) const SizedBox(height: 6),
                Expanded(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(child: room(rooms[i])),
                      const SizedBox(width: 6),
                      Expanded(child: i + 1 < rooms.length ? room(rooms[i + 1]) : const SizedBox()),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  static final _modes = {'vacuum': MdiIcons.broom, 'vac_and_mop': MdiIcons.waterPlus, 'mop': MdiIcons.water};
  static final _powers = {
    'quiet': MdiIcons.fanSpeed1,
    'balanced': MdiIcons.fanSpeed2,
    'turbo': MdiIcons.fanSpeed3,
    'max': MdiIcons.fanPlus,
  };

  Widget _how(Strings tr) {
    final select = v.modeSelect.isEmpty ? null : widget.env.states.get(v.modeSelect);
    final modes = select?.attr<List>('options') ?? const [];
    final powers = v.vacuum?.attr<List>('fan_speed_list') ?? const [];
    Widget group(String key, Map<String, IconData> known, List offered, String? now, Future<bool> Function(String) send) {
      final options = [
        for (final o in known.entries)
          if (offered.contains(o.key)) o,
      ];
      return Expanded(
        flex: options.length,
        child: DecoratedBox(
          decoration: BoxDecoration(color: Ns.surface, borderRadius: BorderRadius.circular(16)),
          child: Padding(
            padding: const EdgeInsets.all(3),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final o in options)
                  Expanded(
                    child: _Option(
                      icon: o.value,
                      label: tr.vacuumMode(o.key),
                      on: (_picked[key] ?? now) == o.key,
                      onTap: () => _pick(key, o.key, () => send(o.key)),
                    ),
                  ),
              ],
            ),
          ),
        ),
      );
    }

    final conn = widget.env.conn;
    final hasModes = _modes.keys.any(modes.contains), hasPowers = _powers.keys.any(powers.contains);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (hasModes)
          group('mode', _modes, modes, select?.state,
              (o) => conn.callService('select', 'select_option', {'entity_id': v.modeSelect, 'option': o})),
        if (hasModes && hasPowers) const SizedBox(width: 8),
        if (hasPowers)
          group('power', _powers, powers, v.vacuum?.attr<String>('fan_speed'),
              (o) => conn.callService('vacuum', 'set_fan_speed', {'entity_id': v.entity, 'fan_speed': o})),
      ],
    );
  }

  Widget _go(Strings tr) {
    final free = v.available && _sentIn == null;
    final (icon, label, run) = v.cleaning
        ? (MdiIcons.pause, tr.vacuumPause, () => _send('pause'))
        : v.paused
        ? (MdiIcons.play, tr.vacuumResume, () => _send('start'))
        : (MdiIcons.play, _chosen.isEmpty ? tr.vacuumCleanAll : tr.vacuumCleanChosen(_chosen.length), _clean);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          flex: 2,
          child: _Wide(icon: icon, label: label, color: v.cleaning ? Ns.amber : Ns.mint, onTap: free ? run : null),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _Wide(
            icon: MdiIcons.homeImportOutline,
            label: tr.vacuumHome,
            onTap: free && !v.docked && v.state != 'returning' ? () => _send('return_to_base') : null,
          ),
        ),
      ],
    );
  }
}

/// What the vacuum's parts need: first what is due, with a button for when it
/// is done, then the hours the others have left.
class UpkeepPage extends StatefulWidget {
  const UpkeepPage({super.key, required this.config, required this.env});
  final CardConfig config;
  final PanelEnv env;

  @override
  State<UpkeepPage> createState() => _UpkeepPageState();
}

class _UpkeepPageState extends State<UpkeepPage> {
  late final v = Vacuum(widget.config, widget.env);
  late final _changes = v.listen(page: true);
  final _sent = <String>{};
  bool _failed = false;

  Future<void> _done(String button) async {
    setState(() {
      _sent.add(button);
      _failed = false;
    });
    final ok = await widget.env.conn.callService('button', 'press', {'entity_id': button});
    if (!ok && mounted) {
      setState(() {
        _sent.remove(button);
        _failed = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _changes,
    builder: (context, _) {
      final tr = v.strings(context), due = v.due;
      final color = _failed ? Ns.danger : due.isEmpty ? Ns.mint : Ns.gold;
      return Material(
        color: Ns.ground,
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _PageHeader(
                  leading: _Round(
                    size: 48,
                    color: color.withValues(alpha: .22),
                    child: Icon(MdiIcons.wrench, size: 26, color: color),
                  ),
                  title: tr.upkeep,
                  line: _failed ? tr.vacuumFailed : tr.upkeepDue(due.length),
                  color: color,
                ),
                const SizedBox(height: 8),
                Expanded(
                  child: ListView(
                    padding: EdgeInsets.zero,
                    children: [
                      for (final u in due) _todo(u, tr),
                      for (final u in v.upkeep)
                        if (!v.isDue(u)) _left(u, tr),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    },
  );

  Widget _todo(CardConfig u, Strings tr) {
    final part = tr.upkeepPart(u.str('part') ?? ''), reset = u.str('reset') ?? '';
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
      decoration: BoxDecoration(color: Ns.surface, borderRadius: BorderRadius.circular(18)),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(part.todo, style: const TextStyle(color: Ns.gold, fontSize: 18, fontWeight: FontWeight.w700)),
                if (part.how.isNotEmpty)
                  Text(part.how, style: TextStyle(color: Ns.text, fontSize: 15, fontWeight: FontWeight.w500)),
              ],
            ),
          ),
          if (reset.isNotEmpty) ...[
            const SizedBox(width: 8),
            SizedBox(
              width: 124,
              height: 60,
              child: _Wide(
                icon: MdiIcons.check,
                label: tr.upkeepDone,
                onTap: _sent.contains(reset) ? null : () => _done(reset),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _left(CardConfig u, Strings tr) {
    final h = v.hours(u);
    final style = TextStyle(color: Ns.muted, fontSize: 17, fontWeight: FontWeight.w600, fontFeatures: Ns.tabular);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
      child: Row(
        children: [
          Expanded(child: Text(tr.upkeepPart(u.str('part') ?? '').name, style: style)),
          Text(h == null ? '–' : tr.upkeepLeft(h.floor()), style: style),
        ],
      ),
    );
  }
}

class _PageHeader extends StatelessWidget {
  const _PageHeader({
    required this.leading,
    required this.title,
    required this.line,
    required this.color,
    this.action,
  });
  final Widget leading;
  final String title, line;
  final Color color;
  final Widget? action;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 64,
    child: Row(
      children: [
        leading,
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: Ns.text, fontSize: 22, height: 1.2, fontWeight: FontWeight.w700),
              ),
              Text(
                line,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: color, fontSize: 15, height: 1.2, fontWeight: FontWeight.w600),
              ),
            ],
          ),
        ),
        if (action != null) ...[const SizedBox(width: 8), action!],
        const SizedBox(width: 10),
        MushroomPress(
          label: 'close',
          onTap: () => Navigator.of(context).maybePop(),
          child: _Round(size: 64, color: Ns.text.withValues(alpha: .14), child: Icon(Icons.close, color: Ns.text, size: 34)),
        ),
      ],
    ),
  );
}

/// The vacuum in a ring that is as full as its battery.
class _Charge extends StatelessWidget {
  const _Charge({required this.level, required this.color});
  final double level;
  final Color color;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: 48,
    child: Stack(
      fit: StackFit.expand,
      children: [
        CircularProgressIndicator(
          value: level.clamp(0, 1),
          strokeWidth: 3.5,
          strokeAlign: BorderSide.strokeAlignInside,
          color: color,
          backgroundColor: color.withValues(alpha: .2),
        ),
        Icon(MdiIcons.robotVacuum, size: 28, color: color),
      ],
    ),
  );
}

class _Round extends StatelessWidget {
  const _Round({required this.size, required this.color, required this.child});
  final double size;
  final Color color;
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    alignment: Alignment.center,
    decoration: BoxDecoration(shape: BoxShape.circle, color: color),
    child: child,
  );
}

class _Option extends StatelessWidget {
  const _Option({required this.icon, required this.label, required this.on, required this.onTap});
  final IconData icon;
  final String label;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = on ? Ns.ground : Ns.text;
    return MushroomPress(
      label: label,
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 2),
        decoration: BoxDecoration(
          color: on ? Ns.text : null,
          borderRadius: BorderRadius.circular(13),
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 22, color: color),
              Text(label, style: TextStyle(color: color, fontSize: 13, height: 1.2, fontWeight: FontWeight.w700)),
            ],
          ),
        ),
      ),
    );
  }
}

class _Wide extends StatelessWidget {
  const _Wide({required this.icon, required this.label, required this.onTap, this.color});
  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final ink = color == null ? Ns.text : Colors.black;
    return MushroomPress(
      label: label,
      onTap: onTap,
      child: Container(
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(color: color ?? Ns.surface2, borderRadius: BorderRadius.circular(18)),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 26, color: ink),
              const SizedBox(width: 10),
              Text(label, style: TextStyle(color: ink, fontSize: 18, fontWeight: FontWeight.w700)),
            ],
          ),
        ),
      ),
    );
  }
}
