import 'dart:async';

/// A server that completes requests only when a test tells it to.
final class FakeServer<A, R>() {
  final requests = <(A, Completer<R>)>[];

  List<A> get received => [for (final (arg, _) in requests) arg];

  Future<R> call(A arg) {
    final response = Completer<R>();
    requests.add((arg, response));
    return response.future;
  }

  void succeed(int index, R value) => requests[index].$2.complete(value);
  void fail(int index) => requests[index].$2.completeError('offline');
}

Future<void> settle() => Future<void>.delayed(.zero);
