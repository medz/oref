# Testing and diagnostics

Test the visible business transition that can fail. `FakeRequests` from
`package:oref/testing.dart` lets a test choose the order in which requests
finish. Neither sleeps nor network access are needed.

## Reproduce a race and a cleanup bug

Run the following in a Dart test file with `test` as a dev dependency.

```dart
import 'package:oref/oref.dart';
import 'package:oref/testing.dart';
import 'package:test/test.dart';

final class Search(final Future<String> Function(String) find) extends Store {
  final term = Signal('a');
  late final result = query(() => term.value, find);
}

void main() {
  test('a late answer cannot replace the current one', () async {
    final requests = FakeRequests<String, String>();
    final search = Search(requests.call)..result;
    addTearDown(search.dispose);
    search.term.value = 'b';
    requests.succeed(1, 'B');
    requests.succeed(0, 'A');
    await Future<void>.delayed(.zero);
    expect(requests.received, ['a', 'b']);
    expect(search.result.data, 'B');
  });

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

To test a restart, pass the same `MemoryStorage` to a second store. To test a lost
network, set `Store.online.value` and restore it in `tearDown`.

## Start from the symptom

Set `Mutation.onActivity = logActivity` first. The Logging view of DevTools then
shows every request with its result.

| Symptom | First check |
| --- | --- |
| Changes appear only after another interaction | Look for an unobserved snapshot, a read after `await` or an [inactive branch](computed-values.md). |
| A list changes in memory but the UI stays stale | For a signal, assign a new snapshot. For a [reactive collection](collections.md), edit through the observed view and consume it inside tracking. |
| One action renders intermediate state | [Batch](batching-and-tracking.md) the synchronous writes after validation. |
| An effect fires twice | Check whether a rebuild creates a second owner or an incidental read became a dependency. |
| A listener fires after navigation | Match each registration to a removal and [dispose owned effects](effects-and-scopes.md). |
| A query never loads | It starts when first read. Check that its key is not null. |
| Offline writes never leave | An unknown write [holds back the rest](offline-and-live.md). Mention every queued write in the store's constructor. |
| A failure goes unnoticed | Mutations do not throw. Show `error`, or set `Mutation.onError`. |
| A value flips back after an edit | The edit function toggles or increments. Make it [set a value](application-state.md). |
| A cleared view fills with old data | Load it with a query whose key becomes null. |

For a performance issue, count model recomputations, notifications and
widget builds separately. A computed can evaluate and suppress a notification.
A widget can also rebuild because its parent changed. Measure the specific
interaction again after narrowing the dependency or moving the builder.
