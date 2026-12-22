import 'collections.dart';
import 'effects.dart';
import 'mutation.dart';
import 'store.dart';

/// One shared copy of each remote object, updated by reads and writes.
///
/// A read that overlaps a write to the same object may carry its old state, so
/// that object keeps its current value. Reads started later replace it.
final class Entities<K extends Object, V>(final K Function(V entity) _id) {
  final _values = ReactiveMap<K, V>({});
  final _writing = <K>[];
  final _written = <K, int>{};
  int _revision = 0;

  /// The entity for an [id] that a read has returned.
  V operator [](K id) => _values[id] as V;

  /// Stores the entities of each fetched page and leaves their ids in the page.
  Future<Paged<C, K>> Function(Q, C?) page<Q, C extends Object>(
    Future<Paged<C, V>> Function(Q key, C? cursor) fetch,
  ) => (key, cursor) async {
    final started = _revision;
    final (:items, :next) = await fetch(key, cursor);
    batch(() {
      for (final entity in items) {
        final id = _id(entity);
        if (!_writing.contains(id) && (_written[id] ?? 0) <= started) {
          _values[id] = entity;
        }
      }
    });
    return (items: [for (final entity in items) _id(entity)], next: next);
  };

  /// Creates one exclusive mutation per entity.
  ///
  /// [apply] runs when the write succeeds. With [undo] it runs immediately and
  /// [undo] reverts the same fields if the write fails.
  Mutation<A, void> Function(K id) edit<A>(
    Future<void> Function(K id, A arg) send, {
    required V Function(V entity, A arg) apply,
    V Function(V entity, A arg)? undo,
  }) {
    final mutations = <K, Mutation<A, void>>{};
    return (id) => mutations[id] ??= .exclusive(
      (arg) => _write(id, () => send(id, arg)),
      commit: undo == null
          ? (arg, _) => _values[id] = apply(this[id], arg)
          : null,
      optimistic: undo == null
          ? null
          : (arg) {
              _values[id] = apply(this[id], arg);
              return () => _values[id] = undo(this[id], arg);
            },
    );
  }

  Future<void> _write(K id, Future<void> Function() send) async {
    _writing.add(id);
    try {
      await send();
    } finally {
      _writing.remove(id);
      _written[id] = ++_revision;
    }
  }
}
