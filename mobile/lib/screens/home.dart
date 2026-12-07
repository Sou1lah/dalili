import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../data.dart';
import '../theme.dart';
import '../widgets.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({this.onAsk, this.onSources, this.onTracker, super.key});

  final ValueChanged<String>? onAsk;
  final VoidCallback? onSources;
  final VoidCallback? onTracker;

  @override
  Widget build(BuildContext context) {
    final state = context.watch<DaliliAppState>();
    final colors = Theme.of(context).colorScheme;
    final open =
        trackedProcedureCatalog
            .where(
              (procedure) =>
                  state.trackedProcedureIds.contains(procedure.id) &&
                  !state.isProcedureDone(
                    procedure.id,
                    procedure.stepKeys.length,
                  ),
            )
            .toList()
          ..sort(
            (a, b) => a
                .daysLeft(state.semester)
                .compareTo(b.daysLeft(state.semester)),
          );

    return ListView(
      padding: screenPadding(context),
      children: [
        ScreenHeading(title: tr(context, 'home')),
        if (open.isNotEmpty) ...[
          const SizedBox(height: 14),
          _NextUp(procedure: open.first, state: state, onTap: onTracker),
        ],
        SectionTitle(tr(context, 'homeServices')),
        for (var index = 0; index < procedures.length; index += 2)
          Padding(
            padding: const EdgeInsetsDirectional.only(bottom: 10),
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final procedure in procedures.skip(index).take(2)) ...[
                    if (procedure != procedures[index])
                      const SizedBox(width: 10),
                    Expanded(
                      child: _ServiceTile(
                        procedure: procedure,
                        onTap: onAsk == null
                            ? null
                            : () => onAsk!(tr(context, procedure.titleKey)),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        SectionTitle(tr(context, 'homeOfficialNotices')),
        Card(
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              _NoticeRow(
                icon: Icons.notifications_none_rounded,
                title: tr(context, 'homeNoticeExams'),
                source: tr(context, 'homeNoticeFaculty'),
                onTap: onSources,
              ),
              Divider(height: 1, indent: 68, color: colors.outlineVariant),
              _NoticeRow(
                icon: Icons.description_outlined,
                title: tr(context, 'homeNoticeRegistration'),
                source: tr(context, 'homeNoticeMinistry'),
                onTap: onSources,
              ),
              Divider(height: 1, indent: 68, color: colors.outlineVariant),
              _NoticeRow(
                icon: Icons.card_giftcard_rounded,
                title: tr(context, 'homeNoticeScholarship'),
                source: tr(context, 'homeNoticeScholarshipSource'),
                onTap: onSources,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// The nearest open deadline: what, what is missing, and by when.
class _NextUp extends StatelessWidget {
  const _NextUp({required this.procedure, required this.state, this.onTap});

  final ProcedureSample procedure;
  final DaliliAppState state;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    const onCard = Colors.white;
    final days = procedure.daysLeft(state.semester);
    final missing = procedure.requiredDocumentIds
        .where((id) => !state.readyDocumentIds.contains(id))
        .length;
    final radius = BorderRadius.circular(28);
    return Material(
      borderRadius: radius,
      clipBehavior: Clip.antiAlias,
      elevation: 6,
      shadowColor: Colors.black.withValues(alpha: 0.4),
      child: Ink(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: AlignmentDirectional.topStart,
            end: AlignmentDirectional.bottomEnd,
            colors: [
              DaliliPalette.primary,
              DaliliPalette.deepPrimary,
              Color(0xFF07482A),
            ],
          ),
        ),
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsetsDirectional.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  tr(context, procedure.titleKey),
                  style: theme.textTheme.titleLarge?.copyWith(
                    color: onCard,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  missing > 0
                      ? '$missing ${tr(context, 'missingDocuments')}'
                      : tr(context, procedure.whereKey),
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: onCard.withValues(alpha: 0.9),
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsetsDirectional.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: onCard.withValues(alpha: 0.18),
                        borderRadius: BorderRadius.circular(99),
                        border: Border.all(
                          color: onCard.withValues(alpha: 0.35),
                        ),
                      ),
                      child: Text(
                        daysLeftLabel(context, days),
                        style: theme.textTheme.labelLarge?.copyWith(
                          color: onCard,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const Spacer(),
                    Text(
                      shortDate(context, days),
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: onCard,
                      ),
                    ),
                  ],
                ),
              ],
            ),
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
      child: Padding(
        padding: const EdgeInsetsDirectional.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            IconTile(procedure.icon, size: 36),
            const SizedBox(height: 12),
            Text(
              tr(context, procedure.titleKey),
              style: Theme.of(context).textTheme.titleSmall
                  ?.copyWith(fontWeight: FontWeight.w600),
            ),
          ],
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
    this.onTap,
  });

  final IconData icon;
  final String title;
  final String source;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    child: Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(14, 12, 12, 12),
      child: Row(
        children: [
          IconTile(icon, size: 40),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: Theme.of(context).textTheme.bodyLarge
                      ?.copyWith(fontWeight: FontWeight.w600),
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
