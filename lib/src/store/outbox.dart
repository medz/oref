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
/// overwrite each other's saved writes. Every name belongs to one action.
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
    _text.owner = _owner;
    _restore();
  }

  final _waiting = Signal<List<_Waiting>>(const []);
  final _actions = <String, ({_Send send, void Function(_Waiting) resume})>{};
  late final _text = SavedText.of(_storage, _key);
  final _owner = Object();
  bool _loaded = false;
  bool _sending = false;
  int _failures = 0;
  Timer? _retry;

  /// The number of writes the server has not answered yet. The storage receives
  /// a write shortly after it is made. `Mutation.onError` reports a failed save.
  int get pending => _waiting.value.length;

  /// Nothing is saved or sent until this succeeds, so a failed read cannot
  /// replace the writes that an earlier run left behind.
  Future<void> _restore([int failures = 0]) async {
    final List<_Waiting> restored;
    try {
      restored = await _read();
    } catch (error, stack) {
      reportFailure(error, stack);
      await Future<void>.delayed(_backoff(failures));
      return _store._disposed ? null : _restore(failures + 1);
    }
    publish(() => _waiting.value = [...restored, ..._waiting.value]);
    restored.forEach(_resume);
    _loaded = true;
    // Restored writes are in the storage already, or were sent meanwhile.
    if (_waiting.value.any((entry) => entry.order == 0)) {
      _update(_waiting.value);
    }
    _send();
  }

  Future<List<_Waiting>> _read() async {
    final text = await _text.read();
    if (text == null) return const [];
    try {
      final saved = jsonDecode(text) as List;
      return [
        for (final (index, dynamic entry) in saved.indexed)
          _Waiting(
            entry['name'] as String,
            entry['id'],
            entry['arg'],
            index - saved.length,
          ),
      ];
    } catch (error, stack) {
      await _storage.write('$_key.unreadable', text);
      reportFailure(error, stack);
      return const [];
    }
  }

  /// Returns a function that queues a call of [send]. Calls saved by an earlier
  /// run of the app go to [resume].
  _Waiting Function(Object? id, Object? arg) _action(
    String name,
    _Send send,
    void Function(_Waiting) resume,
  ) {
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
      return entry;
    };
  }

  void _resume(_Waiting entry) => _actions[entry.name]?.resume(entry);

  void _update(List<_Waiting> waiting) {
    final text = jsonEncode(waiting);
    // After a restart of the store, an old request must not replace new writes.
    if (_loaded && _text.owner == _owner) _text.write(text);
    publish(() => _waiting.value = waiting);
  }

  Future<void> _send() async {
    if (_sending || !_loaded || (_retry?.isActive ?? false)) return;
    _sending = true;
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
