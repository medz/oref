import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:oref/testing.dart';
import 'package:oref_pilot/articles/oref_app.dart';
import 'package:oref_pilot/articles/riverpod_app.dart';
import 'package:oref_pilot/articles/shared.dart';

final class FakeApi() implements ArticleApi {
  final searches = FakeRequests<(String, int?), ArticlePage>();
  final favorites = FakeRequests<(String, bool), void>();
  final renames = FakeRequests<(String, String), void>();
  final creates = FakeRequests<String, Article>();
  final deletes = FakeRequests<String, void>();

  @override
  Future<ArticlePage> search(String term, int? cursor) =>
      searches((term, cursor));
  @override
  Future<void> setFavorite(String id, bool on) => favorites((id, on));
  @override
  Future<void> rename(String id, String title) => renames((id, title));
  @override
  Future<Article> create(String title) => creates(title);
  @override
  Future<void> delete(String id) => deletes(id);
}

void main() {
  _behavesCorrectly('Oref', OrefApp.new);
  _behavesCorrectly('Riverpod', RiverpodApp.new);
}

final _star = find.byIcon(Icons.star);
final _outline = find.byIcon(Icons.star_border);
final _save = find.byType(FilledButton);

ArticlePage _page(String id, String title, {int? next}) =>
    (items: [Article(id: id, title: title)], next: next);

