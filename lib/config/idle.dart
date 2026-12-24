import 'dart:math';

import 'dashboard.dart';

/// The idle screen: a painted picture with the time and the weather, shown
/// when nobody has touched the panel for [after]. setup.json's `idle_screen`
/// sets it; without one there is no idle screen.
class IdleConfig {
  const IdleConfig({
    this.after = const Duration(seconds: 60),
    this.weather = '',
    this.outdoor = '',
    this.indoor = '',
    this.humidity = '',
    this.language = '',
    this.lights = const [],
    this.pictures = '',
    this.picturesUntil,
    this.pictureMinutes = 60,
    this.behindCards = false,
  });

  final Duration after;

  /// A `weather.*` entity: the condition, the forecast, and the temperature
  /// when there is no [outdoor] sensor.
  final String weather;

  /// Sensors of your own; each may be left out.
  final String outdoor, indoor, humidity;

  /// The language of this screen only; empty is the panel's.
  final String language;

  /// Up to [maxLights] lights to switch without leaving the idle screen, as
  /// light cards write them: `entity`, and `name` and `icon` if you like.
  final List<CardConfig> lights;
  static const maxLights = 4;

  /// `christmas` paints Christmas pictures; anything else is the sky there is
  /// outside.
  final String pictures;

  /// The last day of [pictures]; null is for good.
  final DateTime? picturesUntil;

  /// How long each of the [pictures] stays.
  final int pictureMinutes;

  /// Whether the same picture, out of focus, also lies behind the cards.
  final bool behindCards;

  /// Whether it is time for the Christmas pictures. [now] is the fields of
  /// the local time in a UTC [DateTime], as the idle feed tells it.
  bool christmasAt(DateTime? now) {
    if (pictures != 'christmas') return false;
    final until = picturesUntil;
    return until == null || now == null || now.isBefore(until.add(const Duration(days: 1)));
  }

  /// Which of [count] pictures it is the turn of. [seed] shuffles them, and
  /// moves the minute they change at, so that panels do not go in step. All of
  /// them come by before one returns, and none follows itself.
  int pictureAt(DateTime? now, {required int seed, required int count}) {
    final minutes = now == null ? 0 : now.millisecondsSinceEpoch ~/ 60000;
    final turn = (minutes + seed % pictureMinutes) ~/ pictureMinutes;
    List<int> round(int n) => List.generate(count, (i) => i)..shuffle(Random(seed + n));
    final n = turn ~/ count, order = round(n);
    if (count > 2 && order.first == round(n - 1).last) {
      order.insert(1, order.removeAt(0));
    }
    return order[turn % count];
  }

  /// Null for anything that is not a map: `"idle_screen": false` turns it off.
  static IdleConfig? fromJson(dynamic j) {
    if (j is! Map) return null;
    String id(String key) => j[key]?.toString().trim() ?? '';
    final after = j['after'];
    final minutes = j['picture_minutes'];
    final until = DateTime.tryParse(id('pictures_until'));
    return IdleConfig(
      after: Duration(seconds: after is num ? after.toInt().clamp(5, 3600) : 60),
      weather: id('weather'),
      outdoor: id('outdoor'),
      indoor: id('indoor'),
      humidity: id('humidity'),
      language: id('language'),
      lights: [
        for (final l in j.cast<String, dynamic>().maps('lights'))
          if (l.str('entity')?.startsWith('light.') ?? false) l,
      ].take(maxLights).toList(),
      pictures: id('pictures'),
      picturesUntil: until == null ? null : DateTime.utc(until.year, until.month, until.day),
      pictureMinutes: minutes is num ? minutes.toInt().clamp(1, 1440) : 60,
      behindCards: j['behind_cards'] == true,
    );
  }

  Map<String, dynamic> toJson() => {
    'after': after.inSeconds,
    'weather': weather,
    'outdoor': outdoor,
    'indoor': indoor,
    'humidity': humidity,
    'language': language,
    'lights': lights,
    'pictures': pictures,
    'pictures_until': ?picturesUntil?.toIso8601String().substring(0, 10),
    'picture_minutes': pictureMinutes,
    'behind_cards': behindCards,
  };
}
