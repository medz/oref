import 'dart:async';

import 'package:oref/oref.dart';
import 'package:oref_examples/follow.dart';
import 'package:oref_examples/newsroom.dart';
import 'package:oref_examples/profile.dart';
import 'package:oref_examples/publish.dart';
import 'package:oref_examples/search.dart';
import 'package:test/test.dart';

void main() {
  test(
    'saving a profile preserves edits made while the first write is pending',
    () async {
      final ack = Completer<Profile>();
      final sent = <Profile>[];
      final editor = ProfileEditor((name: 'Lin', bio: 'Reader'), (draft) {
        sent.add(draft);
        return sent.length == 1 ? ack.future : Future.value(draft);
      });
      editor.bio.value = ' Writer ';
      final first = editor.save();
      editor.bio.value = 'Editor';
      expect(editor.canSave.value, isFalse);
      ack.complete(sent.first);
      await first;
      expect(editor.canSave.value, isTrue);
      await editor.save();
      expect(sent.map((p) => p.bio), ['Writer', 'Editor']);
      expect(editor.canSave.value, isFalse);
    },
  );

  test(
    'a stale HTTP publish leaves the draft intact until explicit refresh',
    () async {
      final server = await LocalNewsroom.start();
      addTearDown(server.close);
      final editor = ArticleEditor(server.client);
      final article = await editor.open('123');
      server.revise('A new headline');
      await expectLater(
        editor.publish('123', channel: 'tech'),
        throwsA(isA<RevisionConflict>()),
      );
      expect(editor.publish.error.value, isA<RevisionConflict>());
      expect(article.value.revision, 1);
      expect(server.notifications, isEmpty);

      expect(await editor.open('123'), same(article));
      final Future<Article> publication = editor.publish(
        '123',
        channel: 'tech',
      );
      expect(editor.publish.running.value, isTrue);
      final result = await publication;
      expect(result.channel, 'tech');
      expect(article.value, result);
      expect(article.value.revision, 3);
      expect(editor.publish.error.value, isNull);
      expect(server.notifications, ['A new headline']);
    },
  );

  test('two follow buttons share a write and roll back together within one session', () async {
    var writes = 0;
    final ack = Completer<void>();
    final session = Following((_, _) {
      writes++;
      return ack.future;
    });
    final list = session.author('lin', initial: false);
    final detail = session.author('lin', initial: false);
    final other = Following((_, _) async {}).author('lin', initial: false);
    final first = expectLater(list.toggle(), throwsStateError);
    expect(detail.following.value, isTrue);
    expect(other.following.value, isFalse);
    await detail.toggle();
    expect(writes, 1);
    ack.completeError(StateError('offline'));
    await first;
    expect(detail.following.value, isFalse);
    expect(list.saving.value, isFalse);
  });

  test(
    'a failing view rolls back the optimistic follow before any write',
    () async {
      var writes = 0;
      final session = Following((_, _) async => writes++);
      final author = session.author('lin', initial: false);
      final failure = StateError('view');
      final view = Effect((_) {
        if (author.following.value) throw failure;
      });
      addTearDown(view.dispose);

      await expectLater(author.toggle(), throwsA(same(failure)));
      expect(writes, 0);
      expect(author.following.value, isFalse);
      expect(author.saving.value, isFalse);
    },
  );

  test(
    'search debounces, isolates late pages and retries the same cursor',
    () async {
      final old = Completer<Page>();
      final log = <String>[];
      var offline = true;
      final search = ArticleSearch((q, offset) async {
        log.add('$q@$offset');
        if (q == 'old') return old.future;
        if (offset == 0) return (titles: ['A'], next: 1);
        if (offline) throw StateError('offline');
        return (titles: ['B'], next: null);
      }, debounce: .zero);

      search.keyword.value = 'old';
      final previous = search.current.value!;
      await nextLoadingState(previous, true);
      search.keyword.value = 'n';
      search.keyword.value = 'new';
      final current = search.current.value!;
      await nextLoadingState(current, false);
      await expectLater(current.loadMore(), throwsStateError);
      expect(current.error.value, isA<StateError>());
      expect(current.titles.value, ['A']);
      offline = false;
      await Future.wait([current.loadMore(), current.loadMore()]);
      final settled = nextLoadingState(previous, false);
      old.complete((titles: ['stale'], next: null));
      await settled;
      await current.loadMore();
      expect(search.current.value!.titles.value, ['A', 'B']);
      expect(current.hasMore.value, isFalse);
      expect(current.error.value, isNull);
      search.keyword.value = ' new ';
      expect(search.current.value, same(current));

      // A view can close synchronously when the new query is announced.
      search.current.addListener(search.dispose);
      search.keyword.value = 'cancelled';
      search.current.removeListener(search.dispose);
      await Future<void>.delayed(.zero);
      expect(log, ['old@0', 'new@0', 'new@1', 'new@1']);
    },
  );
}
