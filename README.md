# ![Oref](assets/oref.svg)

<p align="center">
  <strong>State for Dart and Flutter, from one value to remote data</strong><br>
  <a href="#get-started">Get started</a> &nbsp;·&nbsp;
  <a href="example/README.md">Examples</a> &nbsp;·&nbsp;
  <a href="#agent-skill">Agent skill</a>
</p>

Oref covers the state of a Flutter app with one style: a local toggle, a shared
cart, a paged list from a server and the form that edits it. There is no code
generation, and a widget follows whatever it reads.

## Get started

```sh
flutter pub add oref
```

```dart
import 'package:oref/flutter.dart';
```

### Local state

```dart
Local(
  create: () => Signal(0),
  builder: (context, count) => TextButton(
    onPressed: () => count.value++,
    child: Text('${count.value}'),
  ),
)
```

`create` runs once. The builder runs again when a value it reads changes.

### Shared state

```dart
final class CartStore() extends Store {
  final prices = ReactiveList<int>([]);
  late final total = Computed(() => prices.fold(0, (a, b) => a + b));
}

StoreProvider(
  create: (_) => CartStore(),
  child: const CartPage(),
)

// Anywhere below the provider:
final cart = context.store<CartStore>();
Watch((_) => Text('${cart.total.value}'));
```

The store lives as long as its provider. Give the provider a `ValueKey(userId)`
to start again with each account.

### Global state

```dart
final darkMode = Signal(false);

Watch((_) => Text(darkMode.value ? 'Dark' : 'Light'));
```

## Load and edit remote data

This store searches as you type, loads more pages, shares each article between
screens and marks favorites before the server answers.

```dart
final class ArticleStore(final Api api) extends Store {
  final term = Signal('');
  late final articles = collection((Article article) => article.id);

  late final results = articles.pages(
    () => term.value.isEmpty ? null : term.value,
    api.search,
    debounce: const Duration(milliseconds: 300),
    freshFor: const Duration(minutes: 1),
  );

  late final create = articles.insert(api.create);
  late final delete = articles.delete(api.delete);
  late final favorite = articles.update(
    api.setFavorite,
    (article, bool on) => article.copyWith(favorite: on),
  );
}
```

```dart
store.favorite(id)(true); // Shows at once. Reverts if the request fails.
store.results.loadMore(); // Two taps send one request.
```

Late responses, failed edits and reads that overlap an edit are handled for you.
If the edit function itself throws, Oref skips that edit and reports the error to
the zone, while the request goes on.
For other writes, a `Mutation` makes you choose what happens when calls overlap:
`exclusive`, `queued`, `autosave`, `latest` or `parallel`.

## Work offline and stay current

```dart
late final writes = outbox(
  storage,
  '$userId/writes',
  isOffline: isNetworkError,
);
late final favorite = articles.update(
  api.setFavorite,
  (article, bool on) => article.copyWith(favorite: on),
  name: 'favorite',
  outbox: writes,
);
late final live = articles.live(() => userId, api.changes);
```

Edits made without a network stay visible, survive a restart and are sent in
order later. A `Cache` shows the last list at once on the next start. Live
changes reconnect by themselves. `Saved` keeps any other state, such as settings
or a draft. See [saved, offline and live state](skills/oref-state-management/references/offline-and-live.md).

## Edit with a form

```dart
final title = Field(
  article.title,
  validate: (text) => text.isEmpty ? 'Enter a title' : null,
);
final form = FormModel([title], () => store.rename(id)(title.value));
```

`form.submit()` shows every problem or sends the form. What someone types during
the request is kept and still counts as unsaved. `TextFieldBuilder` connects a
field to any text input. `check` asks the server while the user types, and a
`FieldList` holds rows that the user adds and removes.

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

## Use it outside widgets

`package:oref/oref.dart` has everything except the widgets and does not import
Flutter, so models run in plain Dart tests and in Jaspr. Installing the package
needs the Flutter SDK.

Every value implements `ValueListenable` from [listen](https://pub.dev/packages/listen).
Pass one to `ValueListenableBuilder` to try Oref in a single widget of an
existing app.

## Explore the examples

| Example | What to watch |
| --- | --- |
| [Tasks](example/tasks/lib/main.dart) | Local, shared and global state in one Flutter app. |
| [Articles](pilot/lib/articles/oref_app.dart) | Search, create, edit and delete with a form. [Compare it with Riverpod](pilot/README.md). |
| [Profile editor](example/dart/lib/profile.dart) | One model in [Flutter](example/flutter/lib/main.dart), [Jaspr](example/jaspr/web/main.dart) and [DartNative](example/dartnative/lib/profile_page.dart). |
| [Article publishing](example/dart/bin/publish.dart) | Handle an HTTP 412 conflict, reload and retry. |
| [Following an author](example/dart/bin/follow.dart) | Update two views at once and revert both on failure. |
| [Offline tasks](example/dart/bin/offline.dart) | Edit without a network, restart, then send the edit. |
| [Search and pagination](example/dart/bin/search.dart) | Keep late responses out of the current results. |

The [example guide](example/README.md) lists the SDK requirements and run
commands for each project.

## Agent skill

From a project that depends on Oref, install its [Dart package skill](https://dart.dev/ai/package-skills).

```sh
dart run skills@ get --package oref
```

Browse the [skill index](skills/oref-state-management/SKILL.md) or go straight to
[application state](skills/oref-state-management/references/application-state.md)
and [forms](skills/oref-state-management/references/forms.md).

---

[MIT license](LICENSE) · [Changelog](CHANGELOG.md) · [Continuous integration](https://github.com/medz/oref/actions/workflows/test.yml)
