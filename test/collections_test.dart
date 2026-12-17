import 'dart:collection';

import 'package:alien_signals/alien_signals.dart' as alien;
import 'package:oref/oref.dart';
import 'package:test/test.dart';

// Observe reads directly so a computed's identity check cannot hide reruns.
List<T> observe<T>(T Function() read) {
  final seen = <T>[];
  final effect = Effect((_) => seen.add(read()));
  addTearDown(effect.dispose);
  return seen;
}

final class User(final int id, final String name) {
  @override
  bool operator ==(Object other) => other is User && other.id == id;

  @override
  int get hashCode => id.hashCode;
}

final class Folder() extends Iterable<Folder> {
  @override
  Iterator<Folder> get iterator => const <Folder>[].iterator;
}

final class CountingList(final List<int> data) extends ListBase<int> {
  int reads = 0;

  @override
  int get length => data.length;

  @override
  set length(int value) => data.length = value;

  @override
  int operator [](int index) {
    reads++;
    return data[index];
  }

  @override
  void operator []=(int index, int value) => data[index] = value;
}

void main() {
  test(
    'native list positions survive shifts, replacements and no-op writes',
    () {
      final source = [1, 2, 3];
      final List<int> items = ReactiveList(source);
      source.clear();
      final first = observe(() => items.first);
      final last = observe(() => items.last);
      final middle = observe(() => items[1]);
      final lengths = observe(() => items.length);
      final empty = observe(() => items.isEmpty);
      final all = observe(() => items.join());

      items[1] = 2;
      items.insert(1, 4);
      items[2] = 5;
      items.removeAt(1);
      items.first = 6;
      items.last = 7;
      items.remove(0);

      expect(first, [1, 6]);
      expect(last, [3, 7]);
      expect(middle, [2, 4, 5]);
      expect(lengths, [3, 4, 3]);
      expect(empty, [false]);
      expect(all, ['123', '1423', '1453', '153', '653', '657']);
    },
  );

  test('an invalidated index can fail, recover and hold a real null', () {
    final items = ReactiveList<int?>();
    final second = Computed(() => items[1]);
    expect(() => second.value, throwsRangeError);
    items.addAll([1, 2]);
    expect(second.value, 2);
    items.length = 1;
    expect(() => second.value, throwsRangeError);
    items.length = 3;
    expect(second.value, isNull);
    items[1] = 5;
    expect(second.value, 5);
  });

  test('range moves, reordering and an outer batch expose complete edits', () {
    final items = ReactiveList([3, 2, 1, 0]);
    final log = observe(() => (items[1], items.length, items.join()));
    items.setRange(1, 4, items);
    items.replaceRange(0, 2, [4, 5, 6]);
    items.sort();
    batch(() {
      items.fillRange(0, 2, 7);
      items.removeWhere((n) => n > 6);
      items.insertAll(0, [0, 1]);
    });
    expect(log, [
      (2, 4, '3210'),
      (3, 4, '3321'),
      (5, 5, '45621'),
      (2, 5, '12456'),
      (1, 5, '01456'),
    ]);

    final ordered = ReactiveList(List.generate(100, (i) => i));
    final orders = observe(ordered.join);
    ordered.sort();
    expect(orders, hasLength(1));
  });

  test(
    'views read their source on demand and retain native copy semantics',
    () {
      final items = ReactiveList([1, 2, 3]);
      final even = items.where((n) => n.isEven).map((n) => n * 2);
      final tail = items.reversed.take(2);
      final byIndex = items.asMap();
      final second = observe(() => byIndex[1]);
      final ranges = observe(() => items.getRange(1, 3));
      final copies = (items.toList(), items.sublist(1), items.toSet());
      final rows = observe(() => (even.join(), tail.join(), byIndex[1]));
      items.cast<num>()[1] = 4;
      items.add(6);
      expect(rows, [('4', '32', 2), ('8', '34', 4), ('812', '63', 4)]);
      expect(second, [2, 4]);
      expect(ranges.single, [4, 3]);
      expect(copies.$1, [1, 2, 3]);
      expect(copies.$2, [2, 3]);
      expect(copies.$3, {1, 2, 3});
      expect(() => byIndex[0] = 0, throwsUnsupportedError);
    },
  );

  test('nested lists keep native growth and write restrictions', () {
    final fixed = List.of([1, 2, 3], growable: false);
    final items = ReactiveList([fixed]).first;
    final log = observe(items.join);
    expect(() => items.replaceRange(0, 2, [9]), throwsUnsupportedError);
    expect(fixed, [1, 2, 3]);
    items.setRange(0, 2, [4, 5]);
    expect(log, ['123', '453']);
    final frozen = ReactiveList([
      List<int>.unmodifiable([1, 2]),
    ]).single;
    expect(frozen.sort, throwsUnsupportedError);
  });

  test('a traversal started inside a range edit sees the committed result', () {
    List<int> replace(int next) {
      final items = ReactiveList([1]);
      late List<int> seen;
      Iterable<int> input() sync* {
        seen = observe(() => items.sublist(0).single);
        yield next;
      }

      items.setRange(0, 1, input());
      return seen;
    }

    expect(replace(2), [1, 2]);
    expect(replace(1), [1]);
  });

  test('lazy range input avoids a full scan for every first-item lookup', () {
    int readsFor(int size) {
      final source = CountingList(.filled(size, 0));
      final items = ReactiveList<List<int>>([source]).single;
      final zeros = Iterable.generate(size, (_) => items.indexOf(0));
      final writer = Effect((_) => items.setRange(0, size, zeros));
      writer.dispose();
      return source.reads;
    }

    // Doubling the input should double the work, even on a no-op copy.
    expect(readsFor(128), lessThan(3 * readsFor(64)));
  });

  test('a reentrant write starts a new baseline for later readers', () {
    final items = ReactiveList([1]);
    final before = observe(items.join);
    late List<String> during;
    Iterable<int> replacements() sync* {
      items[0] = 2;
      during = observe(items.join);
      yield 1;
    }

    items.replaceRange(0, 1, replacements());
    expect(before.last, '1');
    expect(during, ['2', '1']);
  });

  test(
    'readers started at different points during sort see the final order',
    () {
      final items = ReactiveList(List.generate(40, (i) => i));
      final traversals = <List<int>>[];
      final positions = <List<int>>[];
      var calls = 0;
      items.sort((a, b) {
        // The VM can move a pivot through position 13 between these calls.
        // Other backends can keep the list sorted throughout.
        calls++;
        if (calls == 1 || calls == 10) {
          traversals.add(observe(() => items.sublist(0)[13]));
          positions.add(observe(() => items[13]));
        }
        return a.compareTo(b);
      });
      for (final reads in [traversals, positions]) {
        expect(reads.first, [13]);
        expect(reads.last.last, items[13]);
      }
    },
  );

  test('map absence, nullable values and key order are separate reads', () {
    final Map<String, int?> prices = ReactiveMap();
    final keys = prices.keys;
    final entries = prices.entries;
    final byKey = observe(() => prices['a']);
    final exists = observe(() => keys.contains('a'));
    final order = observe(() => keys.join());
    final totals = observe(() => entries.map((e) => e.value).join());
    final sizes = observe(() => prices.values.length);
    prices['a'] = null;
    prices['a'] = 1;
    prices['a'] = 1;
    prices.cast<String, num?>().addEntries({'b': 2, 'c': 3}.entries);
    prices.updateAll((_, v) => v! + 1);
    prices.removeWhere((k, _) => k != 'a');
    prices.remove('missing');
    prices.clear();
    prices.clear();
    expect(byKey, [null, 1, 2, null]);
    expect(exists, [false, true, false]);
    expect(order, ['', 'a', 'abc', 'a', '']);
    expect(totals, ['', 'null', '1', '123', '234', '2', '']);
    expect(sizes, [0, 1, 3, 1, 0]);
  });

  test('set membership and lookup use equality, replacement uses identity', () {
    final alice = User(1, 'Alice');
    final bob = User(1, 'Bob');
    final Set<User> selected = ReactiveSet([alice]);
    final users = ReactiveMap({1: alice});
    final names = observe(() => users[1]!.name);
    final checked = observe(() => selected.contains(bob));
    final found = observe(() => selected.lookup(bob)?.name);
    expect(selected.add(bob), isFalse);
    selected.addAll([User(2, 'C'), User(3, 'D')]);
    selected.retainAll([bob]);
    users[1] = bob;
    batch(() {
      selected.remove(bob);
      selected.add(bob);
    });
    selected.clear();
    expect(names, ['Alice', 'Bob']);
    expect(checked, [true, false]);
    expect(found, ['Alice', 'Bob', null]);
  });

  test('one selection changes only the row that read that member', () {
    final tags = ReactiveSet<int>();
    final a = observe(() => tags.contains(1));
    final b = observe(() => tags.contains(2));
    final all = observe(() => tags.join());
    tags.addAll([1, 3, 1]);
    tags.remove(2);
    tags.removeAll([1, 3]);
    tags.clear();
    expect(a, [false, true, false]);
    expect(b, [false]);
    expect(all, ['', '13', '']);
  });

  test(
    'a nested read follows aliases, replacements and newly inserted values',
    () {
      final raw = [1];
      final groups = ReactiveMap({'a': raw, 'b': raw});
      final old = groups['a']!;
      final counts = observe(() => groups['a']?.length);
      expect(old, same(groups.values.last));
      groups['b']!.add(2);
      expect(raw, [1, 2]);
      groups['a'] = old;
      groups['a'] = [3];
      old.clear();
      groups['a']!.add(4);
      groups.remove('a');
      groups.putIfAbsent('a', () => []).add(5);
      expect(counts, [1, 2, 1, 2, null, 0, 1]);
    },
  );

  test(
    'raw and observed keys, members and list elements can be interchanged',
    () {
      final raw = [1];
      final map = ReactiveMap({raw: 'a'});
      final set = ReactiveSet([raw]);
      final list = ReactiveList([raw, raw]);
      final key = map.keys.single;
      expect(key, isNot(same(raw)));
      expect(key, same(set.lookup(raw)));
      expect(key, same(list.first));
      expect(set.add(key), isFalse);
      expect(set.union({raw}), hasLength(1));
      expect(set.intersection({raw}).single, same(key));
      expect(set.difference({raw}), isEmpty);
      map[key] = 'b';
      expect(map.length, 1);
      expect(map[raw], 'b');
      expect(list.indexOf(key), 0);
      expect(list.lastIndexOf(raw), 1);
      expect(list.remove(key), isTrue);
      expect(list.contains(raw), isTrue);
      expect(set.remove(key), isTrue);
      expect(map.remove(key), 'b');
    },
  );

  test(
    'nested empty containers keep their types, including nullable leaves',
    () {
      final data = ReactiveList([<String, Set<List<int?>>>{}]);
      final bucket = data.single.putIfAbsent('ids', () => {});
      bucket.add(<int?>[]);
      final rows = observe(() => data.single['ids']!.single.join());
      bucket.single.addAll([null, 1]);
      expect(rows, ['', 'null1']);
      final staff = ReactiveMap({'a': <User>[]}, [ReactiveType<User>()]);
      final names = observe(() => staff['a']!.map((user) => user.name).join());
      staff['a']!.add(User(1, 'A'));
      staff.update('a', (_) => []).add(User(2, 'B'));
      expect(names, ['', 'A', '', 'B']);
    },
  );

  test(
    'cyclic data wraps lazily, and already reactive children keep identity',
    () {
      final cycle = <Object?>[];
      cycle.add(cycle);
      final child = ReactiveList<int>();
      final groups = ReactiveList<Object?>([cycle, child]);
      final view = groups.first as List<Object?>;
      expect(view.single, same(view));
      expect(groups.last, same(child));
      final rows = ReactiveMap({
        'a': [child],
      });
      expect(rows['a']!.single, same(child));
      final folders = {'root': <Folder>[]};
      expect(() => ReactiveMap(folders)['root'], throwsUnsupportedError);
      final tree = ReactiveMap(folders, [ReactiveType<Folder>()]);
      final folder = Folder();
      tree['root']!.add(folder);
      expect(tree['root']!.single, same(folder));
      final counts = observe(() => view.length);
      (view.first! as List<Object?>).add(1);
      expect(counts, [1, 2]);
    },
  );

  test('a throwing bulk edit publishes its committed prefix and leaves batching usable', () {
    final items = ReactiveList<int>();
    final log = observe(() => items.join());
    final size = Computed(() => items.length);
    expect(size.value, 0);
    final failure = StateError('incomplete');
    Iterable<int> load() sync* {
      yield 1;
      expect(size.value, 1);
      yield 2;
      throw failure;
    }

    expect(() => items.addAll(load()), throwsA(same(failure)));
    items.add(3);
    expect(log, ['', '12', '123']);
    final scores = ReactiveMap({'a': 1, 'b': 2});
    final totals = observe(() => scores.values.join());
    expect(
      () => scores.updateAll((k, v) => k == 'a' ? 3 : throw failure),
      throwsA(same(failure)),
    );
    expect(totals, ['12', '32']);
  });

  test(
    'upstream branch changes, untracked writes and disposal share one graph',
    () {
      final active = Signal('a');
      final values = ReactiveMap({'a': 1, 'b': 2});
      final log = ReactiveList<int>();
      final stop = alien.effect(() {
        log.add(values[active.value]!);
        untracked(() => values.length);
      });
      active.value = 'b';
      values['a'] = 3;
      log.add(0);
      values['b'] = 4;
      stop();
      values['b'] = 5;
      expect(log, [1, 2, 0, 4]);
    },
  );

  test('a reentrant listener sees updated positions and size together', () {
    final items = ReactiveList([1, 2]);
    final summary = Computed(() => (items.first, items.length));
    final log = <(int, int)>[];
    void onChange() {
      final next = summary.value;
      log.add(next);
      if (next.$1 == 0) items.removeAt(0);
    }

    summary.addListener(onChange);
    items.insert(0, 0);
    summary.removeListener(onChange);
    items.clear();
    expect(log, [(0, 3), (1, 2)]);
  });
}
