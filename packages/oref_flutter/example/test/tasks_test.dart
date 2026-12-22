import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:oref_flutter_tasks/main.dart';

void main() {
  testWidgets('local, shared and global state update their readers', (
    tester,
  ) async {
    await tester.pumpWidget(const TasksApp());
    await tester.enterText(find.byType(TextField), 'Write docs');
    await tester.pump();
    await tester.tap(find.text('Add'));
    await tester.pump();
    expect(find.text('1 left'), findsOneWidget);
    await tester.tap(find.byType(CheckboxListTile));
    await tester.pump();
    expect(find.text('0 left'), findsOneWidget);
    await tester.tap(find.byTooltip('Toggle theme'));
    await tester.pumpAndSettle();
    final page = tester.element(find.byType(TasksPage));
    expect(Theme.of(page).brightness, Brightness.dark);
    expect(find.text('0 left'), findsOneWidget);
  });
}
