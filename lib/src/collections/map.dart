part of '../collections.dart';

/// An insertion-ordered [Map] with separate dependencies for key presence,
/// value, length and traversal. Reading a missing key also tracks it.
final class ReactiveMap<K, V>._(
  @override final Map<K, V> _source,
  final _Types _types,
) extends MapBase<K, V> with _Collection, _Keyed, _MapEdits<K, V> {
  /// Copies the outer entries of [entries]. Nested collections are shared.
  /// See [ReactiveType] for custom types inside nested collections.
  new([Map<K, V>? entries, List<ReactiveType<Object>> types = const []])
    : this._({
        if (entries != null)
          for (final e in entries.entries) _raw(e.key): _raw(e.value),
      }, _Types(types));

  @override
  int get _size => _source.length;

  @override
  bool containsKey(Object? key) {
    key = _key<K>(key);
    final present = _source.containsKey(key);
    _members.read(key, present);
    return present;
  }

  @override
  bool containsValue(Object? value) {
    _iterate();
    return _source.containsValue(_key<V>(value));
  }

  @override
  V? operator [](Object? key) {
    key = _key<K>(key);
    final value = _source[key];
    _lookups.read(key, value);
    return _types.wrap(value);
  }

  @override
  void operator []=(K key, V value) {
    key = _raw(key);
    value = _raw(value);
    final size = _size;
    final before = _source[key];
    _source[key] = value;
    if (_size == size && identical(before, value)) return;
    batch(() {
      _lookups.write(key, value);
      if (_size != size) {
        _membership(key, true);
      } else {
        _parts.tick(.items);
      }
    });
  }

  @override
  V? remove(Object? key) {
    key = _key<K>(key);
    final size = _size;
    final before = _source.remove(key);
    if (_size != size) {
      batch(() {
        _lookups.write(key, null);
        _membership(key, false);
      });
    }
    return _types.wrap(before);
  }

  @override
  void clear() {
    final size = _size;
    _source.clear();
    if (size != 0) batch(_cleared);
  }

  @override
  V putIfAbsent(K key, V Function() ifAbsent) => batch(() {
    if (!_source.containsKey(_raw(key))) this[key] = ifAbsent();
    return this[key] as V;
  });

  @override
  V update(K key, V Function(V) update, {V Function()? ifAbsent}) {
    final raw = _raw(key);
    if (!_source.containsKey(raw)) {
      if (ifAbsent == null) {
        throw ArgumentError.value(key, 'key', 'Key not in map.');
      }
      return putIfAbsent(key, ifAbsent);
    }
    final value = update(_types.wrap(_source[raw] as V));
    this[key] = value;
    return _types.wrap(value);
  }

  @override
  void updateAll(V Function(K, V) update) => batch(() {
    _source.forEach((key, value) {
      this[key] = update(_types.wrap(key), _types.wrap(value));
    });
  });

  @override
  void addAll(Map<K, V> other) => batch(() => super.addAll(other));

  @override
  void removeWhere(bool Function(K, V) test) => _filter(
    (visit) => _source.removeWhere((key, value) {
      visit(key);
      return test(_types.wrap(key), _types.wrap(value));
    }),
    _source.containsKey,
    (key) => _source[key],
  );

  @override
  Iterable<K> get keys =>
      _View(this, .keys, _source.keys.map(_types.wrap<K>), containsKey);

  @override
  Iterable<V> get values =>
      _View(this, .items, _source.values.map(_types.wrap<V>), containsValue);

  @override
  Iterable<MapEntry<K, V>> get entries => _View(
    this,
    .items,
    _source.entries.map(
      (e) => MapEntry(_types.wrap(e.key), _types.wrap(e.value)),
    ),
  );

  @override
  void forEach(void Function(K, V) action) {
    _iterate();
    _source.forEach((k, v) => action(_types.wrap(k), _types.wrap(v)));
  }

  @override
  Map<RK, RV> map<RK, RV>(MapEntry<RK, RV> Function(K, V) transform) {
    _iterate();
    return _source.map((k, v) => transform(_types.wrap(k), _types.wrap(v)));
  }
}

// The SDK's cast view expands addEntries into separate index assignments.
// Keep the same public batch boundary through chained casts.
mixin _MapEdits<K, V> on Map<K, V> {
  @override
  Map<RK, RV> cast<RK, RV>() => _CastMap(super.cast<RK, RV>());

  @override
  void addEntries(Iterable<MapEntry<K, V>> newEntries) =>
      batch(() => super.addEntries(newEntries));
}

final class _CastMap<K, V>(super.map)
    extends MapView<K, V>
    with _MapEdits<K, V>;