void _behavesCorrectly(String name, CreateApp create) => group(name, () {
  late FakeApi api;
  late FakeApi other;
  setUp(() => (api, other) = (FakeApi(), FakeApi()));
  Widget app() => AccountHost(accounts: [api, other], app: create);

  Future<void> search(WidgetTester tester, String term) async {
    await tester.enterText(find.byType(TextField), term);
    await tester.pump();
    await tester.pump(searchDelay);
    await tester.pump();
  }

  Future<void> open(WidgetTester tester, {int? next}) async {
    await tester.pumpWidget(app());
    await search(tester, 'dart');
    api.searches.succeed(0, _page('1', 'Dart', next: next));
    await tester.pump();
    await tester.pump();
  }

  Future<void> openEditor(WidgetTester tester) async {
    await open(tester);
    await tester.tap(find.text('Dart'));
    await tester.pumpAndSettle();
  }

  bool canSave(WidgetTester tester) =>
      tester.widget<FilledButton>(_save).onPressed != null;

  testWidgets('debounces and ignores a late response', (tester) async {
    await tester.pumpWidget(app());
    await tester.enterText(find.byType(TextField), 'd');
    await tester.pump(const Duration(milliseconds: 100));
    await search(tester, 'da');
    await search(tester, 'dart');
    expect(api.searches.received, [('da', null), ('dart', null)]);
    api.searches.succeed(1, _page('1', 'Dart'));
    await tester.pump();
    api.searches.succeed(0, _page('2', 'Dance'));
    await tester.pumpAndSettle();
    expect(find.text('Dart'), findsOneWidget);
    expect(find.text('Dance'), findsNothing);
  });

  testWidgets('clears the results with the search text', (tester) async {
    await open(tester);
    expect(find.text('Dart'), findsOneWidget);
    await search(tester, '');
    expect(find.byType(ArticleRow), findsNothing);
    expect(api.searches.received, [('dart', null)]);
  });

  testWidgets('retries a failed search', (tester) async {
    await tester.pumpWidget(app());
    await search(tester, 'dart');
    api.searches.fail(0, 'offline');
    await tester.pump();
    await tester.pump();
    await tester.tap(find.text('Retry'));
    await tester.pump();
    await tester.pump(searchDelay);
    api.searches.succeed(1, _page('1', 'Dart'));
    await tester.pumpAndSettle();
    expect(find.text('Dart'), findsOneWidget);
    expect(find.text('Retry'), findsNothing);
  });

  testWidgets('shares a favorite and undoes only that field', (tester) async {
    await openEditor(tester);
    await tester.tap(_outline);
    await tester.pump();
    await tester.tap(_star);
    await tester.pump();
    expect(api.favorites.received, [('1', true)]);
    await tester.enterText(find.byType(TextField), 'Dart 3');
    await tester.pump();
    await tester.tap(_save);
    api.renames.succeed(0, null);
    await tester.pump();
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Dart 3'), findsOneWidget);
    expect(_star, findsOneWidget);
    api.favorites.fail(0, 'offline');
    await tester.pump();
    await tester.pump();
    expect(find.text('Dart 3'), findsOneWidget);
    expect(_outline, findsOneWidget);
  });

  testWidgets('keeps edits made during a save', (tester) async {
    await openEditor(tester);
    expect(canSave(tester), false);
    await tester.enterText(find.byType(TextField), 'Dart 3');
    await tester.pump();
    await tester.tap(_save);
    await tester.pump();
    expect(canSave(tester), false);
    await tester.enterText(find.byType(TextField), 'Dart 4');
    api.renames.succeed(0, null);
    await tester.pump();
    await tester.pump();
    expect(find.text('Dart 4'), findsOneWidget);
    expect(canSave(tester), true);
    expect(api.renames.received, [('1', 'Dart 3')]);
  });

  testWidgets('rejects only the title that was sent', (tester) async {
    await openEditor(tester);
    await tester.enterText(find.byType(TextField), 'Dart 3');
    await tester.pump();
    await tester.tap(_save);
    await tester.enterText(find.byType(TextField), 'Dart 4');
    api.renames.fail(0, TitleTaken());
    await tester.pumpAndSettle();
    expect(find.text('Already used'), findsNothing);
    expect(canSave(tester), true);
  });

  testWidgets('finishes a save after its page closes', (tester) async {
    await openEditor(tester);
    await tester.enterText(find.byType(TextField), 'Dart 3');
    await tester.pump();
    await tester.tap(_save);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Dart'), findsOneWidget);
    api.renames.succeed(0, null);
    await tester.pump();
    await tester.pump();
    expect(find.text('Dart 3'), findsOneWidget);
  });

  testWidgets('loads each page once and retries it', (tester) async {
    await open(tester, next: 1);
    await tester.tap(find.text('Load more'));
    await tester.tap(find.text('Load more'));
    api.searches.fail(1, 'offline');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Retry'));
    api.searches.succeed(2, _page('2', 'Dart SDK'));
    await tester.pumpAndSettle();
    expect(api.searches.received, [('dart', null), ('dart', 1), ('dart', 1)]);
    expect(find.byType(ArticleRow), findsNWidgets(2));
    expect(find.text('Load more'), findsNothing);
  });

  testWidgets('drops a page when the search changes', (tester) async {
    await open(tester, next: 1);
    await tester.tap(find.text('Load more'));
    await tester.enterText(find.byType(TextField), 'flutter');
    await tester.pump();
    api.searches.succeed(1, _page('2', 'Dart SDK', next: 2));
    await tester.pump();
    await tester.pump();
    expect(find.text('Dart SDK'), findsNothing);
    expect(find.text('Load more'), findsNothing);
    await tester.pump(searchDelay);
    api.searches.succeed(2, _page('3', 'Flutter'));
    await tester.pumpAndSettle();
    expect(find.byType(ArticleRow), findsOneWidget);
    expect(find.text('Flutter'), findsOneWidget);
  });

  testWidgets('reuses results until they expire', (tester) async {
    await open(tester);
    await search(tester, '');
    await tester.enterText(find.byType(TextField), 'dart');
    await tester.pump();
    await tester.pump();
    expect(find.text('Dart'), findsOneWidget);
    await search(tester, '');
    await tester.pump(resultsLifetime);
    await search(tester, 'dart');
    expect(api.searches.received, [('dart', null), ('dart', null)]);
    api.searches.succeed(1, _page('1', 'Dart'));
    await tester.pumpAndSettle();
  });

  testWidgets('refreshes from the first page', (tester) async {
    await open(tester, next: 1);
    await tester.tap(find.text('Load more'));
    api.searches.succeed(1, _page('2', 'Dart SDK'));
    await tester.pumpAndSettle();
    await tester.fling(find.text('Dart'), const Offset(0, 400), 1000);
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(searchDelay);
    api.searches.succeed(2, _page('3', 'Dart news'));
    await tester.pumpAndSettle();
    expect(find.byType(ArticleRow), findsOneWidget);
    expect(find.text('Dart news'), findsOneWidget);
  });

  testWidgets('keeps a saved title when an older read arrives', (tester) async {
    await open(tester, next: 1);
    await tester.tap(find.text('Load more'));
    await tester.tap(find.text('Dart'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.enterText(find.byType(TextField), 'Dart 3');
    await tester.pump();
    await tester.tap(_save);
    api.renames.succeed(0, null);
    await tester.pump();
    api.searches.succeed(1, _page('1', 'Dart', next: 2));
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Dart 3'), findsWidgets);
    expect(find.text('Dart'), findsNothing);

    // A read that starts after the write is newer and must be accepted.
    await tester.tap(find.text('Load more'));
    api.searches.succeed(2, _page('1', 'Dart 4'));
    await tester.pumpAndSettle();
    expect(find.text('Dart 4'), findsOneWidget);
  });

  testWidgets('keeps a pending favorite when a read arrives', (tester) async {
    await open(tester);
    await tester.tap(_outline);
    await tester.pump();
    await search(tester, 'dart sdk');
    api.searches.succeed(1, _page('1', 'Dart'));
    await tester.pumpAndSettle();
    expect(_star, findsOneWidget);
    api.favorites.fail(0, 'offline');
    await tester.pumpAndSettle();
    expect(_outline, findsOneWidget);
  });

  testWidgets('creates an article after fixing its title', (tester) async {
    await open(tester);
    await tester.tap(find.byIcon(Icons.add));
    await tester.pumpAndSettle();
    expect(find.text('Enter a title'), findsNothing);
    await tester.enterText(find.byType(TextField), 'Dart');
    await tester.enterText(find.byType(TextField), ' ');
    await tester.pump();
    expect(find.text('Enter a title'), findsOneWidget);
    expect(canSave(tester), false);
    await tester.enterText(find.byType(TextField), 'Dart');
    await tester.pump();
    await tester.tap(_save);
    api.creates.fail(0, TitleTaken());
    await tester.pumpAndSettle();
    expect(find.text('Already used'), findsOneWidget);
    expect(find.text('Could not save'), findsNothing);
    await tester.enterText(find.byType(TextField), 'Dart news');
    await tester.pump();
    await tester.tap(_save);
    api.creates.succeed(1, Article(id: '2', title: 'Dart news'));
    await tester.pump(const Duration(seconds: 1));
    expect(canSave(tester), false);
    await tester.pageBack();
    await tester.pump(const Duration(seconds: 1));
    api.searches.succeed(1, (
      items: [
        Article(id: '2', title: 'Dart news'),
        Article(id: '1', title: 'Dart'),
      ],
      next: null,
    ));
    await tester.pumpAndSettle();
    expect(find.byType(ArticleRow), findsNWidgets(2));
    expect(api.creates.received, ['Dart', 'Dart news']);
  });

  testWidgets('deletes at once and restores after a failure', (tester) async {
    await openEditor(tester);
    await tester.tap(_outline);
    await tester.tap(find.byIcon(Icons.delete));
    await tester.pumpAndSettle();
    expect(find.byType(ArticleRow), findsNothing);
    api.favorites.fail(0, 'offline');
    await tester.pumpAndSettle();
    api.deletes.fail(0, 'offline');
    await tester.pumpAndSettle();
    expect(find.text('Dart'), findsOneWidget);
    expect(_outline, findsOneWidget);
  });

  testWidgets('keeps accounts apart', (tester) async {
    await open(tester, next: 1);
    await tester.tap(_outline);
    await tester.tap(find.text('Load more'));
    await tester.pump();
    await tester.tap(find.byIcon(Icons.switch_account));
    await tester.pumpAndSettle();
    expect(find.byType(ArticleRow), findsNothing);
    await search(tester, 'dart');
    other.searches.succeed(0, _page('1', 'Dart for Bob'));
    api.favorites.fail(0, 'offline');
    api.searches.succeed(1, _page('1', 'Dart for Ann'));
    await tester.pumpAndSettle();
    expect(find.text('Dart for Bob'), findsOneWidget);
    expect(_outline, findsOneWidget);
  });
});
