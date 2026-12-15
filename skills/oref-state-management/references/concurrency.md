# Concurrency and errors

A command reports what happened. The model decides which work may start
and which response may change application state.

| Situation | Default policy to consider |
| --- | --- |
| Save a single draft | Disable repeat submission while pending and capture the submitted snapshot |
| Multiple views for one entity | Guard entry on the [shared model](optimistic-updates.md) |
| Replaceable preview or search | Commit only the newest result or isolate each [query](search-and-pagination.md) |
| Independent rows | Give each row a command so progress and errors are scoped to that row |
| Ordered, durable writes | Serialize at the owner and use server-side revision or idempotency checks |

## Understand the two state values

- `running.value` turns true before invocation and stays true until the last
  outstanding call settles. It includes calls started by listeners.
- Starting a call clears `error.value`. Only the most recently **started**
  call can publish its error. An older completion cannot replace that state.
- Each returned future independently completes with its result or exception.
  A successful new call can leave `error.value` null while an older call is
  still running. Use the returned future for per-request handling.
- Command execution starts untracked. Reads in the operation do not subscribe
  an invoking effect. Read the triggering input in the effect itself.

## Guard the write, including invalidation

A listener can synchronously start load B when load A sets `running` to
true. B's command body then runs first. Allocate each ticket at the public
call site, before the command notifies any listeners. Advance the generation
on clear as well as on load.

```dart
import 'dart:async';

import 'package:oref/oref.dart';

final class Preview(final Future<String> Function(String) fetch) {
  int _generation = 0;
  final _text = Signal('');
  Readable<String> get text => _text;
  Readable<bool> get loading => _load.running;
  Readable<Object?> get error => _load.error;

  Future<String> load(String id) => _load(id, ++_generation);

  late final _load = Command((String id, int ticket) async {
    final response = await fetch(id);
    if (ticket == _generation) _text.value = response;
    return response;
  });

  void clear() {
    _generation++;
    _text.value = '';
  }
}

Future<void> main() async {
  final first = Completer<String>();
  final preview = Preview((id) => id == 'a' ? first.future : Future.value('B'));
  late Future<String> latest;
  void loadNext() {
    if (preview.loading.value) latest = preview.load('b');
  }

  preview.loading.addListener(loadNext);
  final old = preview.load('a');
  preview.loading.removeListener(loadNext);
  await latest;
  assert(preview.text.value == 'B');
  assert(preview.loading.value);

  first.complete('A');
  final response = await old;
  assert(response == 'A');
  assert(preview.text.value == 'B');
  assert(!preview.loading.value);
}
```

This guard controls the write to `_text`. It neither cancels network I/O nor
resets the command's aggregate state. If an old spinner or error must disappear
when the user switches queries, make the active query own a separate command.
If the transport supports cancellation, cancel at that boundary too.

## Handle failures at the right layer

Await the operation in an event handler. Handle expected domain failures
there or let them reach an explicit caller. A fire-and-forget operation needs
a deliberate error sink. Use `Future.ignore()` only when another path already
reports the failure and discarding the outcome is intentional.

Observer failures during a command's own state publication go to the current
zone's uncaught-error handler if they escape listener dispatch. They do not
replace the operation's outcome. The zone can still terminate the program.
An outer batch that defers the flush has its own error boundary.
