import 'package:oref/oref.dart';
import 'package:oref_examples/search.dart';

const _catalog = ['Dart streams', 'Flutter forms', 'Dart isolates', 'Dart AOT'];

Future<void> main() async {
  final requests = <String>[];
  final search = ArticleSearch((term, offset) async {
    requests.add('$term@${offset ?? 0}');
    // The answer for Flutter arrives after the ones for Dart.
    if (term == 'Flutter') await _pause(200);
    final hits = _catalog.where((title) => title.contains(term)).toList();
    final end = (offset ?? 0) + 2;
    return (
      items: hits.skip(offset ?? 0).take(2).toList(),
      next: end < hits.length ? end : null,
    );
  }, debounce: const Duration(milliseconds: 20));

  try {
    search.run(() => Effect((_) => print(search.results.items)));
    search.keyword.value = 'Flutter';
    await _pause(50);
    search.keyword.value = 'Da';
    search.keyword.value = 'Dart';
    await _pause(50);
    await [search.results.loadMore(), search.results.loadMore()].wait;
    await _pause(200);
    print('Requests: $requests');
  } finally {
    search.dispose();
  }
}

Future<void> _pause(int milliseconds) =>
    Future.delayed(Duration(milliseconds: milliseconds));
