part of '../collections.dart';

final _missing = Object();

/// A growable [List] that tracks positions, length and traversal independently.
///
/// Inserting at the front changes the positions of existing elements. Use a
/// [ReactiveMap] keyed by stable IDs to follow items across reorderings.
final class ReactiveList<E>._(
  @override final List<E> _source,
  final _Types _types,
) extends Iterable<E> with _Collection implements List<E> {
  /// Copies [elements] into a new list. Nested collections are shared.
  /// See [ReactiveType] for custom types inside nested collections.
  new([Iterable<E>? elements, List<ReactiveType<Object>> types = const []])
    : this._([
        if (elements != null)
          for (final e in elements) _raw(e),
      ], _Types(types));

  final _positions = _Slots<int>();
  _RangeEdit<E>? _range;

  @override
  int get _size => _source.length;

  @override
  void _iterate([_Part part = .items]) {
    super._iterate(part);
    if (preset.getActiveSub() != null) _range?.traverse();
  }

  @override
  Iterator<E> get iterator {
    _iterate();
    return _source.map(_types.wrap<E>).iterator;
  }

  bool _available(int index) {
    if (index < 0) return false;
    if (index < _size) return true;
    _positions.read(index, _missing);
    return false;
  }

  @override
  E operator [](int index) {
    if (!_available(index)) return _source[index];
    return _item(_positions, index, _source[index]);
  }

  E _item<K>(_Slots<K> slots, K key, E value) {
    final tracked = slots.read(key, value);
    if (!identical(tracked, value)) _range?.intermediate();
    return _types.wrap(value);
  }

  @override
  E elementAt(int index) => this[index];

  @override
  E get first => _available(0) ? this[0] : _source.first;

  @override
  E get last {
    if (_source.isEmpty) {
      _Part.last.read(this, _missing);
      return _source.last;
    }
    return _item(_parts, _Part.last, _source.last);
  }

  @override
  E get single => length == 1 ? first : _source.single;

  @override
  set first(E element) {
    if (_source.isEmpty) throw StateError('No element');
    this[0] = element;
  }

  @override
  set last(E element) {
    if (_source.isEmpty) throw StateError('No element');
    this[_size - 1] = element;
  }

  @override
  void operator []=(int index, E value) => batch(() => _write(index, value));

  void _write(int index, E value) {
    value = _raw(value);
    final before = _source[index];
    _source[index] = value;
    if (identical(before, value)) return;
    _positions.write(index, value);
    if (index == _size - 1) _parts.write(.last, value);
    _itemsChanged();
  }

  void _itemsChanged() {
    _parts.tick(.items);
    _range?.invalidate();
  }

  // The backing list owns its growth, mutability and error semantics. Only
  // an observed traversal needs a copy of an overwritten range to distinguish
  // no-ops. Pure insertions/removals are detectable from the length alone.
  R _edit<R>(
    int start,
    R Function() edit, {
    int? end,
    bool mayReorder = false,
  }) => batch(() {
    final before = _size;
    final outer = _range;
    final range = end == null
        ? null
        : _RangeEdit(_source, start, end, outer, mayReorder);
    if (range != null) {
      if (_parts.observed(.items)) range.capture();
      _range = range;
    }
    try {
      return edit();
    } finally {
      _range = outer;
      // A throwing edit may have committed a prefix.
      final resized = _size != before;
      if (resized || range != null) {
        final until = resized ? max(before, _size) : range!.end;
        _positions.refreshRange(start, until, _source);
        if (resized) _resized();
        if (until >= _size) {
          _parts.write(.last, _source.isEmpty ? _missing : _source.last);
        }
        if (resized || range!.changed) _itemsChanged();
        range?.finish();
      }
    }
  });

  @override
  set length(int value) =>
      _edit(min(value, _size), () => _source.length = value);

  @override
  void add(E value) => _edit(_size, () => _source.add(_raw(value)));

  @override
  void addAll(Iterable<E> iterable) {
    if (iterable is List<E>) {
      _edit(
        _size,
        () => _source.addAll(
          identical(iterable, this) ? _source : iterable.map(_raw<E>),
        ),
      );
      return;
    }
    // An input generator can read a computed between yields.
    batch(() {
      for (final value in iterable) {
        add(value);
      }
    });
  }

  @override
  void insert(int index, E element) =>
      _edit(index, () => _source.insert(index, _raw(element)));

  @override
  void insertAll(int index, Iterable<E> iterable) =>
      _edit(index, () => _source.insertAll(index, iterable.map(_raw<E>)));

  @override
  void clear() => _edit(0, _source.clear);

  @override
  bool remove(Object? element) =>
      _edit(0, () => _source.remove(_key<E>(element)));

  @override
  E removeAt(int index) =>
      _types.wrap(_edit(index, () => _source.removeAt(index)));

  @override
  E removeLast() => _types.wrap(_edit(_size - 1, _source.removeLast));

  @override
  void removeRange(int start, int end) =>
      _edit(start, () => _source.removeRange(start, end));

  @override
  void removeWhere(bool Function(E) test) =>
      _edit(0, () => _source.removeWhere((e) => test(_types.wrap(e))));

  @override
  void retainWhere(bool Function(E) test) =>
      _edit(0, () => _source.retainWhere((e) => test(_types.wrap(e))));

  @override
  void fillRange(int start, int end, [E? fillValue]) => _edit(
    start,
    () => _source.fillRange(start, end, _raw(fillValue)),
    end: end,
  );

  @override
  void setRange(
    int start,
    int end,
    Iterable<E> iterable, [
    int skipCount = 0,
  ]) => _edit(start, () {
    final input = identical(iterable, this)
        ? _source
        : iterable is List<E>
        ? _RawList(iterable)
        : iterable.map(_raw<E>);
    _source.setRange(start, end, input, skipCount);
  }, end: end);

  @override
  void setAll(int index, Iterable<E> iterable) {
    if (iterable is List<E>) {
      setRange(index, index + iterable.length, iterable);
      return;
    }
    batch(() {
      for (final e in iterable) {
        _write(index++, e);
      }
    });
  }

  @override
  void replaceRange(int start, int end, Iterable<E> replacements) => _edit(
    start,
    () => _source.replaceRange(start, end, replacements.map(_raw<E>)),
    end: end,
  );

  void _reorder(void Function() edit) =>
      _edit(0, edit, end: _size, mayReorder: true);

  @override
  void sort([int Function(E, E)? compare]) => _reorder(
    () => _source.sort(
      compare == null
          ? null
          : (a, b) => compare(_types.wrap(a), _types.wrap(b)),
    ),
  );

  @override
  void shuffle([Random? random]) => _reorder(() => _source.shuffle(random));

  @override
  bool contains(Object? element) {
    _iterate();
    return _source.contains(_key<E>(element));
  }

  @override
  int indexOf(E element, [int start = 0]) {
    _iterate();
    return _source.indexOf(_raw(element), start);
  }

  @override
  int lastIndexOf(E element, [int? start]) {
    _iterate();
    return _source.lastIndexOf(_raw(element), start);
  }

  @override
  int indexWhere(bool Function(E) test, [int start = 0]) {
    _iterate();
    return _source.indexWhere((e) => test(_types.wrap(e)), start);
  }

  @override
  int lastIndexWhere(bool Function(E) test, [int? start]) {
    _iterate();
    return _source.lastIndexWhere((e) => test(_types.wrap(e)), start);
  }

  @override
  List<R> cast<R>() => List.castFrom<E, R>(this);

  @override
  List<E> operator +(List<E> other) => [...this, ...other];

  @override
  List<E> sublist(int start, [int? end]) {
    _iterate();
    return _source.getRange(start, end ?? _size).map(_types.wrap<E>).toList();
  }

  @override
  Iterable<E> getRange(int start, int end) {
    // Validate now, but subscribe only when the range is consumed. An
    // unavailable endpoint can become valid after a later insertion.
    if (end > _size) _positions.read(end - 1, _missing);
    RangeError.checkValidRange(start, end, _size);
    return UnmodifiableListView<E>(this).skip(start).take(end - start);
  }

  @override
  Iterable<E> get reversed =>
      _View(this, .items, _source.reversed.map(_types.wrap<E>));

  @override
  Map<int, E> asMap() => _IndexMap(this);

  @override
  String toString() => ListBase.listToString(this);
}

