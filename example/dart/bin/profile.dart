import 'package:listen/listen.dart';
import 'package:oref/oref.dart';
import 'package:oref_examples/profile.dart';

Future<void> main() async {
  var stored = (name: 'Lin', bio: 'Reader');
  final editor = ProfileEditor(stored, (changes) async => stored = changes);
  final ValueListenable<bool> enabled = editor.canSave;
  void render() =>
      print('Save button ${enabled.value ? "enabled" : "disabled"}');

  enabled.addListener(render);
  render();
  batch(() {
    editor.name.value = ' Lin Chen ';
    editor.bio.value = 'Writer';
  });
  final saving = editor.save();
  editor.bio.value = 'Editor';
  await saving;
  print('Saved ${stored.bio}, still editing ${editor.bio.value}');

  await editor.save();
  print('Saved ${stored.name}, ${stored.bio}');
  enabled.removeListener(render);
}
