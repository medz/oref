import 'package:material_ui/material_ui.dart';
import 'package:oref/oref.dart';
import 'package:oref_examples/profile.dart';

void main() => runApp(ProfileApp(demoEditor()));

const _teal = Color(0xff007e72);
const _muted = Color(0xff516070);

class ProfileApp(final ProfileEditor editor, {super.key})
    extends StatelessWidget {
  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Edit profile · Oref',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      colorSchemeSeed: _teal,
      scaffoldBackgroundColor: Colors.white,
    ),
    home: Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const .symmetric(horizontal: 20, vertical: 32),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 522),
              child: _ProfileForm(editor),
            ),
          ),
        ),
      ),
    ),
  );
}

class _ProfileForm(final ProfileEditor editor) extends StatelessWidget {
  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: .min,
    crossAxisAlignment: .stretch,
    children: [
      const Text(
        'Edit profile',
        style: TextStyle(
          fontSize: 34,
          fontWeight: .bold,
          letterSpacing: -0.5,
          color: Color(0xff102b38),
        ),
      ),
      const SizedBox(height: 6),
      const Text(
        'Your name and bio appear on your public profile.',
        style: TextStyle(fontSize: 16, color: _muted),
      ),
      const SizedBox(height: 36),
      _Field('Display name', editor.name),
      const SizedBox(height: 22),
      _Field('Bio', editor.bio, lines: 4),
      const SizedBox(height: 26),
      ValueListenableBuilder(
        valueListenable: editor.status,
        builder: (_, status, _) => Wrap(
          alignment: .spaceBetween,
          crossAxisAlignment: .center,
          spacing: 12,
          runSpacing: 12,
          children: [
            Semantics(
              liveRegion: true,
              child: Text(
                status.message,
                style: const TextStyle(fontSize: 15, color: _muted),
              ),
            ),
            FilledButton(
              onPressed: status.canSave ? editor.save.call : null,
              style: FilledButton.styleFrom(
                backgroundColor: _teal,
                disabledBackgroundColor: const Color(0xffe4eeec),
                disabledForegroundColor: const Color(0xff42625e),
                visualDensity: .standard,
                minimumSize: const Size(165, 46),
                shape: RoundedRectangleBorder(borderRadius: .circular(9)),
                textStyle: const TextStyle(fontSize: 17, fontWeight: .w600),
              ),
              child: const Text('Save changes'),
            ),
          ],
        ),
      ),
    ],
  );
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
      Text(label, style: const TextStyle(fontSize: 16, fontWeight: .w600)),
      const SizedBox(height: 9),
      Semantics(
        label: label,
        child: TextFormField(
          initialValue: value.value,
          onChanged: (text) => value.value = text,
          maxLines: lines,
          decoration: InputDecoration(
            contentPadding: const .symmetric(horizontal: 14, vertical: 11),
            border: OutlineInputBorder(borderRadius: .circular(9)),
          ),
        ),
      ),
    ],
  );
}
