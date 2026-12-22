import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:oref/oref.dart';
import 'package:oref/testing.dart';
import 'package:test/test.dart';

typedef Note = ({String id, String title, bool pinned});

Note note(String id, String title, {bool pinned = false}) =>
    (id: id, title: title, pinned: pinned);

final class NoteStore({final Duration freshFor = .zero, final int retries = 0})
    extends Store {
  final folder = Signal<String?>('inbox');
  final reads = FakeRequests<(String, int?), Paged<int, Note>>();
  final pins = FakeRequests<(String, bool), void>();
  final deletes = FakeRequests<String, void>();
  final creates = FakeRequests<String, Note>();

  late final notes = collection((Note note) => note.id);
  late final list = notes.pages(
    () => folder.value,
    (folder, int? cursor) => reads((folder, cursor)),
    freshFor: freshFor,
    retries: retries,
  );
  late final pin = notes.update(
    (id, bool on) => pins((id, on)),
    (note, bool on) => (id: note.id, title: note.title, pinned: on),
  );
  late final delete = notes.delete(deletes.call);
  late final create = notes.insert(creates.call);

  List<String> get titles => [for (final id in list.items) notes[id]!.title];
}

/// Compares by id, as many app models do.
final class Person(final String id, final String name) {
  @override
  bool operator ==(Object other) => other is Person && other.id == id;
  @override
  int get hashCode => id.hashCode;
}

Future<void> settle() => Future<void>.delayed(.zero);

