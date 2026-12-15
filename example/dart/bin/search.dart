import 'dart:async';

import 'package:oref/oref.dart';
import 'package:oref_examples/search.dart';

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
  }, debounce: .zero);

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
