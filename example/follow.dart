import 'package:oref/oref.dart';

typedef SetFollowing = Future<void> Function(String authorId, bool follow);

/// The signed-in session owns this directory. List and detail use the same entry.
final class Following(final SetFollowing write) {
  final _authors = <String, AuthorFollow>{};

  AuthorFollow author(String id, {required bool initial}) => _authors
      .putIfAbsent(id, () => AuthorFollow(initial, (next) => write(id, next)));
}

final class AuthorFollow(
  bool initial,
  final Future<void> Function(bool) write,
) {
  final _following = Signal(initial);
  Readable<bool> get following => _following;
  Readable<bool> get saving => _toggle.running;

  late final _toggle = command(() async {
    final before = _following.value;
    _following.value = !before;
    try {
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
