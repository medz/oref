# Reducing unnecessary work

Start with one interaction, such as incrementing a read count in a long
feed. Count evaluations of the projection, notifications to its listeners
and actual builds of the row separately. These counts answer different
questions. A change can cause an evaluation that produces no notification.

## Observe only what the row displays

This heading displays a title and a badge once a story reaches 1,000 reads.
The live counter belongs in a separate view. Reuse the last immutable
heading when both visible fields are unchanged.

```dart
import 'package:oref/oref.dart';

typedef Story = ({String title, int reads});

final class Heading(final String title, final bool trending);

final class StoryRow(Story initial) {
  final story = Signal(initial);

  late final heading = Computed<Heading>.withPrevious((previous) {
    final data = story.value;
    final trending = data.reads >= 1000;
    if (previous != null &&
        previous.title == data.title &&
        previous.trending == trending) {
      return previous;
    }
    return Heading(data.title, trending);
  });
}

void main() {
  final row = StoryRow((title: 'Launch', reads: 998));
  final changes = <Heading>[];
  void record() => changes.add(row.heading.value);
  row.heading.addListener(record);
  try {
    row.story.value = (title: 'Launch', reads: 999);
    assert(changes.isEmpty);
    row.story.value = (title: 'Launch', reads: 1000);
    row.story.value = (title: 'Launch', reads: 1001);
    assert(changes.single.trending);
    row.story.value = (title: 'Friday launch', reads: 1002);
    assert(changes.length == 2);
    assert(changes.last.title == 'Friday launch');
  } finally {
    row.heading.removeListener(record);
  }
}
```

Each story update can still run the projection. Returning the same heading
keeps its [identity](computed-values.md) stable and skips downstream work.
Include every field consumers can see in the reuse decision. If another
field starts affecting the badge, update the comparison or derive the
badge separately.

## Choose the cheapest boundary

| Observation | Change to try | Cost to check |
| --- | --- | --- |
| Only a boolean changes the view | Compute a boolean or enum directly | One small cached node |
| A hot field forces an expensive projection on every event | Give the field its own signal, read it only where needed | More writes to coordinate when replacing the entity |
| A whole list rebuilds for one row | Separate ordered IDs from stable row models. If Oref exports [reactive collections](collections.md), read a map key or set member per row. Otherwise use a [snapshot](computed-values.md#publish-collections-deliberately) of the IDs. | Release removed rows when no view needs them |
| A single interaction emits intermediate totals | [Batch](batching-and-tracking.md) related writes | Batching cannot reduce work explicitly performed inside the batch |
| A high-volume feed overwhelms the UI | Coalesce replaceable snapshots at the source | Preserve every event when order or accounting matters |

Re-run the same action after the change. For frame time or allocation
claims, compare equivalent builds on the target platform. Prefer a simple
projection when comparing or retaining previous results costs more than
the work saved.
