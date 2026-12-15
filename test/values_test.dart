import 'package:alien_signals/alien_signals.dart' as alien;
import 'package:listen/listen.dart';
import 'package:oref/oref.dart';
import 'package:test/test.dart';

void main() {
  test(
    'one derivation serves listen and alien observers across branch changes',
    () {
      final active = Signal(true);
      final left = Signal(1);
      final right = alien.signal(2);
      var runs = 0;
      final Readable<int> value = Computed(() {
        runs++;
        return active.value ? left.value : right();
      });
      final ValueListenable<int> external = value;
      final snapshots = <int>[];
      void record() => snapshots.add(external.value);
      expect(runs, 0);
      external.addListener(record);
      final seen = <int>[];
      final stop = alien.effect(() => seen.add(value.value));
      expect(snapshots, isEmpty);
      expect(runs, 1);
      batch(() {
        active.value = false;
        right.set(3);
      });
      left.value = 9;
      expect(runs, 2);
      expect(seen, [1, 3]);
      expect(snapshots, [3]);
      stop();
      external.removeListener(record);
      right.set(4);
      expect(runs, 2);
      expect(value.value, 4);
    },
  );

  test('listeners observe changed results and cached failures can recover', () {
    final count = Signal(0);
    final error = StateError('negative');
    final previous = <bool?>[];
    final eligible = Computed<bool>.withPrevious((last) {
      previous.add(last);
      if (count.value < 0) throw error;
      return count.value >= 2;
    });
    final events = <Object>[];
    void read() {
      try {
        events.add(eligible.value);
      } on StateError catch (error) {
        events.add(error);
      }
    }

    eligible.addListener(read);
    count.value = 1;
    count.value = 2;
    count.value = -1;
    expect(() => eligible.value, throwsA(same(error)));
    count.value = 3;
    expect(events, [true, error, true]);
    expect(previous, [null, false, false, true, true]);
    eligible.removeListener(read);
  });

  test('a listener outlives its registering scope and does not track incidental reads', () {
    final scope = ReactiveScope();
    final name = Signal('A');
    final locale = Signal('en');
    final snapshots = <String>[];
    void record() => snapshots.add('${name.value}/${locale.value}');
    scope.run(() => name.addListener(record));
    scope.dispose();
    name.value = 'B';
    locale.value = 'zh';
    name.removeListener(record);
    name.value = 'C';
    expect(snapshots, ['B/en']);
  });

  test('duplicate and reentrant registrations follow listen semantics', () {
    final id = Signal(0);
    final log = <String>[];
    void second() => log.add('second');
    void added() => log.add('new');
    void first() {
      log.add('first');
      id.removeListener(first);
      id.removeListener(second);
      id.addListener(added);
    }

    id.addListener(first);
    id.addListener(second);
    id.addListener(second);
    id.value++;
    expect(log, ['first', 'second']);
    id.value++;
    expect(log, ['first', 'second', 'second', 'new']);
    id.removeListener(second);
    id.removeListener(added);
  });

  test('an error during dispatch does not strand the last registration', () {
    final n = Signal(0);
    final failure = StateError('listener');
    final values = <int>[];
    void next() => values.add(n.value);
    void broken() {
      n.removeListener(broken);
      n.addListener(next);
      throw failure;
    }

    n.addListener(broken);
    expect(() => n.value = 1, throwsA(same(failure)));
    n.value = 2;
    n.removeListener(next);
    n.value = 3;
    expect(values, [2]);
  });

  test('same object writes are silent even after in-place mutation', () {
    final items = Signal(<String>[]);
    var calls = 0;
    void changed() => calls++;
    items.addListener(changed);
    items.value.add('a');
    items.value = items.value;
    items.value = [...items.value, 'b'];
    expect(calls, 1);
    items.removeListener(changed);
  });

  test('a nested listener write reaches earlier observers of a computed', () {
    final quantity = Signal(0);
    final amount = Computed(() => quantity.value * 100);
    final prices = <int>[];
    void render() => prices.add(amount.value);
    void applyMinimum() {
      if (amount.value == 100) quantity.value = 2;
    }

    amount.addListener(render);
    amount.addListener(applyMinimum);
    quantity.value = 1;
    expect(prices, [100, 200]);
    amount.removeListener(applyMinimum);
    amount.removeListener(render);
  });
}
