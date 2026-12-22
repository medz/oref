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
      ids: {
        ...?base?.ids,
        for (final article in page.items) article.id,
      }.toList(),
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

final articleIdsProvider = Provider(
  (ref) => ref.watch(articlesProvider).keys.toSet(),
);

class ArticlesNotifier() extends Notifier<Map<String, Article>> {
  final _favoriting = <String>{};
  final _writing = <String>[];
  final _written = <String, int>{};
  final _deleted = <String, Article>{};
  int revision = 0;

  @override
  Map<String, Article> build() => const {};

  /// Skips articles whose writes overlap a read started at [readRevision].
  void addAll(List<Article> found, int readRevision) => state = {
    ...state,
    for (final article in found)
      if (!_deleted.containsKey(article.id) &&
          !_writing.contains(article.id) &&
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

  void update(String id, {String? title, bool? favorite}) {
    // A write can settle while the article is hidden by a pending delete.
    if (_deleted[id] case final article?) {
      _deleted[id] = article.copyWith(title: title, favorite: favorite);
    } else {
      add(state[id]!.copyWith(title: title, favorite: favorite));
    }
  }

  void add(Article article) => state = {...state, article.id: article};

  Future<void> delete(String id) async {
    final api = ref.read(apiProvider);
    _deleted[id] = state[id]!;
    state = {...state}..remove(id);
    try {
      await api.delete(id);
    } catch (_) {
      if (ref.mounted) add(_deleted.remove(id)!);
    }
  }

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

typedef Draft = ({
  String title,
  String saved,
  bool touched,
  bool taken,
  bool saving,
  bool failed,
});

final draftProvider = NotifierProvider.autoDispose
    .family<DraftNotifier, Draft, String?>(DraftNotifier.new);

class DraftNotifier(final String? id) extends Notifier<Draft> {
  @override
  Draft build() {
    final title = id == null ? '' : ref.read(articlesProvider)[id]!.title;
    return (
      title: title,
      saved: title,
      touched: false,
      taken: false,
      saving: false,
      failed: false,
    );
  }

  void change(String title) => state = _copy(title: title, taken: false);

  bool get _empty => state.title.trim().isEmpty;

  String? get titleError {
    if (!state.touched) return null;
    if (_empty) return 'Enter a title';
    return state.taken ? 'Already used' : null;
  }

  bool get canSave =>
      !state.saving && !state.taken && !_empty && state.title != state.saved;

  Future<void> save() async {
    // The request must finish even if the page and this notifier go away.
    final link = ref.keepAlive();
    final api = ref.read(apiProvider);
    final articles = ref.read(articlesProvider.notifier);
    final results = ref.read(resultsProvider.notifier);
    final title = state.title;
    state = _copy(saving: true, failed: false);
    try {
      if (id case final id?) {
        await articles.write(id, () => api.rename(id, title));
        if (!ref.mounted) return;
        articles.update(id, title: title);
      } else {
        final article = await api.create(title);
        if (!ref.mounted) return;
        articles.add(article);
        results.refresh();
      }
      state = _copy(saved: title, saving: false);
    } on TitleTaken {
      if (ref.mounted) {
        state = _copy(taken: state.title == title, saving: false);
      }
    } catch (_) {
      if (ref.mounted) state = _copy(failed: true, saving: false);
    } finally {
      link.close();
    }
  }

  Draft _copy({
    String? title,
    String? saved,
    bool? taken,
    bool? saving,
    bool? failed,
  }) => (
    title: title ?? state.title,
    saved: saved ?? state.saved,
    touched: true,
    taken: taken ?? state.taken,
    saving: saving ?? state.saving,
    failed: failed ?? state.failed,
  );
}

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
    newArticle: (_) => const _Editor(),
    results: Consumer(
      builder: (_, ref, _) {
        final results = ref.watch(resultsProvider);
        final ids = ref.watch(articleIdsProvider);
        final notifier = ref.read(resultsProvider.notifier);
        // hasMore also depends on the term, which can change on its own.
        ref.watch(termProvider);
        return ResultsView(
          ids: [
            for (final id in results.value?.ids ?? const <String>[])
              if (ids.contains(id)) id,
          ],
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
  Widget build(BuildContext context, WidgetRef ref) {
    final article = ref.watch(articlesProvider.select((all) => all[id]));
    // A deleted article reaches its row before the list drops the row.
    if (article == null) return const SizedBox.shrink();
    return ArticleRow(
      article: article,
      onFavorite: () => ref.read(articlesProvider.notifier).toggleFavorite(id),
      editor: (_) => _Editor(id),
    );
  }
}

class const _Editor([final String? id]) extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(draftProvider(id));
    final draft = ref.read(draftProvider(id).notifier);
    final article = ref.watch(articlesProvider.select((all) => all[id]));
    final articles = ref.read(articlesProvider.notifier);
    return EditorPage(
      title: TextFormField(
        initialValue: state.title,
        onChanged: draft.change,
        decoration: InputDecoration(errorText: draft.titleError),
      ),
      save: SaveBar(
        onSave: draft.canSave ? draft.save : null,
        failed: state.failed,
      ),
      actions: [
        if (article != null) ...[
          FavoriteButton(
            article.favorite,
            () => articles.toggleFavorite(article.id),
          ),
          DeleteButton(() => articles.delete(article.id)),
        ],
      ],
    );
  }
}
