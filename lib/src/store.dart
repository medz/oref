import 'dart:async';

import 'package:clock/clock.dart';

import 'effects.dart';
import 'mutation.dart';
import 'values.dart';

/// Owns the queries and effects of one session, page or editor.
abstract class Store() {
  // A store created or first read during a build must outlive that build.
  final _scope = untracked(ReactiveScope.new);

  /// Loads whenever [key] changes. See [Query].
  Query<K, R> query<K extends Object, R>(
    K? Function() key,
    Future<R> Function(K key) fetch, {
    Duration debounce = .zero,
    Duration cacheFor = .zero,
  }) => _scope.run(
    () => Query._(key, (key, _) => fetch(key), debounce, cacheFor),
  );

  /// Loads a list page by page. A null cursor requests the first page.
  Query<K, Paged<C, T>> pages<K extends Object, C extends Object, T>(
    K? Function() key,
    Future<Paged<C, T>> Function(K key, C? cursor) fetch, {
    Duration debounce = .zero,
    Duration cacheFor = .zero,
  }) => _scope.run(
    () => Query._(
      key,
      (key, loaded) async {
        final page = await fetch(key, loaded?.next);
        return (items: [...?loaded?.items, ...page.items], next: page.next);
      },
      debounce,
      cacheFor,
    ),
  );

  /// Runs [setup] once. Effects it creates stop with this store.
  R run<R>(R Function() setup) => _scope.run(setup);

  void dispose() => _scope.dispose();
}

/// One page of a list. A null [next] cursor marks the last page.
typedef Paged<C, T> = ({List<T> items, C? next});

typedef _Loaded<K, R> = ({K key, R data, DateTime at});

/// Remote data that follows a reactive key.
///
/// A null key clears the data. A new key keeps the previous data until its own
/// arrives. Responses for earlier keys are discarded. Returning to a key within
/// `cacheFor` of loading it shows the same data without a request.
final class Query<K extends Object, R>._(
  final K? Function() _key,
  final Future<R> Function(K key, R? loaded) _fetch,
  final Duration _debounce,
  final Duration _cacheFor,
) {
  this {
    Effect((onCleanup) {
      final key = _current.value;
      _load.cancel();
      if (key == null) {
        _loaded.value = null;
      } else if (_cache[key] case final hit? when !_expired(hit)) {
        _loaded.value = hit;
      } else if (_debounce == .zero) {
        _load((key, null));
      } else {
        onCleanup(Timer(_debounce, () => _load((key, null))).cancel);
      }
    });
  }

  // Equal keys share one identity, so only a real change loads again.
  late final _current = Computed<K?>.withPrevious((previous) {
    final key = _key();
    return key == previous ? previous : key;
  });
  final _loaded = Signal<_Loaded<K, R>?>(null);
  final _cache = <K, _Loaded<K, R>>{};
  late (K, _Loaded<K, R>?) _request;

  // A request without a base starts over. Otherwise it extends the base.
  late final _load = Mutation.latest(
    ((K, _Loaded<K, R>?) request) {
      final (key, base) = _request = request;
      return _fetch(key, base?.data);
    },
    commit: (request, data) {
      final (key, base) = request;
      _cache.removeWhere((_, entry) => _expired(entry));
      _loaded.value = _cache[key] = (
        key: key,
        data: data,
        at: base?.at ?? clock.now(),
      );
    },
  );

  bool _expired(_Loaded<K, R> entry) =>
      clock.now().difference(entry.at) >= _cacheFor;

  R? get data => _loaded.value?.data;
  bool get loading => _load.running.value;
  Object? get error => _load.error.value;

  /// Loads the current key again, ignoring its cached data.
  Future<void> refresh() async {
    if (_current.value case final key?) await _load((key, null));
  }

  /// Repeats the request that produced [error].
  Future<void> retry() async {
    if (error != null) await _load(_request);
  }
}

/// Reading and extending a query created by [Store.pages].
extension PagedQuery<K extends Object, C extends Object, T>
    on Query<K, Paged<C, T>> {
  List<T> get items => data?.items ?? const [];

  /// False while the shown items belong to a previous key.
  bool get hasMore =>
      data?.next != null && _loaded.value!.key == _current.value;

  Future<void> loadMore() async {
    if (hasMore && !loading) await _load((_loaded.value!.key, _loaded.value));
  }
}
