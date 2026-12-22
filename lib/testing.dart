/// Test doubles for code that uses Oref.
library;

import 'dart:async';

import 'src/storage.dart';

/// A request function whose calls finish only when a test says so.
///
/// Pass it where the app expects its API, for example
/// `ArticleStore(search: requests.call)`. Pump or await once after completing a
/// call, so that its result reaches the state.
final class FakeRequests<A, R>() {
  final _calls = <(A, Completer<R>)>[];

  /// The argument of every call, in order.
  List<A> get received => [for (final (arg, _) in _calls) arg];

  Future<R> call(A arg) {
    final response = Completer<R>();
    _calls.add((arg, response));
    return response.future;
  }

  void succeed(int index, R value) => _calls[index].$2.complete(value);

  void fail(int index, Object error) => _calls[index].$2.completeError(error);
}

/// A [Storage] that lives in memory. Pass the same one to a second store to
/// test a restart of the app.
final class MemoryStorage([Map<String, String> values = const {}])
    implements Storage {
  final values = {...values};

  @override
  String? read(String key) => values[key];

  @override
  void write(String key, String value) => values[key] = value;
}