void main() {
  late NoteStore store;
  setUp(() => store = NoteStore()..list);
  tearDown(() => store.dispose());

  Future<void> answer(int read, List<Note> notes, {int? next}) {
    store.reads.succeed(read, (items: notes, next: next));
    return settle();
  }

  test(
    'a read during an edit updates only what the edit leaves alone',
    () async {
      await answer(0, [note('1', 'A')]);
      store.pin('1')(true);
      expect(store.notes['1'], note('1', 'A', pinned: true));
      store.list.refresh();
      await answer(1, [note('1', 'B')]);
      expect(store.notes['1'], note('1', 'B', pinned: true));
      store.pins.fail(0, 'offline');
      await settle();
      expect(store.notes['1'], note('1', 'B'));
    },
  );

  test('an edit that settled during a read is kept', () async {
    await answer(0, [note('1', 'A')]);
    store.list.refresh();
    store.pin('1')(true);
    store.pins.succeed(0, null);
    await settle();
    await answer(1, [note('1', 'B')]);
    expect(store.notes['1'], note('1', 'B', pinned: true));
    store.list.refresh();
    await answer(2, [note('1', 'B')]);
    expect(store.notes['1'], note('1', 'B'));
  });

  test('an object returned by an edit is the newest copy', () async {
    await answer(0, [note('1', 'A')]);
    store.list.refresh();
    final rename = store.notes.update(
      (id, String title) async => note(id, '$title!'),
      (note, String title) => (id: note.id, title: title, pinned: note.pinned),
    );
    await rename('1')('B');
    expect(store.titles, ['B!']);
    await answer(1, [note('1', 'A')]);
    expect(store.titles, ['B!']);
  });

  test('edits that settle out of order keep the last settled value', () async {
    await answer(0, [note('1', 'A')]);
    final requests = FakeRequests<String, void>();
    Mutation<String, void> rename() => store.notes.update(
      (id, String title) => requests(title),
      (note, String title) => (id: note.id, title: title, pinned: note.pinned),
    )('1');
    store.list.refresh();
    rename()('first');
    rename()('second');
    requests.succeed(1, null);
    await settle();
    requests.succeed(0, null);
    await settle();
    expect(store.titles, ['first']);
    await answer(1, [note('1', 'A')]);
    expect(store.titles, ['first']);
  });

  test(
    'a returned object keeps edits that settled after it was sent',
    () async {
      await answer(0, [note('1', 'A')]);
      final renames = FakeRequests<String, Note>();
      final rename = store.notes.update(
        (id, String title) => renames(title),
        (note, String title) =>
            (id: note.id, title: title, pinned: note.pinned),
      );
      rename('1')('B');
      store.pin('1')(true);
      store.pins.succeed(0, null);
      await settle();
      renames.succeed(0, note('1', 'B'));
      await settle();
      expect(store.notes['1'], note('1', 'B', pinned: true));
    },
  );

  test('a failing observer does not undo an accepted edit', () async {
    await answer(0, [note('1', 'A')]);
    final renames = FakeRequests<String, void>();
    final rename = store.notes.update(
      (_, String title) => renames(title),
      (note, String title) => (id: note.id, title: title, pinned: note.pinned),
      optimistic: false,
    );
    store.list.refresh();
    final failures = <Object>[];
    await runZonedGuarded(() async {
      final result = rename('1')('B');
      final view = Effect((_) {
        if (store.notes['1']!.title == 'B') throw StateError('view');
      });
      renames.succeed(0, null);
      expect(await result, isA<Committed<void>>());
      view.dispose();
    }, (error, _) => failures.add(error));
    expect(failures, [isStateError]);
    await answer(1, [note('1', 'A')]);
    expect(store.notes['1'], note('1', 'B'));
  });

  test(
    'an accepted edit that cannot be applied shows the server copy',
    () async {
      await answer(0, [note('1', 'A')]);
      final renames = FakeRequests<String, void>();
      final rename = store.notes.update(
        (_, String title) => renames(title),
        (note, String title) => note.pinned
            ? throw StateError('pinned')
            : (id: note.id, title: title, pinned: false),
      );
      final failures = <Object>[];
      await runZonedGuarded(() async {
        final result = rename('1')('B');
        store.list.refresh();
        await answer(1, [note('1', 'A', pinned: true), note('2', 'D')]);
        expect(store.notes['2'], note('2', 'D'));
        renames.succeed(0, null);
        expect(await result, isA<Committed<void>>());
      }, (error, _) => failures.add(error));
      expect(failures, [isStateError, isStateError]);
      expect(store.notes['1'], note('1', 'A', pinned: true));
      store.list.refresh();
      await answer(2, [note('1', 'C')]);
      expect(store.notes['1'], note('1', 'C'));
    },
  );

  for (final pending in [true, false]) {
    final state = pending ? 'pending' : 'accepted';
    test('a failing $state edit leaves the others in place', () async {
      await answer(0, [note('1', 'A')]);
      final renames = FakeRequests<String, void>();
      final pins = FakeRequests<bool, Note>();
      final rename = store.notes.update(
        (_, String title) => renames(title),
        (note, String title) => note.pinned
            ? throw StateError('pinned')
            : (id: note.id, title: title, pinned: false),
      );
      final pin = store.notes.update(
        (_, bool on) => pins(on),
        (note, bool on) => (id: note.id, title: note.title, pinned: on),
      );
      final failures = <Object>[];
      await runZonedGuarded(() async {
        final pinned = pin('1')(true);
        final renamed = rename('1')('B');
        expect(store.notes['1'], note('1', 'A', pinned: true));
        if (!pending) {
          renames.succeed(0, null);
          await renamed;
        }
        pins.succeed(0, note('1', 'Saved', pinned: true));
        expect(await pinned, isA<Committed<void>>());
        expect(store.notes['1'], note('1', 'Saved', pinned: true));
        if (pending) renames.succeed(0, null);
        await renamed;
      }, (error, _) => failures.add(error));
      expect(failures, everyElement(isStateError));
      expect(store.notes['1'], note('1', 'Saved', pinned: true));
    });
  }

  test('a create that is cancelled too late still reloads the lists', () async {
    await answer(0, []);
    store.create('B');
    store.create.cancel();
    store.creates.succeed(0, note('2', 'B'));
    await settle();
    expect(store.reads.received.length, 2);
  });

  test('a late create reply does not bring back a deleted object', () async {
    await answer(0, []);
    store.create('B');
    store.list.refresh();
    await answer(1, [note('2', 'B')]);
    store.delete('2');
    store.deletes.succeed(0, null);
    await settle();
    store.creates.succeed(0, note('2', 'B'));
    await settle();
    expect(store.notes['2'], null);
  });

  test('a failing observer does not fail a read', () async {
    final failures = <Object>[];
    await runZonedGuarded(() async {
      Effect((_) {
        if (store.notes['1'] != null) throw StateError('view');
      });
      store.list.refresh();
      await answer(1, [note('1', 'A'), note('2', 'B')]);
    }, (error, _) => failures.add(error));
    expect(failures, [isStateError]);
    expect((store.titles.join(), store.list.error), ('AB', null));
  });

  test('a refresh replaces a load that waits for its debounce', () {
    fakeAsync((async) {
      var loads = 0;
      final query = store.query(
        () => 'a',
        (_) async => ++loads,
        debounce: const Duration(seconds: 1),
      );
      query.refresh();
      async.elapse(const Duration(seconds: 2));
      expect(query.data, 1);
    });
  });

  test('a replacement shows even when it compares equal', () async {
    var name = 'A';
    final people = store.collection((Person person) => person.id);
    final person = people.one(() => '1', (id) async => Person(id, name));
    await person.refresh();
    name = 'B';
    await person.refresh();
    expect(people['1']!.name, 'B');
  });

  test('an observer can add a query while others reload', () async {
    await answer(0, [note('1', 'A')]);
    store.run(
      () => Effect((_) {
        if (!store.list.loading) return;
        untracked(
          () => store.notes.one(() => null, (id) async => note(id, '')),
        );
      }),
    );
    store.refreshStale();
    await answer(1, [note('1', 'A')]);
    store.notes.invalidate();
    expect(store.reads.received.length, 3);
  });

  test('an older read cannot replace a newer one', () async {
    store.folder.value = 'archive';
    await answer(1, [note('1', 'new')]);
    await answer(0, [note('1', 'old')]);
    expect(store.titles, ['new']);
  });

  test('a delete hides at once, returns on failure and is final', () async {
    await answer(0, [note('1', 'A'), note('2', 'B')]);
    store.delete('1');
    expect(store.titles, ['B']);
    store.deletes.fail(0, 'offline');
    await settle();
    expect(store.titles, ['A', 'B']);

    store.list.refresh();
    store.delete('1');
    store.deletes.succeed(1, null);
    await settle();
    await answer(1, [note('1', 'A'), note('2', 'B')]);
    expect(store.titles, ['B']);
  });

  test('an insert reloads every loaded page and shows it once', () async {
    await answer(0, [note('1', 'A')], next: 1);
    store.list.loadMore();
    await answer(1, [note('2', 'B')], next: 2);
    store.create('C');
    store.creates.succeed(0, note('3', 'C'));
    await settle();
    expect(store.titles, ['A', 'B']);
    await answer(2, [note('3', 'C'), note('1', 'A')], next: 1);
    await answer(3, [note('1', 'A'), note('2', 'B')], next: 2);
    expect(store.titles, ['C', 'A', 'B']);
    expect(store.list.hasMore, true);
    expect(store.reads.received.skip(2), [('inbox', null), ('inbox', 1)]);
  });

  test('an obsolete reload stops asking for pages', () async {
    await answer(0, [note('1', 'A')], next: 1);
    store.list.loadMore();
    await answer(1, [note('2', 'B')]);
    store.list.invalidate();
    store.folder.value = null;
    await answer(2, [note('1', 'A')], next: 1);
    expect(store.reads.received.length, 3);
  });

  test('a write that finishes after dispose starts no reads', () async {
    await answer(0, [note('1', 'A')], next: 1);
    final created = store.create('B');
    store.dispose();
    store.creates.succeed(0, note('2', 'B'));
    expect(await created, isA<Committed<Note>>());
    store.list.loadMore();
    store.list.refresh();
    expect(store.reads.received.length, 1);
  });

  test('earlier data shows while it reloads, then expires', () {
    fakeAsync((async) {
      final store = NoteStore(freshFor: const Duration(minutes: 1))..list;
      void answer(int read, String title) {
        store.reads.succeed(read, (items: [note(title, title)], next: null));
        async.flushMicrotasks();
      }

      void open(String folder) => store.folder.value = folder;

      answer(0, 'A');
      open('archive');
      answer(1, 'B');
      open('inbox');
      expect((store.titles.single, store.list.loading), ('A', false));
      async.elapse(const Duration(minutes: 2));
      open('archive');
      expect((store.titles.single, store.list.loading), ('B', true));
      async.elapse(const Duration(minutes: 5));
      open('inbox');
      expect((store.titles.single, store.reads.received.length), ('B', 4));
      store.dispose();
    });
  });

  test('retries back off, then stop when the key changes', () {
    fakeAsync((async) {
      final store = NoteStore(retries: 2)..list;
      void fail(int read) {
        store.reads.fail(read, 'offline');
        async.flushMicrotasks();
      }

      fail(0);
      expect(store.list.error, null);
      async.elapse(const Duration(seconds: 1));
      fail(1);
      async.elapse(const Duration(seconds: 2));
      fail(2);
      expect(store.list.error, 'offline');
      store.folder.value = 'archive';
      fail(3);
      store.folder.value = null;
      async.elapse(const Duration(minutes: 1));
      expect(store.reads.received.length, 4);
      store.dispose();
    });
  });
}
