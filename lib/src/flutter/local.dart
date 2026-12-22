import 'package:flutter/widgets.dart';

import '../effects.dart';
import '../store.dart';
import 'watch.dart';

/// State that belongs to one place in the widget tree.
///
/// [create] runs once and its result survives rebuilds. [builder] runs again
/// when a value it reads changes. Effects made by [create], or a [Store] it
/// returns, stop when this widget is removed.
class Local<T>({
  required final T Function() create,
  required final Widget Function(BuildContext context, T state) builder,
  super.key,
}) extends StatefulWidget {
  @override
  State<Local<T>> createState() => _LocalState<T>();
}

class _LocalState<T>() extends State<Local<T>> {
  final _scope = ReactiveScope();
  late final T _state = _scope.run(() {
    final state = widget.create();
    if (state case final Store store) {
      Effect((onCleanup) => onCleanup(store.dispose));
    }
    return state;
  });

  @override
  Widget build(BuildContext context) =>
      Watch((context) => widget.builder(context, _state));

  @override
  void dispose() {
    _scope.dispose();
    super.dispose();
  }
}
