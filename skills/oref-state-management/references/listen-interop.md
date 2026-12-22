# Listenable interop

`Readable<T>` implements `ValueListenable<T>` from `package:listen`. Signals,
computed values, form fields, `mutation.running` and `mutation.error` all satisfy that
contract. Pass the object itself to compatible controls. Passing `.value`
takes one snapshot.

When importing `package:listen/listen.dart` directly, declare `listen` in the
consuming package. A consumer using only `Readable` can import just Oref.

## Choose a subscription

| Need | Mechanism |
| --- | --- |
| Read once when a button is tapped | Read `.value` in the handler |
| Subscribe to one value from a nonreactive API | Pair `addListener` with `removeListener` |
| Select dependencies dynamically and start immediately | [Effect](effects-and-scopes.md) |
| Rebuild part of a view | [Flutter](flutter.md), [Jaspr](jaspr.md) or [DartNative](dartnative.md) binding |

```dart
import 'package:listen/listen.dart';
import 'package:oref/oref.dart';

void Function() bind<T>(ValueListenable<T> source, void Function(T) render) {
  void changed() => render(source.value);
  changed();
  source.addListener(changed);
  return () => source.removeListener(changed);
}

void main() {
  final count = Signal(1);
  final frames = <int>[];
  final detach = bind(count, frames.add);
  count.value++;
  detach();
  count.value++;
  assert(frames.join(',') == '1,2');
}
```

Use a read-only renderer here. The initial render precedes registration.
Each registration adds a callback, even for the same function. Remove once
per registration. Keep the same callback for removal, especially when the
original was a closure.

## Bring an external value into a computation

An unrelated notifier does not participate in Oref tracking just because
its getter is named `value`. If a computation must combine it with Oref
inputs, update one private signal at the integration boundary.

```dart
import 'package:listen/listen.dart';
import 'package:oref/oref.dart';

final class Price(final ValueListenable<int> unitPrice) {
  this {
    unitPrice.addListener(_sync);
  }

  final _cents = Signal(unitPrice.value);
  final quantity = Signal(1);
  late final total = Computed(() => _cents.value * quantity.value);

  void _sync() => _cents.value = unitPrice.value;
  void dispose() => unitPrice.removeListener(_sync);
}

void main() {
  final upstream = ValueNotifier(50);
  final price = Price(upstream);
  price.quantity.value = 3;
  upstream.value = 70;
  assert(price.total.value == 210);
  price.dispose();
  upstream.value = 90;
  assert(price.total.value == 210);
  upstream.dispose();
}
```

The owner of the external notifier disposes it. When changing the source,
detach the old listener before binding the replacement. If the external
value is mutable, take a new immutable snapshot on change.

## Diagnose dispatch

- A listener observes subsequent changes. Its incidental reads create no
  additional subscriptions. A listener registered inside an effect survives
  until explicitly removed.
- A nested write can trigger another notification. Keep callbacks small and
  avoid feedback loops. A callback added during a dispatch waits for a
  subsequent dispatch. Removal can skip a callback that has yet to run.
- Reading a failing computed can throw from the listener. Handle expected
  failures at the read site. The subscription can observe recovery when a
  dependency changes.
- Escaping listener exceptions reach `Listenable.onError`. The default
  handler in `listen` 1.0.1 rethrows, so later callbacks may never run.
  Preserve the host's error policy when integrating a library.
