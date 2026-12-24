import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../config/dashboard.dart';
import '../l10n/strings.dart';
import '../ha/states.dart';
import '../ui/graph.dart';
import '../ui/mushroom.dart';
import '../ui/sheet.dart';
import '../ui/theme.dart';
import '../util/fmt.dart';
import '../util/icons.dart';
import 'env.dart';
import 'visible.dart';

/// The badges above a view, as Home Assistant's own `entity` badge shows
/// them: an icon, the state, and the name when asked for. A tap on a number
/// opens its graph, for Home Assistant's more-info; on any other it does
/// nothing.
class BadgeRow extends StatelessWidget {
  const BadgeRow({super.key, required this.badges, required this.env});
  final List<CardConfig> badges;
  final PanelEnv env;

  @override
  Widget build(BuildContext context) => VisibleCards(
    cards: badges,
    env: env,
    builder: (_, shown) => shown.isEmpty
        ? const SizedBox.shrink()
        : Padding(
            padding: const EdgeInsets.only(bottom: Ns.gap),
            child: Wrap(
              alignment: WrapAlignment.center,
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final i in shown)
                  RepaintBoundary(
                    key: ValueKey(i),
                    child: _Badge(config: badges[i], env: env),
                  ),
              ],
            ),
          ),
  );
}

/// A page under the badges of its view. One that [fills] the screen gets the
/// height they leave.
Widget underBadges(List<CardConfig> badges, PanelEnv env, Widget page, {required bool fills}) =>
    badges.isEmpty
    ? page
    : Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          BadgeRow(badges: badges, env: env),
          if (fills) Expanded(child: page) else page,
        ],
      );

class _Badge extends StatelessWidget {
  const _Badge({required this.config, required this.env});
  final CardConfig config;
  final PanelEnv env;

  @override
  Widget build(BuildContext context) {
    final id = config.str('entity') ?? '';
    return ValueListenableBuilder(
      valueListenable: env.states.listen(id),
      builder: (context, s, _) {
        final n = s?.numeric, unit = s?.unit ?? '';
        final state = s == null || s.isBroken
            ? '—'
            : n == null
            ? L.of(context).state(s.state)
            // as Home Assistant writes them: 23.3 °C, but 45%
            : withUnit(fmt(n), unit);
        final text = [
          if (config.boolOr('show_name', false)) config.titleOr(friendlyName(s, id)),
          if (config.boolOr('show_state', true)) state,
        ].join('  ');
        final badge = Container(
          constraints: const BoxConstraints(minHeight: 36),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          decoration: BoxDecoration(
            color: Ns.card,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: Mush.border),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (config.boolOr('show_icon', true)) ...[
                Icon(
                  mdi(config.str('icon') ?? s?.attr<String>('icon') ?? classIcon(s, id)),
                  size: 18,
                  color: Ns.muted,
                ),
                if (text.isNotEmpty) const SizedBox(width: 6),
              ],
              if (text.isNotEmpty)
                Flexible(
                  child: Text(
                    text,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: Ns.text,
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
            ],
          ),
        );
        final tap = config['tap_action'];
        // one that is away for the moment still has its past
        final number = n != null || (s != null && s.isBroken && unit.isNotEmpty);
        if (!number || (tap is Map && tap['action'] != 'more-info')) return badge;
        return Semantics(
          button: true,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {
              HapticFeedback.lightImpact();
              showControlSheetBuilder(
                context,
                (_) => GraphPage(entity: id, title: config.titleOr(friendlyName(s, id)), env: env),
              );
            },
            child: badge,
          ),
        );
      },
    );
  }
}
