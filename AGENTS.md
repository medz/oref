# Repository Guidelines

## Current scope

Oref 3 is a pure Dart package over alien_signals and listen, with observable
values, synchronous effects and typed async commands.
The old 2.x runtime, Flutter integration, hooks, collections, async utilities,
analyzer plugin, and DevTools extension are removed. Do not restore them or the
closed resource RFC without a new explicit direction.

## Structure

- `lib/oref.dart` is the public entry point.
- `lib/src/` contains values, listener interop, effects, scopes and commands.
- `test/` exercises the public API and example workflows.
- `example/` contains runnable business examples and a loopback HTTP fixture.
- `doc/guide/reactive-core.md` documents semantics and limitations.

## Commands

- `dart pub get`
- `dart format --output=none --set-exit-if-changed lib test example`
- `dart analyze`
- `dart test`
- `dart run example/oref_example.dart`
- `dart run example/publish.dart`
- `dart run example/follow.dart`
- `dart run example/search.dart`
- `dart pub publish --dry-run` (validation only, never publish without approval)

## Architecture

Delegate values, computed caches, dependency tracking, ownership and propagation
to alien_signals. Do not add a second graph, scheduler, notify API, or independent
owner/Zone mechanism. Public values use `.value`; lifecycle objects use `.dispose()`.
The Effect cleanup registration adapter and reusable ReactiveScope.run boundaries
must clearly distinguish their own policies from upstream guarantees.

Use public upstream exports, not package-private imports or numeric flag literals.
Test upstream edge cases rather than promising stronger behavior accidentally.
All tracking and ownership boundaries are synchronous and do not cross await.
Keep computed callbacks free of side effects; this is usage guidance, not a new
runtime write prohibition or a claim that upstream detects arbitrary cycles.

## Changes and review

Use standard Dart formatting and snake_case file names. Keep public exports small.
Add regressions for changes to lifecycle, cleanup, exceptions, or reentrancy.
Update README, the core guide, and Unreleased changelog for public behavior.
Document actual verification and any limitations in PR descriptions. Draft PRs
must not be merged, released, or deployed without explicit authorization.