// A native sort can move a pivot, call user code, then restore the original
// order. Only readers of an intermediate state need an extra dependency.
// The ordinary position and traversal nodes can then stay silent on a no-op.
final class _RangeEdit<E>(
  final List<E> _source,
  final int _start,
  final int end,
  final _RangeEdit<E>? _outer,
  final bool _mayReorder,
) {
  this {
    RangeError.checkValidRange(_start, end, _source.length);
  }

  List<E>? _snapshot;
  preset.SignalNode<bool>? _finished;

  void capture() => _snapshot = _source.sublist(_start, end);

  // A reentrant edit has already notified existing readers. The next reader
  // needs a fresh baseline, even if the outer edit restores the old contents.
  void invalidate() {
    _snapshot = null;
    _outer?.invalidate();
  }

  void traverse() {
    // Range copies write each destination once. Any differing contents will
    // still differ at the end, so lazy inputs only need a single final scan.
    // Sort and shuffle can restore an earlier value between callbacks.
    if (_snapshot == null) {
      capture();
    } else if (_mayReorder && changed) {
      intermediate();
    }
    _outer?.traverse();
  }

  bool get changed {
    final before = _snapshot;
    if (before == null) return false;
    for (var i = 0; i < before.length; i++) {
      if (!identical(before[i], _source[_start + i])) return true;
    }
    return false;
  }

  void intermediate() {
    (_finished ??= preset.SignalNode(
      flags: .mutable,
      currentValue: false,
      pendingValue: false,
    )).get();
  }

  void finish() => _finished?.set(true);
}

// The SDK view also checks length on every lookup. A single index already
// captures both changes to that position and its disappearance.
final class _IndexMap<E>(final ReactiveList<E> _list)
    extends UnmodifiableMapView<int, E> {
  this : super(UnmodifiableListView<E>(_list).asMap());

  @override
  E? operator [](Object? key) =>
      key is int && _list._available(key) ? _list[key] : null;
}

// Keep indexed access for setRange so a small copy need not traverse or
// materialize an entire input list.
final class _RawList<E>(super.source) extends UnmodifiableListView<E> {
  @override
  E operator [](int index) => _raw(super[index]);
}
