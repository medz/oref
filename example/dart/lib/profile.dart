import 'package:oref/oref.dart';

typedef Profile = ({String name, String bio});

enum SaveStatus(final String message) {
  saved('All changes saved'),
  unsaved('Unsaved changes'),
  saving('Saving…'),
  missingName('Enter a name');

  bool get canSave => this == .unsaved;
}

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

  late final status = Computed<SaveStatus>(() {
    if (save.running.value) return .saving;
    final current = draft.value;
    if (current.name.isEmpty) return .missingName;
    return current == _saved.value ? .saved : .unsaved;
  });

  late final canSave = Computed(() => status.value.canSave);

  late final save = Command(() async {
    final submitted = draft.value;
    if (submitted.name.isEmpty) throw ArgumentError('Enter a name');
    // Keep edits typed during the request. Only advance the saved snapshot.
    _saved.value = await update(submitted);
  });
}

ProfileEditor demoEditor() {
  const profile = (name: 'Lin Chen', bio: 'Writer in Singapore.');
  return ProfileEditor(
    profile,
    (draft) => Future.delayed(const Duration(seconds: 1), () => draft),
  );
}
