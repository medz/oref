import 'package:oref/oref.dart';

void main() {
  final order = ReactiveList(['a', 'b']);
  final titles = ReactiveMap({'a': 'Dart streams', 'b': 'Flutter forms'});
  final read = ReactiveSet<String>();

  // A title matters only while its article is in the unread queue.
  final unread = Computed(
    () => order
        .where((id) => !read.contains(id))
        .map((id) => titles[id]!)
        .join(', '),
  );
  final view = Effect((_) => print('Unread: ${unread.value}'));
  try {
    read.add('a');
    titles['a'] = 'Dart streams, revised';
    batch(() {
      titles['c'] = 'Dart isolates';
      order.insert(0, 'c');
    });
  } finally {
    view.dispose();
  }
}
