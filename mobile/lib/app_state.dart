import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api.dart';

class DaliliAppState extends ChangeNotifier {
  DaliliAppState._(this._preferences);

  static const _languageKey = 'language';
  static const _themeKey = 'theme';
  static const _completedStepsKey = 'completed_steps';
  static const _trackedProceduresKey = 'tracked_procedures';
  static const _trackedHappeningsKey = 'tracked_happenings';
  static const _semesterKey = 'semester';
  static const _studentNameKey = 'student_name';
  static const _registrationCodeKey = 'registration_code';
  static const _readyDocumentsKey = 'ready_documents';
  static const _demoModeKey = 'demo_mode';
  static const _answerShortKey = 'answer_short';
  static const _listDocumentsKey = 'answer_list_documents';
  static const _suggestTrackerKey = 'answer_suggest_tracker';
  static const _defaultTrackedProcedures = ['reregistration', 'certificate'];
  static const _defaultReadyDocuments = [
    'birthCertificate',
    'nationalId',
    'baccalaureateCertificate',
  ];
  static const _defaultCompletedSteps = [
    'certificate:0',
    'reregistration:0',
    'reregistration:1',
  ];

  final SharedPreferences _preferences;
  String _languageCode = 'fr';
  ThemeMode _themeMode = ThemeMode.light;
  String _studentName = 'Sample Student';
  String _registrationCode = '202431012345';
  int _semester = 1;
  bool _demoMode = false;
  bool _answerShort = false;
  bool _listDocuments = true;
  bool _suggestTracker = true;
  final Set<String> _completedSteps = {..._defaultCompletedSteps};
  final List<String> _trackedProcedures = [..._defaultTrackedProcedures];
  final Set<String> _trackedHappenings = {};
  final Set<String> _readyDocuments = {..._defaultReadyDocuments};

  String get languageCode => _languageCode;
  ThemeMode get themeMode => _themeMode;
  String get studentName => _studentName;
  String get registrationCode => _registrationCode;
  int get semester => _semester;
  bool get demoMode => _demoMode;
  bool get answerShort => _answerShort;
  bool get listDocuments => _listDocuments;
  bool get suggestTracker => _suggestTracker;
  List<String> get trackedProcedureIds => List.unmodifiable(_trackedProcedures);
  Set<String> get trackedHappeningIds => Set.unmodifiable(_trackedHappenings);
  Set<String> get readyDocumentIds => Set.unmodifiable(_readyDocuments);

  static Future<DaliliAppState> restore() async {
    final preferences = await SharedPreferences.getInstance();
    final state = DaliliAppState._(preferences);
    state._languageCode = switch (preferences.getString(_languageKey)) {
      'ar' => 'ar',
      'en' => 'en',
      _ => 'fr',
    };
    state._themeMode = preferences.getString(_themeKey) == 'dark'
        ? ThemeMode.dark
        : ThemeMode.light;
    state._completedSteps
      ..clear()
      ..addAll(
        preferences.getStringList(_completedStepsKey) ?? _defaultCompletedSteps,
      );
    state._studentName =
        preferences.getString(_studentNameKey) ?? state._studentName;
    state._registrationCode =
        preferences.getString(_registrationCodeKey) ?? state._registrationCode;
    state._semester = preferences.getInt(_semesterKey) == 2 ? 2 : 1;
    // A build without a backend URL starts in demo mode so Ask still answers.
    state._demoMode =
        preferences.getBool(_demoModeKey) ?? DaliliApi.baseUrl.isEmpty;
    state._answerShort = preferences.getBool(_answerShortKey) ?? false;
    state._listDocuments = preferences.getBool(_listDocumentsKey) ?? true;
    state._suggestTracker = preferences.getBool(_suggestTrackerKey) ?? true;
    state._trackedProcedures
      ..clear()
      ..addAll(
        preferences.getStringList(_trackedProceduresKey) ??
            _defaultTrackedProcedures,
      );
    state._trackedHappenings.addAll(
      preferences.getStringList(_trackedHappeningsKey) ?? const [],
    );
    state._readyDocuments
      ..clear()
      ..addAll(
        preferences.getStringList(_readyDocumentsKey) ?? _defaultReadyDocuments,
      );
    return state;
  }

  Future<void> setLanguage(String languageCode) async {
    if (!const {'fr', 'ar', 'en'}.contains(languageCode) ||
        languageCode == _languageCode) {
      return;
    }
    _languageCode = languageCode;
    notifyListeners();
    await _preferences.setString(_languageKey, languageCode);
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    if (mode == _themeMode) return;
    _themeMode = mode;
    notifyListeners();
    await _preferences.setString(_themeKey, mode.name);
  }

  Future<void> setStudentName(String name) async {
    if (name == _studentName) return;
    _studentName = name;
    notifyListeners();
    await _preferences.setString(_studentNameKey, name);
  }

