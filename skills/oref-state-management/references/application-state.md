# Application state and remote data

These APIs need a version of Oref that exports `Store`. Check the resolved
package first. On earlier versions use [commands](commands.md) and guard
responses as in [concurrency](concurrency.md).

## Choose where state lives

| State | Owner |
| --- | --- |
| A draft, tab or toggle used by one widget | `Local` in [Flutter](flutter.md) |
| Data shared by a page, feature or signed-in account | A `Store` |
| One value for the whole program, unrelated to a user | A top-level `Signal` |

Start local and move state up when a second reader needs it. Reads and writes
stay the same after the move.

## Load, share and edit

```dart
import 'package:oref/oref.dart';

typedef Article = ({String id, String title, bool favorite});

abstract interface class Api() {
  Future<Paged<int, Article>> search(String term, int? cursor);
  Future<void> setFavorite(String id, bool on);
  Future<void> rename(String id, String title);
}

final class ArticleStore(final Api api) extends Store {
  final term = Signal('');
  final articles = Entities((Article article) => article.id);

  late final results = pages(
    () => term.value.isEmpty ? null : term.value,
    articles.page(api.search),
    debounce: const Duration(milliseconds: 300),
    cacheFor: const Duration(minutes: 1),
  );

  // With undo, the change shows at once and reverts if the request fails.
  late final favorite = articles.edit(
    api.setFavorite,
    apply: (article, bool on) =>
        (id: article.id, title: article.title, favorite: on),
    undo: (article, bool on) =>
        (id: article.id, title: article.title, favorite: !on),
  );

  // Without undo, the change shows after the request succeeds.
  late final rename = articles.edit(
    api.rename,
    apply: (article, String title) =>
        (id: article.id, title: title, favorite: article.favorite),
  );
}
```

- Bind a list to `results.items`, `loading`, `error` and `hasMore`. Call
  `loadMore`, `refresh` and `retry` directly from controls.
- A null key clears the data. A new key keeps the old data until its own
  arrives, and late responses for old keys are discarded.
- Read one article with `articles[id]`. Pass IDs between pages, not copies.
- Edit with `favorite(id)(true)`. Show `rename(id).running.value` and
  `rename(id).error.value` next to that article.
- A read that overlaps an edit of the same entity leaves that entity alone.
  Write `undo` for the changed field only, never as a restored snapshot.
- Use `query` for a single object in place of `pages`.

## Choose a policy for other writes

| Policy | Overlapping call | Use |
| --- | --- | --- |
| `Mutation.exclusive` | Dropped | Submit, pay |
| `Mutation.queued` | Runs next, in order | Audit log, ordered changes |
| `Mutation.latest` | Supersedes the earlier one | Preview, validation |

```dart
import 'package:oref/oref.dart';

Future<void> main() async {
  final draft = Signal('first');
  final saved = Signal('');
  final save = Mutation.exclusive(
    (String text) => Future<void>.value(),
    commit: (text, _) => saved.value = text,
  );
  final pending = save(draft.value);
  draft.value = 'second';
  assert(await save(draft.value) == .dropped);
  assert(await pending == .committed);
  assert(saved.value == 'first');
}
```

Publish results in `commit`. Writes made inside the request body run even when
the call is obsolete.

## Handle failures

A mutation or query does not throw. Show `error` in the view, and set
`Mutation.onError` once at startup to report failures with their stack trace.
Use [Command](commands.md) when the caller needs the returned value or the
original exception.

## Own and dispose

Create effects for a store with `run(() => Effect(...))`. `dispose` stops them,
the queries and their timers. It does not abort requests already sent. Use one
store per account and replace it on sign-out, so late responses reach only the
old store.
