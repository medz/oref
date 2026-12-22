import 'package:oref/oref.dart';

final class ArticleSearch(
  final Future<Paged<int, String>> Function(String term, int? offset) find, {
  final Duration debounce = const .new(milliseconds: 300),
}) extends Store {
  final keyword = Signal('');
  late final results = pages(
    () {
      final term = keyword.value.trim();
      return term.isEmpty ? null : term;
    },
    find,
    debounce: debounce,
  );
}
