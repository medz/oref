import 'dart:async';
import 'dart:developer' as developer;

import 'package:clock/clock.dart';

import 'effects.dart';
import 'publish.dart';
import 'values.dart';

/// How one [Mutation] call ended.
sealed class const MutationResult<R>();

/// The request succeeded and its commit callback ran.
final class const Committed<R>(final R value) extends MutationResult<R>;

/// The request or commit failed.
final class const Failed(final Object error, final StackTrace stack)
    extends MutationResult<Never>;

/// A newer call or [Mutation.cancel] made this call obsolete.
final class const Superseded() extends MutationResult<Never>;

/// The call did not start, for example because another one was running.
final class const Dropped() extends MutationResult<Never>;

/// One step of a [Mutation] call. The result is null when the call starts.
typedef Activity = ({
  String name,
  Object? arg,
  MutationResult<Object?>? result,
  Duration elapsed,
});

/// Writes an [Activity] to the Logging view of DevTools.
void logActivity(Activity activity) {
  final (:name, :arg, :result, :elapsed) = activity;
  final step = switch (result) {
    null => 'started',
    Committed() => 'committed',
    Failed() => 'failed',
    Superseded() => 'superseded',
    Dropped() => 'dropped',
  };
  final failure = result is Failed ? result : null;
  developer.log(
    '$name(${arg ?? ''}) $step after ${elapsed.inMilliseconds} ms',
    name: 'oref',
    error: failure?.error,
    stackTrace: failure?.stack,
  );
}

enum _Policy() {
  exclusive,
  queued,
  latest,
  autosave,
  parallel,
}

typedef Commit<A, R> = void Function(A arg, R result);

/// An async write with a chosen policy for overlapping calls.
///
/// The body performs the request and `commit` publishes its result. Obsolete
/// calls never reach `commit` and never change [error]. Writes made inside the
/// body bypass this guarantee. A call never throws for a failed request, so a
/// UI event can ignore the returned future.
final class Mutation<A, R>._(
  final _Policy _policy,
  final Future<R> Function(A) _body,
  final Commit<A, R>? _commit,
  final String? _name, [
  final Duration _delay = .zero,
]) {
  /// Calls made while one is running are dropped. Use it for submit and pay.
  factory exclusive(
    Future<R> Function(A) body, {
    Commit<A, R>? commit,
    String? name,
  }) => ._(.exclusive, body, commit, name);

  /// Calls run one at a time in call order. A failure does not stop the queue.
  factory queued(
    Future<R> Function(A) body, {
    Commit<A, R>? commit,
    String? name,
  }) => ._(.queued, body, commit, name);

  /// A new call supersedes the previous one. The server may still receive both
  /// in any order, so use it for previews and not for saved data.
  factory latest(
    Future<R> Function(A) body, {
    Commit<A, R>? commit,
    String? name,
  }) => ._(.latest, body, commit, name);

  /// Waits until calls pause for [delay], then sends only the last one. A
  /// request in flight finishes first, so writes reach the server in order.
  factory autosave(
    Future<R> Function(A) body, {
    Commit<A, R>? commit,
    Duration delay = const Duration(seconds: 1),
    String? name,
  }) => ._(.autosave, body, commit, name, delay);

  /// Every call runs at once. Use it when calls cannot affect each other.
  factory parallel(
    Future<R> Function(A) body, {
    Commit<A, R>? commit,
    String? name,
  }) => ._(.parallel, body, commit, name);

  /// Receives every failure published by a mutation or a query, for example to
  /// send it to a crash reporter. Obsolete failures are not reported.
  static void Function(Object error, StackTrace stack)? onError;

  /// Receives the start and the end of every call, including the requests of
  /// queries. Pass [logActivity] to read them in DevTools.
  static void Function(Activity activity)? onActivity;

  final _running = Signal(false);
  final _error = Signal<Object?>(null);
  int _generation = 0;
  int _calls = 0;
  int _active = 0;
  Future<void>? _tail;

  /// True while a call that can still commit is waiting or running.
  Readable<bool> get running => _running;

  /// The last failure since the most recent accepted call.
  Readable<Object?> get error => _error;

  /// Starts the mutation. Prefer calling it directly, as in `save(text)`.
  Future<MutationResult<R>> run(A arg) =>
      onActivity == null ? _run(arg) : _report(arg);

  Future<MutationResult<R>> _report(A arg) async {
    final watch = clock.stopwatch()..start();
    void report(MutationResult<R>? result) => publish(
      () => untracked(
        () => onActivity?.call((
          name: _name ?? '$runtimeType',
          arg: arg,
          result: result,
          elapsed: watch.elapsed,
        )),
      ),
    );
    // The call takes its place before the callback can make another one.
    final running = _run(arg);
    report(null);
    final result = await running;
    report(result);
    return result;
  }

  Future<MutationResult<R>> _run(A arg) async {
    if (_policy == .exclusive && _active != 0) return const Dropped();
    if (_policy == .latest) _invalidate();
    final generation = _generation;
    final call = ++_calls;
    _active++;

    final done = Completer<void>();
    // Join the queue before listeners can make a nested call.
    var turn = _policy == .queued ? _join(done) : null;
    try {
      _publish(() => _error.value = null);
      if (_policy == .autosave) {
        await Future<void>.delayed(_delay);
        if (generation == _generation && call == _calls) turn = _join(done);
      }
      if (turn != null) await turn;
      if (generation != _generation) return const Superseded();
      if (_policy == .autosave && call != _calls) {
        _active--;
        _publish();
        return const Superseded();
      }

      MutationResult<R> result;
      try {
        result = Committed(await untracked(() => _body(arg)));
      } catch (error, stack) {
        result = Failed(error, stack);
      }
      if (generation != _generation) return const Superseded();
      return _settle(arg, result);
    } finally {
      done.complete();
    }
  }

  /// Makes every outstanding call obsolete. Requests already sent continue.
  void cancel() {
    _invalidate();
    _publish(() => _error.value = null);
  }

  Future<void>? _join(Completer<void> done) {
    final turn = _tail;
    _tail = done.future;
    return turn;
  }

  void _invalidate() {
    _generation++;
    _active = 0;
  }

  MutationResult<R> _settle(A arg, MutationResult<R> result) {
    final generation = _generation;
    var settled = result;
    _active--;
    _publish(() {
      try {
        if (result case Committed(:final value)) _commit?.call(arg, value);
      } catch (error, stack) {
        settled = Failed(error, stack);
      }
      // The commit can start a newer call, which makes this one obsolete.
      if (settled case Failed(:final error, :final stack)
          when generation == _generation) {
        _error.value = error;
        onError?.call(error, stack);
      }
    });
    return settled;
  }

  void _publish([void Function()? change]) => publish(() {
    _running.value = _active != 0;
    change?.call();
  });
}

/// Direct invocation of a mutation without an argument, as in `refresh()`.
extension NullaryMutation<R> on Mutation<void, R> {
  Future<MutationResult<R>> call() => run(null);
}

/// Direct invocation with one argument. Use a record for more, and
/// [Mutation.run] when the argument is nullable.
extension UnaryMutation<A extends Object, R> on Mutation<A, R> {
  Future<MutationResult<R>> call(A arg) => run(arg);
}
