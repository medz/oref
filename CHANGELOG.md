## Unreleased

- Add `Store` with `query` and `pages` for remote data that follows a reactive
  key. Debounce, reuse for a set time, pagination and retry are built in.
- Add `Mutation` for async writes. Choose `exclusive`, `queued` or `latest` for
  overlapping calls and publish results in `commit`. `Command` is unchanged.
- Add `Entities` to share remote objects between pages, edit them with optional
  optimistic updates and keep older reads from replacing newer writes.
- See the [application state guide](skills/oref-state-management/references/application-state.md).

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
