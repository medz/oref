import 'package:test/test.dart';

import '../skills/oref-state-management/assets/name_editor.dart';

void main() {
  test('the editor tells name problems from failed requests', () async {
    final editor = NameEditor((name) async {
      if (name == 'admin') throw NameUnavailable();
      if (name == 'offline') throw StateError('Service unavailable');
    });
    Future<String> submit(String name) async {
      editor.name.value = name;
      await editor.form.submit();
      return editor.message.value;
    }

    expect(await submit(' '), 'Enter a name');
    expect(await submit('admin'), 'Choose another name');
    expect(await submit('offline'), 'Save failed. Try again.');
    expect(await submit('Lin'), '');
  });
}
