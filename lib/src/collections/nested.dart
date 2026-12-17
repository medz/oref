part of '../collections.dart';

// One view per borrowed collection, even across unrelated roots. A root
// constructor owns its copy and never aliases its input.
final _views = Expando<_Collection>();

T _raw<T>(T value) {
  if (value is _Collection) {
    final source = value._source;
    if (source is T && identical(_views[source], value)) return source as T;
  }
  return value;
}

bool _container(Object? value) =>
    value is List<Object?> ||
    value is Map<Object?, Object?> ||
    value is Set<Object?>;

// Object? lookups may use either alias. In a slot explicitly typed as
// ReactiveList<E>, for example, only the view can be the stored key.
Object? _key<T>(Object? value) {
  if (value is T) return _raw<T>(value);
  return _container(value) ? _views[value as Object] ?? value : value;
}

/// Retains an application type for automatically wrapping nested collections.
///
/// Dart can test for a supplied type at runtime but cannot instantiate a new
/// generic class from a [Type]. Use the non-nullable leaf type for both nullable
/// and non-nullable elements, even for empty lists. Direct elements need no hint.
///
/// ```dart
/// final groups = ReactiveMap({'staff': <User>[]}, [ReactiveType<User>()]);
/// ```
final class const ReactiveType<T extends Object>() {
  bool _matches(_Matches matches) => matches<T>();
  bool _includes(ReactiveType<Object> other) => other is ReactiveType<T>;
  _Collection _build(_Build build) => build<T>();
}

typedef _Matches = bool Function<T>();
typedef _Build = _Collection Function<T>();

final class const _Types._(final List<ReactiveType<Object>> hints) {
  factory(List<ReactiveType<Object>> hints) =>
      hints.isEmpty ? const ._([]) : ._(.unmodifiable(hints));

  T wrap<T>(T value) {
    if (value is _Collection || !_container(value)) return value;
    // A concrete collection subtype (e.g. Uint8List) may have additional
    // operations and invariants. A plain Dart interface cannot replace it.
    if (value is List<Object?> && const <Never>[] is! T ||
        value is Set<Object?> && const <Never>{} is! T ||
        value is Map<Object?, Object?> && const <Never, Never>{} is! T) {
      return value;
    }
    final source = value as Object;
    final cached = _views[source];
    if (cached != null && cached is T) return cached as T;
    final view =
        cached ??
        switch (source) {
          List<Object?>() => _bind(
            <E>() => source is List<E>,
            <E>() => ReactiveList<E>._(source as List<E>, this),
          ),
          Set<Object?>() => _bind(
            <E>() => source is Set<E>,
            <E>() => ReactiveSet<E>._(source as Set<E>, this),
          ),
          _ => _bind(
            <K>() => source is Map<K, Object?>,
            <K>() => _bind(
              <V>() => source is Map<K, V>,
              <V>() => ReactiveMap<K, V>._(source as Map<K, V>, this),
            ),
          ),
        };
    if (view is! T) {
      throw UnsupportedError(
        '${view.runtimeType} cannot represent $T. Supply a ReactiveType '
        'for each custom leaf before the first read of this collection '
        'or construct the child as a reactive collection.',
      );
    }
    _views[source] = view;
    return view as T;
  }

  // Narrow the reified container type by testing candidate arguments, never
  // by sampling elements, parsing type names or walking the collection.
  _Collection _bind(_Matches accepts, _Build create, [int depth = 0]) {
    if (accepts<Never>()) return create<Never>();
    if (accepts<Null>()) return create<Null>();
    final nullable = !accepts<Object>();
    bool matches<T>() => nullable ? accepts<T?>() : accepts<T>();
    _Collection build<T>() => nullable ? create<T?>() : create<T>();

    if (matches<String>()) return build<String>();
    if (matches<int>()) return build<int>();
    if (matches<double>()) return build<double>();
    if (matches<num>()) return build<num>();
    if (matches<bool>()) return build<bool>();

    ReactiveType<Object>? selected;
    for (final hint in hints) {
      if (hint._matches(matches) &&
          (selected == null || selected._includes(hint))) {
        selected = hint;
      }
    }
    final hint = selected;
    _Collection resolve<T extends Object>() =>
        hint is ReactiveType<T> ? hint._build(build) : build<T>();

    // A custom leaf may itself implement a collection, e.g. Folder extends
    // Iterable<Folder>. Only expand an interface if the hint accepts even
    // its bottom type, e.g. List<Never>. A concrete model ends the search.
    _Collection descend<T extends Object>(_Matches inner, _Build next) {
      if (hint != null && !hint._includes(ReactiveType<T>())) {
        return hint._build(build);
      }
      // A recursive declaration without a hint has no finite expansion.
      // This bounds type inference, independently of the depth of the data.
      if (depth == 32) {
        throw UnsupportedError(
          'Supply a ReactiveType for a recursive or deeply nested leaf.',
        );
      }
      return _bind(inner, next, depth + 1);
    }

    if (matches<DateTime>()) return resolve<DateTime>();
    if (matches<Duration>()) return resolve<Duration>();
    if (matches<Uri>()) return resolve<Uri>();
    if (matches<BigInt>()) return resolve<BigInt>();
    if (matches<List<Object?>>()) {
      return descend<List<Never>>(
        <E>() => matches<List<E>>(),
        <E>() => matches<ReactiveList<E>>()
            ? build<ReactiveList<E>>()
            : resolve<List<E>>(),
      );
    }
    if (matches<Set<Object?>>()) {
      return descend<Set<Never>>(
        <E>() => matches<Set<E>>(),
        <E>() => matches<ReactiveSet<E>>()
            ? build<ReactiveSet<E>>()
            : resolve<Set<E>>(),
      );
    }
    if (matches<Map<Object?, Object?>>()) {
      return descend<Map<Never, Never>>(
        <K>() => matches<Map<K, Object?>>(),
        <K>() => _bind(
          <V>() => matches<Map<K, V>>(),
          <V>() => matches<ReactiveMap<K, V>>()
              ? build<ReactiveMap<K, V>>()
              : resolve<Map<K, V>>(),
          depth + 1,
        ),
      );
    }
    if (matches<Iterable<Object?>>()) {
      return descend<Iterable<Never>>(
        <E>() => matches<Iterable<E>>(),
        <E>() => resolve<Iterable<E>>(),
      );
    }
    return resolve<Object>();
  }
}
