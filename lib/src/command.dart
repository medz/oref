import 'effects.dart';
import 'values.dart';

/// Preserves the signature of [body] and gives it observable execution state.
///
/// Keep one command per operation, for example `final save = command(api.save)`.
/// Functions returning a Future with zero, one or two required positional
/// parameters can be called directly. See [Command.run] for named arguments.
Command<F> command<F extends Function>(F body) => Command._(body);

/// A typed operation. Each invocation keeps its own result and exceptions.
/// Calls may overlap. No requests are retried, dropped or cancelled.
final class Command<F extends Function> {
  Command._(this._body);

  final F _body;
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
    Object? failure;
    try {
      batch(() {
        _error.value = null;
        _running.value = true;
      });
      return await untracked(() => invoke(_body));
    } catch (error) {
      failure = error;
      rethrow;
    } finally {
      _active--;
      batch(() {
        if (invocation == _latest) _error.value = failure;
        if (_active == 0) _running.value = false;
      });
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
