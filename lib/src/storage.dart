import 'dart:async';
import 'dart:convert';

import 'effects.dart';
import 'mutation.dart';
import 'values.dart';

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
    final initial = untracked(_encode);
    switch (untracked(() => _storage.read(key))) {
      case final Future<String?> pending:
        ready = guardSaved(() async {
          final text = await pending;
          if (text != null && untracked(_encode) == initial) _restore(text);
        }).whenComplete(() => _ready.value = true);
      case final String? text:
        ready = guardSaved(() async {
          if (text != null) _restore(text);
        });
        _ready.value = true;
    }
    Effect((_) {
      if (!_ready.value) return;
      final text = _encode();
      if (text != (_stored ?? initial)) _text.write(_stored = text);
    });
  }

  final _ready = Signal(false);
  String? _stored;
  late final _text = SavedText(_storage, key);

  /// Completes when the saved copy was applied or there was none.
  late final Future<void> ready;

  String _encode() => jsonEncode(_save());

  void _restore(String text) {
    untracked(() => batch(() => _load(jsonDecode(text))));
    _stored = text;
  }
}

/// Writes the latest text for one key, one write at a time.
final class SavedText(final Storage _storage, final String _key) {
  String? _next;
  bool _writing = false;

  Future<void> write(String text) async {
    _next = text;
    if (_writing) return;
    _writing = true;
    // Changes made together need one write.
    await null;
    while (_next != null) {
      final text = _next!;
      _next = null;
      try {
        await _storage.write(_key, text);
      } catch (error, stack) {
        Mutation.onError?.call(error, stack);
      }
    }
    _writing = false;
  }
}

/// Reports a failed [restore] and starts without the saved copy. Text from an
/// older version of the app may not fit.
Future<void> guardSaved(Future<void> Function() restore) async {
  try {
    await restore();
  } catch (error, stack) {
    Mutation.onError?.call(error, stack);
  }
}

/// Keeps loaded data in a [Storage], so it shows at once on the next start.
///
/// Set `keepFor` of the query to how long saved data may still be shown. The
/// key of the query and the cursors of its pages must be JSON values.
final class Cache<T>(
  final Storage storage,
  final String key, {
  required final Object? Function(T data) toJson,
  required final T Function(Object? json) fromJson,
});
