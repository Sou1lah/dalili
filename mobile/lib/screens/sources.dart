import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../data.dart';
import '../widgets.dart';

enum _Filter { all, opportunities, events, announcements, documents }

const _filterLabels = {
  _Filter.all: ('categoryAll', Icons.star_outline_rounded),
  _Filter.opportunities: ('opportunities', Icons.school_outlined),
  _Filter.events: ('events', Icons.event_outlined),
  _Filter.announcements: ('announcements', Icons.campaign_outlined),
  _Filter.documents: ('discoverOfficialPdfs', Icons.description_outlined),
};

// Each notice points at the sample document it comes from.
const _announcements = <({String titleKey, String sourceKey, int document})>[
  (titleKey: 'homeNoticeExams', sourceKey: 'homeNoticeFaculty', document: 3),
  (
    titleKey: 'homeNoticeRegistration',
    sourceKey: 'homeNoticeMinistry',
    document: 0,
  ),
  (
    titleKey: 'homeNoticeScholarship',
    sourceKey: 'homeNoticeScholarshipSource',
    document: 2,
  ),
];

class SourcesScreen extends StatefulWidget {
  const SourcesScreen({this.onAsk, this.onTracker, this.onProfile, super.key});

  final ValueChanged<String>? onAsk;
  final VoidCallback? onTracker;
  final VoidCallback? onProfile;

  @override
  State<SourcesScreen> createState() => _SourcesScreenState();
}

