# Revision conflicts

A shared local model coordinates views in one process. A second device can
still change the document between read and save. Keep the local draft and
its base revision together. Treat a rejected precondition as a decision for
the editor.

## Save against the revision the user saw

This service uses increasing integer revisions for one document. The writer
checks the expected revision before persisting or triggering any side effects.
The editor keeps a stable observable for the base and exposes the conflict
through the command's error.

```dart
import 'package:oref/oref.dart';

typedef Revision = ({int number, String text});
typedef Write = Future<Revision> Function(int expected, String text);

final class Conflict() implements Exception;

final class Editor(Revision initial, final Write write) {
  final _base = Signal(initial);
  Readable<Revision> get base => _base;
  final draft = Signal(initial.text);
  late final save = Command(_save);

  Future<void> _save() async {
    final submitted = draft.value;
    final saved = await write(_base.value.number, submitted);
    if (saved.number > _base.value.number) _base.value = saved;
  }

  void reconcile(Revision remote, String merged) {
    batch(() {
      _base.value = remote;
      draft.value = merged;
    });
  }
}

Future<void> main() async {
  const initial = (number: 1, text: 'Launch');
  var remote = (number: 2, text: 'Friday launch');
  final editor = Editor(initial, (expected, text) async {
    if (expected != remote.number) throw Conflict();
    return remote = (number: expected + 1, text: text);
  });
  final detail = editor.base;
  editor.draft.value = 'Launch at noon';
  try {
    await editor.save();
  } on Conflict {
    assert(editor.save.error.value is Conflict);
    assert(detail.value == initial);
    assert(editor.draft.value == 'Launch at noon');
    // The user has compared the base, draft and latest remote text.
    editor.reconcile(remote, 'Friday launch at noon');
    await editor.save();
  }
  assert(detail.value == (number: 3, text: 'Friday launch at noon'));
  assert(editor.save.error.value == null);
}
```

## Adapt the example to a real transport

1. Persist the server's strong ETag with the base. Send it unchanged in
   `If-Match`. Translate a failed HTTP precondition (`412`) into a typed
   conflict. Only compare revision numbers when the service promises
   increasing numbers. Use opaque ETags for equality checks only.
2. Keep the draft and base intact on rejection. Fetch the current document
   separately and let the user compare all three versions. If the latest
   version has already been published, offer the published view instead
   of repeating the publication.
3. Apply the chosen merge and new base in one batch. Allow one resolution
   at a time. If the draft or base changed during the comparison, present
   the updated inputs again before applying the choice.
4. Retry with the refreshed precondition. Another conflict is possible.
   For irreversible effects such as notifications, make the server enforce
   deduplication when a success response might be lost.

For multiple open documents, key the stable base signal by document ID.
Update its value on acceptance so existing listeners stay connected.
See [forms](modeling-state.md) for preserving edits made during the request
and [concurrency](concurrency.md) for handling stale refreshes.
