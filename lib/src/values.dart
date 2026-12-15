import 'package:alien_signals/alien_signals.dart' as alien;
import 'package:alien_signals/preset.dart' as preset;
import 'package:alien_signals/system.dart' show ReactiveFlags;
import 'package:listen/listen.dart';

import 'effects.dart' show untracked;

/// A value that participates in Oref tracking and the [ValueListenable] protocol.
///
/// Adding a listener observes subsequent changes. Read [value] for the initial
/// snapshot. Remove each registration when its consumer goes away.
abstract interface class Readable<T> implements ValueListenable<T> {
  @override
  T get value;
}

/// A writable value. Assign a new object to publish a collection change.
/// Both signals and computed values use [identical] for change detection.
sealed class Signal<T> implements Readable<T> {
  factory Signal(T value) = _Signal<T>;

  set value(T next);
}

/// A lazy, cached derivation of the values read synchronously by [compute].
///
/// Keep the computation free of side effects. A thrown error is cached until
/// a dependency changes. An active listener keeps the derivation observed.
sealed class Computed<T> implements Readable<T> {
  factory Computed(T Function() compute) => _Computed<T>((_) => compute());

  /// Supplies the last successful result, or null before the first success.
  factory Computed.withPrevious(T Function(T? previous) compute) = _Computed<T>;
}

// Each public value is a single upstream node. Keep graph operations private.
final class _Signal<T> extends preset.SignalNode<T>
    with _Observable<T>
    implements Signal<T> {
  _Signal(T initial)
    : super(flags: .mutable, currentValue: initial, pendingValue: initial);

  @override
  set value(T next) => set(next);
}

final class _Computed<T> extends preset.ComputedNode<T>
    with _Observable<T>
    implements Computed<T> {
  _Computed(T Function(T?) compute) : super(flags: .none, getter: compute);
}

mixin _Observable<T> implements Readable<T> {
  _Listeners? _listeners;

  T get();

  @override
  T get value => get();

  @override
  void addListener(VoidCallback listener) {
    (_listeners ??= _Listeners(this)).add(listener);
  }

  @override
  void removeListener(VoidCallback listener) {
    final listeners = _listeners;
    if (listeners != null && listeners.remove(listener)) {
      _listeners = null;
      listeners.stop();
    }
  }
}

/// One detached upstream effect per externally observed value. An outer
/// effect must neither own this subscription nor track reads by its listeners.
final class _Listeners {
  _Listeners(Readable<Object?> source) {
    stop = untracked(
      () => alien.effect(() {
        try {
          source.value;
        } on Object {
          // A computed links this effect before rethrowing its cached failure.
          // The listener can read that error and observe a subsequent recovery.
        }
        // The initial run precedes registration of the first listener.
        if (_callbacks.isEmpty) return;
        // Tracking is finished for this single-source observer. Allow a
        // listener's nested write to reach it through the upstream queue.
        // Otherwise it looks like an effect mutating its own dependency.
        preset.getActiveSub()!.flags &= ~ReactiveFlags.recursedCheck;
        untracked(_dispatch);
      }),
    );
  }

  late final alien.Effect stop;
  final _callbacks = <VoidCallback?>[];
  int _depth = 0;
  int _removed = 0;

  void add(VoidCallback listener) => _callbacks.add(listener);

  // Preserve duplicate registrations and stable indices during nested calls.
  bool remove(VoidCallback listener) {
    final index = _callbacks.indexOf(listener);
    if (index < 0) return false;
    if (_depth == 0) {
      _callbacks.removeAt(index);
    } else {
      _callbacks[index] = null;
      _removed++;
    }
    return _callbacks.length == _removed;
  }

  void _dispatch() {
    _depth++;
    try {
      final end = _callbacks.length;
      for (var i = 0; i < end; i++) {
        try {
          _callbacks[i]?.call();
        } catch (error, stack) {
          Listenable.onError(error, stack, ErrorContext.listener);
        }
      }
    } finally {
      // The default Dart error handler can throw. Always finish removal.
      if (--_depth == 0 && _removed != 0) {
        _callbacks.removeWhere((listener) => listener == null);
        _removed = 0;
      }
    }
  }
}
