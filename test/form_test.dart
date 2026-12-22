import 'package:fake_async/fake_async.dart';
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

  test('a check waits for a pause and judges only the current value', () {
    fakeAsync((async) {
      final checks = FakeRequests<String, String?>();
      final user = Field(
        '',
        validate: (text) => text.length < 2 ? 'Short' : null,
        check: checks.call,
      );
      void type(String text) => user.value = text;

      type('a');
      expect((user.error, user.checking), ('Short', false));
      type('an');
      type('ann');
      async.elapse(const Duration(seconds: 1));
      expect(checks.received, ['ann']);
      expect((user.checking, user.valid), (true, true));
      type('anna');
      checks.succeed(0, 'Taken');
      async.elapse(const Duration(seconds: 1));
      expect((user.error, checks.received.last), (null, 'anna'));
      checks.succeed(1, 'Taken');
      async.flushMicrotasks();
      expect((user.error, user.checking), ('Taken', false));
      user.reset();
      expect(user.error, null);
    });
  });

  test('a value corrected by an observer is the one to check', () {
    fakeAsync((async) {
      final checks = FakeRequests<String, String?>();
      final user = Field('', check: checks.call);
      Effect((_) {
        if (user.value == 'Ann') untracked(() => user.value = 'ann');
      });
      user.value = 'Ann';
      async.elapse(const Duration(seconds: 1));
      expect(checks.received, ['ann']);
    });
  });

  test('a submit drops a check that is still running', () {
    fakeAsync((async) {
      final checks = FakeRequests<String, String?>();
      final user = Field('', check: checks.call);
      final form = FormModel([user], () async => const Committed(null));
      user.value = 'ann';
      async.elapse(const Duration(seconds: 1));
      form.submit();
      async.flushMicrotasks();
      checks.succeed(0, 'Taken');
      async.flushMicrotasks();
      expect((user.error, user.checking, form.dirty), (null, false, false));
    });
  });

  test('a saved value is not checked again', () {
    fakeAsync((async) {
      final checks = FakeRequests<String, String?>();
      final saves = FakeRequests<void, void>();
      final user = Field('', check: checks.call);
      final form = FormModel([user], () async {
        await saves(null);
        return const Committed(null);
      });
      user.value = 'ann';
      form.submit();
      user.value = 'anna';
      user.value = 'ann';
      async.elapse(const Duration(seconds: 1));
      saves.succeed(0, null);
      async.flushMicrotasks();
      checks.succeed(0, 'Taken');
      async.flushMicrotasks();
      expect((form.dirty, user.error, user.checking), (false, null, false));
    });
  });

  test('a finished check does not block a submit', () {
    fakeAsync((async) {
      final checks = FakeRequests<String, String?>();
      final user = Field('', check: checks.call);
      final form = FormModel([user], () async => const Committed(null));
      user.value = 'ann';
      async.elapse(const Duration(seconds: 1));
      checks.succeed(0, 'Taken');
      async.flushMicrotasks();
      expect((user.error, form.canSubmit), ('Taken', true));
      form.submit();
      async.flushMicrotasks();
      expect((form.dirty, user.error), (false, null));
    });
  });

  test('a check does not hide the answer to a submit', () {
    fakeAsync((async) {
      final checks = FakeRequests<String, String?>();
      final user = Field('', check: checks.call);
      final form = FormModel(
        [user],
        () => Mutation.exclusive(requests.call).run('save'),
        fieldErrors: (_) => {user: 'Refused'},
      );
      user.value = 'ann';
      form.submit();
      user.value = 'anna';
      user.value = 'ann';
      async.elapse(const Duration(seconds: 1));
      requests.fail(0, 'refused');
      async.flushMicrotasks();
      checks.succeed(0, null);
      async.flushMicrotasks();
      expect((user.error, user.valid), ('Refused', false));
    });
  });

  test('a rejection ignores a field that was not sent', () async {
    final added = Field<String?>(null);
    final lines = FieldList<Field<String?>>([], (row) => [row]);
    final form = FormModel(
      [lines],
      () => Mutation.exclusive(requests.call).run('save'),
      fieldErrors: (_) => {added: 'Unknown'},
    );
    final result = form.submit();
    lines.add(added);
    requests.fail(0, 'refused');
    await result;
    expect(added.valid, true);
  });

  test('a list saves the rows that were sent', () async {
    Field<String> line(String text) =>
        Field(text, validate: (text) => text.isEmpty ? 'Empty' : null);
    final [a, b, c] = [line('a'), line('b'), line('')];
    final lines = FieldList(
      [a, b],
      (row) => [row],
      validate: (rows) => rows.isEmpty ? 'Add a line' : null,
    );
    final form = FormModel(
      [lines],
      () => Mutation.exclusive(requests.call).run('save'),
      fieldErrors: (_) => {b: 'Unknown'},
    );

    lines.move(0, 1);
    expect(lines.rows, [b, a]);
    expect(form.dirty, true);
    lines.reset();
    lines.add(c);
    expect((form.dirty, form.valid, c.error), (true, false, null));
    await form.submit();
    expect(c.error, 'Empty');
    c.value = 'c';
    lines.remove(a);

    final rejected = form.submit();
    requests.fail(0, 'server');
    await rejected;
    expect((b.error, form.error), ('Unknown', null));
    b.value = 'B';

    final saved = form.submit();
    lines.remove(c);
    requests.succeed(1, null);
    await saved;
    expect(lines.rows, [b]);
    expect(form.dirty, true);
    form.reset();
    expect(lines.rows, [b, c]);
    expect((b.value, form.dirty), ('B', false));
    lines
      ..remove(b)
      ..remove(c);
    expect(lines.error, 'Add a line');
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
