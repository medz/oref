import 'package:material_ui/material_ui.dart';

final class Article({
  required final String id,
  required final String title,
  final bool favorite = false,
}) {
  Article copyWith({String? title, bool? favorite}) => Article(
    id: id,
    title: title ?? this.title,
    favorite: favorite ?? this.favorite,
  );
}

typedef ArticlePage = ({List<Article> items, int? next});

/// One signed-in account's access to the server.
abstract interface class ArticleApi() {
  Future<ArticlePage> search(String term, int? cursor);
  Future<void> setFavorite(String id, bool favorite);
  Future<void> rename(String id, String title);
}

const searchDelay = Duration(milliseconds: 300);
const resultsLifetime = Duration(minutes: 1);

typedef CreateApp = Widget Function(ArticleApi api, VoidCallback switchAccount);

/// Gives each account its own app state by replacing the whole subtree.
class AccountHost({
  required final List<ArticleApi> accounts,
  required final CreateApp app,
  super.key,
}) extends StatefulWidget {
  @override
  State<AccountHost> createState() => _AccountHostState();
}

class _AccountHostState() extends State<AccountHost> {
  int _account = 0;

  void _switch() =>
      setState(() => _account = (_account + 1) % widget.accounts.length);

  @override
  Widget build(BuildContext context) => KeyedSubtree(
    key: ValueKey(_account),
    child: widget.app(widget.accounts[_account], _switch),
  );
}

// Both apps use these widgets, so only state and binding code differs.

class SearchPage({
  required final ValueChanged<String> onChanged,
  required final VoidCallback onSwitchAccount,
  required final Widget results,
  super.key,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: TextField(onChanged: onChanged),
      actions: [
        IconButton(
          onPressed: onSwitchAccount,
          icon: const Icon(Icons.switch_account),
        ),
      ],
    ),
    body: results,
  );
}

class ResultsView({
  required final List<String> ids,
  required final bool loading,
  required final Object? error,
  required final bool hasMore,
  required final VoidCallback onRetry,
  required final VoidCallback onLoadMore,
  required final RefreshCallback onRefresh,
  required final Widget Function(String id) row,
  super.key,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) => Column(
    children: [
      if (loading) const LinearProgressIndicator(),
      if (error != null)
        TextButton(onPressed: onRetry, child: const Text('Retry')),
      Expanded(
        child: RefreshIndicator(
          onRefresh: onRefresh,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            children: [
              for (final id in ids) row(id),
              if (hasMore)
                TextButton(
                  onPressed: onLoadMore,
                  child: const Text('Load more'),
                ),
            ],
          ),
        ),
      ),
    ],
  );
}

class ArticleRow({
  required final Article article,
  required final VoidCallback onFavorite,
  required final WidgetBuilder editor,
  super.key,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) => ListTile(
    title: Text(article.title),
    trailing: FavoriteButton(article.favorite, onFavorite),
    onTap: () =>
        Navigator.of(context).push(MaterialPageRoute<void>(builder: editor)),
  );
}

class FavoriteButton(final bool value, final VoidCallback onPressed)
    extends StatelessWidget {
  @override
  Widget build(BuildContext context) => IconButton(
    onPressed: onPressed,
    icon: Icon(value ? Icons.star : Icons.star_border),
  );
}

class EditorPage({
  required final String initialTitle,
  required final ValueChanged<String> onChanged,
  required final Widget favorite,
  required final Widget save,
  super.key,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(actions: [favorite]),
    body: Column(
      children: [
        TextFormField(initialValue: initialTitle, onChanged: onChanged),
        save,
      ],
    ),
  );
}

class SaveBar({
  required final VoidCallback? onSave,
  required final Object? error,
  super.key,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) => Column(
    children: [
      if (error != null) const Text('Could not save'),
      FilledButton(onPressed: onSave, child: const Text('Save')),
    ],
  );
}
