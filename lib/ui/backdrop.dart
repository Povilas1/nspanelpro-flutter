import 'dart:async';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../cards/env.dart';
import '../cards/light_controls.dart';
import '../config/idle.dart';
import '../ha/idle_feed.dart';
import 'christmas.dart';
import 'sky.dart';
import 'theme.dart';

/// What the wallpaper shows at a moment: a [Christmas] picture or the [Sky].
/// The idle screen and the [Backdrop] behind the cards show the same one.
@immutable
class Scene {
  const Scene({required this.light, this.condition = '', this.picture, this.lamps = const []});

  Scene.of(IdleConfig c, PanelEnv env, DateTime? now)
    : light = skyLight(env.states.get(_sun)?.numAttr('elevation'), now?.hour ?? 12),
      condition = _condition(c, env),
      picture = c.christmasAt(now) ? c.pictureAt(now, seed: _seed, count: Christmas.count) : null,
      lamps = _lamps(c, env);

  static const _sun = 'sun.sun';

  /// This panel's own order of the pictures, a new one each time it starts.
  static final _seed = Random().nextInt(1 << 30);

  final SkyLight light;

  /// The weather, empty when it is not known.
  final String condition;

  /// Which Christmas picture; null is the sky.
  final int? picture;

  /// The colour each light shines in, null for one that is off. Without
  /// lights the picture has one lamp, and that is on.
  final List<Color?> lamps;

  /// The entities a scene is made of.
  static List<String> entities(IdleConfig c) => [
    _sun,
    if (c.weather.isNotEmpty) c.weather,
    if (c.pictures.isNotEmpty)
      for (final l in c.lights) l['entity'].toString(),
  ];

  static String _condition(IdleConfig c, PanelEnv env) {
    final weather = c.weather.isEmpty ? null : env.states.get(c.weather);
    return weather == null || weather.isBroken ? '' : weather.state;
  }

  static List<Color?> _lamps(IdleConfig c, PanelEnv env) => c.lights.isEmpty
      ? const [Ns.amber]
      : [
          for (final l in c.lights)
            if (LightControls(l, env) case final light)
              light.current?.isOn ?? false ? light.accent(light.current) : null,
        ];

  Widget get widget => switch (picture) {
    final n? => Christmas(picture: n, light: light, lamps: lamps),
    null => Sky(light: light, condition: condition),
  };

  void _paint(Canvas canvas, Size size) => switch (picture) {
    final n? => Christmas.paint(canvas, size, picture: n, light: light, lamps: lamps),
    null => Sky.paint(canvas, size, light: light, condition: condition),
  };

  /// The same to look at, also when only something the picture does not show
  /// has changed.
  @override
  bool operator ==(Object other) =>
      other is Scene &&
      other.picture == picture &&
      other.light == light &&
      (picture == null ? other.condition == condition : listEquals(other.lamps, lamps));

  @override
  int get hashCode => Object.hash(picture, light, picture == null ? condition : Object.hashAll(lamps));
}

/// The wallpaper behind the cards, out of focus and toned down so that they
/// stay easy to read; see [Ns.glass] for the cards.
///
/// It is painted once into a small image, 1 / [_shrink] of the screen, and that
/// is all the panel draws after that: no blur and no picture to paint while a
/// finger is on a card. Something new to show waits until [_calm] after the last
/// change, so a tap on a light card does not pay for it.
class Backdrop extends StatefulWidget {
  const Backdrop({super.key, required this.config, required this.env, required this.feed});
  final IdleConfig config;
  final PanelEnv env;
  final IdleFeed feed;

  @override
  State<Backdrop> createState() => _BackdropState();
}

class _BackdropState extends State<Backdrop> {
  static const _shrink = 4.0;
  static const _calm = Duration(milliseconds: 700);
  Size _size = Size.zero;
  ui.Image? _image;
  (Scene, Size, bool)? _shown;
  Timer? _timer, _minute;

  late final Listenable _values = Listenable.merge([
    widget.feed,
    for (final id in Scene.entities(widget.config)) widget.env.states.listen(id),
  ]);

  @override
  void initState() {
    super.initState();
    widget.feed.start();
    _values.addListener(_changed);
    // for the hour and the day; the clock itself is not a value to listen to
    _minute = Timer.periodic(const Duration(minutes: 1), (_) => _draw());
  }

  @override
  void dispose() {
    _values.removeListener(_changed);
    widget.feed.stop();
    _minute?.cancel();
    _timer?.cancel();
    _image?.dispose();
    super.dispose();
  }

  void _changed() {
    _timer?.cancel();
    _timer = Timer(_calm, _draw);
  }

  Future<void> _draw() async {
    // before Home Assistant has told the time any picture would be a guess
    final now = widget.feed.now;
    if (now == null || _size.isEmpty) return;
    final scene = Scene.of(widget.config, widget.env, now);
    final next = (scene, _size, Ns.light);
    if (next == _shown) return;
    _shown = next;
    final small = _size / _shrink;
    final recorder = ui.PictureRecorder();
    paintBackdrop(Canvas(recorder), small, scene);
    final picture = recorder.endRecording();
    final image = await picture.toImage(small.width.ceil(), small.height.ceil());
    picture.dispose();
    if (!mounted || _shown != next) return image.dispose();
    final old = _image;
    setState(() => _image = image);
    old?.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (_, box) {
      if (box.biggest != _size) {
        _size = box.biggest;
        _changed();
      }
      return RawImage(image: _image, fit: BoxFit.fill, filterQuality: FilterQuality.low);
    },
  );
}

/// [scene] as it lies behind the cards.
@visibleForTesting
void paintBackdrop(Canvas canvas, Size size, Scene scene) {
  final all = Offset.zero & size;
  final soft = size.shortestSide * .0105;
  canvas
    ..clipRect(all)
    ..saveLayer(all, Paint()..imageFilter = ui.ImageFilter.blur(sigmaX: soft, sigmaY: soft, tileMode: TileMode.clamp));
  scene._paint(canvas, size);
  canvas
    ..restore()
    ..drawRect(all, Paint()..color = _veil(scene));
}

Color _veil(Scene s) => Ns.light
    ? Color(s.light == SkyLight.day ? 0x73FFFFFF : 0x99FFFFFF)
    : switch (s.light) {
        SkyLight.day => const Color(0x73101014),
        SkyLight.dusk => const Color(0x59101014),
        SkyLight.night => Color(s.picture == null ? 0x26101014 : 0x40101014),
      };
