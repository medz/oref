# Effects and scopes

Use `Computed` for a derived value. Use `Effect` when a change must reach
something outside the model, such as a timer, a subscription or analytics.
The callback runs immediately and again when tracked inputs change.

## Pair setup with its cleanup

This example changes the observed topic without keeping a timer for the
previous topic. Pass the returned effect to the object that controls the
lifetime of the subscription.

```dart
import 'dart:async';

import 'package:oref/oref.dart';

Effect watchTopic(Readable<String> topic, void Function(String) send) {
  return Effect((onCleanup) {
    final key = topic.value.trim();
    if (key.isEmpty) return;
    final timer = Timer(const Duration(milliseconds: 250), () => send(key));
    onCleanup(timer.cancel);
  });
}

Future<void> main() async {
  final topic = Signal('draft');
  final sent = <String>[];
  final done = Completer<void>();
  final watcher = watchTopic(topic, (key) {
    sent.add(key);
    done.complete();
  });
  try {
    topic.value = 'published';
    await done.future;
    assert(sent.single == 'published');
  } finally {
    watcher.dispose();
  }
}
```

Read the input while the callback is running and capture it for later.
Register cleanup before returning. Cleanup runs before the next execution
and on disposal, with multiple registrations in reverse order. Cancelling
a timer only prevents a pending callback. An in-flight request still needs
a [stale result policy](application-state.md).

## Give related effects one owner

```dart
import 'package:oref/oref.dart';

void main() {
  final active = Signal(true);
  final title = Signal('Draft');
  final seen = <String>[];
  final scope = ReactiveScope();

  try {
    scope.run(() {
      Effect((_) {
        if (active.value) {
          Effect((_) => seen.add(title.value));
        }
      });
    });
    active.value = false;
    title.value = 'Published';
    active.value = true;
  } finally {
    scope.dispose();
  }

  title.value = 'Archived';
  assert(seen.join(',') == 'Draft,Published');
}
```

The child stops before its parent runs again. While inactive, the title has
no observer in this scope. For a single conditional read, a single effect
with an `if` is usually enough. Nest when the child has independent resources
or a different set of triggers.

- `scope.run` executes setup once and returns its result. It can be entered
  again until disposal. A stopped scope rejects further entries. If a
  scope stops during setup, code already executing continues and the
  scope drains any additional synchronous children as setup exits.
- Direct reads in `run` can link dependencies to the scope and affect a
  parent subscriber. Use an effect for work that must actually rerun.
- Create the scope at the lifetime boundary. A scope created inside a tracked
  effect belongs to that run. A scope created in `untracked` needs an explicit
  owner. Ownership ends at the first asynchronous suspension.
- Standard `addListener` registrations have their own lifetime. Pair each
  with `removeListener` even if the registration happens inside `scope.run`.
- If setup can throw before returning an effect handle, create a scope first
  and dispose it on the failure path. A callback that throws never installs
  that run's cleanup. Release partially acquired external resources locally.
- Children stop before the parent's cleanup, which runs outside tracking.
  A throwing cleanup can interrupt later cleanup or propagation. Avoid
  disposing a running effect from inside its own callback. For resources
  with asynchronous teardown see [stream cancellation](streams.md).
