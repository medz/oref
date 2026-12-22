# Batching and tracking

## Make related changes visible together

Use `batch` for synchronous writes that form one change, such as replacing
items and resetting the selected index. Observers flush when the outermost
batch exits. Reads inside it already see each write.

```dart
import 'package:oref/oref.dart';

void main() {
  final count = Signal(1);
  final cents = Signal(1200);
  final total = Computed(() => count.value * cents.value);
  final receipts = <int>[];
  final receipt = Effect((_) => receipts.add(total.value));
  try {
    batch(() {
      count.value = 5;
      assert(total.value == 6000);
      cents.value = 1000;
    });
    assert(receipts.join(',') == '1200,5000');
  } finally {
    receipt.dispose();
  }
}
```

An exception exits the batch and leaves prior writes in place. Validate
first if partial changes would violate a business invariant. A single
record signal is another option when values always change together.

## Keep incidental reads out of a subscription

```dart
import 'package:oref/oref.dart';

void main() {
  final article = Signal('a');
  final locale = Signal('en');
  final events = <String>[];
  final audit = Effect((_) {
    final id = article.value;
    final language = untracked(() => locale.value);
    events.add('$id@$language');
  });
  try {
    locale.value = 'fr';
    article.value = 'b';
    assert(events.join(',') == 'a@en,b@fr');
  } finally {
    audit.dispose();
  }
}
```

Here locale is metadata for an article change. If changing locale must
refresh the screen, keep that read tracked. `untracked` also clears
synchronous child ownership. A scope or effect created there needs its
own disposal path. It does not suspend notifications from writes.

## Put the boundary in the right place

| Operation | Synchronous boundary | After an await |
| --- | --- | --- |
| `batch` | Groups observer notifications | Start a new batch for the response |
| `Effect` | Tracks reads and accepts cleanup registrations | Use captured inputs and check ownership before committing |
| `ReactiveScope.run` | Owns newly created effects and scopes | Enter a live scope again if new work needs ownership |
| `untracked` | Clears the caller's active subscriber | The surrounding tracking context has already ended |

For a network response, first await the data, then call `batch` around
the related writes. A batch around an async closure ends as soon as the
closure returns its future. For racing responses choose a
[commit policy](application-state.md) before writing anything.
