/// The idle screen: a painted sky with the time and the weather, shown when
/// nobody has touched the panel for [after]. setup.json's `idle_screen` sets
/// it; without one there is no idle screen.
class IdleConfig {
  const IdleConfig({
    this.after = const Duration(seconds: 60),
    this.weather = '',
    this.outdoor = '',
    this.indoor = '',
    this.humidity = '',
    this.language = '',
  });

  final Duration after;

  /// A `weather.*` entity: the condition, the forecast, and the temperature
  /// when there is no [outdoor] sensor.
  final String weather;

  /// Sensors of your own; each may be left out.
  final String outdoor, indoor, humidity;

  /// The language of this screen only; empty is the panel's.
  final String language;

  /// Null for anything that is not a map: `"idle_screen": false` turns it off.
  static IdleConfig? fromJson(dynamic j) {
    if (j is! Map) return null;
    String id(String key) => j[key]?.toString().trim() ?? '';
    final after = j['after'];
    return IdleConfig(
      after: Duration(seconds: after is num ? after.toInt().clamp(5, 3600) : 60),
      weather: id('weather'),
      outdoor: id('outdoor'),
      indoor: id('indoor'),
      humidity: id('humidity'),
      language: id('language'),
    );
  }

  Map<String, dynamic> toJson() => {
    'after': after.inSeconds,
    'weather': weather,
    'outdoor': outdoor,
    'indoor': indoor,
    'humidity': humidity,
    'language': language,
  };
}
