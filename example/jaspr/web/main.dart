import 'package:jaspr/client.dart';
import 'package:jaspr/dom.dart';
import 'package:oref/oref.dart';
import 'package:oref_examples/profile.dart';

void main() {
  final editor = demoEditor();
  runApp(
    main_([
      h1([.text('Edit profile')]),
      p([.text('Your name and bio appear on your public profile.')]),
      form(
        [
          label([.text('Display name')], htmlFor: 'name'),
          input<String>(
            id: 'name',
            value: editor.name.value,
            onInput: (value) => editor.name.value = value,
          ),
          label([.text('Bio')], htmlFor: 'bio'),
          textarea(
            [.text(editor.bio.value)],
            id: 'bio',
            rows: 4,
            onInput: (value) => editor.bio.value = value,
          ),
          ValueListenableBuilder(
            listenable: editor.status,
            builder: (_, status) => footer([
              span([.text(status.message)], attributes: {'role': 'status'}),
              button(
                [.text('Save changes')],
                type: .submit,
                disabled: !status.canSave,
              ),
            ]),
          ),
        ],
        events: {
          'submit': (event) {
            event.preventDefault();
            if (editor.canSave.value) editor.save();
          },
        },
      ),
    ]),
  );
}
