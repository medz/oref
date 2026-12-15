import 'package:oref/oref.dart';
import 'package:test/test.dart';

void main() {
  test(
    'nested scopes stop before parent cleanup, in reverse order per run',
    () {
      final scope = ReactiveScope();
      final id = Signal(1);
      final log = <String>[];
      late ReactiveScope child;
      late OnCleanup lateRegistration;
      scope.run(() {
        Effect((onCleanup) {
          final n = id.value;
          lateRegistration = onCleanup;
          onCleanup(() => log.add('end $n'));
          onCleanup(() => log.add('close $n'));
          child = ReactiveScope();
          child.run(() => Effect((stop) => stop(() => log.add('child $n'))));
        });
      });
      final first = child;
      expect(() => lateRegistration(() {}), throwsStateError);
      id.value = 2;
      expect(() => first.run(() {}), throwsStateError);
      scope.dispose();
      id.value = 3;
      expect(log, [
        'child 1',
        'close 1',
        'end 1',
        'child 2',
        'close 2',
        'end 2',
      ]);
    },
  );

  test('a scope drains children created as setup unwinds after disposal', () {
    final scope = ReactiveScope();
    var stops = 0;
    scope.run(() {
      scope.dispose();
      Effect(
        (onCleanup) => onCleanup(() {
          scope.dispose();
          stops++;
        }),
      );
    });
    expect(stops, 1);
    expect(() => scope.run(() {}), throwsStateError);
  });

  test(
    'self-disposal can drain cleanup returned after the callback finishes',
    () {
      final n = Signal(0);
      final stopped = <int>[];
      late Effect effect;
      effect = Effect((onCleanup) {
        final current = n.value;
        onCleanup(() => stopped.add(current));
        if (current == 1) effect.dispose();
      });
      n.value = 1;
      n.value = 2;
      effect.dispose();
      expect(stopped, [0, 1]);
    },
  );

  test('a throwing batch keeps writes and restores the caller’s tracking', () {
    final total = Signal(0);
    final other = Signal(0);
    final seen = <int>[];
    final effect = Effect((_) {
      expect(
        () => untracked(() {
          other.value;
          throw StateError('stop');
        }),
        throwsStateError,
      );
      seen.add(total.value);
    });
    expect(
      () => batch(() {
        total.value++;
        batch(() => total.value++);
        throw StateError('stop');
      }),
      throwsStateError,
    );
    other.value++;
    total.value++;
    expect(seen, [0, 2, 3]);
    effect.dispose();
  });

  test('scope ownership and batch flushing end before await', () async {
    final scope = ReactiveScope();
    final n = Signal(0);
    final seen = <int>[];
    final later = scope.run(() async {
      await Future<void>.value();
      return Effect((_) => seen.add(n.value));
    });
    scope.dispose();
    final outside = await later;
    await batch(() async {
      n.value = 1;
      await Future<void>.value();
      n.value = 2;
    });
    expect(seen, [0, 1, 2]);
    outside.dispose();
  });
}
