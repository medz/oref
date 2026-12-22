import 'package:oref/oref.dart';

typedef Author = ({String id, String name, bool following});

/// The signed-in session owns this store. List and detail read the same author.
final class AuthorStore(
  final Future<Author> Function(String id) fetch,
  final Future<void> Function(String id, bool follow) write,
) extends Store {
  final opened = Signal<String?>(null);
  late final authors = collection((Author author) => author.id);
  late final author = authors.one(() => opened.value, fetch);
  late final follow = authors.update(
    write,
    (author, bool on) => (id: author.id, name: author.name, following: on),
  );
}
