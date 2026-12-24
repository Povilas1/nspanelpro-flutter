import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../ha/live_entity.dart';
import '../ha/states.dart';
import '../ui/theme.dart';
import 'env.dart';

/// Where on the map picture the rooms are, from the attributes the map entity
/// has (`calibration_points` and `rooms`): the lidar also draws what it sees
/// through windows, and that leaves the rooms small. Null shows all of it.
Rect? roomsOnMap(Map<String, dynamic> attributes) {
  final points = attributes['calibration_points'], rooms = attributes['rooms'];
  if (points is! List || points.length < 3 || rooms is! Map) return null;
  double at(dynamic m, String of, String axis) => ((m as Map)[of] as Map)[axis].toDouble() as double;
  try {
    final [a, b, c, ...] = points;
    final ax = at(a, 'vacuum', 'x'), ay = at(a, 'vacuum', 'y');
    final bx = at(b, 'vacuum', 'x') - ax, by = at(b, 'vacuum', 'y') - ay;
    final cx = at(c, 'vacuum', 'x') - ax, cy = at(c, 'vacuum', 'y') - ay;
    final det = bx * cy - cx * by;
    if (det == 0) return null;
    // three points say how the vacuum's millimetres lie on the picture, turned or not
    Offset place(num x, num y) {
      final u = ((x - ax) * cy - cx * (y - ay)) / det, v = (bx * (y - ay) - (x - ax) * by) / det;
      double on(String axis) {
        final o = at(a, 'map', axis);
        return o + u * (at(b, 'map', axis) - o) + v * (at(c, 'map', axis) - o);
      }

      return Offset(on('x'), on('y'));
    }

    Rect? all;
    for (final r in rooms.values.whereType<Map>()) {
      if (r case {'x0': num x0, 'y0': num y0, 'x1': num x1, 'y1': num y1}) {
        for (final room in [
          Rect.fromPoints(place(x0, y0), place(x1, y1)),
          Rect.fromPoints(place(x0, y1), place(x1, y0)),
        ]) {
          all = all?.expandToInclude(room) ?? room;
        }
      }
    }
    return all?.inflate(all.longestSide * .02);
  } catch (_) {
    return null; // attributes of another shape
  }
}

/// A vacuum's map: an `image.*` or `camera.*` entity, asked for only while
/// this is on screen. It is decoded no larger than it is shown and forgotten
/// afterwards.
class VacuumMap extends StatefulWidget {
  const VacuumMap({super.key, required this.entity, required this.env});
  final String entity;
  final PanelEnv env;

  /// Gets the picture; a test puts its own here.
  static Future<Uint8List> Function(Uri) fetch = _fetch;

  static Future<Uint8List> _fetch(Uri uri) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
    try {
      final r = await (await client.getUrl(uri)).close().timeout(const Duration(seconds: 20));
      if (r.statusCode != 200) throw HttpException('${r.statusCode}');
      final b = BytesBuilder(copy: false);
      await r.forEach(b.add);
      return b.takeBytes();
    } finally {
      client.close(force: true);
    }
  }

  @override
  State<VacuumMap> createState() => _VacuumMapState();
}

class _VacuumMapState extends State<VacuumMap> {
  late final _live = LiveEntity(widget.env.conn, widget.entity)..addListener(_load);
  ({ui.Image image, Rect part})? _shown;
  double _size = 0;
  String? _loaded;
  bool _loading = false, _failed = false;

  @override
  void initState() {
    super.initState();
    _live; // starts to follow it
  }

  @override
  void dispose() {
    _live.dispose();
    _shown?.image.dispose();
    super.dispose();
  }

  /// Every new state is a new picture. One at a time, and then the newest.
  Future<void> _load() async {
    final s = _live.value, path = s?.attr<String>('entity_picture');
    if (_loading || !mounted || _size == 0) return;
    if (s == null || s.isBroken || path == null) {
      if (!_failed) setState(() => _failed = true);
      return;
    }
    final url =
        '${widget.env.settings.resolve(path)}${path.contains('?') ? '&' : '?'}state=${Uri.encodeQueryComponent(s.state)}';
    if (url == _loaded) return;
    _loading = true;
    ({ui.Image image, Rect part})? got;
    try {
      got = await _decode(await VacuumMap.fetch(Uri.parse(url)), s);
      _loaded = url;
    } catch (e) {
      debugPrint('vacuum map: ${e.runtimeType}'); // its address has a key in it
    }
    _loading = false;
    if (!mounted) {
      got?.image.dispose();
      return;
    }
    final old = _shown?.image;
    setState(() {
      _failed = got == null;
      if (got != null) _shown = got;
    });
    if (got == null) return;
    old?.dispose();
    unawaited(_load());
  }

  Future<({ui.Image image, Rect part})> _decode(Uint8List bytes, HaState s) async {
    final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
    final picture = await ui.ImageDescriptor.encoded(buffer);
    try {
      final whole = Offset.zero & Size(picture.width.toDouble(), picture.height.toDouble());
      final rooms = roomsOnMap(s.attributes)?.intersect(whole);
      final part = rooms == null || rooms.isEmpty ? whole : rooms;
      final k = math.min(1.0, _size / part.longestSide);
      final codec = await picture.instantiateCodec(
        targetWidth: math.max(1, (whole.width * k).round()),
        targetHeight: math.max(1, (whole.height * k).round()),
      );
      final image = (await codec.getNextFrame()).image;
      codec.dispose();
      return (image: image, part: Rect.fromLTRB(part.left * k, part.top * k, part.right * k, part.bottom * k));
    } finally {
      picture.dispose();
      buffer.dispose();
    }
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final first = _size == 0;
      _size = box.biggest.longestSide * MediaQuery.devicePixelRatioOf(context);
      if (first) scheduleMicrotask(_load);
      final m = _shown;
      return m != null
          ? CustomPaint(size: Size.infinite, painter: _MapPainter(m.image, m.part))
          : Center(
              // nothing turns while it loads: that would be frames for nothing
              child: Icon(
                _failed ? Icons.map_outlined : Icons.more_horiz,
                size: 40,
                color: Ns.muted.withValues(alpha: .5),
              ),
            );
    },
  );
}

class _MapPainter extends CustomPainter {
  _MapPainter(this.image, this.part);
  final ui.Image image;
  final Rect part;

  @override
  void paint(Canvas canvas, Size size) {
    final fit = applyBoxFit(BoxFit.contain, part.size, size);
    canvas.drawImageRect(
      image,
      part,
      Alignment.center.inscribe(fit.destination, Offset.zero & size),
      Paint()..filterQuality = FilterQuality.medium,
    );
  }

  @override
  bool shouldRepaint(_MapPainter old) => old.image != image || old.part != part;
}
