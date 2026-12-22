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
    var result = await publish((channel: 'tech', notify: true));
    if (result case Failed(error: RevisionConflict())) {
      print('Publish rejected (HTTP 412). Reloading before retry.');
      await store.article.refresh();
      if (store.article.error case final error?) {
        print('Not published, because the reload failed: $error');
        return;
      }
      result = await publish((channel: 'tech', notify: false));
    }
    if (result case Failed(:final error)) print('Not published: $error');
    print('Notifications queued: ${server.notifications.length}');
  } finally {
    store.dispose();
    await server.close();
  }
}
