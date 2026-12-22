# Oref roadmap

## Goal

A Flutter developer can take a feature from a local toggle to shared remote data
without changing how they read and write state, and without writing the race,
rollback, form and disposal code themselves.

## Principles

1. **One way to read and write.** Moving state changes its owner, not the code
   that uses it.
2. **Less code in the app.** A new primitive must make a real app shorter. The
   [pilot](pilot/README.md) is the test.
3. **Safe by default.** Late responses, repeat calls and failed edits are the
   library's work. A policy that depends on the product is an explicit choice.
4. **One package.** `oref.dart` is plain Dart code, `flutter.dart` adds widgets
   and `testing.dart` adds test doubles.
5. **One API per job.** Do not offer two ways to do the same thing.

## Features

| Area | Feature | API | Release |
| --- | --- | --- | --- |
| State | Values, derived values, effects | `Signal`, `Computed`, `Effect` | 3.0 |
| State | Collections edited in place | `ReactiveList`, `ReactiveMap`, `ReactiveSet` | 3.1 |
| State | Local state | `Local` | 4.0 |
| State | Shared state and its lifetime | `Store`, `StoreProvider` | 4.0 |
| State | Automatic rebuilds | `Watch` | 4.0 |
| Reads | One value, a list by page | `query`, `pages` | 4.0 |
| Reads | Debounce, late responses, retries | Query options | 4.0 |
| Reads | Fresh data, earlier data while reloading | `freshFor`, `keepFor` | 4.0 |
| Reads | Reload on return to the app | `refreshOnResume` | 4.0 |
| Shared objects | One copy for every page | `collection` | 4.0 |
| Shared objects | Create, read, update, delete | `insert`, `one`, `pages`, `update`, `delete` | 4.0 |
| Shared objects | Edits layered over the server's copy | Built in | 4.0 |
| Writes | Overlap policies, autosave | `Mutation` | 4.0 |
| Writes | Failure reporting | `Mutation.onError` | 4.0 |
| Forms | Values, rules, server errors, reset | `Field`, `FormModel` | 4.0 |
| Forms | Text input binding | `TextFieldBuilder` | 4.0 |
| Forms | Async checks, lists of rows | `check`, `FieldList` | 4.0 |
| Live data | Changes from a server, with reconnecting | `live` | 4.0 |
| Live data | Reload when the network returns | `Store.online` | 4.0 |
| Storage | Saved values and drafts | `Storage`, `Saved` | 4.0 |
| Storage | Last data shown on the next start | `Cache` | 4.0 |
| Storage | Writes made offline | `Outbox` | 4.0 |
| Tools | Every request in the DevTools log | `onActivity`, `logActivity` | 4.0 |
| Tests | Requests that finish on demand, memory storage | `FakeRequests`, `MemoryStorage` | 4.0 |

Outside Oref: routing, HTTP clients, UI components, databases and code
generation.

## Decisions for 4.0

- **The package depends on Flutter.** pub rejects a package that uses Flutter
  without declaring it. Plain Dart and Jaspr projects still work, but installing
  Oref needs a Dart SDK that comes with Flutter. Servers and containers without
  Flutter must stay on 3.x.
- **`Mutation` replaces `Command`.** Two APIs for async work made users choose
  before they could start. A mutation returns its value or error and has a policy.
- **Edits are layers.** The visible object is the server's copy with pending edits
  applied, an idea from [TanStack DB](https://tanstack.com/db). It removes undo
  code and lets a read and an edit of the same object both take effect.
- **Queries are fields, not string keys.** A store refers to them directly. Only a
  query or write that outlives the process needs a name.
- **An outbox is opt-in and strictly ordered.** A later write can depend on an
  earlier one, so nothing overtakes or merges.
- **DevTools integration is a log.** It uses the Logging view that exists. An own
  DevTools extension is a second app to build and ship, and 2.x showed its cost.

## Release and adoption

1. Review and merge 4.0, then publish a prerelease. Try it in one real app before
   the stable release.
2. Publish migration guides from 3.x, `setState`, Provider and Riverpod. Have a
   Riverpod user review the pilot before quoting its numbers.
3. Add features after 4.0 only from requests by people who use it.

Stop and reconsider if no outside project uses 4.0 three months after its stable
release. More features would not fix that.

## Known limits

- An edit function can run more than once, so it must set a value.
- A created object appears in lists after they reload.
- Making a request obsolete does not abort it.
- An id must not be used again for a new object while a request or a queued write
  for the old one is left.
- Objects and their mutations are kept until their store is disposed.
- An autosave that is still waiting is lost if the process ends. Use an outbox.
- A queued write can reach the server twice when an answer is lost.
- A queued write is lost if the process ends before the storage has saved it.
- An object that a write returns can replace a newer live change. Oref does not know
  the versions of a server.
- When edits of one object overlap and each returns the object, a value that the
  server changed on its own, such as a trimmed title, can be missing until the next
  read. Oref cannot tell which field a server changed.
