# DartNative

Check the Dart version bundled with `dn` before investigating a widget.
Oref 3 and 4 require Dart 3.13 or later. DartNative 1.13.1 bundles Dart 3.12.2,
so its standard `dn pub get` cannot resolve either. Oref 4 also needs the Flutter
SDK during dependency resolution. Without it, use Oref 3 and follow the guides
shipped with that version. Keep SDK-injected packages in the native project and
the shared model in pure Dart.

## Use the native watch lifecycle

In SDKs where DartNative defines its own `Listenable`, use this small
bridge in the app. Declare `listen` as a direct dependency. Prefix the
import to keep the two interfaces distinct.

```dart
import 'package:dartnative/dartnative.dart';
import 'package:listen/listen.dart' as listen;

extension WatchValue<T> on listen.ValueListenable<T> {
  T watch(BuildContext context) {
    _NativeListenable(this).watch(context);
    return value;
  }
}

final class _NativeListenable(final listen.Listenable source)
    implements Listenable {
  @override
  void addListener(VoidCallback listener) => source.addListener(listener);

  @override
  void removeListener(VoidCallback listener) => source.removeListener(listener);
}

class SaveLabel(final listen.ValueListenable<bool> running, {super.key})
    extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final busy = running.watch(context);
    return Text(busy ? 'Saving…' : 'Save changes');
  }
}
```

Pass `SaveLabel(editor.save.running)`. A computed status works the same
way with `editor.status.watch(context)`. DartNative registers the calling
element with its own `Listenable.watch`. The bridge forwards callbacks
to the original object, so there is no mirrored value or manual `setState`
listener. If a newer SDK directly accepts `package:listen`, use that
built-in support and remove the bridge.

## Check the boundary

- Call `watch` during `build` using the context of the smallest widget
  that depends on the value. In a tap handler read the current `.value`.
- Keep the same model across rebuilds. When importing Oref and DartNative
  together, prefix one import or hide the native `Signal` if names collide.
- In a native widget test, mutate the source, pump and observe the label.
  Replace the source, then mutate the old one. Remove the widget and verify
  a later change triggers no rebuild. Check that text fields outside the
  watched widget retain their identity.
- Run `dn pub get` and `dn test` in the native app. A standalone Dart
  analyzer can check a forwarding signature against SDK declarations.
  Actual element subscription and teardown require the native test runner.
