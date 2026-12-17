# Reactive collections

Check the resolved `package:oref/oref.dart` for `ReactiveList`, `ReactiveMap`
and `ReactiveSet`. A Git or path dependency can export them while reporting
the same version as a published package. If the exports are absent, as in
the pub.dev 3.0.0 release, use a [signal holding a snapshot](computed-values.md#publish-collections-deliberately).

## Choose the read that matches the question

An index follows a position. A key follows an entity across reordering.
A set answers membership questions and ignores duplicate additions.

```dart
import 'package:oref/oref.dart';

void main() {
  final order = ReactiveList(['a', 'b']);
  final titles = ReactiveMap({'a': 'Streams', 'b': 'Forms'});
  final selected = ReactiveSet<String>();
  final first = Computed(() => titles[order.first]);
  final checked = Computed(() => selected.contains('a'));

  assert(first.value == 'Streams');
  order.insert(0, 'b');
  assert(first.value == 'Forms');
  selected.add('a');
  assert(checked.value);
}
```

| Read | What can invalidate it |
| --- | --- |
| `items[i]`, `items.first`, `items.last` | The value at that position changes identity or becomes available or unavailable. |
| `prices[id]` | The lookup result changes identity. Both a missing entry and a stored null read as null. |
| `prices.containsKey(id)`, `selected.contains(id)` | Membership changes for that key or member. |
| `length`, `isEmpty` | The requested count or emptiness changes. |
| Iteration of `prices.keys` | Keys are added, removed or reordered. |
| Traversing a list, set, map values or entries | Contents or order change. A traversal can rerun even if a filter excludes the changed element. |

Use ordinary equality and consistent hash codes for keys and members.
Dependency tracking assumes Dart's default key equality, including for
nested maps and sets. A replacement compares by identity, so distinct
model objects with equal IDs can still refresh a row.

## Nested collections

Each constructor takes a shallow copy of the outer collection. Nested lists,
maps and sets share their original storage. Oref wraps them on access and
reuses the view when the same child appears under multiple keys. Writes
through the view notify observers. Writes made through the original reference
can leave cached computations stale. Nested fixed-length or unmodifiable
storage retains its restrictions.

```dart
import 'package:oref/oref.dart';

final class User(final String name);

void main() {
  final byTeam = ReactiveMap({'staff': <User>[]}, [ReactiveType<User>()]);
  final count = Computed(() => byTeam['staff']!.length);
  assert(count.value == 0);
  byTeam['staff']!.add(User('Lin'));
  assert(count.value == 1);

  byTeam.putIfAbsent('guests', () => []).add(User('Bo'));
  assert(byTeam['guests']!.single.name == 'Bo');
}
```

Dart can test a generic type supplied by the caller. It cannot turn an
arbitrary runtime `Type` back into a type argument. Strings, numbers,
booleans, `Object`, `DateTime`, `Duration`, `BigInt` and `Uri` work directly,
including nullable forms and nested combinations of the three collections.
For other nested element or key types, pass a hint for the non-nullable
type at the root where a shared child is first read. `ReactiveType<User>()`
covers `User` and `User?`, including empty collections and later insertions.
For a recursive model such as `Folder extends Iterable<Folder>`, supply
`ReactiveType<Folder>()` to stop at the model. Inference follows up to 32
nested type arguments per child. Data depth is independent because each
child is wrapped on demand.
A typed read throws `UnsupportedError` if the view cannot satisfy the requested
type. A direct `ReactiveList<User>()` needs no hint. A child explicitly
constructed as reactive keeps its identity. A field typed as a concrete
subclass such as `Uint8List` retains that object and its own behavior.

Ordinary model properties keep their Dart semantics. For mutable fields
inside a model, read a signal such as `users.first.name.value`. A stored
signal stays a signal.

For a missing key, `(byTeam[id] ??= <User>[])` evaluates to the original
list. Use `putIfAbsent` as above to get the observed view in the same
expression. The original collection and its view work interchangeably in
reactive key and member lookups. Their Dart identities still differ.

## Views, snapshots and batching

A lazy view such as `items.where(test)` can be created outside tracking.
Consume it inside an effect or computation. For example, derive
`Computed(() => visible.length)`. Returning the collection itself reads no
elements. A computed returning a stable reference can suppress notifications.

Copies such as `toList()`, `toSet()`, `sublist()` and `Map.map()` are ordinary
shallow collections. A snapshot of the outer list still shares its elements.
Use `Computed(() => List.unmodifiable(items))` to expose a read-only
snapshot through `Readable`. Bind a smaller computed result to
[ValueListenable](listen-interop.md) when a view only needs one field.

Bulk edits such as `addAll`, `updateAll` and `sort` batch their own writes.
Use [batch](batching-and-tracking.md) for several operations that should
reach observers together. A failure keeps completed writes. Dispose the
effect or remove the listener when the owner goes away.
