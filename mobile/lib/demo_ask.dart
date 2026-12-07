import 'data.dart';
import 'models.dart';
import 'strings.dart';

// Demo mode: answers are built from the bundled sample procedures and cite
// sources labelled as samples. Nothing here comes from real documents.
const _keywords = <String, List<String>>{
  'transcript': ['relevé', 'transcript', 'grade', 'كشف'],
  'reregistration': ['inscri', 'registr', 'تسجيل'],
  'scholarship': ['bourse', 'scholarship', 'منح'],
  'housing': [
    'résidence',
    'hébergement',
    'housing',
    'residence',
    'إقام',
    'إيواء',
  ],
  'appeal': ['recours', 'appeal', 'طعن'],
  'certificate': ['attestation', 'certificate', 'شهادة'],
};

// Scripted small talk, checked after the procedure keywords. One-word
// triggers match whole words so "hi" does not fire inside "this".
const _smallTalk = <String, List<String>>{
  'demoHow': [
    "how are you",
    "how's it going",
    "ça va",
    "ca va",
    "comment vas",
    "comment allez",
    "كيف حالك",
    "كيف الحال",
    "واش راك",
  ],
  'demoAbout': [
    "what is this",
    "what's this",
    "who are you",
    "what are you",
    "what is dalili",
    "c'est quoi",
    "qui es-tu",
    "qui es tu",
    "qui êtes-vous",
    "من أنت",
    "من انت",
    "ما هذا",
    "ما هو دليلي",
  ],
  'demoHelp': [
    "what can you do",
    "help",
    "aide",
    "aidez",
    "que peux-tu",
    "que pouvez-vous",
    "ماذا تستطيع",
    "مساعدة",
    "ساعدني",
  ],
  'demoThanks': ["thanks", "thank", "thx", "merci", "شكرا", "يعطيك الصحة"],
  'demoBye': [
    "bye",
    "goodbye",
    "au revoir",
    "à bientôt",
    "وداعا",
    "مع السلامة",
    "بسلامة",
  ],
  'demoHello': [
    "hey",
    "hi",
    "hello",
    "salut",
    "bonjour",
    "bonsoir",
    "coucou",
    "salam",
    "سلام",
    "السلام",
    "مرحبا",
    "أهلا",
    "اهلا",
  ],
};

const _sampleDocumentIndex = {
  'reregistration': 0,
  'scholarship': 2,
  'housing': 4,
};

Stream<AskEvent> demoAsk(
  String question,
  String languageCode, {
  Duration tokenDelay = const Duration(milliseconds: 35),
  bool short = false,
  bool listDocuments = true,
}) async* {
  final text = question.toLowerCase().replaceAll('’', "'");
  String? id;
  for (final entry in _keywords.entries) {
    if (entry.value.any(text.contains)) {
      id = entry.key;
      break;
    }
  }

  await Future<void>.delayed(tokenDelay * 20); // simulated retrieval
  if (id == null) {
    final words = text.split(RegExp(r'[^\p{L}]+', unicode: true)).toSet();
    for (final entry in _smallTalk.entries) {
      if (entry.value.any(
        (trigger) => trigger.contains(' ')
            ? text.contains(trigger)
            : words.contains(trigger),
      )) {
        // No sources: a scripted reply states nothing from a document.
        yield const AskEvent(type: 'sources', found: true);
        final reply = textFor(languageCode, entry.key);
        for (final word in RegExp(r'\S+\s*').allMatches(reply)) {
          await Future<void>.delayed(tokenDelay);
          yield AskEvent(type: 'token', text: word[0]);
        }
        yield const AskEvent(type: 'complete', found: true);
        return;
      }
    }
    yield const AskEvent(type: 'sources', found: false);
    yield const AskEvent(type: 'complete', found: false);
    return;
  }

  String t(String key) => textFor(languageCode, key);
  final procedure = procedures.firstWhere((item) => item.id == id);
  yield AskEvent(
    type: 'sources',
    found: true,
    procedureId: id,
    sources: [
      sampleDocumentsFor(languageCode)[_sampleDocumentIndex[id] ?? 1].source,
      sampleSourceFor(languageCode),
    ],
  );

  final steps = procedure.stepKeys;
  final documents = [
    for (final document in studentDocuments)
      if (procedure.requiredDocumentIds.contains(document.id))
        t(document.titleKey),
  ];
  final answer = [
    t(procedure.titleKey),
    if (short)
      '${t('nextStep')}: ${t(steps.first)}'
    else
      for (var index = 0; index < steps.length; index++)
        '${index + 1}. ${t(steps[index])}',
    t(procedure.whereKey),
    if (listDocuments && documents.isNotEmpty)
      '${t('requiredDocuments')}: ${documents.join(' · ')}',
  ].join('\n');

  for (final word in RegExp(r'\S+\s*').allMatches(answer)) {
    await Future<void>.delayed(tokenDelay);
    yield AskEvent(type: 'token', text: word[0]);
  }
  yield const AskEvent(type: 'complete', found: true);
}