class _SourcesScreenState extends State<SourcesScreen> {
  final _searchController = TextEditingController();
  Timer? _searchDebounce;
  _Filter _filter = _Filter.all;
  String _query = '';

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  void _updateQuery(String value) {
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 275), () {
      if (mounted) setState(() => _query = value.trim().toLowerCase());
    });
  }

  bool _matches(String titleKey) =>
      _query.isEmpty || tr(context, titleKey).toLowerCase().contains(_query);

  VoidCallback? _ask(String titleKey) =>
      widget.onAsk == null ? null : () => widget.onAsk!(tr(context, titleKey));

  Future<void> _openDocument(SampleDocument document) async {
    final question = tr(context, document.titleKey);
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(20, 8, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(question, style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 8),
              Text(
                _documentMeta(context, document),
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                tr(context, 'sourceDisclaimer'),
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: widget.onAsk == null
                    ? null
                    : () {
                        Navigator.pop(context);
                        widget.onAsk!(question);
                      },
                icon: const Icon(Icons.auto_awesome_outlined),
                label: Text(tr(context, 'askAboutThis')),
              ),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _cards(DaliliAppState state, List<SampleDocument> documents) {
    final colors = Theme.of(context).colorScheme;
    final cards = <(int, Widget)>[];
    for (final item in happenings) {
      final isEvent = item.kindKey == 'event';
      final wanted = isEvent ? _Filter.events : _Filter.opportunities;
      if ((_filter != _Filter.all && _filter != wanted) ||
          !_matches(item.titleKey)) {
        continue;
      }
      final tracked = state.trackedHappeningIds.contains(item.id);
      final missing = [
        for (final id in item.requiredDocuments)
          if (!state.readyDocumentIds.contains(id))
            tr(context, documentTitleKey(id)),
      ];
      cards.add((
        item.daysLeft,
        _DiscoverCard(
          icon: isEvent ? Icons.event_outlined : Icons.school_outlined,
          typeLabel: tr(context, item.kindKey),
          pill: daysLeftLabel(context, item.daysLeft),
          pillIcon: Icons.schedule_rounded,
          urgent: item.daysLeft <= 7,
          title: tr(context, item.titleKey),
          description: tr(context, item.descriptionKey),
          meta: [
            (Icons.calendar_today_outlined, longDate(context, item.daysLeft)),
          ],
          primaryLabel: tr(context, tracked ? 'inTracker' : 'addToTracker'),
          primaryIcon: tracked
              ? Icons.check_rounded
              : Icons.bookmark_border_rounded,
          primaryDone: tracked,
          onPrimary: () => state.setHappeningTracked(item.id, !tracked),
          onAsk: _ask(item.askTextKey),
          chip: missing.isNotEmpty
              ? StatusChip(
                  label: '${tr(context, 'missing')}: ${missing.join(', ')}',
                  color: colors.error,
                  icon: Icons.close_rounded,
                )
              : item.requiredDocuments.isNotEmpty
              ? StatusChip(
                  label: tr(context, 'documentsReady'),
                  color: colors.primary,
                  icon: Icons.check_rounded,
                )
              : null,
        ),
      ));
    }
    if (_filter == _Filter.all || _filter == _Filter.announcements) {
      for (final (index, notice) in _announcements.indexed) {
        if (!_matches(notice.titleKey)) continue;
        final document = documents[notice.document];
        final source = tr(context, notice.sourceKey).split(' · ');
        cards.add((
          1000 + index,
          _DiscoverCard(
            icon: Icons.campaign_outlined,
            typeLabel: tr(context, 'announcement'),
            pill: source.last,
            title: tr(context, notice.titleKey),
            description: tr(context, document.titleKey),
            meta: [(Icons.account_balance_outlined, source.first)],
            primaryLabel: tr(context, 'open'),
            primaryIcon: Icons.description_outlined,
            onPrimary: () => _openDocument(document),
            onAsk: _ask(notice.titleKey),
          ),
        ));
      }
    }
    cards.sort((a, b) => a.$1.compareTo(b.$1));
    return [for (final card in cards) card.$2];
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<DaliliAppState>();
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final allDocuments = sampleDocumentsFor(state.languageCode);
    final documents = allDocuments
        .where((document) => _matches(document.titleKey))
        .toList(growable: false);
    final cards = _filter == _Filter.documents
        ? const <Widget>[]
        : _cards(state, allDocuments);
    final isEmpty = _filter == _Filter.documents
        ? documents.isEmpty
        : cards.isEmpty;
    final reminders = state.trackedHappeningIds.length;
    final deadlines = state.trackedProcedureIds.length + reminders;
    final readyDocuments = studentDocuments
        .where((document) => state.readyDocumentIds.contains(document.id))
        .length;

    return ListView(
      padding: screenPadding(context),
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: ScreenHeading(
                title: tr(context, 'sourceTitle'),
                subtitle: tr(context, 'discoverSubtitle'),
              ),
            ),
            IconButton(
              tooltip: tr(context, 'reminders'),
              onPressed: widget.onTracker,
              color: colors.primary,
              icon: Badge(
                isLabelVisible: reminders > 0,
                smallSize: 9,
                backgroundColor: colors.error,
                child: const Icon(Icons.notifications_none_rounded, size: 26),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        TextField(
          controller: _searchController,
          onChanged: _updateQuery,
          textInputAction: TextInputAction.search,
          decoration: InputDecoration(
            hintText: tr(context, 'searchDiscover'),
            prefixIcon: const Icon(Icons.search_rounded),
            suffixIcon: _query.isEmpty
                ? null
                : IconButton(
                    tooltip: tr(context, 'clear'),
                    onPressed: () {
                      _searchDebounce?.cancel();
                      _searchController.clear();
                      setState(() => _query = '');
                    },
                    icon: const Icon(Icons.close_rounded),
                  ),
          ),
        ),
        const SizedBox(height: 12),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          clipBehavior: Clip.none,
          child: Row(
            children: [
              for (final filter in _Filter.values) ...[
                if (filter != _Filter.all) const SizedBox(width: 8),
                _FilterChip(
                  label: tr(context, _filterLabels[filter]!.$1),
                  icon: _filterLabels[filter]!.$2,
                  selected: _filter == filter,
                  onTap: () => setState(() => _filter = filter),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 14),
        for (final card in cards)
          Padding(
            padding: const EdgeInsetsDirectional.only(bottom: 14),
            child: card,
          ),
        if (_filter == _Filter.documents && documents.isNotEmpty) ...[
          Card(
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                for (final (index, document) in documents.indexed) ...[
                  if (index > 0)
                    Divider(indent: 68, color: colors.outlineVariant),
                  _DocumentRow(
                    document: document,
                    onOpen: () => _openDocument(document),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 10),
          Text(
            tr(context, 'sourceDisclaimer'),
            style: theme.textTheme.bodySmall?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
        ],
        if (isEmpty)
          Padding(
            padding: const EdgeInsetsDirectional.symmetric(vertical: 24),
            child: Text(
              tr(context, 'nothingMatches'),
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
          ),
        SectionTitle(tr(context, 'moreForYou')),
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: _MoreTile(
                  icon: Icons.checklist_rounded,
                  label: tr(context, 'upcomingDeadlines'),
                  count: deadlines,
                  onTap: widget.onTracker,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _MoreTile(
                  icon: Icons.description_outlined,
                  label: tr(context, 'discoverOfficialPdfs'),
                  count: allDocuments.length,
                  onTap: () => setState(() => _filter = _Filter.documents),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _MoreTile(
                  icon: Icons.person_outline_rounded,
                  label: tr(context, 'studentDocuments'),
                  count: readyDocuments,
                  onTap: widget.onProfile,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

String _documentMeta(BuildContext context, SampleDocument document) =>
    '${tr(context, document.categoryKey)} · '
    '${document.source.page} ${tr(context, 'pageShort')} · '
    '${tr(context, document.dateKey)}';

class _FilterChip extends StatelessWidget {
  const _FilterChip({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final tone = selected ? colors.onPrimary : colors.onSurface;
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? colors.primary : colors.surface,
        shape: StadiumBorder(
          side: BorderSide(
            color: selected ? colors.primary : colors.outlineVariant,
          ),
        ),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 44),
            child: Padding(
              padding: const EdgeInsetsDirectional.symmetric(horizontal: 14),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, size: 17, color: tone),
                  const SizedBox(width: 6),
                  Text(
                    label,
                    style: Theme.of(context).textTheme.labelLarge
                        ?.copyWith(color: tone, fontWeight: FontWeight.w600),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DiscoverCard extends StatelessWidget {
  const _DiscoverCard({
    required this.icon,
    required this.typeLabel,
    required this.pill,
    required this.title,
    required this.description,
    required this.meta,
    required this.primaryLabel,
    required this.primaryIcon,
    required this.onPrimary,
    required this.onAsk,
    this.pillIcon,
    this.urgent = false,
    this.primaryDone = false,
    this.chip,
  });

  final IconData icon;
  final String typeLabel;
  final String pill;
  final IconData? pillIcon;
  final bool urgent;
  final String title;
  final String description;
  final List<(IconData, String)> meta;
  final String primaryLabel;
  final IconData primaryIcon;
  final bool primaryDone;
  final VoidCallback onPrimary;
  final VoidCallback? onAsk;
  final Widget? chip;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final primary = primaryDone
        ? FilledButton.tonalIcon(
            onPressed: onPrimary,
            icon: Icon(primaryIcon, size: 18),
            label: Text(primaryLabel),
          )
        : FilledButton.icon(
            onPressed: onPrimary,
            icon: Icon(primaryIcon, size: 18),
            label: Text(primaryLabel),
          );
    final ask = OutlinedButton.icon(
      onPressed: onAsk,
      icon: const Icon(Icons.auto_awesome_outlined, size: 18),
      label: Text(tr(context, 'askAi')),
    );
    final text = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          description,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: colors.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 8),
        for (final item in meta)
          Row(
            children: [
              Icon(item.$1, size: 14, color: colors.onSurfaceVariant),
              const SizedBox(width: 5),
              Expanded(
                child: Text(
                  item.$2,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
      ],
    );

    return Card(
      child: Padding(
        padding: const EdgeInsetsDirectional.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                StatusChip(label: typeLabel, color: colors.primary, icon: icon),
                const Spacer(),
                StatusChip(
                  label: pill,
                  color: urgent ? colors.error : colors.primary,
                  icon: pillIcon,
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                IconTile(icon, size: 68),
                const SizedBox(width: 12),
                Expanded(child: text),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(child: primary),
                const SizedBox(width: 8),
                Expanded(child: ask),
              ],
            ),
            if (chip != null) ...[const SizedBox(height: 12), chip!],
          ],
        ),
      ),
    );
  }
}

class _DocumentRow extends StatelessWidget {
  const _DocumentRow({required this.document, required this.onOpen});

  final SampleDocument document;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      onTap: onOpen,
      child: Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(14, 12, 12, 12),
        child: Row(
          children: [
            const IconTile(Icons.description_outlined, size: 40),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    tr(context, document.titleKey),
                    style: theme.textTheme.bodyLarge?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    _documentMeta(context, document),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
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
}

class _MoreTile extends StatelessWidget {
  const _MoreTile({
    required this.icon,
    required this.label,
    required this.count,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final int count;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final radius = BorderRadius.circular(18);
    return Material(
      color: colors.primary.withValues(alpha: 0.08),
      shape: RoundedRectangleBorder(
        borderRadius: radius,
        side: BorderSide(color: colors.outlineVariant),
      ),
      child: InkWell(
        borderRadius: radius,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsetsDirectional.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, color: colors.primary),
              const SizedBox(height: 8),
              Text(
                label,
                style: theme.textTheme.labelLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 12),
              const Spacer(),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '$count',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ),
                  const DirectionalIcon(Icons.chevron_right_rounded, size: 18),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
