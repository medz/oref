import 'package:alien_signals/alien_signals.dart' as alien;
import 'package:alien_signals/preset.dart' as preset;
import 'package:alien_signals/system.dart' show ReactiveFlags, ReactiveNode;

/// Registers cleanup during the synchronous part of one [Effect] run.
typedef OnCleanup = void Function(void Function() cleanup);

mixin _Disposable {
  bool _disposing = false;

  void _stop();

  /// Stops the upstream handle. A cleanup may call this handle recursively.
  void dispose() {
    if (_disposing) return;
    _disposing = true;
    try {
      _stop();
    } finally {
      _disposing = false;
    }
  }
}

/// Runs immediately and again when synchronous dependencies change.
///
/// Cleanups run in reverse order before a rerun and on disposal. Exceptions
/// propagate. A throwing callback never installs that run's cleanup. Use a
/// [ReactiveScope] when setup may fail before the constructor returns a handle.
final class Effect with _Disposable {
  Effect(void Function(OnCleanup onCleanup) callback) {
    _effect = alien.effect(() {
      List<void Function()>? cleanups;
      var open = true;
      void register(void Function() cleanup) {
        if (!open) {
          throw StateError('Register cleanup during the effect callback.');
        }
        (cleanups ??= []).add(cleanup);
      }

      try {
        callback(register);
      } finally {
        open = false;
      }

      final stack = cleanups;
      if (stack == null) return null;
      if (stack.length == 1) return stack.first;
      return () {
        for (final cleanup in stack.reversed) {
          cleanup();
        }
      };
    });
  }

  late final alien.Effect _effect;

  @override
  void _stop() => _effect();
}

/// Groups effects and nested scopes created synchronously in [run].
///
/// The upstream scope belongs to the subscriber active at construction.
/// It can be entered repeatedly, but does not itself rerun on changes.
final class ReactiveScope with _Disposable {
  ReactiveScope() {
    _scope = alien.effectScope(() => _node = preset.getActiveSub()!);
  }

  late final alien.EffectScope _scope;
  late final ReactiveNode _node;

  // A stopped scope can acquire child flags while a callback is unwinding.
  // Only the upstream mutable bit identifies a live scope.
  bool get _stopped => (_node.flags & ReactiveFlags.mutable) == .none;

  /// Executes [setup] once. If it throws, the scope still owns its children.
  /// Work after an await is outside the scope.
  R run<R>(R Function() setup) {
    if (_stopped) throw StateError('Cannot enter a disposed scope.');
    final previous = preset.setActiveSub(_node);
    try {
      return setup();
    } finally {
      preset.setActiveSub(previous);
      // Disposal cannot abort user code. Drain any children created after a
      // synchronous parent rerun or explicit disposal inside setup.
      if (_stopped) dispose();
    }
  }

  @override
  void _stop() => _scope();
}

/// Defers notifications until the outer synchronous batch exits. Writes
/// are visible immediately and are kept even when [body] throws.
R batch<R>(R Function() body) {
  alien.startBatch();
  try {
    return body();
  } finally {
    alien.endBatch();
  }
}

/// Disables the caller's tracking and child ownership until [body] returns.
/// Any effects created here need their own disposal handle.
R untracked<R>(R Function() body) {
  final previous = preset.setActiveSub(null);
  try {
    return body();
  } finally {
    preset.setActiveSub(previous);
  }
}
