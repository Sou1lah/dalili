import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../data.dart';
import '../widgets.dart';

class TrackerScreen extends StatelessWidget {
  const TrackerScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<DaliliAppState>();
    final tracked = trackedProcedureCatalog
        .where((procedure) => state.trackedProcedureIds.contains(procedure.id))
        .toList(growable: false);
    final available = trackedProcedureCatalog
        .where((procedure) => !state.trackedProcedureIds.contains(procedure.id))
        .toList(growable: false);
    final trackedHappenings = happenings
        .where((item) => state.trackedHappeningIds.contains(item.id))
        .toList(growable: false);

    final totalSteps = tracked.fold<int>(
      0,
      (total, procedure) => total + procedure.stepKeys.length,
    );
    final completedSteps = tracked.fold<int>(
      0,
      (total, procedure) =>
          total + state.completedCount(procedure.id, procedure.stepKeys.length),
    );
    final progress = totalSteps == 0 ? 0 : completedSteps / totalSteps;
    final colors = Theme.of(context).colorScheme;

    return ListView(
      padding: const EdgeInsetsDirectional.fromSTEB(16, 16, 16, 24),
      children: [
        ScreenHeading(title: tr(context, 'tracker')),
        if (tracked.isNotEmpty) ...[
          const SizedBox(height: 14),
          _ProgressSummary(
            progress: progress.toDouble(),
            completedSteps: completedSteps,
            totalSteps: totalSteps,
          ),
        ],
        if (tracked.isEmpty && trackedHappenings.isEmpty)
          Padding(
            padding: const EdgeInsetsDirectional.only(top: 28),
            child: Text(
              tr(context, 'trackerEmpty'),
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium
                  ?.copyWith(color: colors.onSurfaceVariant),
            ),
          ),
        if (tracked.isNotEmpty) SectionHeader(title: tr(context, 'procedures')),
        for (final procedure in tracked)
          _ProcedureCard(
            procedure: procedure,
            state: state,
            onRemove: () => _removeProcedure(context, state, procedure.id),
          ),
        if (trackedHappenings.isNotEmpty)
          SectionHeader(title: tr(context, 'discoverHappening')),
        for (final item in trackedHappenings)
          _HappeningTrackerCard(
            item: item,
            onRemove: () => _removeHappening(context, state, item.id),
          ),
        if (available.isNotEmpty) ...[
          SectionHeader(title: tr(context, 'addToTracker')),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final procedure in available)
                ActionChip(
                  avatar: Icon(procedure.icon, size: 18),
                  label: Text(tr(context, procedure.titleKey)),
                  onPressed: () => state.setProcedureTracked(procedure.id, true),
                ),
            ],
          ),
        ],
      ],
    );
  }

  void _removeProcedure(BuildContext context, DaliliAppState state, String id) {
    state.setProcedureTracked(id, false);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(tr(context, 'removedFromTracker')),
          action: SnackBarAction(
            label: tr(context, 'undo'),
            onPressed: () => state.setProcedureTracked(id, true),
          ),
        ),
      );
  }

  void _removeHappening(BuildContext context, DaliliAppState state, String id) {
    state.setHappeningTracked(id, false);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(tr(context, 'removedFromTracker')),
          action: SnackBarAction(
            label: tr(context, 'undo'),
            onPressed: () => state.setHappeningTracked(id, true),
          ),
        ),
      );
  }
}

class _ProgressSummary extends StatelessWidget {
  const _ProgressSummary({
    required this.progress,
    required this.completedSteps,
    required this.totalSteps,
  });

