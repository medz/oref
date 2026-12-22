import 'dart:async';
import 'dart:convert';

import 'effects.dart';
import 'mutation.dart';
import 'publish.dart';

/// Keeps text by key, for example in a file, a database or preferences.
///
/// A [read] that returns without a future lets state start with its saved
/// value, so the first frame already shows it.
abstract interface class Storage() {
  FutureOr<String?> read(String key);
  FutureOr<void> write(String key, String value);
}

/// Loads state from a [Storage] once and saves it after every change.
///
/// `save` returns a JSON value. It runs again when a value it reads changes.
/// `load` receives that value on the next start. State that changed before the
/// saved copy arrived is newer and stays.
///
/// Saving stops with the store, `Local` or scope that creates this. Give [key]
/// a new version when the shape of the JSON changes.
final class Saved(
  final Storage _storage,
  final String key, {
  required final Object? Function() _save,
  required final void Function(Object? json) _load,
}) {
  this {
    ready =
        guardSaved(() async {
          final read = untracked(_text.read);
          // Waits only if it must, so the first frame can show the saved copy.
          final text = read is Future<String?> ? await read : read;
          if (text != null && !_changed && !_stopped) _restore(text);
        }).whenComplete(() {
          _loaded = true;
          if (_changed && !_stopped) _text.write(_seen);
        });
    Effect((onCleanup) => onCleanup(() => _stopped = true));
    Effect((_) {
      final text = _encode();
      if (text == _seen) return;
      _seen = text;
      _changed = true;
      if (_loaded) _text.write(text);
    });
  }

  late String _seen = untracked(_encode);
  bool _changed = false;
  bool _loaded = false;
  bool _stopped = false;
  late final _text = SavedText.of(_storage, key);

  /// Completes when the saved copy was applied or there was none, and also when
  /// it could not be read. `Mutation.onError` reports that, and the next change
  /// replaces the saved copy.
  late final Future<void> ready;

  String _encode() => jsonEncode(_save());

  void _restore(String text) {
    untracked(
      () => batch(() {
        _load(jsonDecode(text));
        _seen = text;
      }),
    );
  }
}

/// Writes the latest text for one key, one write at a time.
final class SavedText._(final Storage _storage, final String _key) {
  static final _open = Expando<Map<String, SavedText>>();

  /// Owners of one key share this, so a slow write cannot replace a later one.
  static SavedText of(Storage storage, String key) =>
      (_open[storage] ??= {})[key] ??= ._(storage, key);

  /// A token of the latest one to use the key, for owners that must not both
  /// write. It is not the owner itself, which must not outlive its store.
  Object? owner;

  /// The newest text while it is being written, or null.
  String? _latest;
  bool _changed = false;

  FutureOr<String?> read() => _latest ?? _storage.read(_key);

  Future<void> write(String text) async {
    final writing = _latest != null;
    _latest = text;
    _changed = true;
    if (writing) return;
    // Changes made together need one write.
    await null;
    while (_changed) {
      _changed = false;
      try {
        await _storage.write(_key, _latest!);
      } catch (error, stack) {
        reportFailure(error, stack);
      }
    }
    _latest = null;
  }
}

/// Reports a failed [restore] and starts without the saved copy. Text from an
/// older version of the app may not fit.
Future<void> guardSaved(Future<void> Function() restore) async {
  try {
    await restore();
  } catch (error, stack) {
    reportFailure(error, stack);
  }
}

void reportFailure(Object error, StackTrace stack) =>
    publish(() => Mutation.onError?.call(error, stack));

/// Keeps loaded data in a [Storage], so it shows at once on the next start.
///
/// Set `keepFor` of the query to how long saved data may still be shown. The
/// key of the query must be a JSON value. The cursors of its pages must be
/// strings, numbers or booleans, so encode a compound cursor as a string.
final class Cache<T>(
  final Storage storage,
  final String key, {
  required final Object? Function(T data) toJson,
  required final T Function(Object? json) fromJson,
});
