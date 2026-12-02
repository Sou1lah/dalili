import 'package:material_ui/material_ui.dart';

import '../data.dart';
import '../widgets.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({this.onAsk, this.onSources, super.key});

  final ValueChanged<String>? onAsk;
  final VoidCallback? onSources;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return ListView(
      padding: const EdgeInsetsDirectional.fromSTEB(16, 16, 16, 24),
      children: [
        Text(
          tr(context, 'homeServices'),
          style: Theme.of(context).textTheme.titleLarge
              ?.copyWith(fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 8),
        Card(
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              for (var index = 0; index < procedures.length; index++) ...[
                if (index > 0)
                  Divider(height: 1, indent: 62, color: colors.outlineVariant),
                _ServiceRow(
                  procedure: procedures[index],
                  onTap: onAsk == null
                      ? null
                      : () => onAsk!(tr(context, procedures[index].titleKey)),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 20),
        Text(
          tr(context, 'homeOfficialNotices'),
          style: Theme.of(context).textTheme.titleLarge
              ?.copyWith(fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 8),
        Card(
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              _NoticeRow(
                icon: Icons.notifications_none_rounded,
                title: tr(context, 'homeNoticeExams'),
                source: tr(context, 'homeNoticeFaculty'),
                color: colors.primary,
                onTap: onSources,
              ),
              Divider(height: 1, indent: 66, color: colors.outlineVariant),
              _NoticeRow(
                icon: Icons.description_outlined,
                title: tr(context, 'homeNoticeRegistration'),
                source: tr(context, 'homeNoticeMinistry'),
                color: colors.primary,
                onTap: onSources,
              ),
              Divider(height: 1, indent: 66, color: colors.outlineVariant),
              _NoticeRow(
                icon: Icons.card_giftcard_rounded,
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

class _ServiceRow extends StatelessWidget {
  const _ServiceRow({required this.procedure, this.onTap});

  final ProcedureSample procedure;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 60),
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(12, 8, 12, 8),
          child: Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: colors.primaryContainer,
                  borderRadius: BorderRadiusDirectional.circular(10),
                ),
                child: Icon(procedure.icon, color: colors.primary, size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  tr(context, procedure.titleKey),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodyMedium
                      ?.copyWith(fontWeight: FontWeight.w500),
                ),
              ),
              const SizedBox(width: 8),
              const DirectionalIcon(Icons.chevron_right_rounded, size: 20),
            ],
          ),
        ),
      ),
    );
  }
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
      padding: const EdgeInsetsDirectional.fromSTEB(12, 10, 12, 10),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadiusDirectional.circular(10),
            ),
            child: Icon(icon, color: color, size: 19),
          ),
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
                const SizedBox(height: 3),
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
