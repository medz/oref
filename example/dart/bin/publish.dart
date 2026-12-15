import 'package:oref/oref.dart';
import 'package:oref_examples/newsroom.dart';
import 'package:oref_examples/publish.dart';

Future<void> main() async {
  final server = await LocalNewsroom.start();
  final view = ReactiveScope();
  try {
    final editor = ArticleEditor(server.client);
    final article = await editor.open('123');
    view.run(() {
      Effect((_) {
        final draft = article.value;
        print(
          'v${draft.revision} ${draft.title} [${draft.channel ?? "draft"}]',
        );
      });
      Effect((_) {
        if (editor.publish.running.value) {
          print('Publishing…');
        } else if (editor.publish.error.value is RevisionConflict) {
          print('Publish rejected (HTTP 412). Reloading before retry.');
        }
      });
    });

    server.revise('Dart at the edge, revised');
    try {
      await editor.publish('123', channel: 'tech');
    } on RevisionConflict {
      await editor.open('123');
      await editor.publish('123', channel: 'tech', notify: false);
    }
    print('Notifications queued: ${server.notifications.length}');
  } finally {
    view.dispose();
    await server.close();
  }
}
