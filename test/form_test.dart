import 'package:oref/oref.dart';
import 'package:oref/testing.dart';
import 'package:test/test.dart';

void main() {
  late FakeRequests<String, void> requests;
  late Field<String> name;
  late FormModel<void> form;

  setUp(() {
    requests = FakeRequests();
    name = Field('Lin', validate: (text) => text.isEmpty ? 'Required' : null);
    final save = Mutation.exclusive(requests.call);
    form = FormModel(
      [name],
      () => save(name.value),
      fieldErrors: (error) => error == 'taken' ? {name: 'Taken'} : const {},
    );
  });

  test('edits made during a submit stay unsaved', () async {
    name.value = 'Ann';
    final pending = form.submit();
    expect((form.submitting, form.canSubmit), (true, false));
    name.value = 'Bo';
    requests.succeed(0, null);
    await pending;
    expect((name.value, form.dirty, form.canSubmit), ('Bo', true, true));
    form.reset();
    expect((name.value, form.dirty), ('Ann', false));
  });

  test('problems appear after an edit or a submit and block sending', () async {
    final empty = Field('', validate: (text) => text.isEmpty ? 'Empty' : null);
    final create = FormModel([empty], () async => const Committed(null));
    expect((empty.error, create.canSubmit), (null, false));
    expect(await create.submit(), isA<Dropped>());
    expect(empty.error, 'Empty');
  });

  test('a server error lands on its field until the value changes', () async {
    final states = <(String?, Object?)>[];
    final view = Effect((_) => states.add((name.error, form.error)));
    addTearDown(view.dispose);
    name.value = 'Ann';
    final first = form.submit();
    requests.fail(0, 'taken');
    await first;
    expect(states.last, ('Taken', null));
    expect(form.canSubmit, false);
    name.value = 'Bo';
    expect((name.error, form.canSubmit), (null, true));
    final second = form.submit();
    requests.fail(1, 'offline');
    await second;
    expect(states.last, (null, 'offline'));
  });

  test('a late rejection does not apply to a newer value', () async {
    name.value = 'Ann';
    final pending = form.submit();
    name.value = 'Bo';
    requests.fail(0, 'taken');
    await pending;
    expect((name.error, form.error, form.canSubmit), (null, null, true));
  });

  test('an observer cannot submit twice', () async {
    var runs = 0;
    final view = Effect((_) {
      name.error;
      if (++runs == 2) untracked(form.submit);
    });
    addTearDown(view.dispose);
    final pending = form.submit();
    await Future<void>.delayed(.zero);
    expect((requests.received.length, form.submitting), (1, true));
    requests.succeed(0, null);
    await pending;
  });

  test('an observer cannot change what is being sent', () async {
    name.value = 'Ann';
    final view = Effect((_) {
      if (form.submitting) name.value = 'Bo';
    });
    addTearDown(view.dispose);
    final pending = form.submit();
    expect(requests.received, ['Ann']);
    requests.succeed(0, null);
    await pending;
    expect((name.value, form.dirty), ('Bo', true));
    form.reset();
    expect(name.value, 'Ann');
  });

  test('a send that throws leaves the form usable', () async {
    final broken = FormModel<void>([name], () => throw StateError('send'));
    await expectLater(broken.submit(), throwsStateError);
    expect(broken.canSubmit, true);
  });

  test('a rule can depend on another field', () {
    final password = Field('');
    final repeat = Field(
      '',
      validate: (text) => text == password.value ? null : 'Different',
    );
    password.value = 'a';
    repeat.value = 'a';
    expect(repeat.error, null);
    password.value = 'b';
    expect(repeat.error, 'Different');
  });
}
