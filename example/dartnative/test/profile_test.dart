import 'package:dartnative/dartnative.dart';
import 'package:dartnative/testing.dart';
import 'package:listen/listen.dart' as listen;
import 'package:oref_dartnative_example/profile_page.dart';
import 'package:oref_dartnative_example/watch.dart';
import 'package:oref_examples/profile.dart';
import 'package:test/test.dart';

void main() {
  test('the save bar updates without rebuilding the form', () {
    return WidgetTester.run((tester) async {
      await tester.pumpWidget(App(home: ProfilePage(demoEditor())));
      final name = find.byType(TextFormField).first;
      final original = tester.widget<TextFormField>(name);
      expect(find.text('All changes saved').evaluate(), hasLength(1));

      await tester.enterText(find.byType(TextField).last, 'Editor');
      await tester.pump();

      expect(find.text('Unsaved changes').evaluate(), hasLength(1));
      expect(tester.widget<TextFormField>(name), same(original));
    });
  });

  test('watch keeps one status listener until unmount', () {
    return WidgetTester.run((tester) async {
      final status = _Status();
      await tester.pumpWidget(
        App(
          home: Builder(
            builder: (context) => Text(status.watch(context).message),
          ),
        ),
      );
      expect(status.listeners, hasLength(1));

      for (final next in SaveStatus.values.skip(1)) {
        status.value = next;
        status.listeners.single();
        await tester.pump();
        expect(find.text(next.message).evaluate(), hasLength(1));
        expect(status.listeners, hasLength(1));
      }

      await tester.pumpWidget(const App(home: SizedBox()));
      expect(status.listeners, isEmpty);
    });
  });
}

final class _Status() implements listen.ValueListenable<SaveStatus> {
  final listeners = <VoidCallback>[];

  @override
  var value = SaveStatus.saved;

  @override
  void addListener(VoidCallback listener) => listeners.add(listener);

  @override
  void removeListener(VoidCallback listener) => listeners.remove(listener);
}
