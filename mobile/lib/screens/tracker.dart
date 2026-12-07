import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../data.dart';
import '../widgets.dart';

enum _Filter { procedures, events, reminders }

class TrackerScreen extends StatefulWidget {
  const TrackerScreen({this.onAsk, super.key});

  final ValueChanged<String>? onAsk;

  @override
  State<TrackerScreen> createState() => _TrackerScreenState();
}

class _TrackerScreenState extends State<TrackerScreen> {
  _Filter? _filter;
  final Set<String> _expanded = {};

  void _toggle(String key) => setState(
    () => _expanded.contains(key) ? _expanded.remove(key) : _expanded.add(key),
  );

  void _removed(VoidCallback undo) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(tr(context, 'removedFromTracker')),
          action: SnackBarAction(label: tr(context, 'undo'), onPressed: undo),
        ),
      );
  }

  List<String> _missing(DaliliAppState state, List<String> documentIds) => [
    for (final id in documentIds)
      if (!state.readyDocumentIds.contains(id))
        tr(context, documentTitleKey(id)),
  ];

  Widget _procedureCard(DaliliAppState state, ProcedureSample procedure) {
    final steps = procedure.stepKeys;
    final done = state.isProcedureDone(procedure.id, steps.length);
    final days = procedure.daysLeft(state.semester);
    final key = 'p-${procedure.id}';
    final title = tr(context, procedure.titleKey);
    return _TaskCard(
      icon: procedure.icon,
      title: title,
      subtitle: tr(context, procedure.whereKey),
      days: done ? null : days,
      missing: done ? const [] : _missing(state, procedure.requiredDocumentIds),
      expanded: _expanded.contains(key),
      onToggle: () => _toggle(key),
      details: [
        _KeyValue(tr(context, 'deadline'), longDate(context, days)),
        _Label(tr(context, 'stepsTitle')),
        for (final step in steps) _Bullet(tr(context, step)),
      ],
      primaryLabel: tr(context, done ? 'reopen' : 'markDone'),
      onPrimary: () =>
          state.setProcedureDone(procedure.id, steps.length, !done),
      onAsk: widget.onAsk == null ? null : () => widget.onAsk!(title),
      onRemove: () {
        state.setProcedureTracked(procedure.id, false);
        _removed(() => state.setProcedureTracked(procedure.id, true));
      },
    );
  }

  Widget _happeningCard(DaliliAppState state, HappeningSample item) {
    final isEvent = item.kindKey == 'event';
    final key = 'h-${item.id}';
    final title = tr(context, item.titleKey);
    return _TaskCard(
      icon: isEvent ? Icons.event_outlined : Icons.lightbulb_outline_rounded,
      title: title,
      subtitle: tr(context, item.kindKey),
      days: item.daysLeft,
      missing: _missing(state, item.requiredDocuments),
      expanded: _expanded.contains(key),
      onToggle: () => _toggle(key),
      details: [
        Text(tr(context, item.descriptionKey)),
        const SizedBox(height: 10),
        _KeyValue(
          tr(context, isEvent ? 'eventDate' : 'deadline'),
          longDate(context, item.daysLeft),
        ),
      ],
      onAsk: widget.onAsk == null ? null : () => widget.onAsk!(title),
      onRemove: () {
        state.setHappeningTracked(item.id, false);
        _removed(() => state.setHappeningTracked(item.id, true));
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<DaliliAppState>();
    final colors = Theme.of(context).colorScheme;
    final tracked = trackedProcedureCatalog
        .where((procedure) => state.trackedProcedureIds.contains(procedure.id))
        .toList(growable: false);
    final available = trackedProcedureCatalog
        .where((procedure) => !state.trackedProcedureIds.contains(procedure.id))
        .toList(growable: false);
    bool isDone(ProcedureSample procedure) =>
        state.isProcedureDone(procedure.id, procedure.stepKeys.length);
    final open = tracked.where((p) => !isDone(p)).toList(growable: false);
    final finished = tracked.where(isDone).toList(growable: false);
    final trackedHappenings = happenings
        .where((item) => state.trackedHappeningIds.contains(item.id))
        .toList(growable: false);
    final events = trackedHappenings
        .where((item) => item.kindKey == 'event')
        .toList(growable: false);
    final reminders = trackedHappenings
        .where((item) => item.kindKey != 'event')
        .toList(growable: false);
    final progress = tracked.isEmpty ? 0 : finished.length / tracked.length;

    // Soonest first, whatever the type.
    final cards = <(int, Widget)>[
      if (_filter == null || _filter == _Filter.procedures)
        for (final procedure in open)
          (
            procedure.daysLeft(state.semester),
            _procedureCard(state, procedure),
          ),
      if (_filter == null || _filter == _Filter.events)
        for (final item in events) (item.daysLeft, _happeningCard(state, item)),
      if (_filter == null || _filter == _Filter.reminders)
        for (final item in reminders)
          (item.daysLeft, _happeningCard(state, item)),
    ]..sort((a, b) => a.$1.compareTo(b.$1));

    final stats = [
      (_Filter.procedures, Icons.checklist_rounded, 'procedures', open.length),
      (_Filter.events, Icons.event_outlined, 'events', events.length),
      (
        _Filter.reminders,
        Icons.notifications_none_rounded,
        'reminders',
        reminders.length,
      ),
    ];

    return ListView(
      padding: screenPadding(context),
      children: [
        ScreenHeading(
          title: tr(context, 'tracker'),
          subtitle:
              '${tr(context, 'trackerSubtitle')}: ${(progress * 100).round()}%',
        ),
        const SizedBox(height: 14),
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (index, stat) in stats.indexed) ...[
                if (index > 0) const SizedBox(width: 10),
                Expanded(
                  child: _StatTile(
                    icon: stat.$2,
                    label: tr(context, stat.$3),
                    count: stat.$4,
                    selected: _filter == stat.$1,
                    onTap: () => setState(
                      () => _filter = _filter == stat.$1 ? null : stat.$1,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        if (cards.isEmpty)
          Padding(
            padding: const EdgeInsetsDirectional.only(top: 28, bottom: 8),
            child: Text(
              tr(context, 'trackerEmpty'),
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium
                  ?.copyWith(color: colors.onSurfaceVariant),
            ),
          ),
        for (final card in cards)
          Padding(
            padding: const EdgeInsetsDirectional.only(top: 12),
            child: card.$2,
          ),
        if (finished.isNotEmpty &&
            (_filter == null || _filter == _Filter.procedures)) ...[
          SectionTitle(tr(context, 'completedSection')),
          for (final procedure in finished)
            Padding(
              padding: const EdgeInsetsDirectional.only(bottom: 12),
              child: _procedureCard(state, procedure),
            ),
        ],
        if (available.isNotEmpty) ...[
          SectionTitle(tr(context, 'addProcedure')),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final procedure in available)
                ActionChip(
                  avatar: Icon(
                    Icons.add_rounded,
                    size: 18,
                    color: colors.primary,
                  ),
                  label: Text(tr(context, procedure.titleKey)),
                  onPressed: () =>
                      state.setProcedureTracked(procedure.id, true),
                ),
            ],
          ),
        ],
      ],
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({
    required this.icon,
    required this.label,
    required this.count,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final int count;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final radius = BorderRadius.circular(18);
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: colors.primary.withValues(alpha: selected ? 0.2 : 0.08),
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: BorderSide(
            color: selected ? colors.primary : colors.outlineVariant,
            width: selected ? 2 : 1,
          ),
        ),
        child: InkWell(
          borderRadius: radius,
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsetsDirectional.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    IconTile(icon, size: 30),
                    const SizedBox(width: 10),
                    Text(
                      '$count',
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  label,
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Collapsed: what, where, and how long is left. Tap for the details.
class _TaskCard extends StatelessWidget {
  const _TaskCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.days,
    required this.missing,
    required this.expanded,
    required this.onToggle,
    required this.details,
    required this.onRemove,
    this.primaryLabel,
    this.onPrimary,
    this.onAsk,
  });

  final IconData icon;
  final String title;
  final String subtitle;

  /// Null once the task is finished.
  final int? days;
  final List<String> missing;
  final bool expanded;
  final VoidCallback onToggle;
  final List<Widget> details;
  final VoidCallback onRemove;
  final String? primaryLabel;
  final VoidCallback? onPrimary;
  final VoidCallback? onAsk;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            button: true,
            expanded: expanded,
            child: InkWell(
              onTap: onToggle,
              child: Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(16, 16, 16, 12),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    IconTile(icon),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            subtitle,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    if (days != null)
                      Countdown(days: days!)
                    else
                      StatusChip(
                        label: tr(context, 'complete'),
                        color: colors.primary,
                        icon: Icons.check_rounded,
                      ),
                  ],
                ),
              ),
            ),
          ),
          if (missing.isNotEmpty)
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(16, 0, 16, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${tr(context, 'missing')} (${missing.length})',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final name in missing)
                        StatusChip(
                          label: name,
                          color: colors.error,
                          icon: Icons.close_rounded,
                        ),
                    ],
                  ),
                ],
              ),
            ),
          if (expanded) ...[
            Divider(indent: 16, endIndent: 16, color: colors.outlineVariant),
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(16, 14, 16, 4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: details,
              ),
            ),
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(16, 8, 8, 12),
              child: Row(
                children: [
                  if (primaryLabel != null)
                    Flexible(
                      child: FilledButton.tonal(
                        onPressed: onPrimary,
                        child: Text(primaryLabel!),
                      ),
                    ),
                  if (onAsk != null)
                    Flexible(
                      child: TextButton(
                        onPressed: onAsk,
                        child: Text(tr(context, 'askAboutThis')),
                      ),
                    ),
                  const Spacer(),
                  IconButton(
                    tooltip: tr(context, 'removeFromTracker'),
                    onPressed: onRemove,
                    icon: const Icon(Icons.delete_outline_rounded),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _KeyValue extends StatelessWidget {
  const _KeyValue(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: theme.textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }
}

class _Label extends StatelessWidget {
  const _Label(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsetsDirectional.only(top: 12, bottom: 4),
    child: Text(
      text,
      style: Theme.of(context).textTheme.bodySmall
          ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
    ),
  );
}

class _Bullet extends StatelessWidget {
  const _Bullet(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsetsDirectional.only(top: 4),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsetsDirectional.only(top: 8, start: 4, end: 10),
          child: Container(
            width: 5,
            height: 5,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Theme.of(context).colorScheme.onSurface,
            ),
          ),
        ),
        Expanded(child: Text(text)),
      ],
    ),
  );
}
