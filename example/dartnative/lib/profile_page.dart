import 'package:dartnative/dartnative.dart' hide Signal;
import 'package:oref/oref.dart';
import 'package:oref_examples/profile.dart';

import 'watch.dart';

class ProfilePage(final ProfileEditor editor, {super.key})
    extends StatelessWidget {
  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: const Color(0xffffffff),
    body: SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 32),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 522),
            child: Column(
              mainAxisSize: .min,
              crossAxisAlignment: .stretch,
              children: [
                const Text(
                  'Edit profile',
                  style: TextStyle(
                    fontSize: 34,
                    fontWeight: .bold,
                    color: Color(0xff102b38),
                  ),
                ),
                const SizedBox(height: 6),
                const Text('Your name and bio appear on your public profile.'),
                const SizedBox(height: 36),
                _Field('Display name', editor.name),
                const SizedBox(height: 22),
                _Field('Bio', editor.bio, lines: 4),
                const SizedBox(height: 26),
                _SaveBar(editor),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

class _SaveBar(final ProfileEditor editor) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final status = editor.status.watch(context);
    return Wrap(
      alignment: .spaceBetween,
      crossAxisAlignment: .center,
      spacing: 12,
      runSpacing: 12,
      children: [
        Text(status.message),
        FilledButton(
          onPressed: status.canSave ? editor.save.call : null,
          style: FilledButton.styleFrom(
            backgroundColor: const Color(0xff007e72),
          ),
          child: const Text('Save changes'),
        ),
      ],
    );
  }
}

class _Field(
  final String label,
  final Signal<String> value, {
  final int lines = 1,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: .stretch,
    children: [
      Text(label),
      const SizedBox(height: 9),
      TextFormField(
        initialValue: value.value,
        onChanged: (text) => value.value = text,
        maxLines: lines,
        decoration: const InputDecoration(border: OutlineInputBorder()),
      ),
    ],
  );
}
