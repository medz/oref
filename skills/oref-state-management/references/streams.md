# Streams and asynchronous cleanup

Use a stream when the producer emits multiple events over time. Keep the
latest display state in a signal. A [mutation](application-state.md) is useful for a
single operation with an eventual result, such as acknowledging an alert.

## Switch a live subscription

An order screen can stay mounted while the selected order changes. Read
the ID synchronously, subscribe for that run, and register cancellation
before returning. Publish one value containing the order ID and its status
so the previous order's status cannot be mistaken for the new one.

```dart
import 'dart:async';

import 'package:oref/oref.dart';

typedef Tracking = ({String id, String status});

final class OrderTracking(
  Readable<String> selected,
  Stream<String> Function(String) updates,
  void Function(Object, StackTrace) report,
) {
  this {
    _watch = Effect((onCleanup) {
      final id = selected.value;
      _current.value = (id: id, status: 'Connecting');
      final subscription = updates(id).listen(
        (status) => _current.value = (id: id, status: status),
        onError: (Object error, StackTrace stack) {
          _current.value = (id: id, status: 'Unavailable');
          report(error, stack);
        },
      );
      void cancel() => unawaited(subscription.cancel().catchError(report));
      if (_disposed) {
        cancel();
      } else {
        onCleanup(cancel);
      }
    });
  }

  final _current = Signal<Tracking?>(null);
  Readable<Tracking?> get current => _current;
  late final Effect _watch;
  bool _disposed = false;

  void dispose() {
    _disposed = true;
    _watch.dispose();
  }
}

Future<void> main() async {
  final a = StreamController<String>.broadcast(sync: true);
  final b = StreamController<String>.broadcast(sync: true);
  final selected = Signal('A');
  final errors = <Object>[];
  final tracking = OrderTracking(
    selected,
    (id) => id == 'A' ? a.stream : b.stream,
    (error, _) => errors.add(error),
  );
  try {
    a.add('Packing');
    selected.value = 'B';
    assert(!a.hasListener && b.hasListener);
    a.add('Delivered');
    assert(tracking.current.value == (id: 'B', status: 'Connecting'));
    b.addError(StateError('Disconnected'));
    assert(errors.length == 1);
    assert(tracking.current.value?.status == 'Unavailable');
    b.add('Shipped');
    assert(tracking.current.value == (id: 'B', status: 'Shipped'));
  } finally {
    tracking.dispose();
    assert(!b.hasListener);
    await a.close();
    await b.close();
  }
}
```

## Separate cancellation from completion

- The stream factory or `listen` can synchronously dispose the owner during
  a switch. Cleanup for that run has yet to be installed. Cancel the returned
  subscription immediately in this case. To test it, dispose the model
  inside the factory for B and check that neither source retains a listener.
- Cleanup starts cancellation synchronously. The cancellation future can
  complete later or fail. Pass it to a responsible owner or consume its
  error with a reporting callback as above.
- This example allows the next subscription to start during the old
  source's teardown. When a transport requires exclusive access, move
  switching into an async controller that awaits cancellation before
  opening the replacement. Expose an awaitable close method there.
- A callback that already started async work can outlive its subscription.
  Check a [generation or request identity](application-state.md) before committing
  any later result.
- Decide whether stream errors should end the subscription or allow
  recovery. This example accepts a later event. Handle `onDone` explicitly
  if a closed feed needs a different status or a reconnect action.
