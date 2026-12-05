import 'dart:convert';

import 'dart:typed_data';

import 'package:dalili_app/api.dart';
import 'package:dalili_app/voice.dart';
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
          'history': [],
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

    test('sends earlier turns for follow-up questions', () async {
      final client = http_testing.MockClient((request) async {
        expect(jsonDecode(request.body)['history'], [
          {'question': 'Recours ?', 'answer': '1. Déposer.'},
        ]);
        return http.Response('event: complete\ndata: {"found":false}\n\n', 200);
      });
      final api = DaliliApi(client: client);
      await api
          .ask(
            'Et pour le master ?',
            'fr',
            history: [
              {'question': 'Recours ?', 'answer': '1. Déposer.'},
            ],
          )
          .toList();
      api.close();
    });

    test('uploads WAV audio and returns the transcript', () async {
      final client = http_testing.MockClient((request) async {
        expect(request.url.path, '/v1/transcribe');
        expect(request.url.queryParameters['language'], 'ar');
        expect(request.headers['content-type'], startsWith('audio/wav'));
        expect(request.bodyBytes.sublist(0, 4), utf8.encode('RIFF'));
        return http.Response.bytes(
          utf8.encode('{"text":" كيفاش ندير recours "}'),
          200,
        );
      });
      final api = DaliliApi(client: client);
      final wav = wavFromPcm16(Uint8List(32000), 16000);
      expect(await api.transcribe(wav, 'ar'), 'كيفاش ندير recours');
      api.close();
    });

    test('maps transcription failures to API errors', () async {
      final api = DaliliApi(
        client: http_testing.MockClient((_) async => http.Response('', 429)),
      );
      expect(
        () => api.transcribe(wavFromPcm16(Uint8List(32000), 16000), 'fr'),
        throwsA(isA<DaliliApiException>()),
      );
    });
  });

  test('wraps PCM in a valid WAV header', () {
    final wav = wavFromPcm16(Uint8List(32000), 16000);
    final header = ByteData.sublistView(wav, 0, 44);
    expect(String.fromCharCodes(wav.sublist(0, 4)), 'RIFF');
    expect(String.fromCharCodes(wav.sublist(8, 12)), 'WAVE');
    expect(header.getUint32(4, Endian.little), 36 + 32000);
    expect(header.getUint32(24, Endian.little), 16000);
    expect(header.getUint32(40, Endian.little), 32000);
    expect(wav.length, 44 + 32000);
  });
}
