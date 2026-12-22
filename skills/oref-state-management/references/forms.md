# Forms

A `Field` holds a value, its last saved copy and a validation rule. A
`FormModel` submits several fields together.

```dart
import 'package:oref/oref.dart';
import 'package:oref/testing.dart';

final class EmailTaken() implements Exception;

final class AccountForm(final Future<void> Function(String, String) save) {
  final email = Field(
    '',
    validate: (text) => text.contains('@') ? null : 'Enter an email address',
  );
  final password = Field('');
  late final repeat = Field(
    '',
    validate: (text) => text == password.value ? null : 'Passwords differ',
  );
  late final _send = Mutation.exclusive(
    ((String, String) account) => save(account.$1, account.$2),
  );
  late final form = FormModel(
    [email, password, repeat],
    () => _send((email.value, password.value)),
    fieldErrors: (error) =>
        error is EmailTaken ? {email: 'Already registered'} : const {},
  );
}

Future<void> main() async {
  final requests = FakeRequests<(String, String), void>();
  final account = AccountForm((email, password) => requests((email, password)));
  assert(await account.form.submit() is Dropped);
  assert(account.email.error == 'Enter an email address');

  account.email.value = 'lin@example.com';
  final pending = account.form.submit();
  requests.fail(0, EmailTaken());
  await pending;
  assert(account.email.error == 'Already registered');
  account.email.value = 'lin.chen@example.com';
  assert(account.form.canSubmit);
}
```

- Types come from the initial value. Give one explicitly only for a nullable
  field, as in `Field<DateTime?>(null)`.
- `field.error` is empty until the value changes or the form is submitted.
  `field.valid` is always current.
- A rule that reads another field runs again when that field changes.
- `fieldErrors` moves a server error to its fields. It clears when the user
  edits the field. Any other failure appears in `form.error`.
- After a success, the submitted values become the saved copies. Edits made
  during the request stay and count as `dirty`.
- For an edit page, enable the button with `form.dirty && form.canSubmit`.
- `reset` returns to the saved copies.

## Check a value while the user types

```dart
import 'package:oref/oref.dart';

Field<String> userName(Future<bool> Function(String) isTaken) => Field(
  '',
  validate: (text) => text.length < 3 ? 'Too short' : null,
  check: (text) async => await isTaken(text) ? 'Already taken' : null,
);
```

The check starts once typing pauses and `validate` passes. Show `field.checking`
next to the input. Its message appears in `field.error`, but the field stays
`valid`. A check never holds up a submit, because the server must decide anyway. Return the same error through `fieldErrors`.

## Edit a list of rows

```dart
import 'package:oref/oref.dart';

typedef Line = ({Field<String> product, Field<int> count});

Line newLine() => (product: Field(''), count: Field(1));

final class OrderForm(final Future<void> Function(List<(String, int)>) save) {
  final lines = FieldList(
    [newLine()],
    (Line line) => [line.product, line.count],
    validate: (lines) => lines.isEmpty ? 'Add a product' : null,
  );
  late final _send = Mutation.exclusive(save);
  late final form = FormModel(
    [lines],
    () => _send([
      for (final (:product, :count) in lines.rows) (product.value, count.value),
    ]),
  );
}
```

Call `add`, `insert`, `move` and `remove`, and build the view from `lines.rows`.
Give each row widget an `ObjectKey(line.product)` so inputs follow their row.

Connect text inputs with `TextFieldBuilder` in [Flutter](flutter.md). For other
inputs, read `field.value` and assign to it. Keep a form in `Local` when one page
owns it. Dirty checks use `==`, so give custom value types an equality.

Validation in the client helps the user. The server must still check the data.
