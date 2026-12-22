# Signals and computed values

Use a `Signal<T>` for independently mutable input. Keep a `Computed<T>`
when the result is shared, expensive or observed outside another computation.
A plain getter is enough for a cheap transformation that needs no separate
cache or subscription. Keep each computed instance stable across reads.

## Track the active branch

```dart
import 'package:oref/oref.dart';

void main() {
  final useSale = Signal(false);
  final regular = Signal(1200);
  final sale = Signal(950);
  final price = Computed(() => useSale.value ? sale.value : regular.value);
  final seen = <int>[];
  void record() => seen.add(price.value);

  price.addListener(record);
  try {
    record();
    sale.value = 900;
    useSale.value = true;
    regular.value = 1300;
    assert(seen.join(',') == '1200,900');
  } finally {
    price.removeListener(record);
  }
}
```

The conditional reads one price at a time. Reading both prices before the
conditional would subscribe to both. A computed starts lazily, caches its
result and refreshes dependencies when it evaluates. An observed computed
may evaluate to decide whether a listener should run. A stable result can
avoid a notification even when an input changed.

## Publish collections deliberately

For individual edits, use [reactive collections](collections.md) when the
resolved `package:oref/oref.dart` exports them. With the pub.dev 3.0.0
release or another build without these exports, use a signal holding a
replaceable snapshot.

Signal writes and computed results use `identical` for change detection.
Mutating an existing list or map leaves the reference unchanged. Reassigning
that same instance is silent. Replace only the collection that changed.

```dart
import 'package:oref/oref.dart';

final class Selection() {
  final _ids = Signal<Set<String>>(const {});
  Readable<Set<String>> get ids => _ids;

  void add(String id) {
    final before = _ids.value;
    if (before.contains(id)) return;
    _ids.value = .unmodifiable(before.followedBy([id]));
  }
}
```

A read-only getter protects assignment through the public type. The
unmodifiable set also protects its contents. Copying a large collection
on each keystroke can be expensive. Give independently edited rows their
own signals and keep order or membership in a separate value. Derive a
small scalar such as a count for a badge. For composite results, consider
[reusing a stable projection](performance.md).

## Carry the last successful value

`Computed<T>.withPrevious` receives the last successful result, or `null`
on first evaluation. A successful nullable result can also be `null`.
Use a distinct type when absence matters.

```dart
import 'package:oref/oref.dart';

void main() {
  final input = Signal('10');
  final amount = Computed<int>.withPrevious(
    (previous) => int.tryParse(input.value) ?? previous ?? 0,
  );
  final valid = amount.value;
  input.value = '-';
  final incomplete = amount.value;
  input.value = '15';
  assert(valid == 10 && incomplete == valid && amount.value == 15);
}
```

This policy is useful for a preview while typing. Validate the actual input
before submitting it. A computed that throws caches the failure and stack
until a dependency changes. Repeated reads alone cannot retry a failed
request. Keep I/O in a [query or mutation](application-state.md) or [effect](effects-and-scopes.md).
