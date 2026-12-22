import 'package:flutter/widgets.dart';

import '../store.dart';

/// Creates a store for a subtree and disposes it with that subtree.
///
/// When the app returns to the foreground, data that is no longer fresh reloads
/// unless [refreshOnResume] is false.
class StoreProvider<T extends Store>({
  required final T Function(BuildContext context) create,
  required final Widget child,
  final bool refreshOnResume = true,
  super.key,
}) extends StatefulWidget {
  @override
  State<StoreProvider<T>> createState() => _StoreProviderState<T>();
}

class _StoreProviderState<T extends Store>() extends State<StoreProvider<T>> {
  late final _store = widget.create(context);
  late final _lifecycle = AppLifecycleListener(
    onResume: () {
      if (widget.refreshOnResume) _store.refreshStale();
    },
  );

  @override
  void initState() {
    super.initState();
    _lifecycle;
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _store.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      _StoreScope<T>(store: _store, child: widget.child);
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
