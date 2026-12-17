part of '../collections.dart';

// The backing collection is always the source of truth. A slot holds only
// the projection consumed by a reader, so the upstream identity check can
// also suppress changes restored before the end of a batch.
final class _Slot<K>(final Map<K, _Slot<K>> _owner, final K _key, Object? value)
    extends preset.SignalNode<Object?> {
  this : super(flags: .mutable, currentValue: value, pendingValue: value);

  // alien_signals clears the head when unlinking the last subscriber.
  // Release even missing keys and out-of-bounds indices at that point.
  @override
  set subs(Link? next) {
    super.subs = next;
    if (next == null) _owner.remove(_key);
  }
}

final class _Slots<K>() {
  Map<K, _Slot<K>>? _nodes;

  // Return the tracked projection. A native list algorithm can temporarily
  // expose a different value while the edit is still running.
  Object? read(K key, Object? value) {
    if (preset.getActiveSub() == null) return value;
    final nodes = _nodes ??= {};
    return (nodes[key] ??= _Slot(nodes, key, value)).get();
  }

  bool observed(K key) => _nodes?.containsKey(key) ?? false;

  void write(K key, Object? value) => _nodes?[key]?.set(value);

  void tick(K key) {
    final node = _nodes?[key];
    if (node != null) node.set((node.pendingValue as int) + 1);
  }

  void refresh(Object? Function(K) value) {
    _nodes?.forEach((key, node) => node.set(value(key)));
  }
}

extension on _Slots<int> {
  // Appending a small page should not scan a long list of observed positions.
  // Conversely, clearing a large list should only visit observed positions.
  void refreshRange(int start, int end, List<Object?> source) {
    final nodes = _nodes;
    if (nodes == null || nodes.isEmpty) return;
    Object? at(int index) => index < source.length ? source[index] : _missing;
    if (end - start < nodes.length) {
      for (var i = start; i < end; i++) {
        nodes[i]?.set(at(i));
      }
    } else {
      nodes.forEach((index, node) {
        if (index >= start && index < end) node.set(at(index));
      });
    }
  }
}

enum _Part() {
  length,
  empty,
  items,
  keys,
  last;

  T read<T>(_Collection owner, T value) {
    owner._parts.read(this, value);
    return value;
  }
}

mixin _Collection {
  final _parts = _Slots<_Part>();

  int get _size;
  Object get _source;

  int get length => _Part.length.read(this, _size);

  bool get isEmpty => _Part.empty.read(this, _size == 0);

  bool get isNotEmpty => !isEmpty;

  void _resized() {
    _parts.write(.length, _size);
    _parts.write(.empty, _size == 0);
  }

  void _iterate([_Part part = .items]) {
    _parts.read(part, 0);
  }
}

// Map lookups and Set.lookup observe the stored value, independently of
// containsKey/contains. In particular, inserting null changes membership.
mixin _Keyed on _Collection {
  final _members = _Slots<Object?>();
  final _lookups = _Slots<Object?>();

  void _membership(Object? key, bool present) {
    _members.write(key, present);
    _structureChanged();
  }

  void _cleared() {
    _members.refresh((_) => false);
    _lookups.refresh((_) => null);
    _structureChanged();
  }

  // Delegate bulk removal to the collection, including its callback/error
  // semantics. Only re-read the keys that a subscriber actually uses.
  void _filter(
    void Function(void Function(Object?) visit) edit,
    bool Function(Object?) contains,
    Object? Function(Object?) lookup,
  ) => batch(() {
    var size = _size;
    Object? previous;
    try {
      edit((key) {
        // A native predicate may see the preceding removal immediately.
        // Keep computed reads inside that callback in sync with the map/set.
        if (_size < size) {
          _lookups.write(previous, null);
          _membership(previous, false);
          size = _size;
        }
        previous = key;
      });
    } finally {
      // Some implementations defer removals until after the last predicate.
      if (_size != size) {
        _members.refresh(contains);
        _lookups.refresh(lookup);
        _structureChanged();
      }
    }
  });

  void _structureChanged() {
    _resized();
    _parts.tick(.keys);
    _parts.tick(.items);
  }
}

// A retained view subscribes when consumed, including after it was created
// outside a computation. Counting elements never subscribes to their values.
final class _View<E>(
  final _Collection _owner,
  final _Part _part,
  final Iterable<E> _items, [
  final bool Function(Object?)? _contains,
]) extends Iterable<E> {
  @override
  int get length => _owner.length;

  @override
  bool get isEmpty => _owner.isEmpty;

  @override
  bool contains(Object? element) =>
      _contains?.call(element) ?? super.contains(element);

  @override
  Iterator<E> get iterator {
    _owner._iterate(_part);
    return _items.iterator;
  }
}
