import 'dart:async';

import 'effects.dart';

/// Applies [change] in one batch. A failing observer is reported to the zone,
/// so it cannot replace the outcome of the operation that made the change.
void publish(void Function() change) {
  try {
    batch(change);
  } catch (error, stack) {
    Zone.current.handleUncaughtError(error, stack);
  }
}
