# Saved, offline and live state

Implement `Storage` once with what the app already uses, such as preferences, a
file or a database. If `read` returns without a future, the first frame already
shows the saved state. A `write` must replace the old text in one step. With files,
write a second file and rename it, so an interrupted write keeps the old text.

## Keep a value or a draft

```dart
import 'package:oref/oref.dart';
import 'package:oref/testing.dart';

final darkMode = Signal(false);

Saved keepSettings(Storage storage) => Saved(
  storage,
  'settings.v1',
  save: () => {'dark': darkMode.value},
  load: (json) => darkMode.value = (json! as Map)['dark'] as bool,
);

Future<void> main() async {
  final storage = MemoryStorage({'settings.v1': '{"dark":true}'});
  await keepSettings(storage).ready;
  assert(darkMode.value);
}
```

`save` runs again when a value it reads changes. Create a `Saved` for a draft
inside `Local` or a store, so saving stops with it. Change the key when the
shape of the JSON changes. `ready` also completes when the saved copy could not be
read. `Mutation.onError` reports that, and the next change replaces the copy. Never put passwords or tokens in plain storage.

## Show data at once, edit offline and follow the server

```dart
import 'dart:async';

import 'package:oref/oref.dart';

final class Task({
  required final String id,
  required final String title,
  final bool done = false,
}) {
  factory fromJson(Map<String, Object?> json) => Task(
    id: json['id']! as String,
    title: json['title']! as String,
    done: json['done']! as bool,
  );

  Map<String, Object?> toJson() => {'id': id, 'title': title, 'done': done};
}

abstract interface class Api() {
  Future<Paged<int, Task>> list(String project, int? cursor);
  Future<Task> create(Map<String, Object?> task);
  Future<void> setDone(String id, bool done);
  Stream<Change<String, Task>> changes(String project);
}

final class TaskStore(final Api api, final Storage storage, final String userId)
    extends Store {
  this {
    // Writes left by the last run need these to be sent.
    create;
    setDone;
    live;
  }

  final project = Signal('home');
  late final writes = outbox(
    storage,
    '$userId/writes',
    isOffline: (error) => error is TimeoutException,
  );
  late final tasks = collection(
    (Task task) => task.id,
    cache: Cache(
      storage,
      '$userId/tasks',
      toJson: (task) => task.toJson(),
      fromJson: (json) => Task.fromJson(json! as Map<String, Object?>),
    ),
  );
  late final list = tasks.pages(
    () => project.value,
    api.list,
    name: 'list',
    keepFor: const Duration(days: 30),
  );
  late final create = tasks.insert(api.create, name: 'create', outbox: writes);
  late final setDone = tasks.update(
    api.setDone,
    (task, bool done) => Task(id: task.id, title: task.title, done: done),
    name: 'setDone',
    outbox: writes,
  );
  late final live = tasks.live(() => project.value, api.changes);
}
```

Tell Oref about the network once, from the connectivity package of the app:

```text
connectivity.onConnectivityChanged.listen(
  (result) => Store.online.value = !result.contains(ConnectivityResult.none),
);
```

### Cached data

- A `cache` on a collection applies to its queries that have a `name`. Each one
  keeps the result it showed last. `query` and `pages` of a store take their own
  `cache`.
- Set `keepFor` to how long old data may be shown. Data that is not fresh still
  reloads.
- A cache holds what its query showed last. An edit or delete made while that query
  was not open reaches it with the next reload, so keep `freshFor` short for cached
  lists.
- A failed reload keeps the saved data on screen. If the server can withdraw access,
  check `error` before showing it, and clear the saved keys of a user who signs out.
- Keys of queries must be JSON values. Cursors must be strings, numbers or booleans.
  Encode a compound cursor as a string.

### Offline writes

- Writes run one at a time in the order they were made. `writes.pending` counts
  them.
- The storage receives a write shortly after it is made, so `pending` does not mean
  saved. Set `Mutation.onError` to hear about a failed save. If the app ends before
  a save, an edit can be lost, or an answered one can be sent again.
- If the saved writes cannot be read, the outbox tries again and holds back new ones.
  Text that it cannot decode moves to the key of the outbox plus `.unreadable`, so do
  not use that key for anything else.
- Keep the outbox in a store that lives as long as the app, not in one that a page
  creates and disposes. Two outboxes with one key overwrite each other.
- `isOffline` must recognize the errors of the HTTP client for a missing network
  and nothing else. A refusal by the server drops the write and reverts the edit.
- The server can receive a write twice. Create the id of a new object in the app
  and let the server ignore an id it already has.
- Never use the id of a deleted object again. A write queued for the old object would
  reach the new one.
- Give every action of an outbox its own name.
- Mention every queued write in the constructor. An unknown name holds back the
  writes after it. Keep a name while an installed version may have it queued.
- Pass `fromJson` when an argument is not a plain JSON value, such as a
  `List<String>` or an object with `toJson`. A missing one fails on the first use.
- A new object appears in lists after the server accepted it.
- Put the user id in every key. Pending writes then wait for that account.

### Live changes

- Return a stream of `Added`, `Changed` and `Removed`. `Added` reloads the lists,
  because only the server knows where the object belongs.
- After an error, a closed stream or a lost network, the stream opens again with
  a growing delay and the collection reloads. `live.error` holds the reason.
- Pending edits stay on top of a changed object.
- Let `update` return nothing for objects with live changes. A returned object can be
  older than a change that was announced meanwhile, and Oref cannot tell.

## See what happened

Set `Mutation.onActivity = logActivity` in debug builds. The Logging view of
DevTools then lists the start and result of every request, with its name,
argument and duration. Arguments can contain personal data, so do not send them
to a remote log.
