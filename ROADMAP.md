# Oref roadmap

## Goal

A Flutter or Dart developer can take a feature from a local toggle to shared
remote data without changing how they read and write state, and without writing
the race, rollback and disposal code themselves.

## Principles

1. **One way to read and write.** Local, shared and global state use the same
   values. Moving state changes its owner, not the code that uses it.
2. **Less code in the app.** A new primitive must make a real app shorter. The
   [pilot](pilot/README.md) is the test.
3. **Safe by default.** Late responses, repeat calls and failed updates are the
   library's work. A policy that depends on the product is an explicit choice.
4. **Adopt one part at a time.** Every value is a `ValueListenable`, so Oref can
   start in one widget of an app that uses something else.
5. **Stable.** Stay on 3.x and add. No breaking release for this plan.

## The whole picture

| Need | Answer | Status |
| --- | --- | --- |
| A value, a derived value, a side effect | `Signal`, `Computed`, `Effect` | Released |
| Collections | `ReactiveList`, `ReactiveMap`, `ReactiveSet` | Released |
| Local state | `Local` | Milestone 1 |
| Shared state and its lifetime | `Store`, `StoreProvider` | Milestone 1 |
| Global state | Top-level `Signal`, or a store above the app | Milestone 1 |
| Remote reads, pages, reuse | `query`, `pages` | Milestone 1 |
| Writes and overlap | `Mutation` | Milestone 1 |
| Shared remote objects, optimistic edits | `Entities` | Milestone 1 |
| Forms, validation, drafts | To design | Milestone 2 |
| Saved and offline state | To design | Milestone 3 |
| Test helpers, inspection | To design | Milestone 4 |

## Milestones

**1. Application layer.** Implemented on this branch and unreleased. Release
`oref` 3.2.0 first, then `oref_flutter` 3.2.0, which depends on it. The name
`oref_flutter` already exists on pub.dev up to 0.3.2, is discontinued and
belongs to the publisher `odroe.dev`. Confirm access and reactivate it first.

The root ignore rules also hide nested packages from pub. Export the Flutter
package and validate the copy. Without the local override, this also checks it
against the released core:

```sh
mkdir -p build/oref_flutter
git archive HEAD:packages/oref_flutter | tar -x -C build/oref_flutter
rm build/oref_flutter/pubspec_overrides.yaml
(cd build/oref_flutter && dart pub publish --dry-run)
```

**2. Forms.** Extend the pilot's title editor to several fields with sync and
server validation, a dirty state and a reset. Done when the editor needs no
hand-written draft or validation wiring.

**3. Saved and offline state.** Keep a signal, a draft and query results across
restarts through a small storage interface. Oref does not choose a database.
Decide how queued writes resume before promising offline edits.

**4. Confidence.** Fake requests with controlled completion, a way to replace a
store in widget tests and a log of what changed. Consider DevTools only after
people use the packages.

**5. Adoption.** A documentation site, migration guides from `setState`,
Provider and Riverpod, and a public comparison reviewed by a Riverpod user.

Stop and reconsider if milestones 1 and 2 are released and no outside project
has adopted them after three months. More features would not fix that.

## Outside Oref

Routing, HTTP clients, UI components, databases and code generation.

## Known limits

- An overlapping read keeps the whole entity, so an unrelated change to it
  appears with the next read.
- Cached results expire by time only. An edit does not refresh other searches.
- Entities and their mutations are kept until their store is disposed.
- Making a request obsolete does not abort it.
- `Command` and `Mutation` coexist in 3.x. `Command` keeps a method's signature,
  result and exceptions. `Mutation` adds a policy and never throws. Decide on one
  only with evidence from users.
