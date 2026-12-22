# Revision conflicts

A shared local model coordinates views in one process. A second device can
still change the document between read and save. Keep the local draft and
its base revision together. Treat a rejected precondition as a decision for
the editor.

## Save against the revision the user saw

Keep the revision in the shared object. The edit sends it, and the server
answers with the new object or rejects an old revision.

```dart
import 'package:oref/oref.dart';

typedef Doc = ({String id, int revision, String text});

final class Conflict() implements Exception;

final class DocStore(
  final Future<Doc> Function(String id) fetch,
  final Future<Doc> Function(Doc base, String text) write,
) extends Store {
  late final docs = collection((Doc doc) => doc.id);
  late final doc = docs.one(() => 'plan', fetch);
  late final save = docs.update(
    (id, String text) => write(docs[id]!, text),
    (doc, String text) => (id: doc.id, revision: doc.revision, text: text),
    optimistic: false,
  );
}

Future<void> main() async {
  Doc remote = (id: 'plan', revision: 1, text: 'Launch');
  final store = DocStore((_) async => remote, (base, text) async {
    if (base.revision != remote.revision) throw Conflict();
    return remote = (id: base.id, revision: base.revision + 1, text: text);
  });
  await store.doc.refresh();
  remote = (id: 'plan', revision: 2, text: 'Friday launch');

  final save = store.save('plan');
  final result = await save('Launch at noon');
  assert(result is Failed && result.error is Conflict);
  assert(store.docs['plan']!.text == 'Launch');

  // The user compares the draft with the latest text before saving again.
  await store.doc.refresh();
  await save('Friday launch at noon');
  assert(store.docs['plan'] == remote && remote.revision == 3);
  store.dispose();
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
3. Load the new base, then apply the chosen merge to the draft. Allow one resolution
   at a time. If the draft or base changed during the comparison, present
   the updated inputs again before applying the choice.
4. Retry with the refreshed precondition. Another conflict is possible.
   For irreversible effects such as notifications, make the server enforce
   deduplication when a success response might be lost.

See [forms](forms.md) for preserving edits made during the request.
