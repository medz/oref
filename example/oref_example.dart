import 'package:listen/listen.dart';
import 'package:oref/oref.dart';

typedef Profile = ({String name, String bio});

final class ProfileEditor(
  Profile initial,
  final Future<Profile> Function(Profile) update,
) {
  final name = Signal(initial.name);
  final bio = Signal(initial.bio);
  final _saved = Signal(initial);

  late final draft = Computed(
    () => (name: name.value.trim(), bio: bio.value.trim()),
  );

  late final canSave = Computed(() {
    if (save.running.value) return false;
    final current = draft.value;
    return current.name.isNotEmpty && current != _saved.value;
  });

  late final save = Command(() async {
    final submitted = draft.value;
    if (submitted.name.isEmpty) throw ArgumentError('Enter a name');
    // Keep edits typed during the request. Only advance the saved snapshot.
    _saved.value = await update(submitted);
  });
}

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
