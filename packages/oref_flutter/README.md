# Oref for Flutter

Local, shared and global state, all read and written the same way.
No code generation and no dependency lists.

```sh
flutter pub add oref_flutter
```

## Local state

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

## Shared state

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

The store lives as long as its provider. Put the provider above `MaterialApp`
to reach every route. Give it a `ValueKey(userId)` to start again with each
account.

## Global state

```dart
final darkMode = Signal(false);

Watch((_) => Text(darkMode.value ? 'Dark' : 'Light'));
```

A top-level signal needs no provider. It lives as long as the program and
keeps its value between tests, so use a store for anything tied to a user.

## Remote data

A `Store` also loads, caches and edits remote data. See
[application state](https://github.com/medz/oref/blob/main/skills/oref-state-management/references/application-state.md).

The [example](example/lib/main.dart) uses all three kinds of state in one app.
