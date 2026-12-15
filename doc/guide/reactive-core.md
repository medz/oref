# The Oref 3 core

Import `package:oref/oref.dart` from a Dart package. The runtime depends on
[alien_signals](https://pub.dev/packages/alien_signals) and
[listen](https://pub.dev/packages/listen). All Flutter code lives in consumers.

## Values and dependencies

```dart
final quantity = Signal(1);
final unitPrice = Signal(2500);
final total = Computed(() => quantity.value * unitPrice.value);
final freeShipping = Computed(() => total.value >= 9900);

batch(() {
  quantity.value = 4;
  unitPrice.value = 2600;
});
print(total.value); // 10400
```

- Use `Signal<T>` for mutable input. Expose a `Readable<T>` getter to give
  callers a read-only interface to the same object.
- Use `Computed<T>` for shared derived state. It is lazy, tracks the reads on
  the current branch and caches the result. Keep its callback free of side effects.
- Both types delegate comparisons to upstream identity checks. Assign a new
  list or map to publish a change. Mutating and reassigning the same object is silent.
- `Computed.withPrevious` supplies the last successful value. A null value and
  the initial absence of a result are indistinguishable. A thrown computation
  is cached with its stack until a dependency changes.

A batch flushes observers when the outer synchronous callback exits, including
on errors. Reads inside the batch see current writes. There is no rollback.
Use `untracked(() => total.value)` to read without subscribing the caller.
It also detaches effects and scopes created inside that callback from the caller.

## Standard listeners

`Readable<T>` implements `ValueListenable<T>`. Adding a listener establishes
a baseline without calling the listener. The first registration creates one
detached upstream observer. All registrations share it until the last removal.
An observed computed can run when dependencies change to determine whether its
result changed. A stable result avoids a listener callback.

```dart
void render() => print(freeShipping.value);
freeShipping.addListener(render);
try {
  render();
  quantity.value = 1;
} finally {
  freeShipping.removeListener(render);
}
```

Duplicate registrations require matching removals. Dispatch skips callbacks
removed before their turn. It finishes tracking the source before running
listeners so a nested write can notify earlier listeners again. Avoid creating
feedback loops. Listener reads do not add dependencies to this observer.
Listener exceptions go to `Listenable.onError`. The default Dart handler rethrows.

An error cached by a computed remains available through its getter. The observer
stays subscribed across failures so listeners can read the error and observe
recovery. Read a plain external `ValueNotifier` using its own listener protocol.
Reading its getter alone in an Oref computation cannot register a dependency.

## Effects and ownership

```dart
final scope = ReactiveScope();
try {
  scope.run(() {
    Effect((onCleanup) {
      final snapshot = total.value;
      print('Watching $snapshot');
      onCleanup(() => print('Finished $snapshot'));
    });
  });
  quantity.value++;
} finally {
  scope.dispose();
}
```

An effect executes synchronously on creation. It reruns on dependency changes.
The scope owns effects and nested scopes created synchronously inside `run`.
A scope can be entered repeatedly until it stops. Direct reads inside `run`
belong to that scope and can affect its parent. A scope created in an effect
stops before the parent reruns. When a scope stops during its own setup, Oref
drains children created by the rest of that synchronous callback on exit.

Register cleanup synchronously. Oref combines registrations into the upstream
cleanup slot in reverse order. Upstream stops children first and runs cleanup
outside tracking. A throwing callback never installs its cleanup. A throwing
cleanup may interrupt subsequent cleanup or propagation. Initial setup failures
can leave a live subscriber without a returned handle. Use a scope and a
`finally` block around fallible setup. Avoid disposing an effect during its own
callback, as the current run's cleanup is only installed after it returns.

Tracking, cleanup registration, batching and scoped ownership end when the
synchronous callback returns. Only the synchronous prefix of an async function
is inside these boundaries. Arrange cancellation or ownership of later work
explicitly. See [search](../../example/dart/lib/search.dart) for timer cleanup and
per-query result isolation.

## Commands and concurrency

`Command(fn)` stores the typed function on an object with two read-only signals.
Keep that object on the business model so every caller observes the same state.

- `running.value` becomes true before the body runs. It remains true until all
  calls have settled, including calls started by listeners.
- `error.value` clears when a call starts. Only the newest invocation may set it.
  Each caller still receives its own result or exception through a Future.
- Listener failures go to `Listenable.onError` as usual. If an observer error
  escapes while the command flushes its state updates, Oref reports it to
  the current zone's uncaught error handler. The command keeps its own
  outcome, but an unhandled error can still terminate a Dart program.
  An outer `batch` that defers the flush retains its normal error behavior.
- The invocation runs untracked. Oref leaves request cancellation, writes to
  application state, and duplicate-tap policy to the business model.
- `run((fn) => fn(...))` works with named, optional and positional parameters.
  The callback should return the actual operation's Future. Direct call extensions
  cover zero, one and two required positional arguments. Pass `commandObject.call`
  when a function tear-off is required for one of these extensions.

A named signature can have an application-specific extension on
`Command<ThatSignature>`. Keep the extension in scope at the call site.
Default values are absent from Dart function types, so declare the default
once on the public extension and require the value in the inner function.
[Article publishing](../../example/dart/lib/publish.dart) demonstrates this pattern.

The [profile editor](../../example/dart/lib/profile.dart) disables saving while busy.
[Following](../../example/dart/lib/follow.dart) checks for a pending write before acting.
[Search](../../example/dart/lib/search.dart) gives each query its own cursor and command.
