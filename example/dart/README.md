# Dart examples

Run these programs from `example/dart` after [setting up the workspace](../README.md).
Each program uses local data. Publishing also starts a short-lived loopback
HTTP server.

[Cart](#calculate-a-cart-total) · [Reading list](#filter-a-reading-list) · [Profile](#edit-a-profile) · [Publishing](#publish-an-article) · [Following](#follow-an-author) · [Search](#search-articles) · [Offline](#edit-tasks-offline)

## Calculate a cart total

```sh
dart run bin/cart.dart
```

[Cart](bin/cart.dart) batches a quantity change with a volume discount.
The receipt prints the initial total and the discounted total. It never shows
five items at the old price.

```text
Total: $12
Total: $50
```

## Filter a reading list

```sh
dart run bin/reading_list.dart
```

The [reading list](bin/reading_list.dart) keeps order in a list, titles in a
map and read IDs in a set. Marking an article as read drops the dependency
on its title. Editing that title leaves the queue unchanged.

```text
Unread: Dart streams, Flutter forms
Unread: Flutter forms
Unread: Dart isolates, Flutter forms
```

## Edit a profile

```sh
dart run bin/profile.dart
```

[ProfileEditor](lib/profile.dart) keeps the draft separate from the last
saved profile. While the in-memory store saves `Writer`, the user changes
their bio to `Editor`.

```text
Saved Writer, still editing Editor
```

The first save leaves the button enabled because the draft still has unsaved
changes. The second save commits `Editor` and disables the button. The button
listens to `canSave` through the standard `ValueListenable<bool>` interface.

## Publish an article

```sh
dart run bin/publish.dart
```

[Newsroom](lib/publish.dart) sends the draft revision in an HTTP `If-Match`
header. Another editor changes the headline, so the [local server](lib/newsroom.dart)
rejects revision 1 with HTTP 412. The store reloads revision 2 and publishes it
to the tech channel. The server answers with revision 3, which becomes the
shared copy.

```dart
final publish = store.publish('123');
final result = await publish((channel: 'tech', notify: true));
if (result case Failed(error: RevisionConflict())) {
  await store.article.refresh();
}
```

The server listens on a temporary loopback port and closes on exit. The
retry disables notifications, so the local queue stays empty.

```text
v3 Dart at the edge, revised [tech]
Notifications queued: 0
```

## Follow an author

```sh
dart run bin/follow.dart
```

[AuthorStore](lib/follow.dart) keeps one copy of each author in a signed-in
session. The feed and the profile page read that copy. Both show the change at
once, and both return to the server's copy when the first write fails.

Once the connection recovers, the example simulates a tap on both buttons at
once. Only the first tap sends a request, and the subscriptions are `{lin}`.

## Search articles

```sh
dart run bin/search.dart
```

[ArticleSearch](lib/search.dart) declares a paged query whose key is the trimmed
search text. The query `Da` is replaced before the debounce ends, and two taps on
"load more" send one request. The answer for `Flutter` arrives last and is
discarded.

```text
Requests: [Flutter@0, Dart@0, Dart@2]
```

## Edit tasks offline

```sh
dart run bin/offline.dart
```

[TodoStore](lib/offline.dart) caches its list and queues its edits in files. The
example completes a task without a network, starts again and then reconnects.

```text
Loaded: [Task 1, Task 2]
Offline: [Task 1 ✓, Task 2], 1 waiting
Failed: SocketException: offline
Restarted: [Task 1 ✓, Task 2], 1 waiting
Online: 0 waiting, server has {1: true, 2: false}
```

---

[All examples](../README.md) · [Agent skill](../../skills/oref-state-management/SKILL.md) · [Business tests](test/business_test.dart)
