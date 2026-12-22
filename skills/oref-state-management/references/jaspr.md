# Jaspr

Use Jaspr's `ValueListenableBuilder` directly when the resolved release
accepts `ValueListenable` from `package:listen`. The example targets
`jaspr: ^0.24.0-beta.3`. Check this signature before adapting code from
older releases. The argument is `listenable:` and the builder receives the
context and current value.

## Bind a client-side form

Copy [name_editor.dart](../assets/name_editor.dart) next to `web/main.dart`.
It contains the pure Dart `NameEditor` and the `NameUnavailable` exception.
Use the code below in `web/main.dart`. Submitting with Enter and clicking the
button reach the same handler.

```dart
import 'package:jaspr/client.dart';
import 'package:jaspr/dom.dart';
import 'package:oref/oref.dart';

import 'name_editor.dart';

void main() {
  final editor = NameEditor((name) async {
    if (name == 'admin') throw NameUnavailable();
    if (name == 'offline') throw StateError('Service unavailable');
  });
  final ready = Computed(() => editor.form.canSubmit);
  runApp(
    main_([
      form(
        [
          label([.text('Display name')], htmlFor: 'name'),
          input<String>(
            id: 'name',
            onInput: (text) => editor.name.value = text,
          ),
          ValueListenableBuilder(
            listenable: ready,
            builder: (_, ready) =>
                button([.text('Save')], type: .submit, disabled: !ready),
          ),
          ValueListenableBuilder(
            listenable: editor.message,
            builder: (_, text) =>
                span([.text(text)], attributes: {'role': 'status'}),
          ),
        ],
        events: {
          'submit': (event) {
            event.preventDefault();
            editor.form.submit();
          },
        },
      ),
    ]),
  );
}
```

The [form](forms.md) puts `NameUnavailable` on the name field and shows a retry
message for anything else. Set `Mutation.onError` at startup to report
unexpected failures with their stack, and skip expected ones such as
`NameUnavailable` there.

## Check the browser boundary

- Run the client entry point through `dart compile js` or the application's
  Jaspr build. In a browser, try empty input, `admin`, and a valid name.
  Verify keyboard submission, focus retention and absence of navigation.
- Submit `offline`. Verify that the user sees the retry message and the
  text they typed is still there. Retry with a valid name.
- Keep server-rendered user data scoped to each request. Seed the browser
  instance from the same initial state when hydrating. Register client
  timers and listeners only where their lifetime can be managed.
- For a type mismatch, inspect the resolved Jaspr version and the origin
  of the expected interface. Use the shared type on supported versions.
  Adding a proxy to every value creates another subscription to manage.
