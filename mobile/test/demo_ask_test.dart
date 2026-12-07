import 'package:dalili_app/demo_ask.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('demo answer streams sample sources and tokens', () async {
    final events = await demoAsk(
      'Comment faire ma réinscription ?',
      'fr',
      tokenDelay: Duration.zero,
    ).toList();

    expect(events.first.type, 'sources');
    expect(events.first.found, isTrue);
    expect(events.first.sources.first.file, contains('EXEMPLE'));
    expect(events.last.type, 'complete');
    final answer = events.map((event) => event.text ?? '').join();
    expect(answer, contains('Réinscription'));
    expect(answer, contains('Pièces requises'));
  });

  test(
    'demo mode answers small talk from the script, without sources',
    () async {
      Future<String> reply(String question) async {
        final events = await demoAsk(
          question,
          'en',
          tokenDelay: Duration.zero,
        ).toList();
        expect(events.first.found, isTrue);
        expect(events.first.sources, isEmpty);
        return events.map((event) => event.text ?? '').join();
      }

      expect(await reply('hey'), contains('Dalili'));
      expect(await reply('Hello, what is this?'), contains('demo mode'));
      expect(await reply('thanks!'), contains('welcome'));
      // "hi" inside another word is not a greeting.
      final events = await demoAsk(
        'this thing',
        'en',
        tokenDelay: Duration.zero,
      ).toList();
      expect(events.first.found, isFalse);
    },
  );

  test('demo mode reports not found for unknown questions', () async {
    final events = await demoAsk(
      'Quel temps fait-il ?',
      'fr',
      tokenDelay: Duration.zero,
    ).toList();

    expect(events.map((event) => event.found), [false, false]);
  });
}
