# Flutter

Import `package:oref/flutter.dart`. It also exports the core library. Flutter
3.50 or later is required. Models, stores and their tests need only
`package:oref/oref.dart`.

## Choose a widget

| Need | Widget |
| --- | --- |
| State for one place in the tree | `Local(create: ..., builder: ...)` |
| A store for a subtree | `StoreProvider(create: ..., child: ...)` |
| Get that store | `context.store<CartStore>()` |
| Rebuild when a value changes | `Watch((context) => ...)` |
| Connect a text field to a form | `TextFieldBuilder(field: ..., builder: ...)` |

```dart
import 'package:material_ui/material_ui.dart';
import 'package:oref/flutter.dart';

final class ProfileStore(final Future<void> Function(String) rename)
    extends Store {
  late final save = Mutation.exclusive(rename);
}

class const NameForm({super.key}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) => Local(
    create: () {
      final store = context.store<ProfileStore>();
      final name = Field(
        '',
        validate: (text) => text.isEmpty ? 'Enter a name' : null,
      );
      return (name: name, form: FormModel([name], () => store.save(name.value)));
    },
    builder: (context, state) => Column(
      children: [
        TextFieldBuilder(
          field: state.name,
          builder: (_, controller) => TextField(
            controller: controller,
            decoration: InputDecoration(errorText: state.name.error),
          ),
        ),
        FilledButton(
          onPressed: state.form.canSubmit ? state.form.submit : null,
          child: Text(state.form.submitting ? 'Saving…' : 'Save'),
        ),
      ],
    ),
  );
}
```

Import widgets from the library the app already uses, such as
`package:flutter/material.dart`.

## Keep rebuilds small and lifetimes clear

- `context.store` does not subscribe. Read the store's values inside `Watch`,
  `Local` or `TextFieldBuilder`.
- A nested builder, such as the one of `ListView.builder`, runs later than the
  `Watch` around it. Give each row its own `Watch` and pass it an ID.
- `create` runs once. State made in a plain `build` method is lost on the next
  rebuild.
- Put a provider above `MaterialApp` when pushed routes need its store.
- Give a provider a `ValueKey(userId)` to replace its store with each account.
- Returning to the app reloads data that is no longer fresh. Set `freshFor` on
  each query, or pass `refreshOnResume: false`.
- In an app that does not use these widgets, pass any Oref value to
  `ValueListenableBuilder`.

## Test

Replace the API passed to a store with [fake requests](testing-and-diagnostics.md).
Check that a pending button is disabled, that typing during a save is kept, and
that leaving the page and returning shows the saved value.
