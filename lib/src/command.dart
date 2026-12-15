import 'dart:async' show Zone;

import 'effects.dart';
import 'values.dart';

/// An asynchronous operation with its original signature and observable state.
///
/// Keep one command per operation, for example `final save = Command(api.save)`.
/// Functions returning a Future with zero, one or two required positional
/// parameters can be called directly. See [run] for named arguments.
/// Calls may overlap. Each caller keeps its own result and exceptions.
final class Command<F extends Function>(final F _body) {
  final _running = Signal(false);
  final _error = Signal<Object?>(null);
  int _active = 0;
  int _latest = 0;

  /// True from the first start until the last outstanding call settles.
  Readable<bool> get running => _running;

  /// The failure of the most recently started call, cleared on the next start.
  /// Older completions cannot overwrite this value.
  Readable<Object?> get error => _error;

  /// Runs a typed invocation, for example
  /// `await publish.run((send) => send(id, channel: 'tech'))`.
  ///
  /// This is also the forwarding point for application-specific call
  /// extensions. Synchronous reads by the operation are untracked.
  Future<R> run<R>(Future<R> Function(F body) invoke) async {
    final invocation = ++_latest;
    _active++;
    _publishState(invocation);
    Object? failure;
    try {
      return await untracked(() => invoke(_body));
    } catch (error) {
      failure = error;
      rethrow;
    } finally {
      _active--;
      _publishState(invocation, failure);
    }
  }

  // A failing observer must neither prevent the call nor replace its outcome.
  void _publishState(int invocation, [Object? failure]) {
    try {
      batch(() {
        if (invocation == _latest) _error.value = failure;
        _running.value = _active != 0;
      });
    } catch (error, stack) {
      Zone.current.handleUncaughtError(error, stack);
    }
  }
}

/// Direct invocation for a parameterless asynchronous operation.
extension NullaryCommand<R> on Command<Future<R> Function()> {
  Future<R> call() => run((body) => body());
}

/// Direct invocation with one positional argument, including a request model.
extension UnaryCommand<A, R> on Command<Future<R> Function(A)> {
  Future<R> call(A arg) => run((body) => body(arg));
}

/// Direct invocation with two positional arguments.
extension BinaryCommand<A, B, R> on Command<Future<R> Function(A, B)> {
  Future<R> call(A first, B second) => run((body) => body(first, second));
}
