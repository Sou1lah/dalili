import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import 'app_state.dart';
import 'data.dart';
import 'models.dart';
import 'strings.dart';

String tr(BuildContext context, String key) =>
    textFor(context.read<DaliliAppState>().languageCode, key);

class ScreenHeading extends StatelessWidget {
  const ScreenHeading({required this.title, this.subtitle, super.key});

  final String title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Semantics(
        header: true,
        child: Text(
          title,
          style: Theme.of(context).textTheme.headlineLarge
              ?.copyWith(fontWeight: FontWeight.w700, letterSpacing: -0.6),
        ),
      ),
      if (subtitle != null) ...[
        const SizedBox(height: 4),
        Text(
          subtitle!,
          style: Theme.of(context).textTheme.bodyMedium
              ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
        ),
      ],
    ],
  );
}

class SampleNotice extends StatelessWidget {
  const SampleNotice({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsetsDirectional.all(12),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Row(
        children: [
          Icon(Icons.info_outline_rounded, color: colors.primary, size: 19),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              tr(context, 'sampleLabel'),
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class SourceChip extends StatelessWidget {
  const SourceChip({required this.source, this.citationIndex, super.key});

  final SourceRef source;
  final int? citationIndex;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final avatar = citationIndex == null
        ? Icon(Icons.description_outlined, size: 18, color: colors.primary)
        : Text('S$citationIndex');
    final label = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(source.file, maxLines: 1, overflow: TextOverflow.ellipsis),
        if (source.issuer != null)
          Text(
            source.issuer!,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.labelSmall,
          ),
        if (source.articleRef != null || source.sectionRef != null)
          Text(
            source.articleRef ?? source.sectionRef!,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.labelSmall,
          ),
        if (source.page != null)
          Text(
            '${tr(context, 'pageShort')} ${source.page}'
            '${source.pageEnd != null && source.pageEnd != source.page ? '–${source.pageEnd}' : ''}',
            style: Theme.of(context).textTheme.labelSmall,
          ),
        if (source.url != null)
          Text(
            source.url!,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.labelSmall,
          ),
      ],
    );
    if (source.url == null) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 24,
            child: Padding(
              padding: const EdgeInsetsDirectional.only(top: 2),
              child: avatar,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(child: label),
        ],
      );
    }
    return ActionChip(
      avatar: avatar,
      label: label,
      onPressed: () => unawaited(_openSource(context, source.url!)),
    );
  }

  Future<void> _openSource(BuildContext context, String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(tr(context, 'sourceOpenFailed'))));
      return;
    }
    try {
      final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!opened && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(tr(context, 'sourceOpenFailed'))),
        );
      }
    } on PlatformException {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(tr(context, 'sourceOpenFailed'))),
        );
      }
    }
  }
}

class VerificationNote extends StatelessWidget {
  const VerificationNote({super.key});

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsetsDirectional.all(12),
    decoration: BoxDecoration(
      color: Theme.of(context).colorScheme.surface,
      borderRadius: BorderRadiusDirectional.circular(10),
      border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(
          Icons.fact_check_outlined,
          size: 19,
          color: Theme.of(context).colorScheme.primary,
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            tr(context, 'verifyNote'),
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      ],
    ),
  );
}

class ProcedureTile extends StatelessWidget {
  const ProcedureTile({required this.procedure, super.key});

