# Oref

Oref is a pure Dart library for reactive values and observable async operations.
It uses [alien_signals](https://pub.dev/packages/alien_signals) for tracking
and [listen](https://pub.dev/packages/listen) for `ValueListenable` interoperability.

This checkout contains the **Oref 3 development API**. Use Dart 3.13 or newer
and a path dependency to try it before release.

## An editor that keeps unsaved changes

```dart
import 'package:oref/oref.dart';

class BioEditor(String initial, final Future<void> Function(String) update) {
  final bio = Signal(initial);
  final _saved = Signal(initial);

  late final canSave = Computed(
    () => !save.running.value && bio.value.trim() != _saved.value,
  );

  late final save = command(() async {
    final submitted = bio.value.trim();
    await update(submitted);
    _saved.value = submitted;
  });
}
```

The editor snapshots the submitted text. If the user keeps typing while the
request runs, the newer edit stays in the field and enables the next save.

```dart
final editor = BioEditor('Reader', (text) async => print('Saved $text'));
final view = Effect((_) => print('Save enabled: ${editor.canSave.value}'));

try {
  editor.bio.value = 'Writer';
  await editor.save();
} finally {
  view.dispose();
}
```

## Run the examples

```sh
dart pub get
dart run example/oref_example.dart
dart run example/publish.dart
dart run example/follow.dart
dart run example/search.dart
```

| Business code | What to look for |
| --- | --- |
| [Profile editor](example/oref_example.dart) | Keep a new edit during save and use a native `ValueListenable<bool>` for the button. |
| [Article publishing](example/publish.dart) | Call `editor.publish('123', channel: 'tech')`, handle HTTP 412, refresh and retry on a local server. |
| [Following an author](example/follow.dart) | Share one optimistic change between list and detail, roll back offline and suppress a second tap. |
| [Article search](example/search.dart) | Debounce typing, isolate late results and paginate without duplicate reads. |

The examples run without credentials. Only publishing opens a socket, on a
temporary loopback port. The [example guide](example/README.md) includes the
expected results in Chinese.

## Commands

Wrap an async function once. A command tracks `running` and `error` and returns
the original operation's result or exception to its caller. Use direct calls
for zero, one or two required positional arguments.

```dart
final archive = command((int id) async => 'Archived $id');
await archive(42);
```

For arbitrary signatures, `run` supplies the original typed function, including
its named arguments and defaults.

```dart
final publish = command((String id, {required String channel}) async {
  return '$channel/$id';
});
final path = await publish.run((send) => send('123', channel: 'tech'));
```

The publishing example supplies a typed `call` extension for its recurring
signature. Dart cannot automatically forward arbitrary named parameters.
Oref adds no members to `Function` and uses no code generation.

## Flutter

`Readable<T>` implements `ValueListenable<T>` from `package:listen`. On Flutter
versions that share this interface (verified on Flutter 3.50.3), pass computed
values and command state directly to Flutter widgets.

```dart
ValueListenableBuilder(
  valueListenable: editor.canSave,
  builder: (context, enabled, child) => Text(enabled ? 'Save' : 'Save disabled'),
)
```

The [core guide](doc/guide/reactive-core.md) covers subscriptions, cleanup,
batching, asynchronous boundaries and overlapping calls. See [MIT](LICENSE)
for the license.
