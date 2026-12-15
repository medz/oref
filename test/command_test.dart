import 'dart:async';

import 'package:listen/listen.dart';
import 'package:oref/oref.dart';
import 'package:test/test.dart';

void main() {
  test(
    'direct calls and arbitrary signatures preserve typed results and defaults',
    () async {
      final increment = Command((int n) async => n + 1);
      final move = Command((String id, int to) async => (id, to));
      final send = Command(
        (String id, {required String channel, bool notify = true}) async =>
            (id: id, channel: channel, notify: notify),
      );
      final int count = await increment(3);
      final (String, int) entry = await move('a', count);
      final result = await send.run((f) => f(entry.$1, channel: 'tech'));
      expect(result, (id: 'a', channel: 'tech', notify: true));
      expect(entry.$2, 4);
    },
  );

  test(
    'a synchronous failure settles atomically and retry clears the same error',
    () async {
      final failure = StateError('conflict');
      var attempts = 0;
      final save = Command(() {
        if (attempts++ == 0) throw failure;
        return Future.value(7);
      });
      final states = <(bool, Object?)>[];
      final effect = Effect(
        (_) => states.add((save.running.value, save.error.value)),
      );
      await expectLater(save(), throwsA(same(failure)));
      expect(await save(), 7);
      expect(states, [
        (false, null),
        (true, null),
        (false, failure),
        (true, null),
        (false, null),
      ]);
      effect.dispose();
    },
  );

  test(
    'throwing observers cannot prevent a call or replace its outcome',
    () async {
      final start = StateError('start');
      final finish = StateError('finish');
      final failure = StateError('request');
      final load = Command((bool fail) async {
        if (fail) throw failure;
        return 7;
      });
      void observe() => throw load.running.value ? start : finish;
      load.running.addListener(observe);
      addTearDown(() => load.running.removeListener(observe));
      final outcomes = <Object>[];
      final reported = <Object>[];
      await runZonedGuarded(() async {
        for (final fail in [false, true]) {
          try {
            outcomes.add(await load(fail));
          } catch (error) {
            outcomes.add(error);
          }
        }
      }, (error, _) => reported.add(error));

      expect(outcomes, [7, failure]);
      expect(reported, [start, finish, start, finish]);
      expect(load.error.value, same(failure));
      expect(load.running.value, isFalse);
    },
  );

  test(
    'overlapping requests keep their own futures and only the newest error',
    () async {
      final a = Completer<int>(), b = Completer<int>();
      final older = Exception('first');
      final newer = Exception('second');
      final load = Command((Completer<int> request) => request.future);
      final ValueListenable<bool> running = load.running;
      final transitions = <bool>[];
      void record() => transitions.add(running.value);
      running.addListener(record);
      final first = expectLater(load(a), throwsA(same(older)));
      final second = expectLater(load(b), throwsA(same(newer)));
      b.completeError(newer);
      await second;
      expect(running.value, isTrue);
      expect(load.error.value, same(newer));
      a.completeError(older);
      await first;
      expect(load.error.value, same(newer));
      expect(transitions, [true, false]);
      running.removeListener(record);
    },
  );

  test(
    'a running listener can start a second call without an idle pulse',
    () async {
      final gate = Completer<void>();
      final save = Command((Future<void> task) => task);
      late Future<void> nested;
      final transitions = <bool>[];
      void onStart() {
        transitions.add(save.running.value);
        if (save.running.value) nested = save(gate.future);
      }

      save.running.addListener(onStart);
      await save(Future.value());
      expect(save.running.value, isTrue);
      gate.complete();
      await nested;
      expect(transitions, [true, false]);
      save.running.removeListener(onStart);
    },
  );

  test('a command body does not subscribe the invoking effect', () async {
    final token = Signal(1);
    final read = Command(() async => token.value);
    final calls = <Future<int>>[];
    final effect = Effect((_) => calls.add(read()));
    token.value++;
    expect(await Future.wait(calls), [1]);
    effect.dispose();
  });
}
