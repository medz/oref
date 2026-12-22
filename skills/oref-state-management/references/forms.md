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

Connect text inputs with `TextFieldBuilder` in [Flutter](flutter.md). For other
inputs, read `field.value` and assign to it. Keep a form in `Local` when one page
owns it. Dirty checks use `==`, so give custom value types an equality.

Validation in the client helps the user. The server must still check the data.