  final ProcedureSample procedure;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsetsDirectional.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: colors.primaryContainer,
                borderRadius: BorderRadiusDirectional.circular(14),
              ),
              child: Icon(procedure.icon, color: colors.primary),
            ),
            const Spacer(),
            Text(
              tr(context, procedure.titleKey),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.titleSmall
                  ?.copyWith(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 5),
            Text(
              tr(context, 'sample'),
              style: Theme.of(context).textTheme.labelSmall
                  ?.copyWith(color: colors.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }
}

class DirectionalIcon extends StatelessWidget {
  const DirectionalIcon(this.icon, {this.size = 22, super.key});

  final IconData icon;
  final double size;

  @override
  Widget build(BuildContext context) => Transform.flip(
    flipX: Directionality.of(context) == TextDirection.rtl,
    child: Icon(icon, size: size),
  );
}

/// Page padding that clears the floating tab bar: with `extendBody` the
/// scaffold reports the bar's height as bottom padding.
EdgeInsetsDirectional screenPadding(BuildContext context) =>
    EdgeInsetsDirectional.fromSTEB(
      16,
      12,
      16,
      MediaQuery.paddingOf(context).bottom + 16,
    );

DateTime _dateIn(int days) => DateTime.now().add(Duration(days: days));

String shortDate(BuildContext context, int days) =>
    MaterialLocalizations.of(context).formatShortMonthDay(_dateIn(days));

String longDate(BuildContext context, int days) =>
    MaterialLocalizations.of(context).formatFullDate(_dateIn(days));

String daysLeftLabel(BuildContext context, int days) =>
    '$days ${tr(context, 'daysLeft')}';

String documentTitleKey(String id) =>
    'document${id[0].toUpperCase()}${id.substring(1)}';

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.title, {super.key});

  final String title;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsetsDirectional.only(top: 22, bottom: 10),
    child: Semantics(
      header: true,
      child: Text(
        title,
        style: Theme.of(context).textTheme.titleLarge
            ?.copyWith(fontWeight: FontWeight.w700, letterSpacing: -0.2),
      ),
    ),
  );
}

/// Green rounded square that carries an icon.
class IconTile extends StatelessWidget {
  const IconTile(this.icon, {this.size = 44, super.key});

  final IconData icon;
  final double size;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(size * 0.28),
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color.lerp(colors.primary, Colors.white, 0.24)!,
            colors.primary,
          ],
        ),
      ),
      child: Icon(icon, color: colors.onPrimary, size: size * 0.5),
    );
  }
}

/// Small tinted pill. Used only for missing items and important statuses.
class StatusChip extends StatelessWidget {
  const StatusChip({
    required this.label,
    required this.color,
    this.icon,
    super.key,
  });

  final String label;
  final Color color;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsetsDirectional.symmetric(horizontal: 10, vertical: 5),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.12),
      borderRadius: BorderRadius.circular(99),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null) ...[
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 5),
        ],
        Flexible(
          child: Text(
            label,
            style: Theme.of(context).textTheme.labelMedium
                ?.copyWith(color: color, fontWeight: FontWeight.w600),
          ),
        ),
      ],
    ),
  );
}

/// Days left in bold with the date underneath; red at seven days or less.
class Countdown extends StatelessWidget {
  const Countdown({required this.days, super.key});

  final int days;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Text(
          daysLeftLabel(context, days),
          style: Theme.of(context).textTheme.titleSmall?.copyWith(
            color: days <= 7 ? colors.error : colors.primary,
            fontWeight: FontWeight.w700,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
        const SizedBox(height: 2),
        Text(
          shortDate(context, days),
          style: Theme.of(context).textTheme.labelSmall
              ?.copyWith(color: colors.onSurfaceVariant),
        ),
      ],
    );
  }
}

/// iOS-style segmented control.
class Segmented<T> extends StatelessWidget {
  const Segmented({
    required this.selected,
    required this.values,
    required this.labels,
    required this.onSelected,
    super.key,
  });

  final T selected;
  final List<T> values;
  final List<String> labels;
  final ValueChanged<T> onSelected;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(DaliliSegment.radius),
      ),
      child: Row(
        children: [
          for (var index = 0; index < values.length; index++)
            Expanded(
              child: Semantics(
                button: true,
                selected: selected == values[index],
                child: Material(
                  color: selected == values[index]
                      ? (isDark
                            ? Colors.white.withValues(alpha: 0.16)
                            : colors.surface)
                      : Colors.transparent,
                  elevation: selected == values[index] && !isDark ? 1 : 0,
                  shadowColor: Colors.black.withValues(alpha: 0.3),
                  borderRadius: BorderRadius.circular(DaliliSegment.radius - 3),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(
                      DaliliSegment.radius - 3,
                    ),
                    onTap: () => onSelected(values[index]),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 42),
                      child: Center(
                        child: Padding(
                          padding: const EdgeInsetsDirectional.symmetric(
                            horizontal: 6,
                            vertical: 6,
                          ),
                          child: Text(
                            labels[index],
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.labelLarge
                                ?.copyWith(
                                  fontWeight: selected == values[index]
                                      ? FontWeight.w600
                                      : FontWeight.w500,
                                  color: selected == values[index]
                                      ? colors.onSurface
                                      : colors.onSurfaceVariant,
                                ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

abstract final class DaliliSegment {
  static const radius = 13.0;
}
