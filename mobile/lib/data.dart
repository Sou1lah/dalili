import 'package:material_ui/material_ui.dart';

import 'models.dart';

class ProcedureSample {
  const ProcedureSample({
    required this.id,
    required this.titleKey,
    required this.icon,
  });

  final String id;
  final String titleKey;
  final IconData icon;

  List<String> get stepKeys => switch (id) {
    'certificate' => const [
      'certificateStep1',
      'certificateStep2',
      'certificateStep3',
    ],
    'transcript' => const [
      'transcriptStep1',
      'transcriptStep2',
      'transcriptStep3',
    ],
    'reregistration' => const [
      'reregistrationStep1',
      'reregistrationStep2',
      'reregistrationStep3',
    ],
    'scholarship' => const [
      'scholarshipStep1',
      'scholarshipStep2',
      'scholarshipStep3',
    ],
    _ => const ['demoStep1', 'demoStep2', 'demoStep3'],
  };

  int daysLeft(int semester) => switch ((id, semester)) {
    ('certificate', 1) => 14,
    ('certificate', _) => 9,
    ('transcript', 1) => 30,
    ('transcript', _) => 4,
    ('reregistration', 1) => 5,
    ('reregistration', _) => 30,
    ('scholarship', 1) => 21,
    ('scholarship', _) => 12,
    _ => 0,
  };

  String get whereKey => switch (id) {
    'certificate' => 'certificateLocation',
    'transcript' => 'transcriptLocation',
    'reregistration' => 'reregistrationLocation',
    'scholarship' => 'scholarshipLocation',
    _ => 'studentOfficeLocation',
  };

  List<String> get requiredDocumentIds => switch (id) {
    'certificate' => const ['nationalId'],
    'transcript' => const [],
    'reregistration' => const ['nationalId', 'birthCertificate', 'idPhotos'],
    'scholarship' => const [
      'nationalId',
      'birthCertificate',
      'baccalaureateCertificate',
      'bankDetails',
    ],
    _ => const [],
  };
}

class SampleDocument {
  const SampleDocument({
    required this.titleKey,
    required this.source,
    required this.categoryKey,
    required this.dateKey,
  });

  final String titleKey;
  final SourceRef source;
  final String categoryKey;
  final String dateKey;
}

class HappeningSample {
  const HappeningSample({
    required this.id,
    required this.titleKey,
    required this.descriptionKey,
    required this.kindKey,
    required this.daysLeft,
    required this.requiredDocuments,
    required this.askTextKey,
  });

  final String id;
  final String titleKey;
  final String descriptionKey;
  final String kindKey;
  final int daysLeft;
  final List<String> requiredDocuments;
  final String askTextKey;
}

const procedures = <ProcedureSample>[
  ProcedureSample(
    id: 'certificate',
    titleKey: 'certificate',
    icon: Icons.verified_outlined,
  ),
  ProcedureSample(
    id: 'transcript',
    titleKey: 'transcript',
    icon: Icons.article_outlined,
  ),
  ProcedureSample(
    id: 'reregistration',
    titleKey: 'reregistration',
    icon: Icons.autorenew_rounded,
  ),
  ProcedureSample(
    id: 'scholarship',
    titleKey: 'scholarship',
    icon: Icons.account_balance_wallet_outlined,
  ),
  ProcedureSample(
    id: 'housing',
    titleKey: 'housing',
    icon: Icons.apartment_rounded,
  ),
  ProcedureSample(id: 'appeal', titleKey: 'appeal', icon: Icons.gavel_outlined),
];

List<ProcedureSample> get trackedProcedureCatalog =>
    procedures.take(4).toList(growable: false);

