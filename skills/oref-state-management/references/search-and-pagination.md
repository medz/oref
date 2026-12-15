# Search and pagination

A timer can prevent work from starting. An HTTP request that has already
started can still finish. Give each normalized query a fresh result object.
The visible page, loading indicator and retry error then belong to the same
query, including when a user types A, B and A again.

## Debounce the first page, then serialize page loads

```dart
import 'dart:async';

import 'package:oref/oref.dart';

typedef Page = ({List<String> titles, int? next});
typedef Find = Future<Page> Function(String term, int offset);

final class Search(
  final Find _find, {
  Duration delay = const .new(milliseconds: 250),
}) {
  this {
    _watch = Effect((onCleanup) {
      final results = current.value;
      if (results == null) return;
      final timer = Timer(delay, () => results.loadMore().ignore());
      onCleanup(timer.cancel);
    });
  }

  final input = Signal('');
  late final current = Computed<Results?>.withPrevious((previous) {
    final term = input.value.trim();
    if (term.isEmpty) return null;
    return previous?.term == term ? previous : Results(term, _find);
  });

  late final Effect _watch;

  void dispose() => _watch.dispose();
}

final class Results(final String term, final Find find) {
  final _titles = Signal<List<String>>(const []);
  final _next = Signal<int?>(0);
  Readable<List<String>> get titles => _titles;
  Readable<bool> get loading => _fetch.running;
  Readable<Object?> get error => _fetch.error;
  late final hasMore = Computed(() => _next.value != null);

  late final _fetch = Command((int offset) async {
    final page = await find(term, offset);
    batch(() {
      _titles.value = .unmodifiable(_titles.value.followedBy(page.titles));
      _next.value = page.next;
    });
  });

  Future<void> loadMore() async {
    final offset = _next.value;
    if (offset != null && !loading.value) await _fetch(offset);
  }
}
```

Derive the active query separately from the timer. A listener that closes
the view on a query change can then stop the watcher without interrupting
timer setup. Whitespace-only edits preserve the current query and cursor.

Observe `current` first, then bind the list and controls to the selected
`Results`. A derived value such as
`Computed(() => search.current.value?.titles.value ?? const <String>[])`
switches dependencies with the query. A listener attached once to the
first list stays attached to that list.

## Decide what happens on failure

- The first load is background work. Render `error.value` in the page so
  the timer can intentionally ignore its future. Await user-triggered loads
  in a handler and [handle their exceptions](concurrency.md).
- A failed fetch preserves the offset and the existing list. Retry the same
  offset. A successful response commits both the list and cursor together.
- Disable the load-more control until the first page arrives. A manual
  call during the debounce interval would otherwise start the first load
  early. Use the server's cursor to decide when to stop, even for empty pages.
- A new immutable list copies earlier rows. For long feeds, keep immutable
  page chunks and render by page or use a bounded window. Reuse stable row
  models when row state must survive a refresh.

## Verify with controlled completions

Start a request for A, switch to B, finish B, then fail A. Assert that B's
items and error are unchanged. Trigger two page requests before the first
settles and check the offset was requested once. Clear the input during a
debounce and dispose the watcher on route exit. For transport cancellation,
retain the cancellation handle alongside the timer and release both in
[cleanup](effects-and-scopes.md).
