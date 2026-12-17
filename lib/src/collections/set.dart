part of '../collections.dart';

/// An insertion-ordered [Set] that tracks individual members and iteration.
final class ReactiveSet<E>._(
  @override final Set<E> _source,
  final _Types _types,
) extends SetBase<E> with _Collection, _Keyed {
  /// Copies [elements] into a new set. Nested collections are shared.
  /// See [ReactiveType] for custom types inside nested collections.
  new([Iterable<E>? elements, List<ReactiveType<Object>> types = const []])
    : this._({
        if (elements != null)
          for (final e in elements) _raw(e),
      }, _Types(types));

  @override
  int get _size => _source.length;

  @override
  Iterator<E> get iterator {
    _iterate();
    return _source.map(_types.wrap<E>).iterator;
  }

  @override
  bool contains(Object? element) {
    element = _key<E>(element);
    final present = _source.contains(element);
    _members.read(element, present);
    return present;
  }

  @override
  E? lookup(Object? element) {
    element = _key<E>(element);
    final value = _source.lookup(element);
    _lookups.read(element, value);
    return _types.wrap(value);
  }

  @override
  bool add(E value) {
    value = _raw(value);
    if (!_source.add(value)) return false;
    batch(() {
      _lookups.write(value, value);
      _membership(value, true);
    });
    return true;
  }

  @override
  bool remove(Object? value) {
    value = _key<E>(value);
    if (!_source.remove(value)) return false;
    batch(() {
      _lookups.write(value, null);
      _membership(value, false);
    });
    return true;
  }

  @override
  void clear() {
    final size = _size;
    _source.clear();
    if (size != 0) batch(_cleared);
  }

  @override
  void addAll(Iterable<E> elements) => batch(() => super.addAll(elements));

  @override
  void removeAll(Iterable<Object?> elements) =>
      batch(() => super.removeAll(elements));

  @override
  void retainAll(Iterable<Object?> elements) => _filter(
    (_) => _source.retainAll(elements.map(_key<E>)),
    _source.contains,
    _source.lookup,
  );

  @override
  void retainWhere(bool Function(E) test) => removeWhere((e) => !test(e));

  @override
  void removeWhere(bool Function(E) test) => _filter(
    (visit) => _source.removeWhere((e) {
      visit(e);
      return test(_types.wrap(e));
    }),
    _source.contains,
    _source.lookup,
  );

  @override
  Set<E> toSet() => Set.of(this);

  @override
  Set<E> union(Set<E> other) => toSet()..addAll(other.map(_types.wrap<E>));

  @override
  Set<E> intersection(Set<Object?> other) =>
      where((e) => _in(other, e)).toSet();

  @override
  Set<E> difference(Set<Object?> other) => where((e) => !_in(other, e)).toSet();

  bool _in(Set<Object?> other, E value) =>
      other.contains(value) ||
      value is _Collection && other.contains(_raw(value));
}
