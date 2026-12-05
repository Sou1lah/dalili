import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../data.dart';
import '../widgets.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({this.onAsk, this.onSources, this.onTracker, super.key});

  final ValueChanged<String>? onAsk;
  final VoidCallback? onSources;
  final VoidCallback? onTracker;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final state = context.watch<DaliliAppState>();
    final tracked = [
      for (final id in state.trackedProcedureIds)
        ...procedures.where((procedure) => procedure.id == id),
    ];

    return ListView(
      padding: const EdgeInsetsDirectional.fromSTEB(16, 20, 16, 24),
      children: [
        ScreenHeading(
          title: '${tr(context, 'homeGreeting')}, ${state.studentName.split(' ').first}',
          subtitle: tr(context, 'tagline'),
        ),
        const SizedBox(height: 16),
        _AskEntry(onTap: onAsk == null ? null : () => onAsk!('')),
        if (tracked.isNotEmpty) ...[
          SectionHeader(
            title: tr(context, 'homeInProgress'),
            actionLabel: tr(context, 'seeAll'),
            onAction: onTracker,
          ),
          _InProgressCard(procedure: tracked.first, onTap: onTracker),
        ],
        SectionHeader(title: tr(context, 'homeServices')),
        LayoutBuilder(
          builder: (context, constraints) {
            // 2 columns on phones, 3 on wider screens.
            final columns = constraints.maxWidth >= 520 ? 3 : 2;
            const gap = 10.0;
            final width = ((constraints.maxWidth - gap * (columns - 1)) / columns)
                .clamp(0.0, double.infinity);
            return Wrap(
              spacing: gap,
              runSpacing: gap,
              children: [
                for (final procedure in procedures)
                  SizedBox(
                    width: width,
                    child: _ServiceTile(
                      procedure: procedure,
                      onTap: onAsk == null
                          ? null
                          : () => onAsk!(tr(context, procedure.titleKey)),
                    ),
                  ),
              ],
            );
          },
        ),
        SectionHeader(
          title: tr(context, 'homeOfficialNotices'),
          actionLabel: tr(context, 'seeAll'),
          onAction: onSources,
        ),
        Card(
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              _NoticeRow(
                icon: Icons.event_note_outlined,
                title: tr(context, 'homeNoticeExams'),
                source: tr(context, 'homeNoticeFaculty'),
                color: colors.primary,
                onTap: onSources,
              ),
              const Divider(indent: 64),
              _NoticeRow(
                icon: Icons.description_outlined,
                title: tr(context, 'homeNoticeRegistration'),
                source: tr(context, 'homeNoticeMinistry'),
                color: colors.primary,
                onTap: onSources,
              ),
              const Divider(indent: 64),
              _NoticeRow(
                icon: Icons.account_balance_wallet_outlined,
                title: tr(context, 'homeNoticeScholarship'),
                source: tr(context, 'homeNoticeScholarshipSource'),
                color: colors.tertiary,
                onTap: onSources,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Primary action of the app, shaped like a search field.
class _AskEntry extends StatelessWidget {
  const _AskEntry({this.onTap});

  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Material(
      color: colors.primary,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(16, 16, 12, 16),
          child: Row(
            children: [
              Icon(Icons.auto_awesome_rounded, color: colors.onPrimary),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      tr(context, 'askTitle'),
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        color: colors.onPrimary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      tr(context, 'askHint'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: colors.onPrimary.withValues(alpha: 0.85),
                      ),
                    ),
                  ],
                ),
              ),
              DirectionalIcon(Icons.arrow_forward_rounded, size: 22, color: colors.onPrimary),
            ],
          ),
        ),
      ),
    );
  }
}

class _InProgressCard extends StatelessWidget {
  const _InProgressCard({required this.procedure, this.onTap});

  final ProcedureSample procedure;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final state = context.watch<DaliliAppState>();
    final steps = procedure.stepKeys.length;
    final done = state.completedCount(procedure.id, steps);
    final days = procedure.daysLeft(state.semester);
    final urgent = days <= 7;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsetsDirectional.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  IconBadge(icon: procedure.icon),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      tr(context, procedure.titleKey),
                      style: Theme.of(context).textTheme.titleSmall
                          ?.copyWith(fontWeight: FontWeight.w600),
                    ),
                  ),
                  Text(
                    '$days ${tr(context, 'daysLeft')}',
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      color: urgent ? colors.error : colors.onSurfaceVariant,
                      fontWeight: urgent ? FontWeight.w600 : FontWeight.w400,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: steps == 0 ? 0 : done / steps,
                  minHeight: 6,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                '$done/$steps ${tr(context, 'steps')}',
                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(color: colors.onSurfaceVariant),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ServiceTile extends StatelessWidget {
  const _ServiceTile({required this.procedure, this.onTap});

  final ProcedureSample procedure;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Card(
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 96),
        child: Padding(
          padding: const EdgeInsetsDirectional.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              IconBadge(icon: procedure.icon),
              const SizedBox(height: 10),
              Text(
                tr(context, procedure.titleKey),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodyMedium
                    ?.copyWith(fontWeight: FontWeight.w600),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _NoticeRow extends StatelessWidget {
  const _NoticeRow({
    required this.icon,
    required this.title,
    required this.source,
    required this.color,
    this.onTap,
  });

  final IconData icon;
  final String title;
  final String source;
  final Color color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    child: Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(12, 12, 12, 12),
      child: Row(
        children: [
          IconBadge(icon: icon, color: color),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodyMedium
                      ?.copyWith(fontWeight: FontWeight.w500),
                ),
                const SizedBox(height: 2),
                Text(
                  source,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          const DirectionalIcon(Icons.chevron_right_rounded, size: 20),
        ],
      ),
    ),
  );
}
