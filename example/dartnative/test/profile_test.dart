import 'package:dartnative/dartnative.dart';
import 'package:dartnative/testing.dart';
import 'package:oref_dartnative_example/profile_page.dart';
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
}
