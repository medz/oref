import 'package:oref/oref.dart';

final class NameUnavailable() implements Exception;

final class NameEditor(final Future<void> Function(String) write) {
  final name = Field(
    '',
    validate: (text) => text.trim().isEmpty ? 'Enter a name' : null,
  );
  late final _save = Mutation.exclusive(write);
  late final form = FormModel(
    [name],
    () => _save(name.value.trim()),
    fieldErrors: (error) =>
        error is NameUnavailable ? {name: 'Choose another name'} : const {},
  );

  late final message = Computed(() {
    if (form.submitting) return 'Saving…';
    if (form.error != null) return 'Save failed. Try again.';
    return name.error ?? (form.dirty ? 'Unsaved changes' : '');
  });
}
