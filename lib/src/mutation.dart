import 'dart:async';

import 'effects.dart';
import 'values.dart';

/// How one [Mutation] call ended.
enum MutationOutcome() {
  /// The request succeeded and its commit callback ran.
  committed,

  /// The request or commit failed. See [Mutation.error].
  failed,

  /// A newer call or [Mutation.cancel] made this call obsolete.
  superseded,

  /// An exclusive mutation was already running.
  dropped,
}

enum _Policy() {
  latest,
  exclusive,
  queued,
}

typedef Commit<A, R> = void Function(A arg, R result);

/// Applies an expected result immediately and returns how to undo it.
typedef Optimistic<A> = void Function() Function(A arg);

/// An async write with a chosen policy for overlapping calls.
///
/// The body performs the request and `commit` publishes its result. Obsolete
/// calls never reach `commit` and never change [error]. Writes made inside the
/// body bypass this guarantee.
final class Mutation<A, R>._(
  final _Policy _policy,
  final Future<R> Function(A) _body, {
  final Commit<A, R>? _commit,
  final Optimistic<A>? _optimistic,
}) {
  /// A new call supersedes the previous one.
  factory latest(Future<R> Function(A) body, {required Commit<A, R> commit}) =>
      ._(.latest, body, commit: commit);

  /// Calls made while one is running are dropped. Because calls never overlap,
  /// a failed [optimistic] change can be undone safely.
  factory exclusive(
    Future<R> Function(A) body, {
    Commit<A, R>? commit,
    Optimistic<A>? optimistic,
  }) => ._(.exclusive, body, commit: commit, optimistic: optimistic);

  /// Calls run one at a time in call order. A failure does not stop the queue.
  factory queued(Future<R> Function(A) body, {Commit<A, R>? commit}) =>
      ._(.queued, body, commit: commit);

  /// Receives every failure published by a mutation or a query, for example to
  /// send it to a crash reporter. Obsolete failures are not reported.
  static void Function(Object error, StackTrace stack)? onError;

  final _running = Signal(false);
  final _error = Signal<Object?>(null);
  int _generation = 0;
  int _active = 0;
  Future<void>? _tail;

  /// True while a call that can still commit is waiting or running.
  Readable<bool> get running => _running;

  /// The last failure since the most recent accepted call.
  Readable<Object?> get error => _error;

  /// Never throws for a failed request, so a UI event can ignore the future.
  Future<MutationOutcome> call(A arg) async {
    if (_policy == .exclusive && _active != 0) return .dropped;
    if (_policy == .latest) _invalidate();
    final generation = _generation;
    _active++;

    // Join the queue before listeners can make a nested call.
    final turn = _tail;
    final done = Completer<void>();
    if (_policy == .queued) _tail = done.future;
    try {
      void Function()? undo;
      _publish(() {
        _error.value = null;
        undo = _optimistic?.call(arg);
      });
      if (turn != null) await turn;
      if (generation != _generation) return .superseded;

      void Function() change;
      try {
        final result = await untracked(() => _body(arg));
        change = () => _commit?.call(arg, result);
      } catch (error, stack) {
        change = () {
          undo?.call();
          Error.throwWithStackTrace(error, stack);
        };
      }
      if (generation != _generation) return .superseded;
      return _settle(change);
    } finally {
      done.complete();
    }
  }

  /// Makes every outstanding call obsolete. Requests already sent continue and
  /// an optimistic change stays in place.
  void cancel() {
    _invalidate();
    _publish(() => _error.value = null);
  }

  void _invalidate() {
    _generation++;
    _active = 0;
  }

  MutationOutcome _settle(void Function() change) {
    var outcome = MutationOutcome.committed;
    _active--;
    _publish(() {
      try {
        change();
      } catch (error, stack) {
        outcome = .failed;
        _error.value = error;
        onError?.call(error, stack);
      }
    });
    return outcome;
  }

  // Keep observer failures separate from the operation, as Command does.
  void _publish(void Function() change) {
    try {
      batch(() {
        _running.value = _active != 0;
        change();
      });
    } catch (error, stack) {
      Zone.current.handleUncaughtError(error, stack);
    }
  }
}
