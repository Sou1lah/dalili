import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../data.dart';
import '../widgets.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  bool _showDocuments = false;

  Future<void> _showDocument(BuildContext context, String title) async {
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(tr(context, 'sampleDocumentPreview')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(tr(context, 'close')),
          ),
        ],
      ),
    );
  }

  Future<void> _showUploadInfo(BuildContext context) async {
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(tr(context, 'upload')),
        content: Text(tr(context, 'unknownUpload')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(tr(context, 'close')),
          ),
        ],
      ),
    );
  }

  Future<void> _confirmReset(BuildContext context, DaliliAppState state) async {
    final reset = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(tr(context, 'resetDemo')),
        content: Text(tr(context, 'resetDemoConfirmation')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(tr(context, 'cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(tr(context, 'reset')),
          ),
        ],
      ),
    );
    if (reset == true && mounted) {
      await state.resetDemo();
      setState(() => _showDocuments = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<DaliliAppState>();
    final colors = Theme.of(context).colorScheme;
    final readyCount = studentDocuments
        .where((document) => state.readyDocumentIds.contains(document.id))
        .length;

    return ListView(
      padding: screenPadding(context),
      children: [
        if (_showDocuments) ...[
          Row(
            children: [
              IconButton(
                tooltip: tr(context, 'back'),
                onPressed: () => setState(() => _showDocuments = false),
                icon: const DirectionalIcon(Icons.arrow_back_rounded),
              ),
              Expanded(
                child: ScreenHeading(title: tr(context, 'studentDocuments')),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            tr(context, 'sampleLabel'),
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: colors.onSurfaceVariant),
          ),
          const SizedBox(height: 8),
          Card(
            child: Column(
              children: [
                for (var index = 0; index < studentDocuments.length; index++)
                  _DocumentRow(
                    title: tr(context, studentDocuments[index].titleKey),
                    isReady: state.readyDocumentIds.contains(
                      studentDocuments[index].id,
                    ),
                    onOpen: () => _showDocument(
                      context,
                      tr(context, studentDocuments[index].titleKey),
                    ),
                    onUpload: () => _showUploadInfo(context),
                    showDivider: index > 0,
                  ),
              ],
            ),
          ),
        ] else ...[
          ScreenHeading(title: tr(context, 'profileTitle')),
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsetsDirectional.all(12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 72,
                    height: 72,
                    decoration: BoxDecoration(
                      color: colors.primary,
                      borderRadius: BorderRadiusDirectional.circular(22),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      _initials(state.studentName),
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        color: colors.onPrimary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        TextFormField(
                          key: ValueKey('name-${state.studentName}'),
                          initialValue: state.studentName,
                          textCapitalization: TextCapitalization.words,
                          textInputAction: TextInputAction.next,
                          decoration: InputDecoration(
                            labelText: tr(context, 'fullName'),
                            isDense: true,
                          ),
                          onFieldSubmitted: state.setStudentName,
                        ),
                        const SizedBox(height: 8),
                        TextFormField(
                          key: ValueKey('code-${state.registrationCode}'),
                          initialValue: state.registrationCode,
                          textInputAction: TextInputAction.done,
                          decoration: InputDecoration(
                            labelText: tr(context, 'registrationCode'),
                            isDense: true,
                          ),
                          onFieldSubmitted: state.setRegistrationCode,
                        ),
                        if (_isScholarshipHolder(state.registrationCode)) ...[
                          const SizedBox(height: 8),
                          _StatusTag(label: tr(context, 'scholarshipHolder')),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          Card(
            child: Padding(
              padding: const EdgeInsetsDirectional.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          tr(context, 'studentDocuments'),
                          style: Theme.of(context).textTheme.titleSmall
                              ?.copyWith(fontWeight: FontWeight.w600),
                        ),
                      ),
                      _StatusTag(
                        label: '$readyCount/${studentDocuments.length}',
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  LinearProgressIndicator(
                    value: readyCount / studentDocuments.length,
                    minHeight: 5,
                    borderRadius: BorderRadius.circular(5),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '${tr(context, 'missingDocuments')}: '
                    '${studentDocuments.length - readyCount}',
                    style: Theme.of(context).textTheme.bodySmall
                        ?.copyWith(color: colors.onSurfaceVariant),
                  ),
                  const SizedBox(height: 4),
                  TextButton(
                    onPressed: () => setState(() => _showDocuments = true),
                    child: Text(tr(context, 'viewAllDocuments')),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 18),
          Card(
            child: Padding(
              padding: const EdgeInsetsDirectional.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    tr(context, 'profileSettings'),
                    style: Theme.of(context).textTheme.titleLarge
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 14),
                  _SettingLabel(label: tr(context, 'language')),
                  const SizedBox(height: 8),
                  Segmented<String>(
                    selected: state.languageCode,
                    values: const ['fr', 'ar', 'en'],
                    labels: [
                      tr(context, 'french'),
                      tr(context, 'arabic'),
                      tr(context, 'english'),
                    ],
                    onSelected: (value) => unawaited(state.setLanguage(value)),
                  ),
                  const SizedBox(height: 16),
                  _SettingLabel(label: tr(context, 'semester')),
                  const SizedBox(height: 8),
                  Segmented<int>(
                    selected: state.semester,
                    values: const [1, 2],
                    labels: [
                      '${tr(context, 'semester')} 1',
                      '${tr(context, 'semester')} 2',
                    ],
                    onSelected: (value) => unawaited(state.setSemester(value)),
                  ),
                  const SizedBox(height: 16),
                  _SettingLabel(label: tr(context, 'appearance')),
                  const SizedBox(height: 8),
                  Segmented<ThemeMode>(
                    selected: state.themeMode,
                    values: const [ThemeMode.light, ThemeMode.dark],
                    labels: [
                      tr(context, 'lightTheme'),
                      tr(context, 'darkTheme'),
                    ],
                    onSelected: (value) => unawaited(state.setThemeMode(value)),
                  ),
                  const SizedBox(height: 8),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(tr(context, 'demoMode')),
                    subtitle: Text(tr(context, 'demoModeHint')),
                    value: state.demoMode,
                    onChanged: (value) => unawaited(state.setDemoMode(value)),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 18),
          Card(
            child: Padding(
              padding: const EdgeInsetsDirectional.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    tr(context, 'assistantSettings'),
                    style: Theme.of(context).textTheme.titleLarge
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 14),
                  _SettingLabel(label: tr(context, 'answerLength')),
                  const SizedBox(height: 8),
                  Segmented<bool>(
                    selected: state.answerShort,
                    values: const [true, false],
                    labels: [
                      tr(context, 'answerShort'),
                      tr(context, 'answerFull'),
                    ],
                    onSelected: (value) =>
                        unawaited(state.setAnswerShort(value)),
                  ),
                  const SizedBox(height: 8),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(tr(context, 'listDocuments')),
                    value: state.listDocuments,
                    onChanged: (value) =>
                        unawaited(state.setListDocuments(value)),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(tr(context, 'suggestTracker')),
                    value: state.suggestTracker,
                    onChanged: (value) =>
                        unawaited(state.setSuggestTracker(value)),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    tr(context, 'assistantNote'),
                    style: Theme.of(context).textTheme.bodySmall
                        ?.copyWith(color: colors.onSurfaceVariant),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 18),
          Card(
            child: Padding(
              padding: const EdgeInsetsDirectional.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    tr(context, 'profileAboutTitle'),
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      color: colors.primary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(tr(context, 'profileAboutBody')),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          OutlinedButton(
            onPressed: () => _confirmReset(context, state),
            child: Text(tr(context, 'resetDemo')),
          ),
        ],
      ],
    );
  }
}

class _DocumentRow extends StatelessWidget {
  const _DocumentRow({
    required this.title,
    required this.isReady,
    required this.onOpen,
    required this.onUpload,
    required this.showDivider,
  });

  final String title;
  final bool isReady;
  final VoidCallback onOpen;
  final VoidCallback onUpload;
  final bool showDivider;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Column(
      children: [
        if (showDivider)
          Divider(height: 1, indent: 58, color: colors.outlineVariant),
        Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(12, 8, 8, 8),
          child: Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: colors.primaryContainer,
                  borderRadius: BorderRadiusDirectional.circular(10),
                ),
                child: Icon(
                  Icons.description_outlined,
                  color: colors.primary,
                  size: 19,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: Theme.of(context).textTheme.bodyMedium
                          ?.copyWith(fontWeight: FontWeight.w500),
                    ),
                    Text(
                      tr(
                        context,
                        isReady ? 'documentReady' : 'documentMissing',
                      ),
                      style: Theme.of(context).textTheme.bodySmall
                          ?.copyWith(color: colors.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
              TextButton(
                onPressed: isReady ? onOpen : onUpload,
                child: Text(tr(context, isReady ? 'open' : 'upload')),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _StatusTag extends StatelessWidget {
  const _StatusTag({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) =>
      StatusChip(label: label, color: Theme.of(context).colorScheme.primary);
}

class _SettingLabel extends StatelessWidget {
  const _SettingLabel({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) => Text(
    label,
    style: Theme.of(context).textTheme.titleSmall
        ?.copyWith(fontWeight: FontWeight.w500),
  );
}

String _initials(String value) {
  final parts = value.trim().split(RegExp(r'\s+'));
  if (parts.isEmpty || parts.first.isEmpty) return 'SS';
  return parts.take(2).map((part) => part.substring(0, 1).toUpperCase()).join();
}

bool _isScholarshipHolder(String code) =>
    const {'202431012345', '202431067890'}.contains(code.trim());
