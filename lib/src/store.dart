import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:clock/clock.dart';

import 'collections.dart';
import 'effects.dart';
import 'mutation.dart';
import 'publish.dart';
import 'storage.dart';
import 'values.dart';

part 'store/collection.dart';
part 'store/live.dart';
part 'store/outbox.dart';
part 'store/query.dart';

/// Owns the queries, collections and effects of one session, page or feature.
///
/// Queries share these options:
///
/// - `debounce` waits before requesting a new key.
/// - `freshFor` is how long loaded data needs no new request.
/// - `keepFor` is how long the data of an earlier key can be shown again. Data
///   that is no longer fresh is shown while it reloads.
/// - `retries` repeats a failed request after 1, 2, 4 and more seconds.
/// - `name` identifies the query in the activity log and in a [Cache].
abstract class Store() {
  this {
    var wasOnline = true;
    run(
      () => Effect((_) {
        final isOnline = online.value;
        if (isOnline && !wasOnline) untracked(refreshStale);
        wasOnline = isOnline;
      }),
    );
  }

  /// Whether the device has a network. Set it from the connectivity API of the
  /// app. Stale data reloads and live changes reconnect when it turns true.
  static final online = Signal(true);

  // A store created or first read during a build must outlive that build.
  final _scope = untracked(ReactiveScope.new);
  final _queries = <Query<Object, Object?>>[];
  bool _disposed = false;

  /// Loads one value whenever [key] changes.
  Query<K, R> query<K extends Object, R>(
    K? Function() key,
    Future<R> Function(K key) fetch, {
    Duration debounce = .zero,
    Duration freshFor = .zero,
    Duration keepFor = _keepFor,
    int retries = 0,
    String? name,
    Cache<R>? cache,
  }) => run(
    () => ._(
      this,
      key,
      (key, _, _) => fetch(key),
      (
        debounce: debounce,
        freshFor: freshFor,
        keepFor: keepFor,
        retries: retries,
        name: name,
      ),
      switch (cache) {
        null => null,
        Cache(:final storage, :final key, :final toJson, :final fromJson) => (
          storage: storage,
          key: key,
          encode: (data) => [toJson(data)],
          decode: (json) => fromJson(json.single),
        ),
      },
    ),
  );

  /// Loads a list page by page. A null cursor requests the first page.
  Pages<K, C, T> pages<K extends Object, C extends Object, T>(
    K? Function() key,
    Future<Paged<C, T>> Function(K key, C? cursor) fetch, {
    Duration debounce = .zero,
    Duration freshFor = .zero,
    Duration keepFor = _keepFor,
    int retries = 0,
    String? name,
    Cache<T>? cache,
  }) => run(
    () => ._(
      this,
      key,
      fetch,
      (items) => items.toList(),
      (
        debounce: debounce,
        freshFor: freshFor,
        keepFor: keepFor,
        retries: retries,
        name: name,
      ),
      switch (cache) {
        null => null,
        Cache(:final storage, :final key, :final toJson, :final fromJson) => (
          storage: storage,
          key: key,
          encode: _encodePages((items) => items.map(toJson).toList()),
          decode: _decodePages(fromJson),
        ),
      },
    ),
  );

  /// Holds one shared copy of each remote object. See [Collection].
  ///
  /// With a [cache], the queries of the collection that have a name show their
  /// last result again on the next start.
  Collection<K, V> collection<K extends Object, V extends Object>(
    K Function(V entity) id, {
    Cache<V>? cache,
  }) => ._(this, id, cache);

  /// Queues writes in [storage] until the server answers. See [Outbox].
  ///
  /// `isOffline` tells a missing network from a refusal by the server, for
  /// example `(error) => error is SocketException`.
  Outbox outbox(
    Storage storage,
    String key, {
    required bool Function(Object error) isOffline,
  }) => run(() => ._(this, storage, key, isOffline));

  /// Runs [setup] once. Effects it creates stop with this store.
  R run<R>(R Function() setup) => _scope.run(setup);

  /// Reloads the current data of queries that is no longer fresh.
  void refreshStale() {
    // An observer of a reload can add a query.
    for (final query in _queries.toList()) {
      query._refreshIfStale();
    }
  }

  /// Stops every query and effect. Writes already sent still finish.
  void dispose() {
    _disposed = true;
    _scope.dispose();
  }
}
