import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oref_examples/profile.dart';
import 'package:oref_flutter_example/main.dart';

void main() {
  testWidgets('Save follows edits made during an in-flight request', (
    tester,
  ) async {
    await tester.pumpWidget(ProfileApp(demoEditor()));
    final fields = find.byType(TextFormField);
    final save = find.byType(FilledButton);
    bool enabled() => tester.widget<FilledButton>(save).onPressed != null;

    expect(enabled(), isFalse);
    await tester.enterText(fields.first, ' ');
    await tester.pump();
    expect(find.text('Enter a name'), findsOneWidget);
    expect(enabled(), isFalse);

    await tester.enterText(fields.first, 'Lin');
    await tester.pump();
    expect(enabled(), isTrue);
    await tester.tap(save);
    await tester.pump();
    expect(find.text('Saving…'), findsOneWidget);
    expect(enabled(), isFalse);

    await tester.enterText(fields.last, 'Editor');
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Editor'), findsOneWidget);
    expect(enabled(), isTrue);
    await tester.tap(save);
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('All changes saved'), findsOneWidget);
    expect(enabled(), isFalse);
  });
}
