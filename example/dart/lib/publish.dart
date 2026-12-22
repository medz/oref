import 'package:oref/oref.dart';

import 'newsroom.dart';

typedef Publication = ({String channel, bool notify});

final class Newsroom(final NewsroomClient api) extends Store {
  final opened = Signal<String?>(null);
  late final articles = collection((Article article) => article.id);
  late final article = articles.one(() => opened.value, api.fetch);

  // The server checks the revision and answers with the published article.
  late final publish = articles.update(
    (id, Publication to) {
      final article = articles[id]!;
      if (article.channel != null) throw StateError('Already published.');
      return api.publish(article, channel: to.channel, notify: to.notify);
    },
    (article, Publication to) => (
      id: article.id,
      title: article.title,
      revision: article.revision,
      channel: to.channel,
    ),
    optimistic: false,
  );
}
