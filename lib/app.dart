import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';

import 'boot.dart';
import 'cards/badges.dart';
import 'cards/env.dart';
import 'cards/registry.dart';
import 'cards/visible.dart';
import 'config/dashboard.dart';
import 'config/settings.dart';
import 'ha/connection.dart';
import 'ha/idle_feed.dart';
import 'ha/states.dart';
import 'ha/transport.dart';
import 'l10n/ha_language.dart';
import 'l10n/strings.dart';
import 'ui/backdrop.dart';
import 'ui/idle_gate.dart';
import 'ui/idle_screen.dart';
import 'ui/pager.dart';
import 'ui/setup_screen.dart';
import 'ui/sheet.dart';
import 'ui/theme.dart';
import 'ui/warmup.dart';
import 'util/frames.dart';
import 'util/text_scale.dart';

/// Setup screen until there is a token; the dashboard after.
class NsPanelApp extends StatefulWidget {
  const NsPanelApp({super.key, required this.boot});
  final Boot boot;
  @override
  State<NsPanelApp> createState() => _NsPanelAppState();
}

class _NsPanelAppState extends State<NsPanelApp> {
  late Settings? _settings = widget.boot.settings;
  late bool _setup = widget.boot.wantsSetup || _settings == null;
  String? _message;

  /// The panel's language, provided above the navigator by [L].
  late final _strings = ValueNotifier<Strings>(
    Strings.of(_settings?.lang ?? Lang.en),
  );

  void _look(Settings? s) {
    Ns.light = s?.lightTheme ?? false;
    Ns.glass = s?.idleScreen?.behindCards ?? false;
  }

  @override
  void initState() {
    super.initState();
    _look(_settings);
  }

  @override
  void dispose() {
    _strings.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scale = (_settings?.textSize ?? 100) / 100;
    return MaterialApp(
      title: 'NSPanel',
      debugShowCheckedModeBanner: false,
      theme: Ns.theme(),
      builder: (context, child) => L(
        strings: _strings,
        child: scale == 1
            ? child!
            : MediaQuery(
                data: MediaQuery.of(
                  context,
                ).copyWith(textScaler: PanelTextScaler(scale)),
                child: child!,
              ),
      ),
      home: _setup
          ? SetupScreen(
              initial: _settings,
              message: _message,
              onSaved: (s) => setState(() {
                _settings = s;
                _look(s);
                _setup = false;
                _message = null;
                _strings.value = Strings.of(s.lang);
              }),
            )
          : Dashboard(
              settings: _settings!,
              strings: _strings,
              onReconfigure: (msg) => setState(() {
                _setup = true;
                _message = msg;
              }),
            ),
    );
  }
}

class Dashboard extends StatefulWidget {
  const Dashboard({
    super.key,
    required this.settings,
    required this.strings,
    required this.onReconfigure,
  });
  final Settings settings;
  final ValueNotifier<Strings> strings;
  final ValueChanged<String?> onReconfigure;

  @override
  State<Dashboard> createState() => _DashboardState();
}

class _DashboardState extends State<Dashboard> {
  final _frames = FrameWatch();
  bool _warm = false;
  Timer? _warmTimer;
  final HaStates _states = HaStates();
  late final HaConnection _conn;
  late final PanelEnv _env;
  late final _idle = widget.settings.idleScreen;
  late final _idleFeed = IdleFeed(_conn, _idle?.weather ?? '');
  List<PanelPage> _pages = const [];
  PagerOptions _pager = const PagerOptions();

  /// The config the pages were built from, as HA sent it.
  String? _shownConfig;

  /// Worded at draw time, so a language change re-words it too.
  String Function(Strings t)? _error;
  int _lovelaceGen = -1;

  @override
  void initState() {
    super.initState();
    _frames.start();
    final popup = widget.settings.popupTimeout;
    Sheets.autoClose = popup > 0 ? Duration(seconds: popup) : null;
    _conn = HaConnection(
      transportFactory: () => WebSocketTransport.connect(widget.settings.wsUri),
      token: widget.settings.token,
      states: _states,
    );
    _env = PanelEnv(states: _states, conn: _conn, settings: widget.settings);

    // Draw the last known dashboard immediately; HA's answer replaces it if
    // it is a different one.
    final cached = widget.settings.cachedConfig;
    if (cached != null) {
      try {
        _use((jsonDecode(cached) as Map).cast<String, dynamic>(), cached);
      } catch (_) {
        // stale or unparsable cache; the fetch will fix it
      }
    }

    _conn.onReady = () {
      _loadConfig();
      _followHaLanguage();
    };
    _conn.status.addListener(_onStatus);
    _conn.start();
  }

