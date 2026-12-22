import 'package:flutter/widgets.dart';
import 'package:oref/oref.dart';

/// Creates a store for a subtree and disposes it with that subtree.
class StoreProvider<T extends Store>({
  required final T Function(BuildContext context) create,
  required final Widget child,
  super.key,
}) extends StatefulWidget {
  @override
  State<StoreProvider<T>> createState() => _StoreProviderState<T>();
}

class _StoreProviderState<T extends Store>() extends State<StoreProvider<T>> {
  late final _store = widget.create(context);

  @override
  void dispose() {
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
