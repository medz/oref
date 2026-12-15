# Shared state and rollback

For a follow button shown in both a feed and a profile, create one entry per
author **within a signed-in session**. Key the entry by the stable author ID.
Give the views read access and a single operation. Both views then agree on
the pending state, the optimistic value and any rollback.

```dart
import 'dart:async';

import 'package:oref/oref.dart';

typedef SetFollowing = Future<void> Function(String id, bool follow);

final class Following(final SetFollowing write) {
  final _byAuthor = <String, FollowState>{};

  FollowState author(String id, {required bool initial}) =>
      _byAuthor[id] ??= FollowState(initial, (value) => write(id, value));
}

final class FollowState(bool initial, final Future<void> Function(bool) write) {
  final _following = Signal(initial);
  Readable<bool> get following => _following;
  Readable<bool> get saving => _toggle.running;
  Readable<Object?> get error => _toggle.error;

  late final _toggle = Command(() async {
    final before = _following.value;
    try {
      _following.value = !before;
      await write(!before);
    } catch (_) {
      _following.value = before;
      rethrow;
    }
  });

  Future<void> toggle() async {
    if (!saving.value) await _toggle();
  }
}

Future<void> main() async {
  final ack = Completer<void>();
  var writes = 0;
  final session = Following((id, next) {
    writes++;
    return ack.future;
  });
  final feed = session.author('lin', initial: false);
  final profile = session.author('lin', initial: false);
  final pending = feed.toggle();
  await profile.toggle();
  assert(writes == 1 && profile.following.value);

  ack.completeError(StateError('Offline'));
  try {
    await pending;
  } on StateError catch (error) {
    assert(identical(profile.error.value, error));
  }
  assert(!feed.following.value && !profile.following.value);
  assert(!feed.saving.value);
}
```

## Check the policy against the product

- This method drops a repeated tap while busy. The second caller completes
  without waiting for the original result. If both callers need the same
  acknowledgment, return a shared in-flight future instead.
- The saved `before` value is safe to restore here because overlapping
  toggles are excluded and the model owns all writes. With live server
  updates, compare the operation's revision before rolling back. A late
  failure must not undo a newer update.
- Prefer an assignment such as `setFollowing(id, true)` to a remote toggle
  when retries are possible. A timeout may leave the remote outcome unknown.
  Refetch authoritative state before assuming a retry is safe.
- Treat `initial` as a seed. Reopening a row must preserve its current entry.
  Apply later server data through a reconciliation policy. Release the
  directory with the session and dispose any resources individual entries own.
