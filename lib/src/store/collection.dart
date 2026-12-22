part of '../store.dart';

/// One shared copy of each remote object, updated by reads and writes.
///
/// The visible object is the server's copy with every pending edit applied. A
/// failed edit is dropped, which reveals the server's copy again. An edit that
/// overlaps a read is applied to what that read returns, because the server may
/// have answered before the edit. Edits can therefore run more than once and
/// must set a value, not increment or toggle one.
final class Collection<K extends Object, V extends Object>._(
  final Store _store,
  final K Function(V entity) _id,
) {
  final _server = <K, V>{};
  final _visible = ReactiveMap<K, V>({});
  final _edits = <_Edit<K, V>>[];
  final _queries = <Query<Object, Object?>>[];

  // Requests and settled edits share one clock, so their order can be compared.
  int _clock = 0;
  final _requests = <int>[];
  final _readAt = <K, int>{};

  /// The object for [id], or null when it is not loaded or was deleted.
  V? operator [](K id) => _visible[id];

  /// Loads one object. The data of the query is its id.
  Query<K, K> one(
    K? Function() id,
    Future<V> Function(K id) fetch, {
    Duration debounce = .zero,
    Duration freshFor = .zero,
    Duration keepFor = _keepFor,
    int retries = 0,
  }) => _own(
    _store.query(
      id,
      (id) => _read(() => fetch(id), (entity) => [entity]).then(_id),
      debounce: debounce,
      freshFor: freshFor,
      keepFor: keepFor,
      retries: retries,
    ),
  );

  /// Loads a list page by page. Its items are the ids that still exist.
  Pages<Q, C, K> pages<Q extends Object, C extends Object>(
    Q? Function() key,
    Future<Paged<C, V>> Function(Q key, C? cursor) fetch, {
    Duration debounce = .zero,
    Duration freshFor = .zero,
    Duration keepFor = _keepFor,
    int retries = 0,
  }) => _own(
    _store.run(
      () => Pages._(
        _store,
        key,
        (key, cursor) async {
          final (:items, :next) = await _read(
            () => fetch(key, cursor),
            (page) => page.items,
          );
          return (items: items.map(_id).toList(), next: next);
        },
        // Pages can repeat an id when the server's list moves between requests.
        (ids) => ids.toSet().where(_visible.containsKey).toList(),
        (
          debounce: debounce,
          freshFor: freshFor,
          keepFor: keepFor,
          retries: retries,
        ),
      ),
    ),
  );

  /// Creates objects. The lists of this collection reload after a success,
  /// because only the server knows where the new object belongs.
  Mutation<D, V> insert<D>(Future<V> Function(D draft) send) => .exclusive(
    send,
    commit: (_, entity) {
      final id = _id(entity);
      _readAt[id] = ++_clock;
      _setServer(id, entity);
      invalidate();
    },
  );

  /// Edits objects, with one exclusive mutation per id.
  ///
  /// The edit shows at once unless [optimistic] is false. Set [reload] when it
  /// can change which objects a list contains or their order. If [send] returns
  /// the updated object, that becomes the server's copy. Other edits that the
  /// server accepted while that answer was on its way stay on top of it.
  Mutation<A, void> Function(K id) update<A>(
    Future<void> Function(K id, A arg) send,
    V Function(V entity, A arg) apply, {
    bool optimistic = true,
    bool reload = false,
  }) {
    final mutations = <K, Mutation<A, void>>{};
    return (id) => mutations[id] ??= .exclusive((arg) async {
      await _edit(
        _Edit(
          id,
          (entity) => entity == null ? null : apply(entity, arg),
          optimistic,
        ),
        () => send(id, arg),
      );
      if (reload) invalidate();
    });
  }

  /// Deletes objects. They disappear at once and return if the request fails.
  Mutation<K, void> delete(Future<void> Function(K id) send) =>
      .parallel((id) => _edit(_Edit(id, (_) => null, true), () => send(id)));

  /// Reloads what the queries of this collection show.
  void invalidate() {
    for (final query in _queries.toList()) {
      query.invalidate();
    }
  }

  Q _own<Q extends Query<Object, Object?>>(Q query) {
    _queries.add(query);
    return query;
  }

  Future<R> _read<R>(
    Future<R> Function() fetch,
    Iterable<V> Function(R result) entities,
  ) async {
    final started = ++_clock;
    _requests.add(started);
    try {
      final result = await fetch();
      publish(() {
        for (final entity in entities(result)) {
          final id = _id(entity);
          if ((_readAt[id] ?? 0) > started) continue;
          _readAt[id] = started;
          // An edit that cannot be applied must not hold back other objects.
          publish(() => _setServer(id, _replay(id, entity, started)));
        }
      });
      return result;
    } finally {
      _requests.remove(started);
      _forgetEdits();
    }
  }

  Future<void> _edit(_Edit<K, V> edit, Future<void> Function() send) async {
    final started = ++_clock;
    _requests.add(started);
    _edits.add(edit);
    try {
      final result = await _send(edit, send);
      // The server accepted the edit, so a local failure must not deny that.
      publish(() => _settle(edit, result, started));
    } finally {
      _requests.remove(started);
      _forgetEdits();
    }
  }

  void _settle(_Edit<K, V> edit, Object? result, int started) {
    _edits.remove(edit);
    final V? entity;
    try {
      entity = result is V
          ? _replay(edit.id, result, started)
          : edit.apply(_server[edit.id]);
    } catch (_) {
      _show(edit.id);
      rethrow;
    }
    edit.settled = ++_clock;
    // Overlapping requests replay settled edits in the order they settled.
    _edits.add(edit);
    // The answer to a write is newer than any read that is still running.
    if (result is V) _readAt[edit.id] = ++_clock;
    _setServer(edit.id, entity);
  }

  // Only a failure up to the server's answer takes the edit back.
  Future<Object?> _send(_Edit<K, V> edit, Future<void> Function() send) async {
    try {
      _show(edit.id);
      return await (send() as Future<Object?>);
    } catch (_) {
      _edits.remove(edit);
      publish(() => _show(edit.id));
      rethrow;
    }
  }

  void _setServer(K id, V? entity) {
    if (entity == null) {
      _server.remove(id);
    } else {
      _server[id] = entity;
    }
    _show(id);
  }

  void _show(K id) {
    final entity = _apply(id, _server[id], (edit) => edit.pending);
    if (entity == null) {
      _visible.remove(id);
    } else {
      _visible[id] = entity;
    }
  }

  // An answer can miss edits that settled after its request started.
  V? _replay(K id, V entity, int started) =>
      _apply(id, entity, (edit) => edit.settled > started);

  V? _apply(K id, V? entity, bool Function(_Edit<K, V>) test) => _edits
      .where((edit) => edit.id == id && test(edit))
      .fold(entity, (entity, edit) => edit.apply(entity));

  // A settled edit matters only to requests that started before it settled.
  void _forgetEdits() => _edits.removeWhere(
    (edit) =>
        edit.settled != 0 &&
        _requests.every((started) => started > edit.settled),
  );
}

final class _Edit<K, V>(
  final K id,
  final V? Function(V? entity) apply,
  final bool _optimistic,
) {
  /// When the server accepted this edit, or zero until then.
  int settled = 0;

  bool get pending => settled == 0 && _optimistic;
}
