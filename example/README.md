# Oref examples

Start with a [shopping cart](dart/bin/cart.dart), or compare the same
[profile editor](dart/lib/profile.dart) across three UI frameworks. Each
project has its own `pubspec.yaml`.

| Project | Start here | What it shows |
| --- | --- | --- |
| [Dart](dart/README.md) | [Cart](dart/bin/cart.dart) | Batch changes, save drafts, roll back an optimistic update, retry a publish and paginate search results. |
| [Tasks](tasks/lib/main.dart) | [One file](tasks/lib/main.dart) | Local, shared and global state in one Flutter app. Run `flutter run -d chrome` in `example/tasks`. |
| [Flutter](#flutter) | [Profile form](flutter/lib/main.dart) | Pass a computed value directly to `ValueListenableBuilder`. |
| [Jaspr](#jaspr) | [Web form](jaspr/web/main.dart) | Pass the same computed value to Jaspr's builder and handle form submission. |
| [DartNative](dartnative/README.md) | [Save bar](dartnative/lib/profile_page.dart) | Read `editor.status.watch(context)` inside the widget that needs updates. |

## Dart workspace

The Dart SDK that comes with Flutter 3.50 or later runs the core library, the [six CLI examples](dart/README.md)
and the Jaspr client. Run these commands from the repository root.

```sh
flutter pub get
dart run example/dart/bin/cart.dart
dart run example/dart/bin/reading_list.dart
dart run example/dart/bin/profile.dart
```

The cart prints `$12` and then `$50`. Changing the quantity and the unit price
in one batch keeps the intermediate `$60` off the receipt.

## One editor, three views

Change the bio and select **Save changes**. Keep typing while the button is
disabled. After one second, the first save finishes and **Unsaved changes**
returns. Save again to see **All changes saved**. Clear the display name to
see **Enter a name**.

All three views use [`ProfileEditor`](dart/lib/profile.dart) and the same
in-memory save. Only the status and button subscribe to `editor.status`.
Flutter and DartNative resolve their dependencies separately with their own
SDKs.

### Flutter

Use Flutter 3.50 or later. The web target runs in Chrome.

```sh
cd example/flutter
flutter pub get
flutter run -d chrome
```

### Jaspr

Jaspr [0.24.0-beta.3](https://pub.dev/packages/jaspr/versions/0.24.0-beta.3)
uses the same `ValueListenable` from `package:listen` as Oref and Flutter.
After resolving the workspace, compile the client and serve the web directory.
Open [the local page](http://127.0.0.1:8080/) in a browser.

```sh
cd example/jaspr
dart compile js web/main.dart -o web/main.dart.js
python3 -m http.server 8080 --bind 127.0.0.1 --directory web
```

### DartNative

The [DartNative guide](dartnative/README.md) covers the local `listen` adapter
and native host setup. The SDK must bundle Dart 3.13 or later. DartNative
1.13.1 bundles Dart 3.12.2, so its standard dependency resolver cannot yet
load this example.

---

[Oref](../README.md) · [Agent skill](../skills/oref-state-management/SKILL.md) · [Business tests](dart/test/business_test.dart)
