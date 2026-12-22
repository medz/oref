import 'package:oref/oref.dart';
import 'package:oref_examples/newsroom.dart';
import 'package:oref_examples/publish.dart';

Future<void> main() async {
  final server = await LocalNewsroom.start();
  final store = Newsroom(server.client);
  try {
    store.opened.value = '123';
    await store.article.refresh();
    store.run(
      () => Effect((_) {
        final (:revision, :title, :channel, id: _) = store.articles['123']!;
        print('v$revision $title [${channel ?? "draft"}]');
      }),
    );

    server.revise('Dart at the edge, revised');
    final publish = store.publish('123');
    if (await publish((channel: 'tech', notify: true)) case Failed(
      error: RevisionConflict(),
    )) {
      print('Publish rejected (HTTP 412). Reloading before retry.');
      await store.article.refresh();
      final retry = await publish((channel: 'tech', notify: false));
      if (retry case Failed(:final error)) print('Still not published: $error');
    }
    print('Notifications queued: ${server.notifications.length}');
  } finally {
    store.dispose();
    await server.close();
  }
}
