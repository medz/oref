---
name: oref-state-management
description: >-
  Build, review and debug Flutter and Dart state with package:oref. Use for
  local, shared and global state, remote data, forms, optimistic and offline
  edits, live updates, persistence, signals,
  reactive collections and effects in Flutter, Jaspr or DartNative.
---

# Oref state management

Use this guidance with Oref 4, which needs Flutter 3.50 or later to install, even
in a project without widgets. Stay on Oref 3 where only the Dart SDK is
available. Check the consuming project's resolved version first. Import `package:oref/flutter.dart` in Flutter
widgets and `package:oref/oref.dart` elsewhere.

## Start with one user action

1. Decide who owns the state. Use `Local` for one Flutter widget, a `Store` for a
   page or account and a top-level `Signal` for the whole program.
2. Put inputs in `Signal`. Derive values with a pure `Computed`. Read and write
   through `.value`.
3. Load remote data with a store's `collection`, `query` or `pages`. Do not write
   your own debounce, late-response check, rollback or loading flag.
4. For other writes, choose a `Mutation` policy. Pass the input as its argument
   and publish the result in `commit`.
5. Use `Field` and `FormModel` for editable input.
6. In Flutter, read values inside `Watch` or `Local`. In [Jaspr](references/jaspr.md)
   and [DartNative](references/dartnative.md), use the binding from their guide.
   Use `Effect` only for external work.
7. Verify the transition that could lose user data. For a save, type again
   before the first request completes and confirm the newer edit survives.

## Choose the relevant reference

Read only the guides needed for the task.

| Task | Guide |
| --- | --- |
| Choose an owner. Load, cache, page, create, edit or delete remote data | [Application state](references/application-state.md) |
| Validate input, show server errors and keep edits during a save | [Forms](references/forms.md) |
| Save state, show data after a restart, write offline or follow live changes | [Saved, offline and live state](references/offline-and-live.md) |
| Use the widgets and limit rebuilds | [Flutter](references/flutter.md) |
| Test a race, or find the cause of a stale or missing update | [Testing and diagnostics](references/testing-and-diagnostics.md) |
| Recover from a conflicting edit on the server | [Revision conflicts](references/revision-conflicts.md) |
| Update a list, map or set in place and observe specific rows | [Reactive collections](references/collections.md) |
| Diagnose stale snapshots, branch changes or cached failures | [Signals and computed values](references/computed-values.md) |
| Reduce row rebuilds and preserve stable results on a hot path | [Performance](references/performance.md) |
| Group writes or suppress incidental reads | [Batching and tracking](references/batching-and-tracking.md) |
| Own timers, subscriptions and nested effects | [Effects and scopes](references/effects-and-scopes.md) |
| Switch live event sources and handle async cancellation | [Streams](references/streams.md) |
| Connect a standard listener or an external notifier | [Listenable interop](references/listen-interop.md) |
| Connect a browser form, with a [reusable editor](assets/name_editor.dart) | [Jaspr](references/jaspr.md) |
| Use `watch(context)` with the native widget lifecycle | [DartNative](references/dartnative.md) |

## Check the result

Run the consuming package's analyzer and focused tests. For UI changes,
exercise the host's build and test tools. State any SDK limitation that
prevented a real run.
