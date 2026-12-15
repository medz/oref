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
import 'dart:js_interop';

import 'package:jaspr/client.dart';
import 'package:jaspr/dom.dart';

import 'name_editor.dart';

@JS('console.error')
external void _consoleError(String message, String stack);

void main() {
  final editor = NameEditor((name) async {
    if (name == 'admin') throw NameUnavailable();
    if (name == 'offline') throw StateError('Service unavailable');
  }, (error, stack) => _consoleError('Save failed: $error', stack.toString()));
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
            listenable: editor.ready,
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
            editor.submit();
          },
        },
      ),
    ]),
  );
}
```

The editor catches `NameUnavailable` as a validation result. For any other
failure it shows a retry message and passes the original error and stack to
the reporter. Capture the stack in the handler because `save.error.value`
holds only the exception. This demo writes to the browser console. In an
app, inject its error reporter and redact sensitive data at that boundary.

The message reports the last submission. For a form that must distinguish
saved and unsaved edits, derive a status from the
[submitted snapshot](modeling-state.md) and current draft. Reuse that one
status in a single footer builder when its parts change together.

## Check the browser boundary

- Run the client entry point through `dart compile js` or the application's
  Jaspr build. In a browser, try empty input, `admin`, and a valid name.
  Verify keyboard submission, focus retention and absence of navigation.
- Submit `offline`. Verify that the user sees the retry message and the
  browser console receives one error with its stack. Retry with a valid
  name. Submitting `admin` should produce no console error.
- Keep server-rendered user data scoped to each request. Seed the browser
  instance from the same initial state when hydrating. Register client
  timers and listeners only where their lifetime can be managed.
- For a type mismatch, inspect the resolved Jaspr version and the origin
  of the expected interface. Use the shared type on supported versions.
  Adding a proxy to every value creates another subscription to manage.
