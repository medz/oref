part of '../store.dart';

typedef _Send = Future<Object?> Function(Object? id, Object? arg);

/// Writes that wait for the network, in order, and survive a restart.
///
/// Pass it to `insert`, `update` or `delete` of a collection together with a
/// name. A write that fails while offline stays and is sent again when
/// [Store.online] turns true, or after a growing delay. Any other failure drops
/// the write, which reveals the server's copy.
///
/// Create one per key, in a store that lives as long as the app. Two at once
/// overwrite each other's saved writes.
///
/// The server can receive a write twice when its answer is lost, so give new
/// objects their id in the app and make writes set values.
final class Outbox._(
  final Store _store,
  final Storage _storage,
  final String _key,
  final bool Function(Object error) _isOffline,
) {
  this {
    Effect((onCleanup) {
      onCleanup(() => _retry?.cancel());
      if (Store.online.value) untracked(_send);
    });
    guardSaved(() async {
      final text = await _storage.read(_key);
      if (text == null) return;
      final saved = jsonDecode(text) as List;
      final restored = [
        for (final (index, dynamic entry) in saved.indexed)
          _Waiting(
            entry['name'] as String,
            entry['id'],
            entry['arg'],
            index - saved.length,
          ),
      ];
      publish(() => _waiting.value = [...restored, ..._waiting.value]);
      restored.forEach(_resume);
    }).whenComplete(() {
      _loaded = true;
      // Restored writes are in the storage already, or were sent meanwhile.
      if (_waiting.value.any((entry) => entry.order == 0)) {
        _update(_waiting.value);
      }
      _send();
    });
  }

  final _waiting = Signal<List<_Waiting>>(const []);
  final _actions = <String, ({_Send send, void Function(_Waiting) resume})>{};
  late final _text = SavedText(_storage, _key);
  bool _loaded = false;
  bool _sending = false;
  int _failures = 0;
  Timer? _retry;

  /// The number of writes the server has not answered yet.
  int get pending => _waiting.value.length;

  /// Returns a function that queues a call of [send]. Calls saved by an earlier
  /// run of the app go to [resume].
  _Send _action(String name, _Send send, void Function(_Waiting) resume) {
    _actions[name] = (send: send, resume: resume);
    untracked(() {
      _waiting.value.where((entry) => entry.name == name).forEach(_resume);
      _send();
    });
    return (id, arg) {
      // Sends what a restart would send, so an argument that JSON cannot
      // restore fails on its first use.
      final entry = _Waiting(name, id, jsonDecode(jsonEncode(arg)));
      _update([..._waiting.value, entry]);
      _send();
      return entry.answer.future;
    };
  }

  void _resume(_Waiting entry) => _actions[entry.name]?.resume(entry);

  void _update(List<_Waiting> waiting) {
    final text = jsonEncode(waiting);
    if (_loaded) _text.write(text);
    publish(() => _waiting.value = waiting);
  }

  Future<void> _send() async {
    if (_sending || !_loaded) return;
    _sending = true;
    _retry?.cancel();
    while (pending != 0 && Store.online.value && !_store._disposed) {
      final entry = _waiting.value.first;
      // Its collection may not exist yet. Later writes can depend on this one.
      final action = _actions[entry.name];
      if (action == null) break;
      try {
        final answer = await action.send(entry.id, entry.arg);
        _update(_waiting.value.sublist(1));
        entry.answer.complete(answer);
        _failures = 0;
      } catch (error, stack) {
        if (_isOffline(error)) {
          if (!_store._disposed) _retry = Timer(_backoff(_failures++), _send);
          break;
        }
        _update(_waiting.value.sublist(1));
        entry.answer.completeError(error, stack);
      }
    }
    _sending = false;
  }
}

final class _Waiting(
  final String name,
  final Object? id,
  final Object? arg, [
  final int order = 0,
]) {
  // Nobody waits for the answer to a restored write that cannot be decoded.
  final answer = Completer<Object?>()..future.ignore();

  Map<String, Object?> toJson() => {'name': name, 'id': id, 'arg': arg};
}
