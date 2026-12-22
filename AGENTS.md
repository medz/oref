# Repository Guidelines

## Current scope

Oref 4 is one package for local, shared and global state, remote data and forms,
built on alien_signals and listen. `ROADMAP.md` holds its scope and decisions.
`lib/oref.dart` and `lib/testing.dart` must not import Flutter.
Reactive collections implement List, Map and Set directly and share the same
alien_signals graph as Signal and Computed.
The 2.x runtime, hooks, analyzer plugin and DevTools extension are removed. Do
not restore them. Add a primitive only when the pilot app needs it and gets
shorter.

## Structure

- `lib/oref.dart`, `lib/flutter.dart` and `lib/testing.dart` are the public libraries.
- `lib/src/` contains values, collections, effects, mutations, stores, forms and storage.
- `lib/src/flutter/` contains the widgets.
- `pilot/` is an unpublished app that tests the application layer against Riverpod.
- `example/tasks/` shows local, shared and global state in Flutter.
- `test/` exercises the public API.
- `example/dart/` contains the CLI programs, shared models and business tests.
- `example/jaspr/` shares the root Dart workspace with `example/dart/`.
- `example/flutter/` and `example/dartnative/` use their SDKs independently.
- `skills/oref-state-management/` ships guidance and examples for package consumers.

## Commands

- `flutter pub get`
- `dart format --output=none --set-exit-if-changed lib test example skills`
- `dart analyze`
- `dart run skills_lint`
- `flutter test`
- `(cd example/dart && dart test)`
- `dart run example/dart/bin/profile.dart` (see `example/README.md` for all examples)
- `(cd example/jaspr && dart compile js web/main.dart -o web/main.dart.js)`
- `(cd example/flutter && flutter pub get && flutter analyze --fatal-infos && flutter test)`
- `(cd pilot && flutter pub get && flutter analyze --fatal-infos && flutter test)`
  Repeat in `example/tasks`.
- `dart pub publish --dry-run` (validation only, never publish without approval)

## Architecture

Delegate values, computed caches, dependency tracking, ownership and propagation
to alien_signals. Do not add a second graph, scheduler, notify API, or independent
owner/Zone mechanism. Public values use `.value`. Collections use native Dart
reads and mutations. Lifecycle objects use `.dispose()`.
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
Update README, the relevant skill references and the Unreleased changelog for
public behavior. Keep the skill usable when installed outside this repository.
Document actual verification and any limitations in PR descriptions. Draft PRs
must not be merged, released, or deployed without explicit authorization.
