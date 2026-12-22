---
name: oref-state-management
description: >-
  Build, review and debug Dart state models with package:oref. Use for Oref
  signals, stores, queries, mutations, collections, computed values, effects, commands, overlapping
  requests and ValueListenable bindings in Flutter, Jaspr or DartNative.
---

# Oref state management

Use this guidance with Oref 3 and Dart 3.13 or later. Check the consuming
project's resolved versions first. Import `package:oref/oref.dart` for the
public API. Keep the model independent of its UI framework.

## Start with one user action

1. Identify who owns the state and how long it lives. Keep one model per
   editor, query or signed-in session. Reuse it across rebuilds.
2. Put mutable inputs in `Signal`. Derive shared values with a pure
   `Computed`. Read and write through `.value`. Expose `Readable<T>` when
   callers should only observe a value. For in-place edits, check whether
   the resolved package exports the [reactive collections](references/collections.md).
3. For remote data, prefer a [Store](references/application-state.md) when
   the resolved package exports it. Otherwise keep ordinary Dart methods. Wrap an async operation once, for example
   `late final publish = Command(_publish);`. Read `publish.running.value`
   and `publish.error.value`. Await the call and handle its own failure.
4. Subscribe where the value is consumed. Use `Effect` for external work
   and dispose it with its owner. Tracking and cleanup registration are
   synchronous.
5. Verify the transition that could lose user data. For a save, type again
   before the first request completes and confirm the newer edit survives.

## Choose the relevant reference

Read only the guides needed for the task. The Jaspr guide includes a
[reusable editor](assets/name_editor.dart). For a standalone example with
`main`, save the block in a Dart package and run
`dart run --enable-asserts <file.dart>`.

| Task | Guide |
| --- | --- |
| Choose local, shared or global state, and load or edit remote data | [Application state](references/application-state.md) |
| Keep a form draft separate from its saved snapshot | [Model ownership and forms](references/modeling-state.md) |
| Update a list, map or set in place and observe specific rows | [Reactive collections](references/collections.md) |
| Diagnose stale snapshots, branch changes or cached failures | [Signals and computed values](references/computed-values.md) |
| Reduce row rebuilds and preserve stable results on a hot path | [Performance](references/performance.md) |
| Group writes, suppress incidental reads or handle an async boundary | [Batching and tracking](references/batching-and-tracking.md) |
| Own timers, subscriptions and nested effects | [Effects and scopes](references/effects-and-scopes.md) |
| Switch live event sources and handle async cancellation | [Streams](references/streams.md) |
| Preserve a method signature, named arguments and defaults | [Typed commands](references/commands.md) |
| Decide which overlapping requests can commit results | [Concurrency and errors](references/concurrency.md) |
| Share an optimistic update across screens and undo a failed write | [Shared state and rollback](references/optimistic-updates.md) |
| Debounce searches and isolate late pages | [Search and pagination](references/search-and-pagination.md) |
| Recover from a conflicting edit on the server | [Revision conflicts](references/revision-conflicts.md) |
| Connect a standard listener or an external notifier | [Listenable interop](references/listen-interop.md) |
| Limit widget rebuilds and handle async button errors | [Flutter](references/flutter.md) |
| Connect a browser form directly to Oref | [Jaspr](references/jaspr.md) |
| Use `watch(context)` with the native widget lifecycle | [DartNative](references/dartnative.md) |
| Reproduce a state, notification or lifecycle bug | [Testing and diagnostics](references/testing-and-diagnostics.md) |

## Check the result

Run the consuming package's analyzer and focused tests. For UI changes,
exercise the host's build and test tools. State any SDK limitation that
prevented a real run. Keep the existing architecture when a local change
to ownership, a dependency read or an invocation policy solves the problem.
