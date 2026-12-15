# Model ownership and forms

Choose the smallest owner that can answer every question about the workflow.
A route can own a draft. Two routes editing the same object should receive
the same model if they must share pending writes. A session can own a
[directory of models](optimistic-updates.md) keyed by ID.

## Keep the draft editable while saving

Capture a normalized snapshot before awaiting the writer. When it succeeds,
advance only the saved baseline. If it fails, leave both baseline and draft
alone. This example lets the user edit during a save and disables a second
submission in the view.

```dart
import 'dart:async';

import 'package:oref/oref.dart';

typedef Profile = ({String name, String bio});

final class ProfileEditor(
  Profile initial,
  final Future<void> Function(Profile) write,
) {
  final name = Signal(initial.name);
  final bio = Signal(initial.bio);
  final _saved = Signal(initial);

  late final draft = Computed(
    () => (name: name.value.trim(), bio: bio.value.trim()),
  );

  late final save = Command(_save);
  late final canSave = Computed(() {
    if (save.running.value) return false;
    final current = draft.value;
    return current.name.isNotEmpty && current != _saved.value;
  });

  Future<void> _save() async {
    final submitted = draft.value;
    if (submitted.name.isEmpty) throw ArgumentError('Enter a name');
    await write(submitted);
    _saved.value = submitted;
  }
}

Future<void> main() async {
  final ack = Completer<void>();
  const initial = (name: 'Lin', bio: 'Reader');
  final editor = ProfileEditor(initial, (_) => ack.future);

  editor.bio.value = 'Writer';
  final first = editor.save();
  editor.bio.value = 'Editor';
  assert(!editor.canSave.value);
  ack.complete();
  await first;
  assert(editor.canSave.value);
  assert(editor.bio.value == 'Editor');
}
```

Dart records compare their fields in `current != _saved.value`. That explicit
comparison defines what the form considers dirty. Oref's propagation uses
[identity](computed-values.md). Normalize the initial profile with the same
policy if stored data may contain surrounding whitespace.

## Decide who may write

- Inputs bound to editable controls can be public signals. For a change
  requiring validation or authorization, keep the signal private, expose a
  `Readable<T>` getter and route writes through a method. The getter restricts
  the static API. It does not secure data from an untrusted client.
- Derive booleans or an enum for related UI states. A single status value
  lets the button and status message change together.
- `canSave` is a presentation rule. If multiple callers share the command,
  enforce the [admission policy](concurrency.md) at the shared model boundary.
- If the server returns canonical data, store that response as the baseline.
  Update the visible draft only when doing so preserves subsequent edits.
  A revision conflict calls for [explicit reconciliation](revision-conflicts.md).

Signals, computed values and commands have no public `dispose()`. Release
listeners, effects and any external resources held by the owner.
