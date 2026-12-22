# Flutter

Use a Flutter SDK whose `ValueListenableBuilder` accepts the shared
`package:listen` type. Flutter 3.50 or later is the baseline for this
example. It uses `material_ui` 1.1 for Material widgets. Keep the app's
existing imports when they already expose the required widgets.

## Prefer the Flutter package when it is available

If the project depends on `oref_flutter`, import only that package. It exports
Oref as well.

| Need | Widget |
| --- | --- |
| State for one place in the tree | `Local(create: ..., builder: ...)` |
| A store for a subtree | `StoreProvider(create: ..., child: ...)` |
| Get that store | `context.store<CartStore>()` |
| Rebuild when a value changes | `Watch((context) => ...)` |

```dart
import 'package:flutter/widgets.dart';
import 'package:oref_flutter/oref_flutter.dart';

class const Counter({super.key}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) => Local(
    create: () => Signal(0),
    builder: (context, count) => GestureDetector(
      onTap: () => count.value++,
      child: Text('${count.value}'),
    ),
  );
}
```

`context.store` does not subscribe. Read the store's values inside `Watch` or
`Local`. A nested builder, such as the one of `ListView.builder`, runs later
and needs its own `Watch`. The rest of this guide uses only the core package.

## Bind one region to a command

Create the model once above the button. Pass the existing command from the
model, for example `SaveButton(editor.save)`. Only the button needs to
observe progress in this version.

```dart
import 'package:material_ui/material_ui.dart';
import 'package:oref/oref.dart';

final class SaveFailed() implements Exception;

class SaveButton(final Command<Future<void> Function()> save, {super.key})
    extends StatelessWidget {
  Future<void> _submit(BuildContext context) async {
    if (save.running.value) return;
    try {
      await save();
    } catch (error, stack) {
      if (error is! SaveFailed) {
        FlutterError.reportError(
          FlutterErrorDetails(exception: error, stack: stack),
        );
      }
      if (!context.mounted) return;
      const retry = SnackBar(content: Text('Save failed. Try again.'));
      ScaffoldMessenger.of(context).showSnackBar(retry);
    }
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: save.running,
    child: const Text('Save changes'),
    builder: (context, busy, label) => FilledButton(
      onPressed: busy ? null : () => _submit(context),
      child: busy ? const Text('Saving…') : label,
    ),
  );
}
```

Map expected transport failures to the app's domain exception. Report
unexpected failures with their original stack and show a safe retry message.
Use the context after awaiting only while mounted. If the message must stay
visible while the user edits, render the command's error in a persistent
status area. The event handler still owns the returned future.

## Keep input and rebuild lifetimes separate

- For a [form](modeling-state.md), pass a computed status combining
  validation, dirty state and progress to one builder. Read the status
  supplied by `builder`. A plain `.value` read in `build` takes a snapshot.
- Place the builder around the smallest dependent subtree. Pass stable
  children through `child`. Keep input widgets and their focus outside a
  progress-only rebuild.
- Use `initialValue` plus `onChanged` for a field seeded once. For a reset
  or remote replacement, synchronize a controller explicitly. Preserve the
  selection and composing range when relevant and dispose owned controllers.
- A route that creates effects or scopes disposes them on removal. A builder
  manages its own listener. If several entry points can save, enforce the
  [submission policy](concurrency.md) in the shared model.

## Verify

Pump a route with a pending save backed by a `Completer`. Tap once, pump,
and check that the button is disabled while the text field keeps focus.
Complete with `SaveFailed` and verify the message and retry path. For an
unexpected failure, verify the app's error handler also receives it. Repeat
after popping the route to check for stale context use.
