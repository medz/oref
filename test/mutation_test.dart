import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:oref/oref.dart';
import 'package:oref/testing.dart';
import 'package:test/test.dart';

void main() {
  test('a listener that supersedes a call prevents its request', () async {
    final server = FakeRequests<String, String>();
    final shown = Signal('');
    final load = Mutation.latest(
      server.call,
      commit: (_, text) => shown.value = text,
    );
    late Future<MutationResult<String>> second;
    void restart() {
      load.running.removeListener(restart);
      second = load('b');
    }

    load.running.addListener(restart);
    expect(await load('a'), isA<Superseded>());
    server.succeed(0, 'B');
    expect(await second, isA<Committed<Object?>>());
    expect(server.received, ['b']);
    expect(shown.value, 'B');
  });

  test('the queue continues after a failure and keeps its error', () async {
    final server = FakeRequests<String, void>();
    final committed = <String>[];
    final send = Mutation.queued(
      server.call,
      commit: (text, _) => committed.add(text),
    );
    final calls = [send('a'), send('b')];
    await settle();
    expect(server.received, ['a']);
    server.fail(0, 'offline');
    await settle();
    expect(server.received, ['a', 'b']);
    server.succeed(1, null);
    expect(await calls.wait, [isA<Failed>(), isA<Committed<Object?>>()]);
    expect(committed, ['b']);
    expect(send.error.value, 'offline');
  });

  test('a new queued call waits for a cancelled request', () async {
    final server = FakeRequests<String, void>();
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
      isA<Superseded>(),
      isA<Superseded>(),
      isA<Committed<Object?>>(),
    ]);
  });

  test('a throwing commit fails its call', () async {
    final save = Mutation.exclusive(
      (String text) async => text,
      commit: (_, _) => throw 'commit',
    );
    expect(await save('a'), isA<Failed>());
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
    expect(await save('a'), isA<Failed>());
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

  test('autosave sends the last edit after the one in flight', () {
    fakeAsync((async) {
      final server = FakeRequests<String, void>();
      final saved = <String>[];
      final save = Mutation.autosave(
        server.call,
        commit: (text, _) => saved.add(text),
      );
      save('a');
      async.elapse(const Duration(milliseconds: 500));
      save('ab');
      async.elapse(const Duration(seconds: 1));
      expect(server.received, ['ab']);
      save('abc');
      save('abcd');
      async.elapse(const Duration(seconds: 5));
      expect(server.received, ['ab']);
      expect(save.running.value, true);
      server.succeed(0, null);
      async.flushMicrotasks();
      expect(server.received, ['ab', 'abcd']);
      server.succeed(1, null);
      async.flushMicrotasks();
      expect(saved, ['ab', 'abcd']);
      expect(save.running.value, false);
    });
  });

  test('an autosave replaced by a listener still stops running', () {
    fakeAsync((async) {
      final save = Mutation.autosave((String text) async {});
      var nested = false;
      save.running.addListener(() {
        if (nested) return;
        nested = true;
        save('second');
      });
      save('first');
      async.elapse(const Duration(seconds: 2));
      expect(save.running.value, false);
    });
  });

  test(
    'a commit that starts a newer call cannot publish its failure',
    () async {
      late final Mutation<int, int> load;
      late Future<MutationResult<int>> newer;
      load = Mutation.latest(
        (id) async => id,
        commit: (id, _) {
          if (id == 2) return;
          newer = load(2);
          throw StateError('commit');
        },
      );
      expect(await load(1), isA<Failed>());
      expect(load.error.value, null);
      expect(await newer, isA<Committed<int>>());
      expect(load.error.value, null);
    },
  );

  test('activity reports the start and the end of a call', () async {
    final activities = <Activity>[];
    Mutation.onActivity = activities.add;
    addTearDown(() => Mutation.onActivity = null);
    final save = Mutation.exclusive(
      (String text) async => throw StateError(text),
      name: 'save',
    );
    await save('a');
    final [start, end] = activities;
    expect((start.name, start.arg, start.result), ('save', 'a', null));
    expect(end.result, isA<Failed>());
    logActivity(end);
  });

  test('an activity callback adds no dependency to its caller', () {
    final verbose = Signal(false);
    Mutation.onActivity = (_) => verbose.value;
    addTearDown(() => Mutation.onActivity = null);
    final load = Mutation.parallel((int _) async {});
    var runs = 0;
    final effect = Effect((_) {
      runs++;
      load(0);
    });
    verbose.value = true;
    expect(runs, 1);
    effect.dispose();
  });

  test('a call made by an activity callback comes after its cause', () async {
    final sent = <int>[];
    late final Mutation<int, void> save;
    save = Mutation.queued((value) async => sent.add(value));
    Mutation.onActivity = (activity) {
      if (activity.arg == 1 && activity.result == null) save(2);
    };
    addTearDown(() => Mutation.onActivity = null);
    await save(1);
    await Future<void>.delayed(.zero);
    expect(sent, [1, 2]);
  });

  test('a failing activity callback does not change the outcome', () async {
    final failures = <Object>[];
    Mutation.onActivity = (_) => throw StateError('log');
    addTearDown(() => Mutation.onActivity = null);
    await runZonedGuarded(() async {
      final save = Mutation.exclusive((String text) async => text.length);
      expect(await save('ab'), isA<Committed<int>>());
    }, (error, _) => failures.add(error));
    expect(failures, [isStateError, isStateError]);
  });

  test('a mutation without an argument returns its value', () async {
    final load = Mutation.parallel((void _) async => 7);
    final result = await load();
    expect(result, isA<Committed<int>>().having((r) => r.value, 'value', 7));
  });
}

final class _Watcher(Readable<int> source, List<int> seen) extends Store {
  this {
    run(() => Effect((_) => seen.add(source.value)));
  }
}

Future<void> settle() => Future<void>.delayed(.zero);
