import 'package:flutter/widgets.dart';
import 'package:oref/oref.dart';

import 'store.dart';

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
  T store<T extends Store>() =>
      getInheritedWidgetOfExactType<_StoreScope<T>>()!.store;
}

/// Rebuilds when a value read synchronously by [builder] changes.
class Watch(final WidgetBuilder builder, {super.key}) extends StatefulWidget {
  @override
  State<Watch> createState() => _WatchState();
}

class _WatchState() extends State<Watch> {
  Effect? _reads;

  // Each effect observes one build. Its rerun only asks for the next build.
  @override
  Widget build(BuildContext context) {
    _reads?.dispose();
    Widget? result;
    _reads = untracked(
      () => Effect((_) {
        if (result == null) {
          result = widget.builder(context);
        } else {
          setState(() {});
        }
      }),
    );
    return result!;
  }

  @override
  void dispose() {
    _reads?.dispose();
    super.dispose();
  }
}
