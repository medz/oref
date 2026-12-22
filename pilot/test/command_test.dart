import 'package:flutter_test/flutter_test.dart';
import 'package:oref/oref.dart';
import 'package:oref_pilot/kit/command.dart';

import 'fake_server.dart';

void main() {
  test('a listener that supersedes a call prevents its request', () async {
    final server = FakeServer<String, String>();
    final shown = Signal('');
    final load = PolicyCommand.latest(
      server.call,
      commit: (_, text) => shown.value = text,
    );
    late Future<Outcome> second;
    void restart() {
      load.running.removeListener(restart);
      second = load('b');
    }

    load.running.addListener(restart);
    expect(await load('a'), Outcome.superseded);
    server.succeed(0, 'B');
    expect(await second, Outcome.committed);
    expect(server.received, ['b']);
    expect(shown.value, 'B');
  });

  test('the queue continues after a failure and keeps its error', () async {
    final server = FakeServer<String, void>();
    final committed = <String>[];
    final send = PolicyCommand.queued(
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
    expect(await calls.wait, [Outcome.failed, Outcome.committed]);
    expect(committed, ['b']);
    expect(send.error.value, 'offline');
  });

  test('a new queued call waits for a cancelled request', () async {
    final server = FakeServer<String, void>();
    final send = PolicyCommand.queued(server.call);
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
      Outcome.superseded,
      Outcome.superseded,
      Outcome.committed,
    ]);
  });

  test('a throwing commit fails its call', () async {
    final save = PolicyCommand.exclusive(
      (String text) async => text,
      commit: (_, _) => throw 'commit',
    );
    expect(await save('a'), Outcome.failed);
    expect((save.running.value, save.error.value), (false, 'commit'));
  });
}
