import 'package:oref/oref.dart';
import 'package:oref_examples/follow.dart';

Future<void> main() async {
  final subscriptions = <String>{};
  var offline = true;
  final store = AuthorStore(
    (id) async => (id: id, name: 'Lin', following: subscriptions.contains(id)),
    (id, on) async {
      if (offline) throw StateError('offline');
      on ? subscriptions.add(id) : subscriptions.remove(id);
    },
  );
  try {
    store.opened.value = 'lin';
    await store.author.refresh();
    final following = Computed(() => store.authors['lin']!.following);
    store.run(() {
      Effect((_) => print('List badge: ${following.value}'));
      Effect(
        (_) => print('Detail: ${following.value ? "Unfollow" : "Follow"}'),
      );
    });

    if (await store.follow('lin')(true) case Failed(:final error)) {
      print('$error. Both views returned to the saved state.');
    }

    offline = false;
    await [store.follow('lin')(true), store.follow('lin')(true)].wait;
    print('Subscriptions after two overlapping taps: $subscriptions');
  } finally {
    store.dispose();
  }
}
