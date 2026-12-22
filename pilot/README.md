# Oref application pilot

Can Oref cover a feature from server request to screen with less code than a
common alternative? This unpublished package answers with one small app written
twice. The public Oref API is unchanged.

## The app

Search articles page by page, mark a favorite from the list or the editor,
rename an article and switch accounts. [Oref](lib/articles/oref_app.dart) and
[Riverpod](lib/articles/riverpod_app.dart) share the same
[widgets and API](lib/articles/shared.dart) and pass the same
[thirteen behavior tests](test/articles_test.dart).

| Problem | Oref pilot |
| --- | --- |
| Debounce, late responses, retry | `query(key, fetch, debounce: ...)` |
| Pagination, one request per page | `pages(key, fetch)`, `loadMore()` |
| Reusing results until they expire | `cacheFor: ...` |
| Keeping accounts apart | One `Store` per account, no extra API |
| Repeat taps, ordered writes | `PolicyCommand.exclusive`, `latest`, `queued` |
| One article on two pages | `Entities`, `articles.page(fetch)` |
| Optimistic change and undo | `articles.edit(send, apply: ..., undo: ...)` |
| Progress and errors per article | One command per ID from `edit` |
| An older read arriving after a write | Built into `page` and `edit` |
| Ownership and disposal | `Store`, `StoreProvider` |
| Rebuilding only what changed | `Watch((context) => ...)` |

## Result

Lines exclude blanks, comments and the shared widgets.

| | Oref | Riverpod |
| --- | ---: | ---: |
| State, stage 1 | 44 | 75 |
| State, stage 2 | 45 | 122 |
| State, overlapping reads and writes fixed | 33 | 142 |
| View, now | 66 | 67 |
| Total, now | 99 | 209 |

The saving is in state code. The view code is about the same size. The Oref
version relies on about 310 lines of new library code in [`lib/kit`](lib/kit).
A Riverpod team could also move its coordination code into a shared helper.

## Overlapping reads and writes

A read that overlaps a write to the same article may carry its old state. That
article keeps its current value and the rest of the page is stored as usual.
A read that starts after the write replaces it. The whole article is kept, so
an unrelated change made elsewhere shows up with the next read.

The behavior differs in one tested place. Refreshing and retrying wait for the
search delay in the Riverpod version and start at once in the Oref version.

This is one app by one author, who also designed the Oref API. Riverpod code
generation and experimental mutations were not used. Have a Riverpod user
review the comparison before publishing it.

## Scope

"Complete" means one path is covered end to end: remote data, shared state,
user edits, writes and the screen.

| Stage | Contents |
| --- | --- |
| 1, done | Queries, write policies, optimistic changes, ownership, Flutter binding |
| 2, done | Pagination, reuse and expiry of cached data, switching accounts |
| 3 | Saved drafts and offline data, form validation, test helpers |
| Outside Oref | Routing, HTTP clients, UI components, code generation |

The core package stays pure Dart. Flutter bindings belong in a second package.

[PR 46](https://github.com/medz/oref/pull/46) covered much of stages 1 and 2 and
was closed. Add a primitive only when the app here needs it and gets shorter.

## Open questions

- Cached results are per query and only expire by time. A rename does not
  refresh searches that should gain or lose the article.
- Articles and their commands are kept until the account changes.
- A failed command returns `Outcome.failed` and publishes `error`. It does not
  throw, so buttons need no error handling, but a view that ignores `error`
  hides the failure and its stack trace.
- `cancel()` ignores a response. It does not abort the request.
- `PolicyCommand` overlaps with the public `Command`. Release only one of them.
