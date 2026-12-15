import 'dart:async';

import 'package:oref/oref.dart';

typedef Page = ({List<String> titles, int? next});
typedef FindArticles = Future<Page> Function(String term, int offset);

final class ArticleSearch {
  ArticleSearch(
    FindArticles find, {
    Duration debounce = const Duration(milliseconds: 300),
  }) {
    _watch = Effect((onCleanup) {
      final term = keyword.value.trim();
      if (term.isEmpty) {
        _current.value = null;
        return;
      }

      // Each search owns its pages. A late response only updates its old list.
      final results = SearchResults(term, find);
      _current.value = results;
      final timer = Timer(debounce, () {
        // Background errors are displayed through results.error.
        results.loadMore().ignore();
      });
      onCleanup(timer.cancel);
    });
  }

  final keyword = Signal('');
  final _current = Signal<SearchResults?>(null);
  Readable<SearchResults?> get current => _current;
  late final Effect _watch;

  void dispose() => _watch.dispose();
}

final class SearchResults(final String term, final FindArticles find) {
  final _titles = Signal<List<String>>(const []);
  final _next = Signal<int?>(0);
  Readable<List<String>> get titles => _titles;
  Readable<bool> get loading => _load.running;
  Readable<Object?> get error => _load.error;
  late final hasMore = Computed(() => _next.value != null);

  late final _load = command((int offset) async {
    final page = await find(term, offset);
    batch(() {
      _titles.value = List.unmodifiable(_titles.value.followedBy(page.titles));
      _next.value = page.next;
    });
  });

  Future<void> loadMore() async {
    final offset = _next.value;
    if (offset != null && !loading.value) await _load(offset);
  }
}

Future<void> main() async {
  const catalog = [
    'Dart streams',
    'Flutter forms',
    'Dart isolates',
    'Dart AOT',
  ];
  final slow = Completer<Page>();
  final requests = <String>[];
  final search = ArticleSearch((term, offset) async {
    requests.add('$term@$offset');
    if (term == 'Flutter') return slow.future;
    final hits = catalog.where((title) => title.contains(term)).toList();
    final titles = hits.skip(offset).take(2).toList();
    final end = offset + titles.length;
    return (titles: titles, next: end < hits.length ? end : null);
  }, debounce: Duration.zero);

  final view = Effect((_) {
    final results = search.current.value;
    if (results == null) return;
    print('${results.term}: ${results.error.value ?? results.titles.value}');
  });
  try {
    search.keyword.value = 'Flutter';
    final previous = search.current.value!;
    await nextLoadingState(previous, true);
    search.keyword.value = 'Da';
    search.keyword.value = 'Dart';
    final results = search.current.value!;
    await nextLoadingState(results, false);
    await Future.wait([results.loadMore(), results.loadMore()]);
    final settled = nextLoadingState(previous, false);
    slow.complete((titles: ['Flutter forms'], next: null));
    await settled;
    print('Requests: $requests');
    print('After stale response: ${results.titles.value}');
  } finally {
    view.dispose();
    search.dispose();
  }
}

// Drive the console demo by observing actual request transitions. A zero-delay
// timer alone does not guarantee that the first page has finished loading.
Future<void> nextLoadingState(SearchResults results, bool expected) {
  final done = Completer<void>();
  void changed() {
    if (results.loading.value != expected) return;
    results.loading.removeListener(changed);
    done.complete();
  }

  results.loading.addListener(changed);
  return done.future;
}
