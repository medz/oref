import 'package:material_ui/material_ui.dart';
import 'package:oref/flutter.dart';

import 'shared.dart';

final class ArticleStore(final ArticleApi api) extends Store {
  final term = Signal('');
  late final articles = collection((Article article) => article.id);

  late final results = articles.pages(
    () => term.value.trim().isEmpty ? null : term.value.trim(),
    api.search,
    debounce: searchDelay,
    freshFor: resultsLifetime,
  );

  late final favorite = articles.update(
    api.setFavorite,
    (article, bool on) => article.copyWith(favorite: on),
  );
  late final rename = articles.update(
    api.rename,
    (article, String title) => article.copyWith(title: title),
    optimistic: false,
  );
  late final create = articles.insert(api.create);
  late final delete = articles.delete(api.delete);
}

final class ArticleEditor(final ArticleStore store, [final String? id]) {
  late final title = Field(
    id == null ? '' : store.articles[id!]!.title,
    validate: (text) => text.trim().isEmpty ? 'Enter a title' : null,
  );
  late final form = FormModel<void>(
    [title],
    () =>
        id == null ? store.create(title.value) : store.rename(id!)(title.value),
    fieldErrors: (error) =>
        error is TitleTaken ? {title: 'Already used'} : const {},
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
      newArticle: (_) => const _Editor(),
      results: Watch(
        (_) => ResultsView(
          ids: store.results.items,
          loading: store.results.loading,
          error: store.results.error,
          hasMore: store.results.hasMore,
          onRetry: store.results.retry,
          onLoadMore: store.results.loadMore,
          onRefresh: store.results.refresh,
          row: (id) => Watch((_) {
            final article = store.articles[id]!;
            return ArticleRow(
              article: article,
              onFavorite: () => store.favorite(id)(!article.favorite),
              editor: (_) => _Editor(id),
            );
          }),
        ),
      ),
    );
  }
}

class const _Editor([final String? id]) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final store = context.store<ArticleStore>();
    return Local(
      create: () => ArticleEditor(store, id),
      builder: (_, editor) {
        final ArticleEditor(:title, :form) = editor;
        final article = id == null ? null : store.articles[id!];
        return EditorPage(
          title: TextFieldBuilder(
            field: title,
            builder: (_, controller) => TextField(
              controller: controller,
              decoration: InputDecoration(errorText: title.error),
            ),
          ),
          save: SaveBar(
            onSave: form.dirty && form.canSubmit ? form.submit : null,
            failed: form.error != null,
          ),
          actions: [
            if (article != null) ...[
              FavoriteButton(
                article.favorite,
                () => store.favorite(article.id)(!article.favorite),
              ),
              DeleteButton(() => store.delete(article.id)),
            ],
          ],
        );
      },
    );
  }
}