  void _use(Map<String, dynamic> cfg, String raw) {
    _pages = pagesFromLovelace(cfg);
    _pager = pagerOptionsFromLovelace(cfg);
    _shownConfig = raw;
    _scheduleWarmup();
  }

  /// A second after the pages appear every page is painted once, hidden, so
  /// the first swipe does not pay for shader compilation. See [Warmup].
  void _scheduleWarmup() {
    _warmTimer?.cancel();
    if (_pages.length < 2) return;
    _warmTimer = Timer(const Duration(milliseconds: 1500), () {
      if (mounted) setState(() => _warm = true);
    });
  }

  // a card whose `visibility` (or conditional card's `conditions`) does not
  // hold is left out, and the page closes up around it
  Widget _page(PanelPage p) {
    final fills = p.cards.length == 1 && fillsPage(p.cards.first);
    return underBadges(
      p.badges,
      _env,
      fills ? buildCard(p.cards.first, _env) : _column(p),
      fills: fills,
    );
  }

  Widget _column(PanelPage p) => VisibleCards(
    cards: p.cards,
    env: _env,
    builder: (_, shown) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var k = 0; k < shown.length; k++) ...[
          if (k > 0) const SizedBox(height: Ns.gap),
          // its own layer: a finger on one card repaints that card only
          RepaintBoundary(
            key: ValueKey(shown[k]),
            child: buildCard(p.cards[shown[k]], _env),
          ),
        ],
      ],
    ),
  );

  // ---- language --------------------------------------------------------------

  Future<void> Function()? _unsubLanguage;
  int _languageGen = -1;

  /// HA's language, asked on every connect (subscriptions die with the
  /// socket) and followed live, so changing it in HA changes the panel. Kept
  /// in the settings, so the next start draws in it before HA answers.
  Future<void> _followHaLanguage() async {
    if (_languageGen == _conn.generation) return;
    _languageGen = _conn.generation;
    final unsub = await followHaLanguage(_conn, (code) {
      if (code == widget.settings.haLanguage) return;
      widget.settings.haLanguage = code;
      widget.settings.save();
      if (mounted) widget.strings.value = Strings.of(widget.settings.lang);
    });
    await _unsubLanguage?.call();
    _unsubLanguage = unsub;
  }

  @override
  void dispose() {
    _hold?.cancel();
    _warmTimer?.cancel();
    _frames.stop();
    _conn.status.removeListener(_onStatus);
    _idleFeed.dispose();
    _conn.dispose();
    super.dispose();
  }

  void _onStatus() {
    if (_conn.status.value == HaStatus.authFailed) {
      widget.onReconfigure(widget.strings.value.tokenRejected);
    }
  }

  Future<void> _loadConfig() async {
    final path = widget.settings.dashboardPath;
    try {
      // Edit the dashboard in HA and the panel follows. Subscriptions die
      // with the socket, so this is per connection, not once. Before the
      // fetch, so an edit in between is not missed.
      if (_lovelaceGen != _conn.generation) {
        _lovelaceGen = _conn.generation;
        unawaited(
          _conn
              .subscribe({
                'type': 'subscribe_events',
                'event_type': 'lovelace_updated',
              }, _onLovelaceUpdated)
              .then<void>((_) {})
              .catchError(
                (Object e) => debugPrint('lovelace_updated refused: $e'),
              ),
        );
      }
      final cfg = onlyView(
        await _conn.fetchLovelace(path),
        widget.settings.dashboardView,
      );
      if (!mounted) return;
      final raw = jsonEncode(cfg);
      final changed = raw != _shownConfig;
      // The usual case, on every start and reconnect: the dashboard is the
      // one already on screen. Nothing to rebuild, warm up or write.
      if (!changed && _error == null) return;
      setState(() {
        if (changed) _use(cfg, raw);
        _error = _pages.isEmpty
            ? (t) => t.noCards(path.isEmpty ? t.defaultDashboardShort : path)
            : null;
      });
      if (changed) widget.settings.cacheConfig(raw);
    } catch (e) {
      final msg = await _explain(path, e);
      if (!mounted) return;
      setState(() => _error = msg);
    }
  }

  /// HA says which dashboard was edited; the others are not on this panel.
  void _onLovelaceUpdated(dynamic ev) {
    final data = ev is Map ? ev['data'] : null;
    if (data is Map && data.containsKey('url_path')) {
      final edited = data['url_path']?.toString() ?? '';
      final own = widget.settings.dashboardPath;
      if (edited != own && !(own.isEmpty && edited == 'lovelace')) return;
    }
    _loadConfig();
  }

  /// "Not found" from lovelace/config means one of two different things, and
  /// the person standing at the panel cannot tell which. Ask HA which
  /// dashboards exist and say so.
  Future<String Function(Strings)> _explain(String path, Object e) async {
    String name(Strings t) => path.isEmpty ? t.theDefaultDashboard : '"$path"';
    List<Map<String, dynamic>> list = const [];
    try {
      final r = await _conn.send({'type': 'lovelace/dashboards/list'});
      list = (r as List)
          .whereType<Map>()
          .map((m) => m.cast<String, dynamic>())
          .toList();
    } catch (_) {
      return (Strings t) => t.couldNotLoad(name(t), e);
    }
    final paths = list
        .map((d) => d['url_path']?.toString())
        .whereType<String>()
        .toList();
    if (path.isNotEmpty && paths.contains(path)) {
      return (Strings t) => t.notTakenOver(path);
    }
    return (Strings t) {
      final known = [t.emptyForDefault, ...paths];
      return '${t.couldNotLoad(name(t), e)}\n\n${t.dashboardsHere}\n'
          '${known.map((p) => '  • $p').join('\n')}\n\n'
          '${t.howToChange}';
    };
  }

  /// Two fingers held still for a moment opens the setup screen.
  ///
  /// It used to be a triple-tap in a corner, and the corner is always on top
  /// of somebody's first card - three taps on a "Goodmorning" button with
  /// confirm on is one armed and one fired. A gesture the cards never use
  /// cannot be mistaken for one they do.
  final _fingers = <int, Offset>{};
  Timer? _hold;

  void _pointerDown(PointerDownEvent e) {
    _fingers[e.pointer] = e.position;
    if (_fingers.length == 2) {
      _hold?.cancel();
      _hold = Timer(const Duration(milliseconds: 1200), () {
        if (_fingers.length == 2 && mounted) widget.onReconfigure(null);
      });
    } else {
      _hold?.cancel();
    }
  }

  void _pointerMove(PointerMoveEvent e) {
    if (_hold == null) return;
    final start = _fingers[e.pointer];
    if (start != null && (e.position - start).distance > 24) _hold?.cancel();
  }

  void _pointerUp(int pointer) {
    _fingers.remove(pointer);
    _hold?.cancel();
  }

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    final error = _error?.call(t);
    return Scaffold(
      body: Listener(
        onPointerDown: _pointerDown,
        onPointerMove: _pointerMove,
        onPointerUp: (e) => _pointerUp(e.pointer),
        onPointerCancel: (e) => _pointerUp(e.pointer),
        child: Stack(
          children: [
            Positioned.fill(
              child: IdleGate(
                after: _idle?.after,
                idle: (_, wake) => IdleScreen(config: _idle!, env: _env, feed: _idleFeed, onWake: wake),
                child: _dashboard(t, error),
              ),
            ),
            Positioned(
              top: 6,
              right: 8,
              child: ValueListenableBuilder<HaStatus>(
                valueListenable: _conn.status,
                builder: (_, st, _) => st == HaStatus.online
                    ? const SizedBox.shrink()
                    : Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: st == HaStatus.connecting
                              ? Ns.gold
                              : Ns.danger,
                        ),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _dashboard(Strings t, String? error) => Stack(
    children: [
      if (_idle case final idle? when idle.behindCards)
        Positioned.fill(
          child: RepaintBoundary(child: Backdrop(config: idle, env: _env, feed: _idleFeed)),
        ),
      if (_pages.isNotEmpty)
        PanelPager(
          key: ValueKey('pager|${_pager.dots}|${_pager.start}'),
          showDots: _pager.dots,
          initialPage: _pager.start,
          pages: [for (final p in _pages) _page(p)],
        )
      else
        Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              error ?? t.connecting,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: error == null ? Ns.muted : Ns.danger,
                fontSize: 15,
                height: 1.4,
              ),
            ),
          ),
        ),
      if (_warm)
        Warmup(
          onDone: () => setState(() => _warm = false),
          children: [for (final p in _pages) _page(p)],
        ),
      if (error != null && _pages.isNotEmpty)
        Positioned(
          left: 12,
          right: 12,
          bottom: 30,
          child: Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: Ns.surface,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              error,
              style: const TextStyle(color: Ns.danger, fontSize: 12),
            ),
          ),
        ),
    ],
  );
}
