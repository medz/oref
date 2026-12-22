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
  final Cache<V>? _cache,
) {
  final _server = ReactiveMap<K, V>({});

  /// When the server last told about an object, in milliseconds. Caches keep it
  /// to find the newest copy.
  final _heardAt = <K, int>{};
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
    String? name,
  }) => _own(
    () => Query._(
      _store,
      id,
      (id, _, _) => _read(() => fetch(id), (entity) => [entity]).then(_id),
      (
        debounce: debounce,
        freshFor: freshFor,
        keepFor: keepFor,
        retries: retries,
        name: name,
      ),
      _codec(name, (id) => [?_encode(id)], (json) => _decode(json.single)),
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
    String? name,
  }) => _own(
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
        name: name,
      ),
      _codec(
        name,
        _encodePages((ids) => [for (final id in ids) ?_encode(id)]),
        _decodePages(_decode),
      ),
    ),
  );

  /// Creates objects. The lists of this collection reload after a success,
  /// because only the server knows where the new object belongs.
  ///
  /// With an [outbox], [name] is required and the draft must have a JSON form.
  /// [fromJson] restores a draft that is not a plain JSON value.
  Mutation<D, V> insert<D>(
    Future<V> Function(D draft) send, {
    String? name,
    Outbox? outbox,
    D Function(Object? json)? fromJson,
  }) {
    Future<V> create(Future<V> Function() send) async {
      final entity = await _read(send, (entity) => [entity]);
      invalidate();
      return entity;
    }

    if (outbox == null) {
      return .exclusive((draft) => create(() => send(draft)), name: name);
    }
    final resumed = Mutation<_Waiting, V>.parallel(
      (entry) => create(() async => await entry.answer.future as V),
      name: name,
    );
    final queue = outbox._action(
      name!,
      (_, draft) => send(_restore(draft, fromJson)),
      resumed.run,
    );
    return .parallel(
      (draft) =>
          create(() async => await queue(null, draft).answer.future as V),
      name: name,
    );
  }

  /// Edits objects, with one exclusive mutation per id.
  ///
  /// The edit shows at once unless [optimistic] is false. Set [reload] when it
  /// can change which objects a list contains or their order. If [send] returns
  /// the updated object, that becomes the server's copy. Other edits that the
  /// server accepted while that answer was on its way stay on top of it.
  ///
  /// With an [outbox], every call is queued instead of dropped while another
  /// one runs. Then [name] is required, the id must be a JSON value and the
  /// argument must have a JSON form. [fromJson] restores an argument that is not
  /// a plain JSON value, such as a typed list or an object with `toJson`.
  Mutation<A, void> Function(K id) update<A>(
    Future<void> Function(K id, A arg) send,
    V Function(V entity, A arg) apply, {
    bool optimistic = true,
    bool reload = false,
    String? name,
    Outbox? outbox,
    A Function(Object? json)? fromJson,
  }) {
    Future<void> edit(
      K id,
      A arg,
      Future<void> Function() send, [
      int order = 0,
    ]) async {
      await _edit(
        _Edit(
          id,
          (entity) => entity == null ? null : apply(entity, arg),
          optimistic,
          order,
        ),
        send,
      );
      if (reload) invalidate();
    }

    final queue = _queue(name, outbox, send, edit, fromJson);
    final mutations = <K, Mutation<A, void>>{};
    return (id) => mutations[id] ??= queue == null
        ? .exclusive((arg) => edit(id, arg, () => send(id, arg)), name: name)
        : .parallel((arg) => queue(id, arg), name: name);
  }

  /// Deletes objects. They disappear at once and return if the request fails.
  ///
  /// With an [outbox], [name] is required and the id must be a JSON value.
  Mutation<K, void> delete(
    Future<void> Function(K id) send, {
    String? name,
    Outbox? outbox,
  }) {
    Future<void> edit(
      K id,
      Object? _,
      Future<void> Function() send, [
      int order = 0,
    ]) => _edit(_Edit(id, (_) => null, true, order), send);
    final queue = _queue(name, outbox, (id, Object? _) => send(id), edit, null);
    return .parallel(
      (id) => queue?.call(id, null) ?? edit(id, null, () => send(id)),
      name: name,
    );
  }

  /// Queues edits, and shows those that an earlier run of the app left behind.
  Future<void> Function(K id, A arg)? _queue<A>(
    String? name,
    Outbox? outbox,
    Future<void> Function(K id, A arg) send,
    Future<void> Function(K id, A arg, Future<void> Function() send, int order)
    edit,
    A Function(Object? json)? fromJson,
  ) {
    if (outbox == null) return null;
    // Applies what is sent, even if the caller changes its argument later.
    Future<void> apply(_Waiting entry) async => edit(
      entry.id as K,
      _restore(entry.arg, fromJson),
      () => entry.answer.future,
      entry.order,
    );
    final queue = outbox._action(
      name!,
      (id, arg) => send(id as K, _restore(arg, fromJson)) as Future<Object?>,
      Mutation<_Waiting, void>.parallel(apply, name: name).run,
    );
    return (id, arg) {
      // Observers can write too, so the queue and the edit come first.
      late final Future<void> done;
      publish(() => done = Future.sync(() => apply(queue(id, arg))));
      return done;
    };
  }

  static A _restore<A>(Object? json, A Function(Object? json)? fromJson) =>
      fromJson == null ? json as A : fromJson(json);

  /// Applies the changes that the server sends while [key] is not null.
  Live<Q, Change<K, V>> live<Q extends Object>(
    Q? Function() key,
    Stream<Change<K, V>> Function(Q key) connect,
  ) => _store.run(() => ._(key, connect, _receive, invalidate));

  /// Reloads what the queries of this collection show.
  void invalidate() {
    for (final query in _queries.toList()) {
      query.invalidate();
    }
  }

  Q _own<Q extends Query<Object, Object?>>(Q Function() create) {
    final query = _store.run(create);
    _queries.add(query);
    return query;
  }

  _Codec<R>? _codec<R>(
    String? name,
    List<Object?> Function(R data) encode,
    R Function(List<Object?> json) decode,
  ) => switch (_cache) {
    Cache(:final storage, :final key) when name != null => (
      storage: storage,
      key: '$key/$name',
      encode: encode,
      decode: decode,
    ),
    _ => null,
  };

  // Pending edits are not saved, because the server can still refuse them.
  Object? _encode(K id) {
    final entity = _server[id];
    return entity == null ? null : [_heardAt[id], _cache!.toJson(entity)];
  }

  K _decode(Object? json) {
    final [at as int, saved] = json! as List<Object?>;
    final entity = _cache!.fromJson(saved);
    final id = _id(entity);
    // A removal during this run counts too, so the object stays away.
    if (at > (_heardAt[id] ?? 0)) {
      final current = _replay(id, entity, 0);
      _setServer(id, current, identical(current, entity) ? at : null);
    }
    return id;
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
          _setServer(id, _replay(id, entity, started));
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
    final later = _edits.indexWhere((other) => other.order > edit.order);
    _edits.insert(later < 0 ? _edits.length : later, edit);
    try {
      final result = await _send(edit, send);
      final entity = result is V
          ? _replay(edit.id, result, started)
          : edit.applyTo(_server[edit.id]);
      edit.settled = ++_clock;
      // Overlapping requests replay settled edits in the order they settled.
      _edits
        ..remove(edit)
        ..add(edit);
      // The answer to a write is newer than any read that is still running.
      if (result is V) _readAt[edit.id] = ++_clock;
      // An edit of an object that was never loaded tells nothing about it.
      if (result is V || _server.containsKey(edit.id)) {
        publish(() => _setServer(edit.id, entity));
      }
    } finally {
      _requests.remove(started);
      _forgetEdits();
    }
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

  // An announced object is newer than any read that is still running.
  void _receive(Change<K, V> change) {
    final (id, entity) = switch (change) {
      Added(:final entity) || Changed(:final entity) => (_id(entity), entity),
      Removed(:final id) => (id, null),
    };
    _readAt[id] = ++_clock;
    // Like an accepted delete, a removal also applies to answers under way,
    // unless the object is announced again.
    _edits.removeWhere((edit) => edit is _Removal && edit.id == id);
    if (entity == null) _edits.add(_Removal(id)..settled = ++_clock);
    publish(() => _setServer(id, entity));
    _forgetEdits();
    if (change is Added) invalidate();
  }

  void _setServer(K id, V? entity, [int? at]) {
    // Rises with every change, even within one millisecond.
    _heardAt[id] =
        at ?? max(clock.now().millisecondsSinceEpoch, (_heardAt[id] ?? 0) + 1);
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
      .fold(entity, (entity, edit) => edit.applyTo(entity));

  // A settled edit matters only to requests that started before it settled, and
  // to a cached copy that is not loaded yet.
  void _forgetEdits() => _edits.removeWhere(
    (edit) =>
        edit.settled != 0 &&
        (_cache == null || _heardAt.containsKey(edit.id)) &&
        _requests.every((started) => started > edit.settled),
  );
}

/// A removal that the server announced.
final class _Removal<K, V>(K id) extends _Edit<K, V> {
  this : super(id, (_) => null, false);
}

final class _Edit<K, V>(
  final K id,
  final V? Function(V? entity) _apply,
  final bool _optimistic, [

  /// Below zero for a write of an earlier run, which comes before new ones.
  final int order = 0,
]) {
  /// When the server accepted this edit, or zero until then.
  int settled = 0;

  bool get pending => settled == 0 && _optimistic;

  /// Skips and reports an edit that fails, so it cannot hold back other edits
  /// or the server's copy.
  V? applyTo(V? entity) {
    try {
      return _apply(entity);
    } catch (error, stack) {
      Zone.current.handleUncaughtError(error, stack);
      return entity;
    }
  }
}
