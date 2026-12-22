import 'dart:async';
import 'dart:convert';

import 'package:fake_async/fake_async.dart';
import 'package:oref/oref.dart';
import 'package:oref/testing.dart';
import 'package:test/test.dart';

typedef Note = ({String id, String title, bool pinned});

Note note(String id, String title, {bool pinned = false}) =>
    (id: id, title: title, pinned: pinned);

final class SlowStorage(final Future<String?> text) implements Storage {
  final written = <String>[];
  @override
  Future<String?> read(String key) => text;
  @override
  Future<void> write(String key, String value) async => written.add(value);
}

final class FlakyStorage() implements Storage {
  final written = <String>[];
  bool broken = true;
  @override
  String? read(String key) => null;
  @override
  void write(String key, String value) =>
      broken ? throw StateError('disk') : written.add(value);
}

final class EmptyStore() extends Store;

final class BrokenStorage() implements Storage {
  @override
  String? read(String key) => throw StateError('disk');
  @override
  void write(String key, String value) {}
}

final class LockedStorage(String saved) implements Storage {
  final values = {'writes': saved};
  bool locked = true;
  @override
  String? read(String key) => locked ? throw StateError('disk') : values[key];
  @override
  void write(String key, String value) => values[key] = value;
}

/// Finishes each write only when a test says so.
final class ManualStorage() implements Storage {
  final writes = FakeRequests<String, void>();
  @override
  String? read(String key) => null;
  @override
  Future<void> write(String key, String value) => writes(value);
}

final class Notes(final Storage storage) extends Store {
  final folder = Signal<String?>('inbox');
  final reads = FakeRequests<String, Paged<int, Note>>();
  final pins = FakeRequests<(String, bool), void>();
  final deletes = FakeRequests<String, void>();
  final creates = FakeRequests<Map<String, Object?>, Note>();

  late final writes = outbox(
    storage,
    'writes',
    isOffline: (error) => error is TimeoutException,
  );
  late final notes = collection(
    (Note note) => note.id,
    cache: Cache(
      storage,
      'notes',
      toJson: (note) => [note.id, note.title, note.pinned],
      fromJson: (json) {
        final [id as String, title as String, pinned as bool] = json! as List;
        return note(id, title, pinned: pinned);
      },
    ),
  );
  late final list = notes.pages(
    () => folder.value,
    (folder, int? _) => reads(folder),
    keepFor: const Duration(days: 7),
    name: 'list',
  );
  late final pin = notes.update(
    (id, bool on) => pins((id, on)),
    (note, bool on) => (id: note.id, title: note.title, pinned: on),
    name: 'pin',
    outbox: writes,
  );
  late final delete = notes.delete(
    deletes.call,
    name: 'delete',
    outbox: writes,
  );
  late final create = notes.insert(
    creates.call,
    name: 'create',
    outbox: writes,
  );

  List<Note> get shown => [for (final id in list.items) notes[id]!];
}

Future<void> settle() => Future<void>.delayed(.zero);

