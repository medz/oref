import 'package:oref/oref.dart';

import 'newsroom.dart';

final class ArticleEditor(final NewsroomClient api) {
  final _drafts = <String, Signal<Article>>{};

  late final open = Command((String id) async => _accept(await api.fetch(id)));
  late final publish = Command(_publish);

  Future<Article> _publish(
    String id, {
    required String channel,
    required bool notify,
  }) async {
    final draft = _drafts[id]?.value;
    if (draft == null || draft.channel != null) {
      throw StateError('Open an unpublished draft first.');
    }
    final published = await api.publish(
      draft,
      channel: channel,
      notify: notify,
    );
    _accept(published);
    return published;
  }

  // Detail and list views keep their original reference across refreshes.
  Readable<Article> _accept(Article article) {
    final slot = _drafts[article.id] ??= Signal(article);
    if (article.revision > slot.value.revision) slot.value = article;
    return slot;
  }
}

// One typed forwarding signature for the newsroom. Only this layer owns the
// default for notify. No extension on Function or application names in Oref.
typedef Publication<R> = Future<R> Function(
  String id, {
  required String channel,
  required bool notify,
});

extension PublishCall<R> on Command<Publication<R>> {
  Future<R> call(String id, {required String channel, bool notify = true}) =>
      run((send) => send(id, channel: channel, notify: notify));
}
