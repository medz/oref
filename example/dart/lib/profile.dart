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
    if (_save.running.value) return .saving;
    final current = draft.value;
    if (current.name.isEmpty) return .missingName;
    return current == _saved.value ? .saved : .unsaved;
  });

  late final canSave = Computed(() => status.value.canSave);

  // Keep edits typed during the request. Only advance the saved snapshot.
  late final _save = Mutation.exclusive(
    update,
    commit: (_, saved) => _saved.value = saved,
  );

  Future<MutationResult<Profile>> save() async =>
      canSave.value ? _save(draft.value) : const Dropped();
}

ProfileEditor demoEditor() {
  const profile = (name: 'Lin Chen', bio: 'Writer in Singapore.');
  return ProfileEditor(
    profile,
    (draft) => Future.delayed(const Duration(seconds: 1), () => draft),
  );
}
