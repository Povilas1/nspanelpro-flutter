import 'dart:async';

import 'package:flutter/foundation.dart';

import 'connection.dart';
import 'states.dart';

/// One entity followed only between creation and [dispose], unlike what a card
/// listens to on [HaStates], which stays subscribed. For something big that
/// changes all the time and is seldom on screen, such as a vacuum's map.
class LiveEntity extends ValueNotifier<HaState?> {
  LiveEntity(this.conn, this.entity) : super(null) {
    conn.status.addListener(_sync);
    _own.listen(entity).addListener(_changed);
    _sync();
  }

  final HaConnection conn;
  final String entity;
  final _own = HaStates();
  Future<void> Function()? _unsub;
  int _generation = -1;
  bool _gone = false;

  void _changed() => value = _own.get(entity);

  Future<void> _sync() async {
    if (_gone || conn.status.value != HaStatus.online || _generation == conn.generation) return;
    final of = _generation = conn.generation;
    _unsub = null; // the old socket took its subscription along
    try {
      final unsub = await conn.subscribe({
        'type': 'subscribe_entities',
        'entity_ids': [entity],
      }, _onEvent);
      if (_gone) {
        if (of == conn.generation) await unsub();
      } else if (of == _generation) {
        _unsub = unsub;
      }
    } catch (e) {
      debugPrint('$entity: $e');
    }
  }

  void _onEvent(dynamic ev) {
    if (_gone || ev is! Map) return;
    final added = ev['a'], changed = ev['c'];
    if (added is Map && added[entity] is Map) {
      _own.update(entity, HaState.compressed(entity, added[entity] as Map));
    }
    if (changed is Map && changed[entity] is Map) {
      _own.applyDiff(entity, changed[entity] as Map);
    }
  }

  @override
  void dispose() {
    _gone = true;
    conn.status.removeListener(_sync);
    _unsub?.call();
    super.dispose();
  }
}
