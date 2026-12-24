import 'package:flutter/material.dart';

/// Home Assistant's own dark theme, or its light one, so the panel and the
/// dashboard it draws look like one thing. The dark [ground] is also in
/// drawable*/launch_background.xml.
class Ns {
  /// The panel's `theme` setting. Set before the first frame and when the
  /// settings are saved; everything is built anew after that.
  static bool light = false;

  /// Whether the wallpaper lies behind the cards: they let some of it through,
  /// and the quieter text is less quiet. Set together with [light].
  static bool glass = false;

  static Color get ground => light ? const Color(0xFFFAFAFA) : const Color(0xFF111111);
  static Color get surface => light ? const Color(0xFFFFFFFF) : const Color(0xFF1C1C1C);
  static Color get surface2 => light ? const Color(0xFFEBEBEB) : const Color(0xFF282828);
  static Color get text => light ? const Color(0xFF141414) : const Color(0xFFE1E1E1);
  static Color get muted => glass
      ? (light ? const Color(0xFF4C4C4C) : const Color(0xFFC2C2C2))
      : (light ? const Color(0xFF5E5E5E) : const Color(0xFF9B9B9B));

  /// What a card on the dashboard is filled with; [surface] is for what lies
  /// on a page of its own.
  static Color get card => glass ? surface.withValues(alpha: light ? .78 : .74) : surface;

  /// A faint layer that lifts a control off the card it is on.
  static Color over(double alpha) => (light ? Colors.black : Colors.white).withValues(alpha: alpha);

  /// What is written on a surface filled with [accent].
  static Color on(Color accent) =>
      !light ? ground : accent.computeLuminance() > .35 ? text : Colors.white;

  static const amber = Color(0xFFFFB74A);
  static const sky = Color(0xFF7CC4FF);
  static const ember = Color(0xFFFF8A65);
  static const violet = Color(0xFFA78BFA);
  static const mint = Color(0xFF8DDBA4);
  static const gold = Color(0xFFF0A03C);
  static const danger = Color(0xFFF87171);

  static const radius = 22.0;
  static const gap = 12.0;

  /// Text sits over an arbitrary fill, so it carries a small shadow - the
  /// same one the web card uses. Glyph shadows are rasterised with the text,
  /// not as a separate blur pass.
  /// Dark text on a light card needs none.
  static List<Shadow> get shadow => light
      ? const []
      : const [Shadow(offset: Offset(0, 1), blurRadius: 3, color: Color(0x73000000))];

  static const tabular = [FontFeature.tabularFigures()];

  static ThemeData theme() => ThemeData(
        useMaterial3: true,
        brightness: light ? Brightness.light : Brightness.dark,
        scaffoldBackgroundColor: ground,
        colorScheme: light
            ? ColorScheme.light(primary: amber, surface: surface)
            : ColorScheme.dark(primary: amber, surface: surface),
        fontFamily: 'Roboto',
        splashFactory: NoSplash.splashFactory,
        highlightColor: Colors.transparent,
      );
}