void main() {
  tearDown(() {
    Store.online.value = true;
    Mutation.onError = null;
  });

  Saved save(Storage storage, Signal<int> count) => Saved(
    storage,
    'count',
    save: () => count.value,
    load: (json) => count.value = json! as int,
  );

  test('state loads at once and saves only changes', () async {
    final storage = MemoryStorage({'count': '3'});
    final count = Signal(0);
    save(storage, count);
    expect(count.value, 3);
    count.value = 4;
    count.value = 5;
    await settle();
    expect(storage.values, {'count': '5'});
  });

  test('a change made while loading wins over the saved copy', () async {
    final text = Completer<String?>();
    final storage = SlowStorage(text.future);
    final (kept, changed) = (Signal(0), Signal(0));
    final ready = [save(storage, kept).ready, save(storage, changed).ready];
    changed.value = 1;
    text.complete('3');
    await ready.wait;
    await settle();
    expect((kept.value, changed.value), (3, 1));
    expect(storage.written, ['1']);
  });

  test(
    'a storage that throws at once is reported like a late failure',
    () async {
      final errors = <Object>[];
      Mutation.onError = (error, _) => errors.add(error);
      final count = Signal(0);
      await save(BrokenStorage(), count).ready;
      expect((count.value, errors.length), (0, 1));
    },
  );

  test('writes of two owners of one key do not overlap', () async {
    final storage = ManualStorage();
    final scope = ReactiveScope();
    final (first, second) = (Signal(0), Signal(0));
    scope.run(() => save(storage, first));
    first.value = 1;
    await settle();
    scope.dispose();
    save(storage, second);
    second.value = 2;
    await settle();
    expect(storage.writes.received, ['1']);
    storage.writes.succeed(0, null);
    await settle();
    expect(storage.writes.received, ['1', '2']);
  });

  test('a change made during a failing save is saved', () async {
    final storage = ManualStorage();
    final count = Signal(0);
    save(storage, count);
    count.value = 1;
    await settle();
    count.value = 2;
    count.value = 1;
    storage.writes.fail(0, 'disk');
    await settle();
    expect(storage.writes.received, ['1', '1']);
  });

  test('a failing error callback does not stop later saves', () async {
    final failures = <Object>[];
    final storage = FlakyStorage();
    final count = Signal(0);
    Mutation.onError = (_, _) => throw StateError('report');
    await runZonedGuarded(() async {
      save(storage, count);
      count.value = 1;
      await settle();
      storage.broken = false;
      count.value = 2;
      await settle();
    }, (error, _) => failures.add(error));
    expect(storage.written, ['2']);
    expect(failures, [isStateError]);
  });

  test('cached pages keep null items', () async {
    final storage = MemoryStorage();
    Pages<String, int, String?> letters(Store store) => store.pages(
      () => 'all',
      (_, int? _) async => (items: ['A', null, 'B'], next: null),
      cache: Cache(
        storage,
        'letters',
        toJson: (item) => item,
        fromJson: (json) => json as String?,
      ),
    );
    final first = EmptyStore();
    letters(first);
    await settle();
    first.dispose();
    final second = EmptyStore();
    expect(letters(second).items, ['A', null, 'B']);
    second.dispose();
  });

  test('a queued argument is decoded before and after a restart', () async {
    final storage = MemoryStorage();
    final sent = <List<String>>[];
    (Store, Mutation<List<String>, void> Function(String)) open() {
      final store = EmptyStore();
      return (
        store,
        store
            .collection((Note note) => note.id)
            .update(
              (_, List<String> tags) async => sent.add(tags),
              (note, _) => note,
              name: 'tag',
              outbox: store.outbox(storage, 'tags', isOffline: (_) => false),
              fromJson: (json) => (json! as List).cast(),
            ),
      );
    }

    final (first, tag) = open();
    await settle();
    await tag('1')(['a']);
    Store.online.value = false;
    tag('1')(['b']);
    await settle();
    first.dispose();
    Store.online.value = true;
    final (second, _) = open();
    await settle();
    expect(sent, [
      ['a'],
      ['b'],
    ]);
    second.dispose();
  });

  test('a value typed and cleared while loading stays cleared', () async {
    final text = Completer<String?>();
    final count = Signal(0);
    final saved = save(SlowStorage(text.future), count);
    count.value = 1;
    count.value = 0;
    text.complete('3');
    await saved.ready;
    expect(count.value, 0);
  });

  test('a load that ends after its owner changes nothing', () async {
    final text = Completer<String?>();
    final storage = SlowStorage(text.future);
    final (kept, changed) = (Signal(0), Signal(0));
    final scope = ReactiveScope();
    final ready = scope.run(
      () => [save(storage, kept).ready, save(storage, changed).ready],
    );
    changed.value = 1;
    scope.dispose();
    text.complete('3');
    await ready.wait;
    await settle();
    expect(kept.value, 0);
    expect(storage.written, isEmpty);
  });

  test('a cached query keeps data that is encoded as null', () async {
    final storage = MemoryStorage();
    Query<String, bool> flag(Store store) => store.query(
      () => 'flag',
      (_) async => false,
      cache: Cache(
        storage,
        'flag',
        toJson: (on) => on ? true : null,
        fromJson: (json) => json != null,
      ),
    );
    final first = EmptyStore();
    flag(first);
    await settle();
    first.dispose();
    final second = EmptyStore();
    expect(flag(second).data, false);
    second.dispose();
  });

  test('a late load does not bring back writes sent meanwhile', () async {
    const waiting = '[{"name":"pin","id":"1","arg":true}]';
    final text = Completer<String?>();
    final storage = SlowStorage(text.future);
    final store = Notes(storage)..pin;
    store.dispose();
    text.complete(waiting);
    await settle();
    expect(storage.written, isEmpty);
  });

  test('writes that cannot be read yet are not replaced', () {
    fakeAsync((async) {
      final storage = LockedStorage('[{"name":"pin","id":"1","arg":true}]');
      final store = Notes(storage)..pin;
      store.pin('2')(true);
      async.flushMicrotasks();
      expect(store.pins.received, isEmpty);
      storage.locked = false;
      async.elapse(const Duration(seconds: 1));
      expect(store.writes.pending, 2);
      expect(store.pins.received, [('1', true)]);
      expect(jsonDecode(storage.values['writes']!), hasLength(2));
      store.dispose();
    });
  });

  test('a successor sees a write that is still being saved', () async {
    final storage = ManualStorage();
    final first = Notes(storage)..pin;
    await settle();
    first.pin('1')(true);
    first.dispose();
    final second = Notes(storage)..pin;
    await settle();
    expect(second.pins.received, [('1', true)]);
    second.dispose();
  });

  test('a disposed outbox does not overwrite its successor', () async {
    final storage = MemoryStorage();
    final first = Notes(storage)..pin;
    await settle();
    first.pin('1')(true);
    await settle();
    first.dispose();
    final second = Notes(storage)..pin;
    second.pin('2')(true);
    await settle();
    first.pins.succeed(0, null);
    await settle();
    expect(jsonDecode(storage.values['writes']!), hasLength(2));
    second.dispose();
  });

  test('writes that cannot be decoded are kept aside', () async {
    final storage = MemoryStorage({'writes': '[{'});
    final store = Notes(storage)..pin;
    store.pin('1')(true);
    await settle();
    expect(store.pins.received, [('1', true)]);
    expect(storage.values['writes.unreadable'], '[{');
    store.dispose();
  });

  test('a queued edit applies what is sent', () async {
    final store = EmptyStore();
    final sent = FakeRequests<List<String>, void>();
    final notes = store.collection((Note note) => note.id);
    notes.live(() => 'all', (_) => Stream.value(Changed(note('1', 'A'))));
    final rename = notes.update(
      (_, List<String> words) => sent(words),
      (entity, List<String> words) => note(entity.id, words.join(' ')),
      name: 'rename',
      outbox: store.outbox(MemoryStorage(), 'names', isOffline: (_) => false),
      fromJson: (json) => (json! as List).cast<String>(),
    );
    await settle();
    final words = ['B'];
    rename('1')(words);
    words[0] = 'C';
    sent.succeed(0, null);
    await settle();
    expect(notes['1'], note('1', 'B'));
    store.dispose();
  });

  test('restored edits stay below newer ones', () async {
    final storage = MemoryStorage();
    final first = Notes(storage)..list;
    first.reads.succeed(0, (items: [note('1', 'A')], next: null));
    await settle();
    Store.online.value = false;
    first.pin('1')(false);
    first.pin('1')(true);
    await settle();
    first.dispose();

    final second = Notes(storage)
      ..list
      ..pin;
    second.pin('1')(false);
    await settle();
    expect(second.writes.pending, 3);
    expect(second.shown, [note('1', 'A')]);
    second.dispose();
  });

  test('accepted edits and deletes reach the cache', () async {
    final storage = MemoryStorage();
    final first = Notes(storage)..list;
    first.reads.succeed(0, (
      items: [note('1', 'A'), note('2', 'B')],
      next: null,
    ));
    await settle();
    first.pin('1')(true);
    first.delete('2');
    await settle();
    first.pins.succeed(0, null);
    await settle();
    first.deletes.succeed(0, null);
    await settle();
    first.dispose();

    final second = Notes(storage);
    expect(second.shown, [note('1', 'A', pinned: true)]);
    second.dispose();
  });

  for (final pause in [Duration.zero, const Duration(seconds: 1)]) {
    test('the newest cached copy wins after $pause', () {
      fakeAsync((async) {
        final storage = MemoryStorage();
        Query<String, String> open(Notes store) => store.notes.one(
          () => '1',
          (_) async => note('1', 'B'),
          freshFor: const Duration(days: 1),
          name: 'open',
        );
        final first = Notes(storage)..list;
        first.reads.succeed(0, (items: [note('1', 'A')], next: null));
        async.elapse(pause);
        final oldList = storage.values['notes/list'];
        open(first);
        async.elapse(pause);
        first.dispose();
        storage.values['notes/list'] = oldList!;

        for (final listFirst in [true, false]) {
          final third = Notes(MemoryStorage(storage.values));
          if (listFirst) third.list;
          open(third);
          expect(third.shown, [note('1', 'B')]);
          third.dispose();
        }
      });
    });
  }

  test('writes accepted before a cache loads apply to it', () async {
    final storage = MemoryStorage();
    final first = Notes(storage)..list;
    first.reads.succeed(0, (
      items: [note('1', 'A'), note('2', 'B')],
      next: null,
    ));
    await settle();
    first.dispose();

    final second = Notes(storage);
    second.pin('1')(true);
    second.delete('2');
    await settle();
    second.pins.succeed(0, null);
    await settle();
    second.deletes.succeed(0, null);
    await settle();
    expect(second.shown, [note('1', 'A', pinned: true)]);
    second.dispose();
  });

  test('an object removed while its cache loads stays removed', () async {
    final storage = MemoryStorage();
    final first = Notes(storage)..list;
    first.reads.succeed(0, (
      items: [note('1', 'A'), note('2', 'B')],
      next: null,
    ));
    await settle();
    first.dispose();

    final text = Completer<String?>();
    final second = Notes(SlowStorage(text.future))..list;
    final changes = StreamController<Change<String, Note>>();
    second.notes.live(() => 'inbox', (_) => changes.stream);
    changes.add(const Removed('1'));
    await settle();
    text.complete(storage.values['notes/list']);
    await settle();
    expect(second.shown, [note('2', 'B')]);
    second.dispose();
  });

  test('text that does not fit is reported and replaced later', () async {
    final errors = <Object>[];
    Mutation.onError = (error, _) => errors.add(error);
    final storage = MemoryStorage({'count': '"three"'});
    final count = Signal(0);
    save(storage, count);
    expect(count.value, 0);
    count.value = 1;
    await settle();
    expect(errors, hasLength(1));
    expect(storage.values, {'count': '1'});
  });

  test(
    'a list shows its saved objects after a restart, then reloads',
    () async {
      final storage = MemoryStorage();
      final first = Notes(storage)..list;
      first.reads.succeed(0, (
        items: [note('1', 'A'), note('2', 'B')],
        next: 2,
      ));
      await settle();
      Store.online.value = false;
      first.pin('1')(true);
      await settle();
      first.dispose();
      storage.values.remove('writes');

      final second = Notes(storage);
      expect(second.shown, [note('1', 'A'), note('2', 'B')]);
      expect((second.list.loading, second.list.hasMore), (true, true));
      second.dispose();

      final other = Notes(storage)
        ..folder.value = 'archive'
        ..list;
      expect(other.shown, isEmpty);
      other.dispose();
    },
  );

  test('saved data expires', () {
    fakeAsync((async) {
      final storage = MemoryStorage();
      final first = Notes(storage)..list;
      first.reads.succeed(0, (items: [note('1', 'A')], next: null));
      async.elapse(const Duration(seconds: 1));
      first.dispose();
      async.elapse(const Duration(days: 8));
      final second = Notes(storage)..list;
      expect(second.shown, isEmpty);
      second.dispose();
    });
  });

  test('writes made offline survive a restart and run in order', () async {
    final storage = MemoryStorage();
    final first = Notes(storage)..list;
    first.reads.succeed(0, (
      items: [note('1', 'A'), note('2', 'B')],
      next: null,
    ));
    await settle();
    Store.online.value = false;
    first.create({'id': '3'});
    first.pin('1')(true);
    first.pin('1')(false);
    first.pin('1')(true);
    first.delete('2');
    await settle();
    expect(first.writes.pending, 5);
    expect(first.shown, [note('1', 'A', pinned: true)]);
    expect(first.pins.received, isEmpty);
    first.dispose();
    await settle();

    final second = Notes(storage)
      ..pin
      ..delete;
    await settle();
    expect(second.shown, [note('1', 'A', pinned: true)]);
    Store.online.value = true;
    await settle();
    expect(second.pins.received, isEmpty, reason: 'create is not declared yet');
    second.create;
    second.creates.succeed(0, note('3', 'C'));
    await settle();
    second.pins.succeed(0, null);
    await settle();
    second.pins.succeed(1, null);
    await settle();
    second.pins.fail(2, 'refused');
    await settle();
    expect(second.shown.single.pinned, false);
    second.deletes.succeed(0, null);
    await settle();
    expect((second.writes.pending, storage.values['writes']), (0, '[]'));
    expect(second.pins.received, [('1', true), ('1', false), ('1', true)]);
    second.dispose();
  });

  test('a failing observer does not lose a waiting write', () async {
    final failures = <Object>[];
    late final Notes store;
    await runZonedGuarded(() async {
      store = Notes(MemoryStorage())..pin;
      await settle();
      store.pin('1')(true);
      store.pin('2')(true);
      Effect((_) {
        if (store.writes.pending == 1) throw StateError('view');
      });
      store.pins.succeed(0, null);
      await settle();
    }, (error, _) => failures.add(error));
    expect((failures.length, store.writes.pending), (1, 1));
    expect(store.pins.received, [('1', true), ('2', true)]);
    store.dispose();
  });

  test('a failing observer does not stop restored writes', () async {
    final failures = <Object>[];
    final text = Completer<String?>();
    late final Notes store;
    await runZonedGuarded(() async {
      store = Notes(SlowStorage(text.future))..pin;
      store.notes.live(
        () => 'inbox',
        (_) => Stream.value(Changed(note('1', 'A'))),
      );
      Effect((_) {
        if (store.writes.pending == 1) throw StateError('view');
      });
      Store.online.value = false;
      Store.online.value = true;
      text.complete('[{"name":"pin","id":"1","arg":true}]');
      await settle();
      store.pins.succeed(0, null);
      await settle();
    }, (error, _) => failures.add(error));
    expect(failures, [isStateError]);
    expect(store.notes['1'], note('1', 'A', pinned: true));
    store.dispose();
  });

  test('writes made by an observer come after the one it saw', () async {
    final storage = MemoryStorage();
    final store = Notes(storage)
      ..list
      ..pin;
    store.reads.succeed(0, (items: [note('1', 'A')], next: null));
    await settle();
    Effect((_) {
      if (store.notes['1']!.pinned) untracked(() => store.pin('1')(false));
    });
    store.pin('1')(true);
    expect(store.shown, [note('1', 'A')]);
    store.pins.succeed(0, null);
    await settle();
    expect(store.pins.received, [('1', true), ('1', false)]);
    store.dispose();
  });

  test('a write that cannot reach the server is sent again', () {
    fakeAsync((async) {
      final store = Notes(MemoryStorage())..list;
      async.flushMicrotasks();
      store.pin('1')(true);
      async.flushMicrotasks();
      store.pins.fail(0, TimeoutException('offline'));
      async.flushMicrotasks();
      expect((store.writes.pending, store.pins.received.length), (1, 1));
      store.pin('2')(true);
      async.flushMicrotasks();
      expect(store.pins.received.length, 1);
      async.elapse(const Duration(seconds: 1));
      expect(store.pins.received.length, 2);
      store.pins.fail(1, TimeoutException('offline'));
      async.flushMicrotasks();
      store.dispose();
      async.elapse(const Duration(minutes: 1));
      expect(store.pins.received.length, 2);
    });
  });
}
