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
      Text(
        title,
        style: Theme.of(context).textTheme.headlineSmall
            ?.copyWith(fontWeight: FontWeight.w600, letterSpacing: -0.3),
      ),
      if (subtitle != null) ...[
        const SizedBox(height: 4),
        Text(
          subtitle!,
          style: Theme.of(context).textTheme.bodySmall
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
    final text = Theme.of(context).textTheme;
    final article = source.articleRef;
    final meta = [
      if (article != null)
        'Art. $article'
      else if (source.sectionRef != null)
        source.sectionRef!,
      if (source.page != null)
        '${tr(context, 'pageShort')} ${source.page}'
            '${source.pageEnd != null && source.pageEnd != source.page ? '–${source.pageEnd}' : ''}',
    ].join(' · ');
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: source.url == null
          ? null
          : () => unawaited(_openSource(context, source.url!)),
      child: Padding(
        padding: const EdgeInsetsDirectional.symmetric(
          vertical: 6,
          horizontal: 4,
        ),
        child: Row(
          children: [
            Container(
              width: 28,
              height: 22,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: colors.primaryContainer,
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                citationIndex == null ? '•' : 'S$citationIndex',
                style: text.labelSmall?.copyWith(
                  color: colors.onPrimaryContainer,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    source.file,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: text.bodySmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(text: meta),
                        if (!source.trusted)
                          TextSpan(
                            text:
                                '${meta.isEmpty ? '' : ' · '}${tr(context, 'unverifiedSource')}',
                            style: TextStyle(
                              color: colors.error,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                      ],
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: text.labelSmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            if (source.url != null)
              Icon(
                Icons.open_in_new_rounded,
                size: 16,
                color: colors.onSurfaceVariant,
              ),
          ],
        ),
      ),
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
  const DirectionalIcon(this.icon, {this.size = 22, this.color, super.key});

  final IconData icon;
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) => Transform.flip(
    flipX: Directionality.of(context) == TextDirection.rtl,
    child: Icon(icon, size: size, color: color),
  );
}

/// Section title with an optional trailing action, used on every tab.
class SectionHeader extends StatelessWidget {
  const SectionHeader({
    required this.title,
    this.actionLabel,
    this.onAction,
    super.key,
  });

  final String title;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsetsDirectional.only(top: 22, bottom: 8),
    child: Row(
      children: [
        Expanded(
          child: Semantics(
            header: true,
            child: Text(
              title,
              style: Theme.of(context).textTheme.titleMedium
                  ?.copyWith(fontWeight: FontWeight.w600),
            ),
          ),
        ),
        if (actionLabel != null && onAction != null)
          TextButton(onPressed: onAction, child: Text(actionLabel!)),
      ],
    ),
  );
}

/// Tinted rounded square holding an icon.
class IconBadge extends StatelessWidget {
  const IconBadge({required this.icon, this.color, this.size = 38, super.key});

  final IconData icon;
  final Color? color;
  final double size;

  @override
  Widget build(BuildContext context) {
    final tint = color ?? Theme.of(context).colorScheme.primary;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: tint.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(size * 0.3),
      ),
      child: Icon(icon, color: tint, size: size * 0.53),
    );
  }
}

/// Renders a templated server answer: `**bold**` spans, and `> ` lines as a
/// note box (the verification and unverified-source notices).
class AnswerText extends StatelessWidget {
  const AnswerText(this.text, {super.key});

  final String text;

  static final _bold = RegExp(r'\*\*(.+?)\*\*');

  static TextSpan _spans(String line) {
    final spans = <TextSpan>[];
    var start = 0;
    for (final match in _bold.allMatches(line)) {
      if (match.start > start) {
        spans.add(TextSpan(text: line.substring(start, match.start)));
      }
      spans.add(
        TextSpan(
          text: match.group(1),
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
      );
      start = match.end;
    }
    if (start < line.length) spans.add(TextSpan(text: line.substring(start)));
    return TextSpan(children: spans);
  }

  @override
  Widget build(BuildContext context) {
    final lines = text.trimRight().split('\n');
    final body = lines
        .where((line) => !line.startsWith('> '))
        .join('\n')
        .trim();
    final notes = [
      for (final line in lines)
        if (line.startsWith('> ')) line.substring(2),
    ];
    final colors = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (body.isNotEmpty) Text.rich(_spans(body)),
        if (notes.isNotEmpty) ...[
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsetsDirectional.all(12),
            decoration: BoxDecoration(
              borderRadius: BorderRadiusDirectional.circular(10),
              border: Border.all(color: colors.outlineVariant),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.fact_check_outlined,
                  size: 19,
                  color: colors.primary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    notes.join('\n'),
                    style: Theme.of(context).textTheme.bodySmall
                        ?.copyWith(color: colors.onSurfaceVariant),
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

/// Answer sources, collapsed by default so the answer stays the focus.
class SourceList extends StatelessWidget {
  const SourceList({required this.sources, super.key});

  final List<SourceRef> sources;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final unverified = sources.where((source) => !source.trusted).length;
    // Own Material so the tile's ink is not hidden by the coloured answer bubble.
    return Material(
      type: MaterialType.transparency,
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          tilePadding: EdgeInsets.zero,
          childrenPadding: EdgeInsets.zero,
          dense: true,
          visualDensity: VisualDensity.compact,
          leading: Icon(
            Icons.menu_book_outlined,
            size: 18,
            color: colors.primary,
          ),
          title: Text(
            '${tr(context, 'answerSources')} (${sources.length})',
            style: Theme.of(context).textTheme.labelLarge,
          ),
          subtitle: unverified == 0
              ? null
              : Text(
                  unverified == 1
                      ? '1 ${tr(context, 'unverifiedSource').toLowerCase()}'
                      : '$unverified ${tr(context, 'unverifiedSources')}',
                  style: Theme.of(context).textTheme.labelSmall
                      ?.copyWith(color: colors.error),
                ),
          children: [
            for (var index = 0; index < sources.length; index++)
              SourceChip(source: sources[index], citationIndex: index + 1),
          ],
        ),
      ),
    );
  }
}
