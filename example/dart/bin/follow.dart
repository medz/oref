import 'package:oref/oref.dart';
import 'package:oref_examples/follow.dart';

Future<void> main() async {
  final subscriptions = <String>{};
  var offline = true;
  final session = Following((id, next) async {
    if (offline) throw StateError('offline');
    if (next) {
      subscriptions.add(id);
    } else {
      subscriptions.remove(id);
    }
  });

  final list = session.author('lin', initial: false);
  final detail = session.author('lin', initial: false);
  final views = ReactiveScope();
  views.run(() {
    Effect((_) => print('List badge: ${list.following.value}'));
    Effect(
      (_) => print(
        'Detail button: ${detail.following.value ? "Unfollow" : "Follow"}',
      ),
    );
  });
  try {
    try {
      await detail.toggle();
    } on StateError {
      print('Offline. Both views rolled back.');
    }

    offline = false;
    await Future.wait([list.toggle(), detail.toggle()]);
    print('Subscriptions after two overlapping taps: $subscriptions');
  } finally {
    views.dispose();
  }
}