  Future<void> setRegistrationCode(String code) async {
    if (code == _registrationCode) return;
    _registrationCode = code;
    notifyListeners();
    await _preferences.setString(_registrationCodeKey, code);
  }

  Future<void> setSemester(int semester) async {
    if ((semester != 1 && semester != 2) || semester == _semester) return;
    _semester = semester;
    notifyListeners();
    await _preferences.setInt(_semesterKey, semester);
  }

  Future<void> setDemoMode(bool enabled) async {
    if (enabled == _demoMode) return;
    _demoMode = enabled;
    notifyListeners();
    await _preferences.setBool(_demoModeKey, enabled);
  }

  Future<void> setAnswerShort(bool value) async {
    if (value == _answerShort) return;
    _answerShort = value;
    notifyListeners();
    await _preferences.setBool(_answerShortKey, value);
  }

  Future<void> setListDocuments(bool value) async {
    if (value == _listDocuments) return;
    _listDocuments = value;
    notifyListeners();
    await _preferences.setBool(_listDocumentsKey, value);
  }

  Future<void> setSuggestTracker(bool value) async {
    if (value == _suggestTracker) return;
    _suggestTracker = value;
    notifyListeners();
    await _preferences.setBool(_suggestTrackerKey, value);
  }

  Future<void> setProcedureTracked(String procedureId, bool tracked) async {
    if (tracked) {
      if (_trackedProcedures.contains(procedureId)) return;
      _trackedProcedures.add(procedureId);
    } else {
      if (!_trackedProcedures.remove(procedureId)) return;
    }
    notifyListeners();
    await _preferences.setStringList(_trackedProceduresKey, _trackedProcedures);
  }

  Future<void> setHappeningTracked(String happeningId, bool tracked) async {
    if (tracked) {
      if (!_trackedHappenings.add(happeningId)) return;
    } else {
      if (!_trackedHappenings.remove(happeningId)) return;
    }
    notifyListeners();
    await _preferences.setStringList(
      _trackedHappeningsKey,
      _trackedHappenings.toList(),
    );
  }

  Future<void> setDocumentReady(String documentId, bool ready) async {
    if (ready) {
      if (!_readyDocuments.add(documentId)) return;
    } else {
      if (!_readyDocuments.remove(documentId)) return;
    }
    notifyListeners();
    await _preferences.setStringList(
      _readyDocumentsKey,
      _readyDocuments.toList(),
    );
  }

  bool isStepComplete(String procedureId, int stepIndex) =>
      _completedSteps.contains('$procedureId:$stepIndex');

  int completedCount(String procedureId, int stepCount) => List<int>.generate(
    stepCount,
    (index) => index,
  ).where((index) => isStepComplete(procedureId, index)).length;

  bool isProcedureDone(String procedureId, int stepCount) =>
      completedCount(procedureId, stepCount) == stepCount;

  /// A procedure is finished or not as a whole; steps are guidance only.
  Future<void> setProcedureDone(
    String procedureId,
    int stepCount,
    bool done,
  ) async {
    for (var index = 0; index < stepCount; index++) {
      final key = '$procedureId:$index';
      done ? _completedSteps.add(key) : _completedSteps.remove(key);
    }
    notifyListeners();
    await _preferences.setStringList(
      _completedStepsKey,
      _completedSteps.toList(),
    );
  }

  Future<void> setStepComplete(
    String procedureId,
    int stepIndex,
    bool complete,
  ) async {
    final key = '$procedureId:$stepIndex';
    if (complete) {
      _completedSteps.add(key);
    } else {
      _completedSteps.remove(key);
    }
    notifyListeners();
    await _preferences.setStringList(
      _completedStepsKey,
      _completedSteps.toList(),
    );
  }

  Future<void> resetDemo() async {
    _studentName = 'Sample Student';
    _registrationCode = '202431012345';
    _semester = 1;
    _trackedProcedures
      ..clear()
      ..addAll(_defaultTrackedProcedures);
    _trackedHappenings.clear();
    _readyDocuments
      ..clear()
      ..addAll(_defaultReadyDocuments);
    _completedSteps
      ..clear()
      ..addAll(_defaultCompletedSteps);
    notifyListeners();
    await Future.wait([
      _preferences.setString(_studentNameKey, _studentName),
      _preferences.setString(_registrationCodeKey, _registrationCode),
      _preferences.setInt(_semesterKey, _semester),
      _preferences.setStringList(_trackedProceduresKey, _trackedProcedures),
      _preferences.setStringList(_trackedHappeningsKey, const []),
      _preferences.setStringList(_readyDocumentsKey, _readyDocuments.toList()),
      _preferences.setStringList(_completedStepsKey, _completedSteps.toList()),
    ]);
  }
}
