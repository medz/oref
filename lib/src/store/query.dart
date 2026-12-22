part of '../store.dart';

const _keepFor = Duration(minutes: 5);

typedef _Options = ({
  Duration debounce,
  Duration freshFor,
  Duration keepFor,
  int retries,
  String? name,
});

/// Turns the data of a query into JSON and back. An empty list means that the
/// data no longer exists.
typedef _Codec<R> = ({
  Storage storage,
  String key,
  List<Object?> Function(R data) encode,
  R Function(List<Object?> json) decode,
});

typedef _Loaded<K, R> = ({K key, R data, DateTime at});

/// Tells a request with several steps that its result is no longer wanted.
typedef _Obsolete = bool Function();

final class _Request<K, R>(
  final K key,
  final Future<R> Function(_Obsolete obsolete) fetch, {
  final DateTime? at,
}) {
  @override
  String toString() => '$key';
}

/// Remote data that follows a reactive key.
///
/// A null key clears the data. A new key keeps the previous data until its own
/// arrives. Responses for earlier keys are discarded.
class Query<K extends Object, R>._(
  final Store _store,
  final K? Function() _key,
  // Receives the current data when it is loaded again.
  final Future<R> Function(K key, R? previous, _Obsolete obsolete) _fetch,
  final _Options _options,
  final _Codec<R>? _codec,
) {
  this {
    _store._queries.add(this);
    if (_codec case final codec?) _saveWith(codec);
    Effect((onCleanup) {
      onCleanup(_stop);
      final key = _current.value;
      if (key == null) {
        _loaded.value = null;
        return;
      }
      if (_cache[key] case final hit? when _age(hit) < _options.keepFor) {
        _loaded.value = hit;
        if (_age(hit) < _options.freshFor) return;
      }
      if (_options.debounce == .zero) {
        _start(key);
      } else {
        _debounce = Timer(
          _options.debounce,
          () => _start(key, _shown(key)?.data),
        );
      }
    });
  }

  late final _current = _distinct(_key);
  final _loaded = Signal<_Loaded<K, R>?>(null);
  final _cache = <K, _Loaded<K, R>>{};
  late _Request<K, R> _request;
  int _attempt = 0;
  Timer? _debounce;

  late final _load = Mutation.latest(
    (_Request<K, R> request) => _withRetries(_request = request),
    commit: (request, data) {
      _cache.removeWhere((_, entry) => _age(entry) >= _options.keepFor);
      _loaded.value = _cache[request.key] = (
        key: request.key,
        data: data,
        at: request.at ?? clock.now(),
      );
    },
    name: _options.name ?? '$runtimeType',
  );

  R? get data => _loaded.value?.data;
  bool get loading => _load.running.value;
  Object? get error => _load.error.value;

  /// Loads the current key from the start.
  Future<void> refresh() async {
    if (_current.value case final key?) await _start(key);
  }

  /// Repeats the request that produced [error].
  Future<void> retry() async {
    if (error != null) await _send(_request);
  }

  /// Drops data kept for other keys and reloads what is shown.
  Future<void> invalidate() async {
    _cache.clear();
    if (_current.value case final key?) await _start(key, _shown(key)?.data);
  }

  Future<void> _start(K key, [R? previous]) {
    _debounce?.cancel();
    return _send(_Request(key, (obsolete) => _fetch(key, previous, obsolete)));
  }

  // A write that outlives its store can still ask for a reload.
  Future<void> _send(_Request<K, R> request) async {
    if (!_store._disposed) await _load(request);
  }

  Future<R> _withRetries(_Request<K, R> request) async {
    final attempt = ++_attempt;
    bool obsolete() => attempt != _attempt;
    for (var retry = 0; ; retry++) {
      try {
        return await request.fetch(obsolete);
      } catch (_) {
        if (retry == _options.retries) rethrow;
        await Future<void>.delayed(_backoff(retry));
        if (obsolete()) rethrow;
      }
    }
  }

  /// Saves what is shown and shows it again on the next start.
  void _saveWith(_Codec<R> codec) => Saved(
    codec.storage,
    codec.key,
    save: () => switch (_loaded.value) {
      null => null,
      (:final key, :final data, :final at) => {
        'key': key,
        'at': at.millisecondsSinceEpoch,
        'data': codec.encode(data),
      },
    },
    load: (dynamic json) {
      final key = _current.value;
      if (json == null || jsonEncode(json['key']) != jsonEncode(key)) return;
      final data = json['data'] as List;
      if (data.isEmpty) return;
      final at = DateTime.fromMillisecondsSinceEpoch(json['at'] as int);
      if (clock.now().difference(at) >= _options.keepFor) return;
      _loaded.value = _cache[key!] = (
        key: key,
        data: codec.decode(data),
        at: at,
      );
    },
  );

  void _refreshIfStale() {
    if (_current.value case final key? when !loading) {
      final shown = _shown(key);
      if (shown == null || _age(shown) >= _options.freshFor) {
        _start(key, shown?.data);
      }
    }
  }

  void _stop() {
    _debounce?.cancel();
    _attempt++;
    _load.cancel();
  }

  _Loaded<K, R>? _shown(K key) {
    final loaded = _loaded.value;
    return loaded?.key == key ? loaded : null;
  }

  Duration _age(_Loaded<K, R> entry) => clock.now().difference(entry.at);
}

