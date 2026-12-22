import 'package:material_ui/material_ui.dart';
import 'package:oref/oref.dart';

import '../kit/entities.dart';
import '../kit/flutter.dart';
import '../kit/store.dart';
import 'shared.dart';

final class ArticleStore(final ArticleApi api) extends Store {
  final term = Signal('');
  final articles = Entities((Article article) => article.id);

  late final results = pages(
    () => term.value.trim().isEmpty ? null : term.value.trim(),
    articles.page(api.search),
    debounce: searchDelay,
    cacheFor: resultsLifetime,
  );

  late final favorite = articles.edit(
    api.setFavorite,
    apply: (article, bool on) => article.copyWith(favorite: on),
    undo: (article, bool on) => article.copyWith(favorite: !on),
  );

  late final rename = articles.edit(
    api.rename,
    apply: (article, String title) => article.copyWith(title: title),
  );
}

final class TitleEditor(final ArticleStore store, final String id)
    extends Store {
  late final title = Signal(store.articles[id].title);
  late final save = store.rename(id);
  late final canSave = Computed(
    () => !save.running.value && title.value != store.articles[id].title,
  );
}

class OrefApp(
  final ArticleApi api,
  final VoidCallback switchAccount, {
  super.key,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) => StoreProvider(
    create: (_) => ArticleStore(api),
    child: MaterialApp(home: _Search(switchAccount)),
  );
}

class const _Search(final VoidCallback switchAccount) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final store = context.store<ArticleStore>();
    return SearchPage(
      onChanged: (text) => store.term.value = text,
      onSwitchAccount: switchAccount,
      results: Watch(
        (_) => ResultsView(
          ids: store.results.items,
          loading: store.results.loading,
          error: store.results.error,
          hasMore: store.results.hasMore,
          onRetry: store.results.retry,
          onLoadMore: store.results.loadMore,
          onRefresh: store.results.refresh,
          row: (id) => Watch(
            (_) => ArticleRow(
              article: store.articles[id],
              onFavorite: () =>
                  store.favorite(id)(!store.articles[id].favorite),
              editor: (_) => StoreProvider(
                create: (_) => TitleEditor(store, id),
                child: const _Editor(),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class const _Editor() extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final editor = context.store<TitleEditor>();
    final TitleEditor(:store, :id) = editor;
    return EditorPage(
      initialTitle: editor.title.value,
      onChanged: (text) => editor.title.value = text,
      favorite: Watch((_) {
        final on = store.articles[id].favorite;
        return FavoriteButton(on, () => store.favorite(id)(!on));
      }),
      save: Watch(
        (_) => SaveBar(
          onSave: editor.canSave.value
              ? () => editor.save(editor.title.value)
              : null,
          error: editor.save.error.value,
        ),
      ),
    );
  }
}
