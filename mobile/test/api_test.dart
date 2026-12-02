import 'dart:convert';

import 'package:dalili_app/api.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart' as http_testing;

void main() {
  group('DaliliApi', () {
    test('decodes UTF-8 response bytes', () {
      final response = http.Response.bytes(
        utf8.encode('{"answer":"démarche"}'),
        200,
      );

      expect(DaliliApi.decodeResponse(response)['answer'], 'démarche');
    });

    test('streams answer tokens and source metadata from SSE', () async {
      final client = http_testing.MockClient((request) async {
        expect(request.url.path, '/v1/ask');
        expect(request.headers['accept'], 'text/event-stream');
        expect(jsonDecode(request.body), {
          'question': 'Comment faire ?',
          'language': 'fr',
        });
        return http.Response.bytes(
          utf8.encode(
            'event: sources\n'
            'data: {"found":true,"sources":[{"title":"Règlement","issuer":"UBMA","url":"https://univ-annaba.dz/reglement.pdf","page_start":4,"page_end":5,"article_ref":"12"}]}\n\n'
            'event: token\n'
            'data: {"text":"Réponse"}\n\n'
            'event: complete\n'
            'data: {"found":true}\n\n',
          ),
          200,
        );
      });
      final api = DaliliApi(client: client);

      final events = await api.ask('Comment faire ?', 'fr').toList();
      api.close();

      expect(events.map((event) => event.type), [
        'sources',
        'token',
        'complete',
      ]);
      expect(events.first.sources.single.file, 'Règlement');
      expect(events.first.sources.single.page, 4);
      expect(events.first.sources.single.pageEnd, 5);
      expect(events.first.sources.single.articleRef, '12');
      expect(events[1].text, 'Réponse');
    });
  });
}
