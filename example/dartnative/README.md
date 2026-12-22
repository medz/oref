# DartNative profile editor

[The save bar](lib/profile_page.dart) reads one value during its build.

```dart
final status = editor.status.watch(context);
```

The [local extension](lib/watch.dart) accepts any `ValueListenable<T>` from
`package:listen`. It forwards listener registration to the original value
and lets DartNative's `Listenable.watch(context)` manage the widget lifetime.
The form fields keep their identity as the save bar changes. The
[widget test](test/profile_test.dart) checks that boundary.

## Run with DartNative

Use a [DartNative SDK](https://dartnative.com/docs/getting-started/installation/)
that bundles Dart 3.13 or later. **DartNative 1.13.1 bundles Dart 3.12.2.**
Its standard `dn pub get` cannot resolve Oref and `alien_signals` yet. Oref 4
also needs the Flutter SDK during dependency resolution.

With a compatible SDK, run the following from this directory. The first command
creates the platform hosts once, keeping the existing Dart files and manifest.
The SDK generates the binding registrant used by [main.dart](lib/main.dart).

```sh
dn create --empty --platforms=ios,android --project-name oref_dartnative_example --no-pub .
dn pub get
dn test
dn run
```

To use the form in an existing app, mount `ProfilePage(demoEditor())` under
the app's existing `App`. The [editor](../dart/lib/profile.dart) is shared
with the Flutter and Jaspr examples.
