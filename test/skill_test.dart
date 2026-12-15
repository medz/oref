import 'package:test/test.dart';

import '../skills/oref-state-management/assets/name_editor.dart';

void main() {
  test(
    'name validation stays local and unexpected failures keep their stack',
    () async {
      final failure = StateError('Service unavailable');
      final origin = StackTrace.current;
      final reports = <(Object, StackTrace)>[];
      final editor = NameEditor((name) async {
        if (name == 'admin') throw NameUnavailable();
        if (name == 'offline') Error.throwWithStackTrace(failure, origin);
      }, (error, stack) => reports.add((error, stack)));

      editor.name.value = 'admin';
      await editor.submit();
      expect(editor.message.value, 'Choose another name');
      expect(reports, isEmpty);

      editor.name.value = 'offline';
      await editor.submit();
      expect(editor.message.value, 'Save failed. Try again.');
      expect(reports.single.$1, same(failure));
      expect(reports.single.$2.toString(), origin.toString());

      editor.name.value = 'Lin';
      await editor.submit();
      expect(editor.message.value, 'Saved');
      expect(reports, hasLength(1));
    },
  );
}
