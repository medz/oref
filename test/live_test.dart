import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:oref/oref.dart';
import 'package:oref/testing.dart';
import 'package:test/test.dart';

typedef Note = ({String id, String title, bool pinned});

Note note(String id, String title, {bool pinned = false}) =>
    (id: id, title: title, pinned: pinned);

final class Room() extends Store {
  final folder = Signal<String?>('inbox');
  final reads = FakeRequests<String, Paged<int, Note>>();
  final pins = FakeRequests<bool, void>();
  final streams = <StreamController<Change<String, Note>>>[];

  late final notes = collection((Note note) => note.id);
  late final list = notes.pages(
    () => folder.value,
    (folder, int? _) => reads(folder),
    freshFor: const Duration(minutes: 1),
  );
  late final pin = notes.update(
    (_, bool on) => pins(on),
    (note, bool on) => (id: note.id, title: note.title, pinned: on),
  );
  late final live = notes.live(() => folder.value, (_) {
    streams.add(StreamController());
    return streams.last.stream;
  });

  List<String> get titles => [for (final id in list.items) notes[id]!.title];
}

void main() {
  tearDown(() => Store.online.value = true);

  void withRoom(void Function(FakeAsync async, Room room) body) =>
      fakeAsync((async) {
        final room = Room()
          ..list
          ..live;
        room.reads.succeed(0, (items: [note('1', 'A')], next: null));
        async.flushMicrotasks();
        body(async, room);
        room.dispose();
        async.flushMicrotasks();
        expect(room.streams.last.hasListener, false);
      });

  test('announced changes keep pending edits and beat running reads', () {
    withRoom((async, room) {
      void announce(Change<String, Note> change) {
        room.streams.single.add(change);
        async.flushMicrotasks();
      }

      room.pin('1')(true);
      room.list.refresh();
      announce(Changed(note('1', 'B')));
      expect(room.notes['1'], note('1', 'B', pinned: true));
      room.reads.succeed(1, (items: [note('1', 'A')], next: null));
      async.flushMicrotasks();
      expect(room.titles, ['B']);
      room.pins.fail(0, 'offline');
      async.flushMicrotasks();
      expect(room.notes['1'], note('1', 'B'));

      announce(Added(note('2', 'C')));
      expect(room.reads.received.length, 3);
      announce(const Removed('1'));
      expect(room.titles, isEmpty);
    });
  });

  test('a break reconnects with a delay and reloads', () {
    withRoom((async, room) {
      room.streams[0].addError('closed');
      async.flushMicrotasks();
      expect((room.live.error, room.streams.length), ('closed', 1));
      async.elapse(const Duration(seconds: 1));
      expect((room.streams.length, room.reads.received.length), (2, 2));
      room.streams[1].close();
      async.elapse(const Duration(seconds: 1));
      expect(room.streams.length, 2);
      async.elapse(const Duration(seconds: 1));
      expect(room.streams.length, 3);
      expect(room.live.error, null, reason: 'a quiet stream is no break');
    });
  });

  test('an observer that ends the store also ends reconnecting', () {
    withRoom((async, room) {
      Effect((_) {
        if (room.live.error != null) untracked(room.dispose);
      });
      room.streams.single.addError('lost');
      async.elapse(const Duration(minutes: 1));
      expect(room.streams.length, 1);
    });
  });

  test('a connect that ends the store leaves no subscription', () {
    fakeAsync((async) {
      final store = Room();
      final streams = [
        for (var i = 0; i < 2; i++) StreamController<Change<String, Note>>(),
      ];
      var opened = 0;
      store.notes.live(() => 'inbox', (_) {
        if (opened == 1) store.dispose();
        return streams[opened++].stream;
      });
      streams.first.addError('closed');
      async.elapse(const Duration(seconds: 1));
      expect((opened, streams.last.hasListener), (2, false));
    });
  });

  test('a connect that changes the key keeps the error of the new one', () {
    fakeAsync((async) {
      final store = Room();
      final key = Signal('a');
      var attempts = 0;
      final live = store.notes.live(() => key.value, (current) {
        if (current == 'b') throw StateError('b');
        if (attempts++ == 0) return Stream.error('closed');
        key.value = 'b';
        return const Stream.empty();
      });
      async.elapse(const Duration(seconds: 1));
      expect(live.error, isStateError);
      store.dispose();
    });
  });

  test('a late answer to an edit does not bring back a removed object', () {
    withRoom((async, room) {
      final renames = FakeRequests<String, Note>();
      final rename = room.notes.update(
        (_, String title) => renames(title),
        (note, String title) =>
            (id: note.id, title: title, pinned: note.pinned),
      );
      rename('1')('B');
      room.streams.single.add(const Removed('1'));
      async.flushMicrotasks();
      renames.succeed(0, note('1', 'B'));
      async.flushMicrotasks();
      expect(room.notes['1'], null);

      rename('1')('C');
      room.streams.single
        ..add(const Removed('1'))
        ..add(Changed(note('1', 'New')));
      async.flushMicrotasks();
      renames.succeed(1, note('1', 'C'));
      async.flushMicrotasks();
      expect(room.notes['1'], isNotNull, reason: 'it was announced again');
    });
  });

  test('a failing observer does not hold back an announced object', () {
    final failures = <Object>[];
    runZonedGuarded(
      () => fakeAsync((async) {
        final room = Room()
          ..list
          ..live;
        Effect((_) {
          if (room.notes['1'] != null) throw StateError('view');
        });
        room.streams.single.add(Added(note('1', 'A')));
        async.flushMicrotasks();
        expect(room.reads.received.length, 2);
        room.dispose();
      }),
      (error, _) => failures.add(error),
    );
    expect(failures, [isStateError]);
  });

  test('a return to an earlier key reloads what may have changed', () {
    withRoom((async, room) {
      room.folder.value = 'archive';
      room.reads.succeed(1, (items: [], next: null));
      async.flushMicrotasks();
      room.folder.value = 'inbox';
      async.flushMicrotasks();
      expect(room.titles, ['A']);
      expect(room.reads.received, ['inbox', 'archive', 'inbox']);
    });
  });

  test('a failing observer of the error does not drop a change', () {
    final failures = <Object>[];
    runZonedGuarded(
      () => withRoom((async, room) {
        room.streams.single.addError('lost');
        async.flushMicrotasks();
        Effect((_) {
          if (room.live.error == null) throw StateError('view');
        });
        async.elapse(const Duration(seconds: 1));
        room.streams.last.add(const Removed('1'));
        async.flushMicrotasks();
        expect(room.titles, isEmpty);
      }),
      (error, _) => failures.add(error),
    );
    expect(failures, [isStateError]);
  });

  test('a connect that throws is tried again', () {
    fakeAsync((async) {
      final room = Room();
      var attempts = 0;
      final live = room.notes.live(() => 'inbox', (String _) {
        if (attempts++ < 2) throw StateError('no socket');
        return const Stream.empty();
      });
      expect(live.error, isStateError);
      async.elapse(const Duration(seconds: 3));
      expect(attempts, 3);
      room.dispose();
      async.elapse(const Duration(minutes: 1));
      expect(attempts, 3);
    });
  });

  test('a new key subscribes once and does not reload the new list twice', () {
    withRoom((async, room) {
      room.folder.value = 'archive';
      async.flushMicrotasks();
      expect(room.streams[0].hasListener, false);
      expect((room.streams.length, room.reads.received.length), (2, 2));
    });
  });

  test('a network return reconnects and reloads', () {
    withRoom((async, room) {
      Store.online.value = false;
      async.elapse(const Duration(hours: 1));
      expect(room.streams.single.hasListener, false);
      expect(room.reads.received.length, 1);
      Store.online.value = true;
      async.flushMicrotasks();
      expect(room.streams.length, 2);
      expect(room.titles, ['A']);
      expect(room.list.loading, true);
    });
  });
}
