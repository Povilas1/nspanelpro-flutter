import 'package:flutter/material.dart';
import 'package:material_design_icons_flutter/material_design_icons_flutter.dart';

import '../cards/echo.dart';
import '../cards/env.dart';
import '../cards/light_controls.dart';
import '../cards/light_sheet.dart';
import '../cards/light_tap.dart';
import '../config/dashboard.dart';
import '../ha/states.dart';
import '../util/icons.dart';
import 'hold.dart';
import 'sheet.dart';

/// A light on the idle screen: a tap switches it, a hold opens its page.
class IdleLight extends StatefulWidget {
  const IdleLight({
    super.key,
    required this.config,
    required this.env,
    required this.ready,
    required this.scale,
    this.pill = false,
  });
  final CardConfig config;
  final PanelEnv env;

  /// Asked at every touch; while it says no, nothing happens.
  final bool Function() ready;
  final double scale;

  /// The icon beside the name instead of above it.
  final bool pill;

  @override
  State<IdleLight> createState() => _IdleLightState();
}

class _IdleLightState extends State<IdleLight> with EchoMixin, LightTap {
  static const _ink = Color(0xFF2A1C05);

  @override
  LightControls get controls => LightControls(widget.config, widget.env);

  void _tap() {
    if (widget.ready()) toggleLight();
  }

  void _open() {
    if (!widget.ready() || !controls.capabilities.available) return;
    showControlSheetBuilder(
      context,
      (_) => LightSheet(
        config: widget.config,
        env: widget.env,
        resolveValue: display,
        onLevelChanged: (v) {
          if (mounted) holdLocal(v, echoMs);
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<HaState?>(
    valueListenable: widget.env.states.listen(controls.entity),
    builder: (context, s, _) {
      final k = widget.scale;
      final available = controls.capabilities.available;
      final on = available && shownLight(s).on;
      final ink = on ? _ink : Colors.white.withValues(alpha: available ? 1 : .4);
      final icon = Icon(
        mdi(widget.config.str('icon') ?? s?.attr<String>('icon'), MdiIcons.lightbulbOutline),
        size: (widget.pill ? 26 : 36) * k,
        color: ink,
      );
      final name = FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          widget.config.titleOr(friendlyName(s, controls.entity)),
          maxLines: 1,
          style: TextStyle(color: ink, fontSize: (widget.pill ? 16 : 17) * k, fontWeight: FontWeight.w500),
        ),
      );
      return Semantics(
        button: true,
        toggled: on,
        child: Hold(
          onHold: _open,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _tap,
            child: Container(
              padding: EdgeInsets.all((widget.pill ? 10 : 14) * k),
              decoration: BoxDecoration(
                color: on ? const Color(0xFFFFC46B) : const Color(0x8C0B1024),
                borderRadius: BorderRadius.circular((widget.pill ? 36 : 22) * k),
                border: Border.all(color: Colors.white.withValues(alpha: on ? 0 : .16)),
              ),
              child: widget.pill
                  ? Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        icon,
                        SizedBox(width: 6 * k),
                        Flexible(child: name),
                      ],
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [icon, name],
                    ),
            ),
          ),
        ),
      );
    },
  );
}
