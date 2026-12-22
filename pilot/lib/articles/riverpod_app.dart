import 'package:clock/clock.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'shared.dart';

final apiProvider = Provider<ArticleApi>((_) => throw UnimplementedError());

final termProvider = NotifierProvider<TermNotifier, String>(TermNotifier.new);

class TermNotifier() extends Notifier<String> {
  @override
  String build() => '';
  void change(String term) => state = term.trim();
}

typedef Results = ({String term, List<String> ids, int? next, DateTime at});

final resultsProvider = AsyncNotifierProvider<ResultsNotifier, Results>(
  ResultsNotifier.new,
);

class ResultsNotifier() extends AsyncNotifier<Results> {
  final _cache = <String, Results>{};

  @override
  Future<Results> build() async {
    final ref = this.ref;
    final term = ref.watch(termProvider);
    if (term.isEmpty) {
      return (term: term, ids: const <String>[], next: null, at: clock.now());
    }
    _cache.removeWhere(
      (_, entry) => clock.now().difference(entry.at) >= resultsLifetime,
    );
    if (_cache[term] case final hit?) return hit;
    await Future<void>.delayed(searchDelay);
    // A newer build ignores this result, so its value does not matter.
    if (!ref.mounted) return state.requireValue;
    return _fetch(ref, term);
  }

  Future<Results> _fetch(Ref ref, String term, [Results? base]) async {
    final articles = ref.read(articlesProvider.notifier);
    final started = articles.revision;
    final page = await ref.read(apiProvider).search(term, base?.next);
    final results = (
      term: term,
      ids: [...?base?.ids, for (final article in page.items) article.id],
      next: page.next,
      at: base?.at ?? clock.now(),
    );
    if (ref.mounted) {
      articles.addAll(page.items, started);
      _cache[term] = results;
    }
    return results;
  }

  bool get hasMore =>
      state.value?.next != null && state.value!.term == ref.read(termProvider);

  Future<void> loadMore() async {
    if (state.isLoading || !hasMore) return;
    final ref = this.ref;
    final base = state.requireValue;
    state = const AsyncLoading();
    final next = await AsyncValue.guard(() => _fetch(ref, base.term, base));
    if (ref.mounted) state = next;
  }

  Future<void> retry() => hasMore ? loadMore() : refresh();

  Future<void> refresh() async {
    _cache.remove(ref.read(termProvider));
    ref.invalidateSelf();
    await future.then((_) {}, onError: (_) {});
  }
}

final articlesProvider =
    NotifierProvider<ArticlesNotifier, Map<String, Article>>(
      ArticlesNotifier.new,
    );

class ArticlesNotifier() extends Notifier<Map<String, Article>> {
  final _favoriting = <String>{};
  final _writing = <String>[];
  final _written = <String, int>{};
  int revision = 0;

  @override
  Map<String, Article> build() => const {};

  /// Skips articles whose writes overlap a read started at [readRevision].
  void addAll(List<Article> found, int readRevision) => state = {
    ...state,
    for (final article in found)
      if (!_writing.contains(article.id) &&
          (_written[article.id] ?? 0) <= readRevision)
        article.id: article,
  };

  Future<void> write(String id, Future<void> Function() send) async {
    _writing.add(id);
    try {
      await send();
    } finally {
      _writing.remove(id);
      _written[id] = ++revision;
    }
  }

  void update(String id, {String? title, bool? favorite}) => state = {
    ...state,
    id: state[id]!.copyWith(title: title, favorite: favorite),
  };

  Future<void> toggleFavorite(String id) async {
    if (!_favoriting.add(id)) return;
    final on = !state[id]!.favorite;
    update(id, favorite: on);
    try {
      final api = ref.read(apiProvider);
      await write(id, () => api.setFavorite(id, on));
    } catch (_) {
      if (ref.mounted) update(id, favorite: !on);
    } finally {
      _favoriting.remove(id);
    }
  }
}

final renameProvider =
    NotifierProvider.family<RenameNotifier, AsyncValue<void>, String>(
      RenameNotifier.new,
    );

class RenameNotifier(final String id) extends Notifier<AsyncValue<void>> {
  @override
  AsyncValue<void> build() => const AsyncData(null);

  Future<void> save(String title) async {
    if (state.isLoading) return;
    state = const AsyncLoading();
    final api = ref.read(apiProvider);
    final articles = ref.read(articlesProvider.notifier);
    final saved = await AsyncValue.guard(
      () => articles.write(id, () => api.rename(id, title)),
    );
    if (!ref.mounted) return;
    if (saved.hasValue) articles.update(id, title: title);
    state = saved;
  }
}

final draftProvider = NotifierProvider.autoDispose
    .family<DraftNotifier, String, String>(DraftNotifier.new);

class DraftNotifier(final String id) extends Notifier<String> {
  @override
  String build() => ref.read(articlesProvider)[id]!.title;
  void change(String title) => state = title;
}

final canSaveProvider = Provider.autoDispose.family<bool, String>((ref, id) {
  final saved = ref.watch(articlesProvider.select((all) => all[id]!.title));
  // Watch the draft unconditionally, or it is disposed during a save.
  final draft = ref.watch(draftProvider(id));
  return !ref.watch(renameProvider(id)).isLoading && draft != saved;
});

class RiverpodApp(
  final ArticleApi api,
  final VoidCallback switchAccount, {
  super.key,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) => ProviderScope(
    retry: (_, _) => null,
    overrides: [apiProvider.overrideWithValue(api)],
    child: MaterialApp(home: _Search(switchAccount)),
  );
}

class const _Search(final VoidCallback switchAccount) extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) => SearchPage(
    onChanged: ref.read(termProvider.notifier).change,
    onSwitchAccount: switchAccount,
    results: Consumer(
      builder: (_, ref, _) {
        final results = ref.watch(resultsProvider);
        final notifier = ref.read(resultsProvider.notifier);
        // hasMore also depends on the term, which can change on its own.
        ref.watch(termProvider);
        return ResultsView(
          ids: results.value?.ids ?? const [],
          loading: results.isLoading,
          error: results.isLoading ? null : results.error,
          hasMore: notifier.hasMore,
          onRetry: notifier.retry,
          onLoadMore: notifier.loadMore,
          onRefresh: notifier.refresh,
          row: _Row.new,
        );
      },
    ),
  );
}

class const _Row(final String id) extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) => ArticleRow(
    article: ref.watch(articlesProvider.select((all) => all[id]!)),
    onFavorite: () => ref.read(articlesProvider.notifier).toggleFavorite(id),
    editor: (_) => _Editor(id),
  );
}

class const _Editor(final String id) extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) => EditorPage(
    initialTitle: ref.read(draftProvider(id)),
    onChanged: (text) => ref.read(draftProvider(id).notifier).change(text),
    favorite: Consumer(
      builder: (_, ref, _) => FavoriteButton(
        ref.watch(articlesProvider.select((all) => all[id]!.favorite)),
        () => ref.read(articlesProvider.notifier).toggleFavorite(id),
      ),
    ),
    save: Consumer(
      builder: (_, ref, _) => SaveBar(
        onSave: ref.watch(canSaveProvider(id))
            ? () => ref
                  .read(renameProvider(id).notifier)
                  .save(ref.read(draftProvider(id)))
            : null,
        error: ref.watch(renameProvider(id)).error,
      ),
    ),
  );
}
