import 'dart:convert';

import 'package:dalili_app/api.dart';
import 'package:dalili_app/models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  group('DaliliApi', () {
    final api = DaliliApi();

    test('returns a sample answer with a source reference', () async {
      final answer = await api.ask('transcript', 'fr');

      expect(answer.found, isTrue);
      expect(answer.answer.split('\n'), hasLength(3));
      expect(answer.sources, hasLength(1));
      expect(answer.sources.single.page, 12);
      expect(answer.sources.single.file, contains('guide'));
    });

    test('returns no answer for weather questions', () async {
      final answer = await api.ask('weather tomorrow', 'en');

      expect(answer.found, isFalse);
      expect(answer.answer, isEmpty);
      expect(answer.sources, isEmpty);
    });

    test('uses the backend answer when API_URL is set', () async {
      late http.Request sent;
      final api = DaliliApi(
        baseUrl: 'https://example.test',
        client: MockClient((request) async {
          sent = request;
          return http.Response.bytes(
            utf8.encode(
              '{"found":true,"answer":"1. Étape","sources":[{"file":"a.pdf","page":3}]}',
            ),
            200,
          );
        }),
      );

      final answer = await api.ask('attestation', 'fr');

      expect(sent.url.toString(), 'https://example.test/ask');
      expect(jsonDecode(sent.body), {'question': 'attestation', 'lang': 'fr'});
      expect(answer.answer, '1. Étape');
      expect(answer.sources.single.file, 'a.pdf');
    });

    test('falls back to demo answers when the backend fails', () async {
      final api = DaliliApi(
        baseUrl: 'https://example.test',
        client: MockClient((_) async => http.Response('', 502)),
      );

      final answer = await api.ask('transcript', 'fr');

      expect(answer.found, isTrue);
      expect(answer.sources.single.page, 12);
    });

    test('decodes UTF-8 response bytes', () {
      final response = http.Response.bytes(
        utf8.encode('{"answer":"démarche"}'),
        200,
      );

      expect(DaliliApi.decodeResponse(response)['answer'], 'démarche');
    });

    test('parses missing and malformed fields safely', () {
      final answer = Answer.fromJson({
        'found': null,
        'answer': null,
        'sources': [
          {'file': 'guide.pdf', 'page': '12'},
          {'file': 'valid.pdf', 'page': 4},
          null,
        ],
      });

      expect(answer.found, isFalse);
      expect(answer.answer, isEmpty);
      expect(answer.sources, hasLength(1));
      expect(answer.sources.single.file, 'valid.pdf');
    });
  });
}
