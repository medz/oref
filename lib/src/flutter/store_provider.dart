import 'package:flutter/widgets.dart';

import '../effects.dart';
import '../store.dart';
import 'local.dart';

/// Creates a store for a subtree and disposes it with that subtree.
///
/// When the app returns to the foreground, data that is no longer fresh reloads
/// unless [refreshOnResume] is false. Like [create], it is read once.
class StoreProvider<T extends Store>({
  required final T Function(BuildContext context) create,
  required final Widget child,
  final bool refreshOnResume = true,
  super.key,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) => Local(
    create: () {
      final store = create(context);
      if (refreshOnResume) {
        final lifecycle = AppLifecycleListener(onResume: store.refreshStale);
        Effect((onCleanup) => onCleanup(lifecycle.dispose));
      }
      return store;
    },
    builder: (_, store) => _StoreScope<T>(store: store, child: child),
  );
}

class _StoreScope<T extends Store>({
  required final T store,
  required super.child,
}) extends InheritedWidget {
  @override
  bool updateShouldNotify(_StoreScope<T> old) => false;
}

extension StoreContext on BuildContext {
  /// The nearest store of type [T]. Read its values inside a `Watch`.
  T store<T extends Store>() {
    final scope = getInheritedWidgetOfExactType<_StoreScope<T>>();
    if (scope == null) {
      throw FlutterError(
        'No StoreProvider<$T> found above $widget.\n'
        'Wrap a parent widget, or the whole app, in '
        'StoreProvider(create: (_) => $T(...), child: ...).',
      );
    }
    return scope.store;
  }
}