/// One page of a list. A null [next] cursor marks the last page.
typedef Paged<C, T> = ({List<T> items, C? next});

/// A [Query] for a list that loads page by page.
final class Pages<K extends Object, C extends Object, T>._(
  Store store,
  K? Function() key,
  final Future<Paged<C, T>> Function(K key, C? cursor) _fetchPage,
  final List<T> Function(Iterable<T> items) _select,
  _Options options,
  _Codec<List<Paged<C, T>>>? codec,
) extends Query<K, List<Paged<C, T>>> {
  this
    : super._(
        store,
        key,
        (key, previous, obsolete) =>
            _fetchPages(_fetchPage, key, previous?.length ?? 1, obsolete),
        options,
        codec,
      );

  /// Loads [count] pages in order, or fewer when the list became shorter.
  static Future<List<Paged<C, T>>> _fetchPages<K, C extends Object, T>(
    Future<Paged<C, T>> Function(K key, C? cursor) fetch,
    K key,
    int count,
    _Obsolete obsolete,
  ) async {
    final pages = <Paged<C, T>>[];
    do {
      pages.add(await fetch(key, pages.lastOrNull?.next));
    } while (pages.last.next != null && pages.length < count && !obsolete());
    return pages;
  }

  /// The items of every loaded page.
  List<T> get items => _items.value;
  late final _items = Computed(
    () => _select(data?.expand((page) => page.items) ?? const []),
  );

  /// False while the shown items belong to a previous key.
  bool get hasMore {
    final key = _current.value;
    return key != null && _shown(key)?.data.last.next != null;
  }

  Future<void> loadMore() async {
    if (!hasMore || loading) return;
    final (:key, :data, :at) = _loaded.value!;
    await _send(
      _Request(
        key,
        (_) async => [...data, await _fetchPage(key, data.last.next)],
        at: at,
      ),
    );
  }
}

List<Object?> Function(List<Paged<C, T>>) _encodePages<C, T>(
  List<Object?> Function(List<T> items) encode,
) =>
    (pages) => [
      for (final (:items, :next) in pages)
        {'items': encode(items), 'next': next},
    ];

List<Paged<C, T>> Function(List<Object?>) _decodePages<C, T>(
  T Function(Object? json) decode,
) =>
    (json) => [
      for (final dynamic page in json)
        (
          items: [for (final item in page['items'] as List) decode(item)],
          next: page['next'] as C?,
        ),
    ];
