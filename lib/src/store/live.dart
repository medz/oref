part of '../store.dart';

/// A change to an object that the server announced.
sealed class const Change<K, V>();

/// A new object. The lists of its collection reload to place it.
final class const Added<K, V>(final V entity) extends Change<K, V>;

/// The current copy of an object. Pending edits stay on top of it.
final class const Changed<K, V>(final V entity) extends Change<K, V>;

/// An object that no longer exists. It leaves every list at once.
final class const Removed<K, V>(final K id) extends Change<K, V>;

/// A subscription that follows a reactive key and reconnects after a break.
///
/// A break is an error, a closed stream or [Store.online] turning false. The
/// collection reloads after each one and on a return to an earlier key, because
/// changes may have been missed.
final class Live<Q extends Object, E>._(
  final Q? Function() _key,
  final Stream<E> Function(Q key) _connect,
  final void Function(E change) _onChange,
  final void Function() _onReconnect,
) {
  this {
    Effect((onCleanup) {
      final key = _current.value;
      if (key == null || !Store.online.value) return;
      onCleanup(_close);
      untracked(() => _open(key));
    });
  }

  late final _current = _distinct(_key);
  final _error = Signal<Object?>(null);
  StreamSubscription<E>? _events;
  Timer? _retry;
  final _opened = <Q>{};
  int _failures = 0;
  int _closed = 0;

  /// The reason for the current break, or null while changes can arrive.
  Object? get error => _error.value;

  void _open(Q key) {
    final missedChanges = !_opened.add(key);
    final closed = _closed;
    final Stream<E> changes;
    try {
      changes = _connect(key);
    } catch (error) {
      if (closed == _closed) _reopen(key, error);
      return;
    }
    // Connecting or an observer of the error can close this.
    if (closed != _closed) return;
    publish(() => _error.value = null);
    if (closed != _closed) return;
    _events = changes.listen(
      (change) {
        _failures = 0;
        _onChange(change);
      },
      onError: (Object error) => _reopen(key, error),
      onDone: () => _reopen(key, StateError('The stream closed.')),
      cancelOnError: true,
    );
    // Queries follow the key first, so their kept data shows during the reload.
    if (missedChanges) scheduleMicrotask(_onReconnect);
  }

  void _reopen(Q key, Object error) {
    // An observer of the error can close this, which must stop the timer too.
    _retry = Timer(_backoff(_failures++), () => _open(key));
    _error.value = error;
  }

  void _close() {
    _closed++;
    _retry?.cancel();
    _events?.cancel();
    _failures = 0;
    _error.value = null;
  }
}

// Equal keys share one identity, so only a real change starts again.
Computed<K?> _distinct<K>(K? Function() key) => .withPrevious((previous) {
  final next = key();
  return next == previous ? previous : next;
});

/// Waits 1, 2, 4 and up to 32 seconds.
Duration _backoff(int failures) =>
    Duration(seconds: 1 << (failures < 5 ? failures : 5));
