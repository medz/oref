import 'dart:async';

import 'package:oref/oref.dart';
import 'package:test/test.dart';

void main() {
  test('a listener that supersedes a call prevents its request', () async {
    final server = FakeServer<String, String>();
    final shown = Signal('');
    final load = Mutation.latest(
      server.call,
      commit: (_, text) => shown.value = text,
    );
    late Future<MutationOutcome> second;
    void restart() {
      load.running.removeListener(restart);
      second = load('b');
    }

    load.running.addListener(restart);
    expect(await load('a'), MutationOutcome.superseded);
    server.succeed(0, 'B');
    expect(await second, MutationOutcome.committed);
    expect(server.received, ['b']);
    expect(shown.value, 'B');
  });

  test('the queue continues after a failure and keeps its error', () async {
    final server = FakeServer<String, void>();
    final committed = <String>[];
    final send = Mutation.queued(
      server.call,
      commit: (text, _) => committed.add(text),
    );
    final calls = [send('a'), send('b')];
    await settle();
    expect(server.received, ['a']);
    server.fail(0);
    await settle();
    expect(server.received, ['a', 'b']);
    server.succeed(1, null);
    expect(await calls.wait, [
      MutationOutcome.failed,
      MutationOutcome.committed,
    ]);
    expect(committed, ['b']);
    expect(send.error.value, 'offline');
  });

  test('a new queued call waits for a cancelled request', () async {
    final server = FakeServer<String, void>();
    final send = Mutation.queued(server.call);
    final calls = [send('a'), send('b')];
    send.cancel();
    expect(send.running.value, false);
    calls.add(send('c'));
    await settle();
    expect(server.received, ['a']);
    server.succeed(0, null);
    await settle();
    expect(server.received, ['a', 'c']);
    server.succeed(1, null);
    expect(await calls.wait, [
      MutationOutcome.superseded,
      MutationOutcome.superseded,
      MutationOutcome.committed,
    ]);
  });

  test('a throwing commit fails its call', () async {
    final save = Mutation.exclusive(
      (String text) async => text,
      commit: (_, _) => throw 'commit',
    );
    expect(await save('a'), MutationOutcome.failed);
    expect((save.running.value, save.error.value), (false, 'commit'));
  });

  test('a current failure is reported with its stack', () async {
    final origin = StackTrace.current;
    final reports = <(Object, String)>[];
    Mutation.onError = (error, stack) => reports.add((error, '$stack'));
    addTearDown(() => Mutation.onError = null);
    final save = Mutation.exclusive(
      (String _) async => Error.throwWithStackTrace('offline', origin),
    );
    expect(await save('a'), MutationOutcome.failed);
    expect(reports, [('offline', '$origin')]);
  });

  test('a store created inside an effect outlives its rerun', () {
    final source = Signal(0);
    final seen = <int>[];
    late final store = _Watcher(source, seen);
    final trigger = Signal(0);
    final outer = Effect((_) {
      trigger.value;
      store;
    });
    trigger.value++;
    source.value = 1;
    store.dispose();
    source.value = 2;
    outer.dispose();
    expect(seen, [0, 1]);
  });
}

final class _Watcher(Readable<int> source, List<int> seen) extends Store {
  this {
    run(() => Effect((_) => seen.add(source.value)));
  }
}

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
