import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oref_flutter/oref_flutter.dart';

void main() {
  testWidgets('local state survives rebuilds and stops with its widget', (
    tester,
  ) async {
    final source = Signal(0);
    final seen = <int>[];
    late Signal<int> count;
    var created = 0;
    Widget app(String label) => Local(
      create: () {
        created++;
        Effect((_) => seen.add(source.value));
        return count = Signal(0);
      },
      builder: (_, count) => _text('$label ${count.value}'),
    );

    await tester.pumpWidget(app('a'));
    count.value++;
    await tester.pump();
    expect(find.text('a 1'), findsOneWidget);
    await tester.pumpWidget(app('b'));
    expect(find.text('b 1'), findsOneWidget);
    expect(created, 1);

    await tester.pumpWidget(const SizedBox());
    source.value++;
    expect(seen, [0]);
  });

  testWidgets('both owners dispose their store', (tester) async {
    final local = _Probe();
    final shared = _Probe();
    await tester.pumpWidget(
      StoreProvider(
        create: (_) => shared,
        child: Local(create: () => local, builder: (_, _) => const SizedBox()),
      ),
    );
    await tester.pumpWidget(const SizedBox());
    expect((local.disposed, shared.disposed), (true, true));
  });

  testWidgets('a missing provider names the store', (tester) async {
    await tester.pumpWidget(
      Builder(
        builder: (context) {
          context.store<_Probe>();
          return const SizedBox();
        },
      ),
    );
    expect('${tester.takeException()}', contains('StoreProvider<_Probe>'));
  });

  testWidgets('watch follows the branch it reads and recovers from errors', (
    tester,
  ) async {
    final showName = Signal(false);
    final name = Signal('Lin');
    var builds = 0;
    await tester.pumpWidget(
      Watch((_) {
        builds++;
        if (!showName.value) return _text('hidden');
        if (name.value.isEmpty) throw StateError('empty');
        return _text(name.value);
      }),
    );
    name.value = 'Ann';
    await tester.pump();
    expect(builds, 1);
    showName.value = true;
    await tester.pump();
    expect(find.text('Ann'), findsOneWidget);
    name.value = '';
    await tester.pump();
    expect(tester.takeException(), isStateError);
    name.value = 'Bo';
    await tester.pump();
    expect(find.text('Bo'), findsOneWidget);
  });
}

Widget _text(String value) => Text(value, textDirection: .ltr);

final class _Probe() extends Store {
  bool disposed = false;

  @override
  void dispose() {
    disposed = true;
    super.dispose();
  }
}
