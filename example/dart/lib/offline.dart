import 'dart:io';

import 'package:oref/oref.dart';

typedef Todo = ({String id, String title, bool done});

final class FileStorage(final Directory folder) implements Storage {
  File _file(String key) =>
      File('${folder.path}/${Uri.encodeComponent(key)}.json');

  @override
  Future<String?> read(String key) async {
    final file = _file(key);
    return await file.exists() ? file.readAsString() : null;
  }

  // Replaces the file in one step, so an interrupted write keeps the old one.
  @override
  Future<void> write(String key, String value) async {
    final file = _file(key);
    final next = File('${file.path}.next');
    await next.writeAsString(value, flush: true);
    await next.rename(file.path);
  }
}

/// Stands in for a remote API that can become unreachable.
final class TodoServer() {
  final done = <String, bool>{'1': false, '2': false};
  bool reachable = true;

  Future<Paged<int, Todo>> list(String _, int? _) async {
    _connect();
    return (
      items: [
        for (final MapEntry(key: id, value: done) in done.entries)
          (id: id, title: 'Task $id', done: done),
      ],
      next: null,
    );
  }

  Future<void> setDone(String id, bool value) async {
    _connect();
    done[id] = value;
  }

  void _connect() {
    if (!reachable) throw const SocketException('offline');
  }
}

final class TodoStore(final TodoServer server, final Storage storage)
    extends Store {
  this {
    // Writes left by the last run need this to be sent.
    setDone;
  }

  late final writes = outbox(
    storage,
    'writes',
    isOffline: (error) => error is SocketException,
  );
  late final todos = collection(
    (Todo todo) => todo.id,
    cache: Cache(
      storage,
      'todos',
      toJson: (todo) => [todo.id, todo.title, todo.done],
      fromJson: (json) {
        final [id as String, title as String, done as bool] = json! as List;
        return (id: id, title: title, done: done);
      },
    ),
  );
  late final list = todos.pages(
    () => 'all',
    server.list,
    name: 'list',
    keepFor: const Duration(days: 30),
  );
  late final setDone = todos.update(
    server.setDone,
    (todo, bool done) => (id: todo.id, title: todo.title, done: done),
    name: 'setDone',
    outbox: writes,
  );

  List<String> get titles => [
    for (final id in list.items)
      if (todos[id]! case (:final title, :final done, id: _))
        done ? '$title ✓' : title,
  ];
}
