# Jaspr

Use Jaspr's `ValueListenableBuilder` directly when the resolved release
accepts `ValueListenable` from `package:listen`. The example targets
`jaspr: ^0.24.0-beta.3`. Check this signature before adapting code from
older releases. The argument is `listenable:` and the builder receives the
context and current value.

## Bind a client-side form

Create one editor at client startup. Keep input events on the input and
observe the status in the footer. Submitting with Enter and clicking the
button reach the same handler.

```dart
import 'package:jaspr/client.dart';
import 'package:jaspr/dom.dart';
import 'package:oref/oref.dart';

final class NameUnavailable() implements Exception;

final class NameEditor(final Future<void> Function(String) write) {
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
    } catch (error) {
      message.value = error is NameUnavailable
          ? 'Choose another name'
          : 'Save failed. Try again.';
    }
  }
}

void main() {
  final editor = NameEditor((name) async {
    if (name == 'admin') throw NameUnavailable();
  });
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

Every failure replaces the pending message. The command keeps the original
exception in `save.error.value` for diagnostics. Report unexpected failures
through the app's error handler if available.

The message reports the last submission. For a form that must distinguish
saved and unsaved edits, derive a status from the
[submitted snapshot](modeling-state.md) and current draft. Reuse that one
status in a single footer builder when its parts change together.

## Check the browser boundary

- Run the client entry point through `dart compile js` or the application's
  Jaspr build. In a browser, try empty input, `admin`, and a valid name.
  Verify keyboard submission, focus retention and absence of navigation.
- Keep server-rendered user data scoped to each request. Seed the browser
  instance from the same initial state when hydrating. Register client
  timers and listeners only where their lifetime can be managed.
- For a type mismatch, inspect the resolved Jaspr version and the origin
  of the expected interface. Use the shared type on supported versions.
  Adding a proxy to every value creates another subscription to manage.
