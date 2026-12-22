# ![Oref](assets/oref.svg)

<p align="center">
  <strong>State for Dart and Flutter, from one value to remote data</strong><br>
  <a href="#get-started">Get started</a> &nbsp;·&nbsp;
  <a href="example/README.md">Examples</a> &nbsp;·&nbsp;
  <a href="#agent-skill">Agent skill</a>
</p>

Oref brings reactive state to ordinary Dart classes. Store a value in a
`Signal`, derive another with `Computed`, and wrap an async method in a
`Command` to track progress and errors. Oref requires neither Flutter nor
code generation.

## Get started

```sh
dart pub add oref
```

### Keep edits made during a save

Someone taps **Save** and keeps typing. The button should stay disabled while
the request runs, then turn back on if there are newer edits.

```dart
import 'package:oref/oref.dart';

class BioEditor(String initial) {
  final bio = Signal(initial);
  final _saved = Signal(initial);

  late final save = Command(_save);
  late final canSave = Computed(
    () => !save.running.value &&
        bio.value != _saved.value,
  );

  Future<void> _save() async {
    final text = bio.value;
    await send(text);
    _saved.value = text;
  }
}

Future<void> send(String bio) async {
  print('Saved $bio');
}
```

`_save` remembers the text it sent. When the request finishes, it updates
only `_saved`. The draft stays intact and `canSave` updates automatically.

<details>
<summary>Run the editor in a Dart program</summary>

Add this `main` function to the same file. The `Effect` prints the button
state whenever it changes.

```dart
Future<void> main() async {
  final editor = BioEditor('Reader');
  final button = Effect((_) {
    print(editor.canSave.value);
  });

  try {
    editor.bio.value = 'Writer';
    final pending = editor.save();
    editor.bio.value = 'Editor';
    await pending;
  } finally {
    button.dispose();
  }
}
```

The request saves **Writer**. The final value is `true` because **Editor**
is still unsaved.

</details>

## Edit collections in place

`ReactiveList`, `ReactiveMap` and `ReactiveSet` implement the corresponding
Dart collection interfaces. Use indexing, iteration and ordinary methods
directly. A computation subscribes to what it reads.

```dart
import 'package:oref/oref.dart';

void main() {
  final folders = ReactiveMap({
    'inbox': ['A', 'B'],
    'later': <String>[],
  });
  final read = ReactiveSet<String>();
  final unread = Computed(
    () => folders['inbox']!.where((id) => !read.contains(id)).length,
  );

  print(unread.value); // 2
  folders['later']!.add('C'); // Leaves the inbox computation cached.
  read.add('A');
  print(unread.value); // 1
  folders['inbox']!.addAll(['D', 'E']);
  print(unread.value); // 3
}
```

The constructor copies the outer collection. Nested Dart collections get
shared reactive views on access. Write through those views so readers see
each change. For models, try `ReactiveMap({'team': ReactiveList<User>()})`.
If you already have a `Map<String, List<User>>`, supply the model type once
with `ReactiveMap(teams, [ReactiveType<User>()])`.

Use `Computed(() => items.length)` for a listenable badge or
`Computed(() => List.unmodifiable(items))` for a shallow snapshot.
A plain `Signal<List<T>>` still observes replacement by identity.

An index tracks a position. An ID follows an article as it moves. The
reading list example keeps the order in a list of IDs, looks up titles
by ID in a map and uses a set to remember which articles you have read.
Run `dart run example/dart/bin/reading_list.dart` from the repository root.

## Load and edit remote data

A `Store` keeps the data for a page or an account. This one searches as you
type, loads more pages, shares each article between screens and marks
favorites before the server answers.

```dart
final class ArticleStore(final Api api) extends Store {
  final term = Signal('');
  final articles = Entities((Article article) => article.id);

  late final results = pages(
    () => term.value.isEmpty ? null : term.value,
    articles.page(api.search),
    debounce: const Duration(milliseconds: 300),
    cacheFor: const Duration(minutes: 1),
  );

  late final favorite = articles.edit(
    api.setFavorite,
    apply: (article, bool on) => article.copyWith(favorite: on),
    undo: (article, bool on) => article.copyWith(favorite: !on),
  );
}
```

Late responses, repeat taps, failed updates and reads that overlap a write are
handled for you. For other writes, a `Mutation` makes you choose what happens
when calls overlap. The [application state guide](skills/oref-state-management/references/application-state.md)
covers both.

## Use it in Flutter

[`oref_flutter`](packages/oref_flutter/README.md) adds widgets for local and shared
state. A builder follows whatever it reads.

```dart
Local(
  create: () => Signal(0),
  builder: (context, count) => TextButton(
    onPressed: () => count.value++,
    child: Text('${count.value}'),
  ),
)
```

The core package also works alone. Every `Readable<T>` implements
`ValueListenable<T>` from [listen](https://pub.dev/packages/listen), so you can
pass `editor.canSave` to Flutter's own `ValueListenableBuilder`.

## Explore the examples

Start with the [cart](example/dart/bin/cart.dart) for signals, computed values
and batching. Then try editing the same [profile](example/dart/lib/profile.dart)
in [Flutter](example/flutter/lib/main.dart), [Jaspr](example/jaspr/web/main.dart)
or [DartNative](example/dartnative/lib/profile_page.dart). Only the view changes.

| Dart workflow | What to watch |
| --- | --- |
| [Reading list](#edit-collections-in-place) | Track article order, title lookups and read status independently. |
| [Profile editor](example/dart/lib/profile.dart) | Save a snapshot while keeping newer edits. |
| [Article publishing](example/dart/bin/publish.dart) | Handle an HTTP 412 conflict, reload the draft and retry. |
| [Following an author](example/dart/lib/follow.dart) | Update two views optimistically and roll both back on failure. |
| [Search and pagination](example/dart/lib/search.dart) | Debounce input and keep late responses out of the current results. |

The [example guide](example/README.md) lists the SDK requirements and run
commands for each project.

## How it works

- **Values** use [alien_signals](https://pub.dev/packages/alien_signals) for
  dependency tracking and caching. A computed value tracks only the inputs it
  reads on its current branch.
- **Effects** run immediately and again when their dependencies change. Call
  `dispose()` to stop one effect or group several in a `ReactiveScope`.
- **Commands** expose `running` and `error` as read-only values. Listener
  failures leave each call's result or exception intact. Direct calls support
  up to two required positional arguments. For named arguments, use `run` or
  share a typed `call` extension as in the [publishing example](example/dart/lib/publish.dart).

## Agent skill

From a project that depends on Oref, install its [Dart package skill](https://dart.dev/ai/package-skills).

```sh
dart run skills@ get --package oref
```

Browse the [skill index](skills/oref-state-management/SKILL.md) or go straight
to [typed commands](skills/oref-state-management/references/commands.md),
[out-of-order responses](skills/oref-state-management/references/concurrency.md)
and [reducing rebuilds](skills/oref-state-management/references/performance.md).

---

[MIT license](LICENSE) · [Changelog](CHANGELOG.md) · [Continuous integration](https://github.com/medz/oref/actions/workflows/test.yml)
