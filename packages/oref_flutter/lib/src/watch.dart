import 'package:flutter/widgets.dart';
import 'package:oref/oref.dart';

/// Rebuilds when a value read synchronously by [builder] changes.
class Watch(final WidgetBuilder builder, {super.key}) extends StatefulWidget {
  @override
  State<Watch> createState() => _WatchState();
}

class _WatchState() extends State<Watch> {
  Effect? _reads;

  // Each effect observes one build. Its rerun only asks for the next build.
  // Errors leave the effect first, so a failed build still tracks its reads.
  @override
  Widget build(BuildContext context) {
    _reads?.dispose();
    Widget Function()? result;
    _reads = untracked(
      () => Effect((_) {
        if (result != null) return setState(() {});
        try {
          final child = widget.builder(context);
          result = () => child;
        } catch (error, stack) {
          result = () => Error.throwWithStackTrace(error, stack);
        }
      }),
    );
    return result!();
  }

  @override
  void dispose() {
    _reads?.dispose();
    super.dispose();
  }
}
