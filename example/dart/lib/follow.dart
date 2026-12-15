import 'package:oref/oref.dart';

typedef SetFollowing = Future<void> Function(String authorId, bool follow);

/// The signed-in session owns this directory. List and detail use the same entry.
final class Following(final SetFollowing write) {
  final _authors = <String, AuthorFollow>{};

  AuthorFollow author(String id, {required bool initial}) =>
      _authors[id] ??= AuthorFollow(initial, (next) => write(id, next));
}

final class AuthorFollow(
  bool initial,
  final Future<void> Function(bool) write,
) {
  final _following = Signal(initial);
  Readable<bool> get following => _following;
  Readable<bool> get saving => _toggle.running;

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
