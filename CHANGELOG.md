## 4.0.0-dev.1

Oref now covers local, shared and global state, remote data and forms in one
package.

- Add `package:oref/flutter.dart` with `Watch`, `Local`, `StoreProvider` and
  `TextFieldBuilder`.
- Add `Store` with `query`, `pages` and `collection`. Debounce, retries, fresh and
  kept data, pagination and discarding late responses are built in.
- Add collections with `one`, `pages`, `insert`, `update` and `delete`. Edits show
  at once, revert on failure and combine with reads that overlap them. An edit
  function that throws is skipped and reported to the zone. Its request goes on.
- Add `Mutation` with `exclusive`, `queued`, `autosave`, `latest` and `parallel`.
- Add `Field` and `FormModel` for validation, server errors and unsaved edits.
- Add async checks with `check` and lists of rows with `FieldList`.
- Add `live` to collections for changes that a server announces, and
  `Store.online` to reload and reconnect when the network returns.
- Add `Storage`, `Saved` and `Cache` to keep state and loaded data across restarts.
- Add `Outbox` for edits, creates and deletes made offline.
- Add `Mutation.onActivity` and `logActivity` to follow requests in DevTools.
- Add `package:oref/testing.dart` with `FakeRequests` and `MemoryStorage`.

### Migrating from 3.x

**Breaking changes.** Signals, computed values, effects and reactive collections
are unchanged.

- Installing Oref needs the Flutter SDK. Stay on 3.x where it is not available.
- Replace `Command(_save)` with a `Mutation`. Use `Mutation.parallel` to keep the
  old overlap behavior, or choose a stricter policy.
- A mutation takes one argument. Use a record for several.
- A mutation does not throw. Replace `try` and `catch` with a match on
  `Committed(:final value)` and `Failed(:final error)`.

## 3.1.0

- Add `ReactiveList`, `ReactiveMap` and `ReactiveSet` for in-place Dart
  collection edits. Observe positions, keys, membership and traversal with
  existing effects and computed values. Bulk methods batch their writes.
- Share lazy views of nested collections. Use a local `ReactiveType<T>` hint
  for custom nested element types. See the [collection guide](skills/oref-state-management/references/collections.md)
  and [reading list example](example/dart/bin/reading_list.dart).
- `Signal` continues to compare replacements by identity.

## 3.0.0

Oref now runs on Dart 3.13 or later without Flutter or code generation.
It uses `alien_signals` for dependency tracking and `listen` for
`ValueListenable` interoperability.

### Migrating from 2.x

**Breaking changes.** The 2.x runtime, Flutter widget helpers and hooks,
reactive collections, async utilities, analyzer plugin and DevTools extension
have been removed.

- Create `Signal(0)` once in the model that owns the state. Replace `count()`
  and `count.set(1)` with `count.value` and `count.value = 1`.
- Derive values with `Computed(() => count.value * 2)`. Both `Signal` and
  `Computed` implement `Readable<T>`. Pass them to a compatible
  `ValueListenableBuilder` in place of `SignalBuilder`.
- Register cleanup synchronously with the `onCleanup` callback supplied
  by `Effect`. Call `dispose()` when its owner goes away. Create related
  effects inside `scope.run(setup)` on a `ReactiveScope` to dispose them together.
- Group synchronous writes with `batch`. Replace `untrack(count)` with
  `untracked(() => count.value)` for reads outside dependency tracking.
- Assign a new collection to a signal when its contents change.

### Highlights

- External listeners on the same value share one upstream observer.
- Wrap a method with `late final save = Command(_save);` and observe
  `save.running.value` and `save.error.value`. Overlapping calls keep their
  own results and exceptions. Only the most recently started call updates
  the error. Observer failures are reported separately.
- Explore five [Dart examples](example/dart/README.md) and a shared
  [profile editor](example/README.md) for Flutter, Jaspr and DartNative.
- Install the [Oref skill](skills/oref-state-management/SKILL.md) with
  `dart run skills@ get --package oref` for 16 guides and a reusable editor.
