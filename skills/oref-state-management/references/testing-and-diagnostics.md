# Testing and diagnostics

Test the visible business transition that can fail. Use `Completer` to
choose the order in which requests finish. Capture the state before and
after each completion. Neither sleeps nor network access are needed.

## Reproduce a race and a cleanup bug

Run the following in a Dart test file with `test` as a dev dependency.
Attach an error expectation before completing a future with an error.

```dart
import 'dart:async';

import 'package:oref/oref.dart';
import 'package:test/test.dart';

void main() {
  test(
    'an old failure reaches its caller without replacing a newer success',
    () async {
      final first = Completer<int>();
      final second = Completer<int>();
      final load = Command((int id) => id == 1 ? first.future : second.future);

      final failure = StateError('Old request');
      final old = expectLater(load(1), throwsA(same(failure)));
      final recent = load(2);
      second.complete(20);
      expect(await recent, 20);
      expect(load.running.value, isTrue);

      first.completeError(failure);
      await old;
      expect(load.running.value, isFalse);
      expect(load.error.value, isNull);
    },
  );

  test('switching rooms releases the old subscription and leaving releases the last', () {
    final room = Signal('news');
    final events = <String>[];
    final watcher = Effect((onCleanup) {
      final id = room.value;
      events.add('join $id');
      onCleanup(() => events.add('leave $id'));
    });
    room.value = 'sports';
    watcher.dispose();
    room.value = 'travel';
    expect(events, ['join news', 'leave news', 'join sports', 'leave sports']);
  });
}
```

## Start from the symptom

| Symptom | First check |
| --- | --- |
| Changes appear only after another interaction | Look for an unobserved snapshot, a read after `await` or an [inactive branch](computed-values.md). |
| A list changes in memory but the UI stays stale | For a signal, assign a new snapshot. For a [reactive collection](collections.md), edit through the observed view and consume it inside tracking. |
| One action renders intermediate state | [Batch](batching-and-tracking.md) the synchronous writes after validation. |
| An effect fires twice | Check whether a rebuild creates a second owner or an incidental read became a dependency. |
| A listener fires after navigation | Match each registration to a removal and [dispose owned effects](effects-and-scopes.md). |
| A spinner persists after a successful request | Check for an older outstanding call on the same [command](concurrency.md). |
| The view shows the right error but the zone still reports it | Await the returned future and catch the expected failure in the event handler. |
| A named argument disappears at a call site | Check imports and the inferred function type. Try [typed forwarding](commands.md). |
| A cleared view fills with old data | Invalidate pending work on clear or isolate results [per query](search-and-pagination.md). |

For a performance issue, count model recomputations, notifications and
widget builds separately. A computed can evaluate and suppress a notification.
A widget can also rebuild because its parent changed. Measure the specific
interaction again after narrowing the dependency or moving the builder.
