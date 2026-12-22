import 'dart:io';

import 'package:oref/oref.dart';
import 'package:oref_examples/offline.dart';

Future<void> main() async {
  Mutation.onError = (error, _) => print('Failed: $error');
  final folder = await Directory.systemTemp.createTemp('oref_offline');
  final storage = FileStorage(folder);
  final server = TodoServer();
  try {
    final first = TodoStore(server, storage);
    await first.list.refresh();
    print('Loaded: ${first.titles}');

    server.reachable = false;
    Store.online.value = false;
    first.setDone('1')(true);
    print('Offline: ${first.titles}, ${first.writes.pending} waiting');
    await _pause();
    first.dispose();

    // The app starts again without a network.
    final second = TodoStore(server, storage)..list;
    await _pause();
    print('Restarted: ${second.titles}, ${second.writes.pending} waiting');

    server.reachable = true;
    Store.online.value = true;
    await _pause();
    print(
      'Online: ${second.writes.pending} waiting, server has ${server.done}',
    );
    second.dispose();
    await _pause();
  } finally {
    await folder.delete(recursive: true);
  }
}

Future<void> _pause() => Future.delayed(const Duration(milliseconds: 100));
