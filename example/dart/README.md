# Dart examples

Run these programs from `example/dart` after [setting up the workspace](../README.md).
Each program uses local data. Publishing also starts a short-lived loopback
HTTP server.

[Cart](#calculate-a-cart-total) · [Reading list](#filter-a-reading-list) · [Profile](#edit-a-profile) · [Publishing](#publish-an-article) · [Following](#follow-an-author) · [Search](#search-articles)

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

[ArticleEditor](lib/publish.dart) sends the draft revision in an HTTP `If-Match`
header. Another editor changes the headline, so the [local server](lib/newsroom.dart)
rejects revision 1 with HTTP 412. The editor reloads revision 2 and publishes
it to the tech channel. The original subscriber sees revision 3.

The editor declares `late final publish = Command(_publish);` and Dart infers
the method's full signature. After opening the latest draft, the caller can
check `running` immediately and await the published `Article`.

```dart
final sending = editor.publish(
  '123',
  channel: 'tech',
  notify: false,
);
print(editor.publish.running.value);
final article = await sending;
print(article.channel); // tech
```

The example's `PublishCall` extension supplies the default for `notify` and
works with any command that shares the signature. For a one-off call, use the
original function through `run` without writing an extension.

```dart
await editor.publish.run((send) {
  return send(
    '123',
    channel: 'tech',
    notify: false,
  );
});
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

[Following](lib/follow.dart) keeps one entry per author in a signed-in session.
The feed and the profile page share that entry. Both show the change immediately
and both roll back when the first write fails offline.

```text
Offline. Both views rolled back.
```

Once the connection recovers, the example simulates a tap on both buttons at
once. Only the first tap writes to the store. The final set of subscriptions
is `{lin}`. A new session gets its own author directory.

## Search articles

```sh
dart run bin/search.dart
```

[ArticleSearch](lib/search.dart) gives each search its own results and cursor.
Editing surrounding whitespace keeps the current pages and cursor. Changing
the query or closing the page cancels the pending timer. Requests already
in flight can finish, but they can only update their original results.

The demo uses a local catalog and a zero-delay timer in place of the default
300 ms debounce. It holds the Flutter response until both Dart pages arrive.

```text
Requests: [Flutter@0, Dart@0, Dart@2]
```

The intermediate query `Da` never reaches the catalog. Two requests for the
next page produce a single read at offset 2. Even after the Flutter response
arrives, the results are still `Dart streams`, `Dart isolates` and `Dart AOT`.

---

[All examples](../README.md) · [Agent skill](../../skills/oref-state-management/SKILL.md) · [Business tests](test/business_test.dart)
