import 'package:oref/oref.dart';
import 'package:oref/testing.dart';
import 'package:oref_examples/follow.dart';
import 'package:oref_examples/newsroom.dart';
import 'package:oref_examples/profile.dart';
import 'package:oref_examples/publish.dart';
import 'package:test/test.dart';

void main() {
  test('saving a profile preserves edits made during the write', () async {
    final writes = FakeRequests<Profile, Profile>();
    final editor = ProfileEditor((name: 'Lin', bio: 'Reader'), writes.call);
    editor.bio.value = ' Writer ';
    final first = editor.save();
    editor.bio.value = 'Editor';
    expect(editor.canSave.value, isFalse);
    writes.succeed(0, writes.received.single);
    await first;
    expect(editor.canSave.value, isTrue);
    editor.save();
    expect(writes.received.map((p) => p.bio), ['Writer', 'Editor']);
  });

  test('a stale HTTP publish keeps the draft until it is reloaded', () async {
    final server = await LocalNewsroom.start();
    final store = Newsroom(server.client)..opened.value = '123';
    addTearDown(server.close);
    addTearDown(store.dispose);
    await store.article.refresh();
    server.revise('A new headline');

    final publish = store.publish('123');
    expect(
      await publish((channel: 'tech', notify: true)),
      isA<Failed>().having((r) => r.error, 'error', isA<RevisionConflict>()),
    );
    expect(store.articles['123']!.revision, 1);
    expect(server.notifications, isEmpty);

    await store.article.refresh();
    await publish((channel: 'tech', notify: true));
    expect(store.articles['123'], (
      id: '123',
      title: 'A new headline',
      revision: 3,
      channel: 'tech',
    ));
    expect(await publish((channel: 'news', notify: true)), isA<Failed>());
    expect(server.notifications, ['A new headline']);
  });

  test('a failing view cancels a follow before any write', () async {
    var writes = 0;
    final store = AuthorStore(
      (id) async => (id: id, name: 'Lin', following: false),
      (_, _) async => writes++,
    )..opened.value = 'lin';
    addTearDown(store.dispose);
    await store.author.refresh();
    store.run(
      () => Effect((_) {
        if (store.authors['lin']!.following) throw StateError('view');
      }),
    );
    expect(await store.follow('lin')(true), isA<Failed>());
    expect(writes, 0);
    expect(store.authors['lin']!.following, isFalse);
  });
}
