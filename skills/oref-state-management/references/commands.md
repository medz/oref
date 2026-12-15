# Typed async commands

Keep the operation as an ordinary Dart method or an injected function. Store
one `Command` on the model for each operation whose progress and error state
callers share. Import `package:oref/oref.dart` at invocation sites so the call
extensions are in scope.

| Method shape | Invocation |
| --- | --- |
| No arguments | `await editor.save()` |
| One required positional argument | `await editor.open(id)` |
| Two required positional arguments | `await board.move(id, position)` |
| Named, optional or more positional arguments | `await publish.run((send) => send(id, channel: channel))` |
| Repeated business signature | A typed `call` extension on the matching `Command<F>` |

## Preserve argument names and defaults

Use `run` for a one-off signature. It hands the original function to the
callback. Return that invocation's future so the reported lifetime and
result match the actual operation.

```dart
import 'package:oref/oref.dart';

Future<String> send(
  String id, {
  required String channel,
  bool notify = true,
}) async => '$id/$channel/$notify';

Future<int> quote(int quantity, [int cents = 250]) async => quantity * cents;

Future<void> main() async {
  final publish = Command(send);
  final price = Command(quote);
  final String result = await publish.run((fn) => fn('42', channel: 'tech'));
  final int amount = await price.run((fn) => fn(3));
  assert(result == '42/tech/true');
  assert(amount == 750);
}
```

The inferred function type keeps the parameter names, optionality and
return type. Default values belong to the function implementation. Avoid
erasing the type to `Function`, routing through `dynamic` or generating a
class for every operation.

## Make a common signature callable

If a domain uses the same named arguments repeatedly, share an extension
across commands with that signature. Declare each default once on the
public extension. Require it on the inner method so the two cannot drift.

```dart
import 'package:oref/oref.dart';

typedef Publication<R> = Future<R> Function(
  String id, {
  required String channel,
  required bool notify,
});

extension PublishCall<R> on Command<Publication<R>> {
  Future<R> call(String id, {required String channel, bool notify = true}) =>
      run((send) => send(id, channel: channel, notify: notify));
}

final class Editor() {
  late final publish = Command(_publish);

  Future<String> _publish(
    String id, {
    required String channel,
    required bool notify,
  }) async => '$channel/$id/$notify';
}

Future<void> main() async {
  final editor = Editor();
  final Future<String> sent = editor.publish('42', channel: 'tech');
  assert(editor.publish.running.value);
  final result = await sent;
  assert(result == 'tech/42/true');
  assert(!editor.publish.running.value);
}
```

A typedef is a structural alias. Extensions over identical signatures can
compete when both are imported. Scope the extension to the feature, give
it an explicit name for disambiguation, or use `run` at the call site.

## Integrate with callbacks

Pass `editor.save.call` where a function tear-off is required and the host
already handles failure. For callbacks that discard futures, await the
command inside a handler and decide how to surface failure. Binding
`error.value` in a view does not consume the exception from the future.
See [concurrency and errors](concurrency.md) for overlapping calls.
