import 'package:oref/oref.dart';

final class NameUnavailable() implements Exception;

final class NameEditor(
  final Future<void> Function(String) write,
  final void Function(Object, StackTrace) report,
) {
  final name = Signal('');
  late final save = Command(() => write(name.value.trim()));
  late final ready = Computed(
    () => !save.running.value && name.value.trim().isNotEmpty,
  );
  final message = Signal('');

  Future<void> submit() async {
    if (!ready.value) return;
    message.value = 'Saving…';
    try {
      await save();
      message.value = 'Saved';
    } on NameUnavailable {
      message.value = 'Choose another name';
    } catch (error, stack) {
      message.value = 'Save failed. Try again.';
      report(error, stack);
    }
  }
}