const happenings = <HappeningSample>[
  HappeningSample(
    id: 'hackathon',
    titleKey: 'happeningHackathon',
    descriptionKey: 'happeningHackathonDescription',
    kindKey: 'event',
    daysLeft: 5,
    requiredDocuments: [],
    askTextKey: 'happeningHackathon',
  ),
  HappeningSample(
    id: 'language-courses',
    titleKey: 'happeningLanguageCourses',
    descriptionKey: 'happeningLanguageCoursesDescription',
    kindKey: 'opportunity',
    daysLeft: 9,
    requiredDocuments: ['nationalId', 'idPhotos'],
    askTextKey: 'happeningLanguageCourses',
  ),
  HappeningSample(
    id: 'internship-fair',
    titleKey: 'happeningInternshipFair',
    descriptionKey: 'happeningInternshipFairDescription',
    kindKey: 'event',
    daysLeft: 12,
    requiredDocuments: ['nationalId'],
    askTextKey: 'happeningInternshipFair',
  ),
  HappeningSample(
    id: 'erasmus',
    titleKey: 'happeningErasmus',
    descriptionKey: 'happeningErasmusDescription',
    kindKey: 'opportunity',
    daysLeft: 18,
    requiredDocuments: ['ielts', 'nationalId', 'baccalaureateCertificate'],
    askTextKey: 'happeningErasmus',
  ),
];

SourceRef sampleSourceFor(String languageCode) => SourceRef(
  file: switch (languageCode) {
    'ar' => 'مثال — دليل الطالب (للعرض فقط).pdf',
    'en' => 'SAMPLE — student guide (demo only).pdf',
    _ => 'EXEMPLE — guide étudiant (démo).pdf',
  },
  page: 12,
);

List<SampleDocument> sampleDocumentsFor(String languageCode) => [
  SampleDocument(
    titleKey: 'sourceRegistrationTitle',
    source: SourceRef(
      file: switch (languageCode) {
        'ar' => 'مثال — القرار رقم 711 (افتراضي).pdf',
        'en' => 'SAMPLE — Order 711 (fictional).pdf',
        _ => 'EXEMPLE — Arrêté 711 (fictif).pdf',
      },
      page: 24,
    ),
    categoryKey: 'categoryMinistry',
    dateKey: 'sourceDateJuly',
  ),
  SampleDocument(
    titleKey: 'sourceGuideTitle',
    source: SourceRef(
      file: switch (languageCode) {
        'ar' => 'مثال — دليل الطالب UBMA 2026/27.pdf',
        'en' => 'SAMPLE — UBMA student guide 2026/27.pdf',
        _ => 'EXEMPLE — Guide étudiant UBMA 2026/27.pdf',
      },
      page: 58,
    ),
    categoryKey: 'categoryUniversity',
    dateKey: 'sourceDateSeptember',
  ),
  SampleDocument(
    titleKey: 'sourceScholarshipTitle',
    source: SourceRef(
      file: switch (languageCode) {
        'ar' => 'مثال — نظام المنح الوطني (افتراضي).pdf',
        'en' => 'SAMPLE — National scholarship rules (fictional).pdf',
        _ => 'EXEMPLE — Règlement des bourses (fictif).pdf',
      },
      page: 16,
    ),
    categoryKey: 'categoryMinistry',
    dateKey: 'sourceDateAugust',
  ),
  SampleDocument(
    titleKey: 'sourceCalendarTitle',
    source: SourceRef(
      file: switch (languageCode) {
        'ar' => 'مثال — التقويم الطلابي (افتراضي).pdf',
        'en' => 'SAMPLE — student calendar (fictional).pdf',
        _ => 'EXEMPLE — calendrier étudiant (fictif).pdf',
      },
      page: 4,
    ),
    categoryKey: 'categoryFaculty',
    dateKey: 'sourceDateNovember',
  ),
  SampleDocument(
    titleKey: 'sourceResidenceTitle',
    source: SourceRef(
      file: switch (languageCode) {
        'ar' => 'مثال — ملف الإقامة الجامعية (افتراضي).pdf',
        'en' => 'SAMPLE — University residence application (fictional).pdf',
        _ => 'EXEMPLE — Dossier résidence universitaire (fictif).pdf',
      },
      page: 9,
    ),
    categoryKey: 'categoryUniversity',
    dateKey: 'sourceDateSeptember',
  ),
];

const studentDocuments = <({String id, String titleKey})>[
  (id: 'birthCertificate', titleKey: 'documentBirthCertificate'),
  (id: 'nationalId', titleKey: 'documentNationalId'),
  (id: 'baccalaureateCertificate', titleKey: 'documentBaccalaureate'),
  (id: 'idPhotos', titleKey: 'documentIdPhotos'),
  (id: 'bankDetails', titleKey: 'documentBankDetails'),
  (id: 'ielts', titleKey: 'documentIelts'),
];
