import 'dart:convert';
import 'dart:io';

typedef Article = ({String id, String title, int revision, String? channel});

final class RevisionConflict implements Exception {}

/// A real HTTP client. The server at the bottom of this file is a local fixture.
final class NewsroomClient(final Uri origin) {
  final _http = HttpClient();

  Uri _article(String id) => origin.replace(pathSegments: ['articles', id]);

  Future<Article> fetch(String id) async =>
      _send(await _http.getUrl(_article(id)));

  Future<Article> publish(
    Article draft, {
    required String channel,
    required bool notify,
  }) async {
    final request = await _http.putUrl(_article(draft.id));
    request.headers.set(HttpHeaders.ifMatchHeader, '"${draft.revision}"');
    request.headers.contentType = ContentType.json;
    request.add(
      utf8.encode(jsonEncode({'channel': channel, 'notify': notify})),
    );
    return _send(request);
  }

  Future<Article> _send(HttpClientRequest request) async {
    final response = await request.close();
    final body = await utf8.decoder.bind(response).join();
    if (response.statusCode == HttpStatus.preconditionFailed) {
      throw RevisionConflict();
    }
    if (response.statusCode != HttpStatus.ok) {
      throw HttpException('HTTP ${response.statusCode}', uri: request.uri);
    }
    final data = jsonDecode(body) as Map<String, Object?>;
    return (
      id: data['id'] as String,
      title: data['title'] as String,
      revision: data['revision'] as int,
      channel: data['channel'] as String?,
    );
  }

  void close() => _http.close();
}

/// One draft on an ephemeral loopback port. No external accounts or messages.
final class LocalNewsroom {
  LocalNewsroom._(this._server) {
    _server.listen(_serve);
  }

  static Future<LocalNewsroom> start() async =>
      LocalNewsroom._(await HttpServer.bind(InternetAddress.loopbackIPv4, 0));

  final HttpServer _server;
  late final client = NewsroomClient(
    Uri.http('127.0.0.1:${_server.port}', '/'),
  );
  final notifications = <String>[];
  var _revision = 1;
  var _title = 'Dart at the edge';
  String? _channel;

  void revise(String title) {
    _title = title;
    _revision++;
  }

  Future<void> _serve(HttpRequest request) async {
    final response = request.response;
    try {
      if (request.uri.path != '/articles/123') {
        response.statusCode = HttpStatus.notFound;
        return;
      }
      if (request.method == 'PUT') {
        final body = await utf8.decoder.bind(request).join();
        if (request.headers.value(HttpHeaders.ifMatchHeader) !=
            '"$_revision"') {
          response.statusCode = HttpStatus.preconditionFailed;
          return;
        }
        final input = jsonDecode(body) as Map<String, Object?>;
        _channel = input['channel'] as String;
        _revision++;
        if (input['notify'] == true) notifications.add(_title);
      }
      response.headers.contentType = ContentType.json;
      response.headers.set(HttpHeaders.etagHeader, '"$_revision"');
      response.add(
        utf8.encode(
          jsonEncode({
            'id': '123',
            'revision': _revision,
            'title': _title,
            'channel': _channel,
          }),
        ),
      );
    } finally {
      await response.close();
    }
  }

  Future<void> close() async {
    client.close();
    await _server.close(force: true);
  }
}
