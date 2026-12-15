import 'package:dartnative/dartnative.dart';
import 'package:listen/listen.dart' as listen;

extension WatchValue<T> on listen.ValueListenable<T> {
  T watch(BuildContext context) {
    _NativeListenable(this).watch(context);
    return value;
  }
}

// DartNative owns the subscription. Forward callbacks to the original source.
final class _NativeListenable(final listen.Listenable source)
    implements Listenable {
  @override
  void addListener(VoidCallback listener) => source.addListener(listener);

  @override
  void removeListener(VoidCallback listener) => source.removeListener(listener);
}
