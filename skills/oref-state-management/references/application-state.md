# Application state and remote data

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
  Future<Article> create(String title);
  Future<void> setFavorite(String id, bool on);
  Future<Article> rename(String id, String title);
  Future<void> delete(String id);
}

final class ArticleStore(final Api api) extends Store {
  final term = Signal('');
  late final articles = collection((Article article) => article.id);

  late final results = articles.pages(
    () => term.value.isEmpty ? null : term.value,
    api.search,
    debounce: const Duration(milliseconds: 300),
    freshFor: const Duration(minutes: 1),
  );

  late final create = articles.insert(api.create);
  late final delete = articles.delete(api.delete);
  late final favorite = articles.update(
    api.setFavorite,
    (article, bool on) =>
        (id: article.id, title: article.title, favorite: on),
  );
  late final rename = articles.update(
    api.rename,
    (article, String title) =>
        (id: article.id, title: title, favorite: article.favorite),
    optimistic: false,
  );
}
```

- Bind a list to `results.items`, `loading`, `error` and `hasMore`. Call
  `loadMore`, `refresh` and `retry` directly from controls.
- Items are IDs. Read one with `articles[id]` and pass IDs between pages.
- Edit with `favorite(id)(true)`. Show `rename(id).running.value` and
  `rename(id).error.value` next to that article.
- Load one object with `articles.one(key, fetch)`. Use `query` and `pages` of
  the store for data that is not a shared object.

## What the library handles

| Situation | Result |
| --- | --- |
| The key changes during a request | The late response is discarded |
| A read overlaps an edit | New fields arrive and the edit stays |
| An edit or delete fails | The server's copy shows again |
| A create succeeds | Lists reload every page they had loaded |
| Load more is tapped twice | One request |
| An edit returns the object | That object becomes the server's copy |

An edit function can run more than once. Make it set a value from its argument.
Never toggle or increment inside it.

## Choose how long data lasts

`freshFor` avoids a new request. `keepFor`, five minutes by default, lets
earlier data show at once while it reloads. A null key clears the data.
`retries` is zero by default. Enable it for reads that may fail for a moment,
and not where an error means that the request itself is wrong.

[Saved, offline and live state](offline-and-live.md) shows how data survives a
restart, how writes wait for the network and how a server pushes changes.

Edits do not reload lists. Pass `reload: true` to `update` when the edit can
change which objects a list contains or their order.

## Choose a policy for other writes

| Policy | Overlapping call | Use |
| --- | --- | --- |
| `Mutation.exclusive` | Dropped | Submit, pay |
| `Mutation.queued` | Runs next, in order | Audit log |
| `Mutation.autosave` | Only the last waiting call is sent | Notes, settings |
| `Mutation.latest` | Supersedes the earlier one | Preview |
| `Mutation.parallel` | Runs at once | Independent items |

```dart
import 'package:oref/oref.dart';

Future<void> main() async {
  final draft = Signal('first');
  final saved = Signal('');
  final save = Mutation.exclusive(
    (String text) async => text.length,
    commit: (text, length) => saved.value = '$text $length',
  );
  final pending = save(draft.value);
  draft.value = 'second';
  assert(await save(draft.value) is Dropped);
  if (await pending case Committed(:final value)) assert(value == 5);
  assert(saved.value == 'first 5');
}
```

Pass the input as the argument, so the request and `commit` use what the user
submitted. Publish results in `commit`. Writes made inside the request body run
even when the call is obsolete. For several inputs, use a record.

## Handle failures

A mutation or query does not throw. Match on `Failed(:final error)` for the next
step, or show `error` in the view. Set `Mutation.onError` once at startup to
report failures with their stack trace.

An error thrown by the edit function of `update` takes another path. The server did
not cause it, so the edit is skipped, the zone receives the error and the request
goes on. The result can be `Committed` while the view shows the object without the
edit. `Mutation.onError` does not receive it. Catch it with the zone or
`PlatformDispatcher.onError`, fix the function, and call `refresh()` or set
`reload: true` to load the object again.

## Own and dispose

Create effects for a store with `run(() => Effect(...))`. `dispose` stops them,
the queries and their timers. It does not abort requests already sent. Use one
store per account and replace it on sign-out, so late responses reach only the
old store.