  final double progress;
  final int completedSteps;
  final int totalSteps;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Card(
      color: colors.primaryContainer,
      child: Padding(
        padding: const EdgeInsetsDirectional.all(16),
        child: Row(
          children: [
            SizedBox(
              width: 56,
              height: 56,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  SizedBox.expand(
                    child: CircularProgressIndicator(
                      value: progress,
                      strokeWidth: 6,
                      backgroundColor: colors.surface,
                    ),
                  ),
                  Text(
                    '${(progress * 100).round()}%',
                    style: Theme.of(context).textTheme.labelLarge
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${tr(context, 'trackerSubtitle')}: ${(progress * 100).round()}%',
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: colors.onPrimaryContainer,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '$completedSteps/$totalSteps ${tr(context, 'steps')}',
                    style: Theme.of(context).textTheme.bodySmall
                        ?.copyWith(color: colors.onPrimaryContainer),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ProcedureCard extends StatelessWidget {
  const _ProcedureCard({
    required this.procedure,
    required this.state,
    required this.onRemove,
  });

  final ProcedureSample procedure;
  final DaliliAppState state;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final steps = procedure.stepKeys;
    final completed = state.completedCount(procedure.id, steps.length);
    final progress = completed / steps.length;
    final colors = Theme.of(context).colorScheme;
    final missingDocuments = procedure.requiredDocumentIds
        .where((id) => !state.readyDocumentIds.contains(id))
        .length;

    return Card(
      margin: const EdgeInsetsDirectional.only(top: 12),
      child: Padding(
        padding: const EdgeInsetsDirectional.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: colors.primaryContainer,
                    borderRadius: BorderRadiusDirectional.circular(10),
                  ),
                  child: Icon(procedure.icon, color: colors.primary, size: 19),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        tr(context, procedure.titleKey),
                        style: Theme.of(context).textTheme.titleSmall
                            ?.copyWith(fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        tr(context, procedure.whereKey),
                        style: Theme.of(context).textTheme.bodySmall
                            ?.copyWith(color: colors.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: tr(context, 'removeFromTracker'),
                  onPressed: onRemove,
                  icon: const Icon(Icons.delete_outline_rounded),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                _TrackerTag(
                  label:
                      '${procedure.daysLeft(state.semester)} '
                      '${tr(context, 'daysLeft')}',
                  tone: procedure.daysLeft(state.semester) <= 7
                      ? colors.error
                      : colors.primary,
                ),
                _TrackerTag(
                  label: completed == steps.length
                      ? tr(context, 'complete')
                      : '$completed/${steps.length} ${tr(context, 'steps')}',
                  tone: completed == steps.length
                      ? colors.tertiary
                      : colors.onSurfaceVariant,
                ),
                if (procedure.requiredDocumentIds.isNotEmpty)
                  _TrackerTag(
                    label: missingDocuments == 0
                        ? tr(context, 'documentsReady')
                        : '$missingDocuments ${tr(context, 'missingDocuments')}',
                    tone: missingDocuments == 0
                        ? colors.tertiary
                        : colors.error,
                  ),
              ],
            ),
            const SizedBox(height: 8),
            LinearProgressIndicator(
              value: progress,
              minHeight: 5,
              borderRadius: BorderRadius.circular(5),
            ),
            if (procedure.requiredDocumentIds.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                tr(context, 'requiredDocuments'),
                style: Theme.of(context).textTheme.labelMedium,
              ),
              const SizedBox(height: 4),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final documentId in procedure.requiredDocumentIds)
                    _TrackerTag(
                      label:
                          '${state.readyDocumentIds.contains(documentId) ? '✓' : '×'} '
                          '${tr(context, _documentTitleKey(documentId))}',
                      tone: state.readyDocumentIds.contains(documentId)
                          ? colors.tertiary
                          : colors.error,
                    ),
                ],
              ),
            ],
            const SizedBox(height: 6),
            for (var index = 0; index < steps.length; index++)
              CheckboxListTile(
                value: state.isStepComplete(procedure.id, index),
                onChanged: (value) =>
                    state.setStepComplete(procedure.id, index, value ?? false),
                title: Text(
                  tr(context, steps[index]),
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                dense: true,
                visualDensity: VisualDensity.compact,
              ),
          ],
        ),
      ),
    );
  }
}

class _HappeningTrackerCard extends StatelessWidget {
  const _HappeningTrackerCard({required this.item, required this.onRemove});

  final HappeningSample item;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Card(
      margin: const EdgeInsetsDirectional.only(top: 12),
      child: Padding(
        padding: const EdgeInsetsDirectional.all(14),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    tr(context, item.titleKey),
                    style: Theme.of(context).textTheme.titleSmall
                        ?.copyWith(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${tr(context, item.kindKey)} · ${item.daysLeft} '
                    '${tr(context, 'daysLeft')}',
                    style: Theme.of(context).textTheme.bodySmall
                        ?.copyWith(color: colors.onSurfaceVariant),
                  ),
                ],
              ),
            ),
            IconButton(
              tooltip: tr(context, 'removeFromTracker'),
              onPressed: onRemove,
              icon: const Icon(Icons.delete_outline_rounded),
            ),
          ],
        ),
      ),
    );
  }
}

class _TrackerTag extends StatelessWidget {
  const _TrackerTag({required this.label, required this.tone});

  final String label;
  final Color tone;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsetsDirectional.symmetric(horizontal: 7, vertical: 3),
    decoration: BoxDecoration(
      border: Border.all(color: tone),
      borderRadius: BorderRadius.circular(4),
    ),
    child: Text(
      label,
      style: Theme.of(context).textTheme.labelSmall
          ?.copyWith(color: tone, fontWeight: FontWeight.w500),
    ),
  );
}

String _documentTitleKey(String id) =>
    'document${id[0].toUpperCase()}${id.substring(1)}';
