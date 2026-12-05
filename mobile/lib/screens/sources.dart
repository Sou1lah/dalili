import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../data.dart';
import '../widgets.dart';

enum _DiscoverView { happening, officialPdfs }

const _categories = [
  'categoryAll',
  'categoryMinistry',
  'categoryUniversity',
  'categoryFaculty',
];

class SourcesScreen extends StatefulWidget {
  const SourcesScreen({this.onAsk, super.key});

  final ValueChanged<String>? onAsk;

  @override
  State<SourcesScreen> createState() => _SourcesScreenState();
}

class _SourcesScreenState extends State<SourcesScreen> {
  final _searchController = TextEditingController();
  Timer? _searchDebounce;
  _DiscoverView _view = _DiscoverView.happening;
  int _categoryIndex = 0;
  String _query = '';

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  List<SampleDocument> _filteredDocuments(String languageCode) {
    final normalizedQuery = _query.trim().toLowerCase();
    return sampleDocumentsFor(languageCode)
        .where((document) {
          final matchesCategory =
              _categoryIndex == 0 ||
              document.categoryKey == _categories[_categoryIndex];
          final matchesQuery =
              normalizedQuery.isEmpty ||
              tr(
                context,
                document.titleKey,
              ).toLowerCase().contains(normalizedQuery);
          return matchesCategory && matchesQuery;
        })
        .toList(growable: false);
  }

  void _updateQuery(String value) {
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 275), () {
      if (mounted) setState(() => _query = value);
    });
  }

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
                '${tr(context, document.categoryKey)} · '
                '${document.source.page} ${tr(context, 'pageShort')} · '
                '${tr(context, document.dateKey)}',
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

  @override
  Widget build(BuildContext context) {
    final state = context.watch<DaliliAppState>();
    final colors = Theme.of(context).colorScheme;
    final documents = _filteredDocuments(state.languageCode);

    return ListView(
      padding: const EdgeInsetsDirectional.fromSTEB(16, 16, 16, 24),
      children: [
        ScreenHeading(title: tr(context, 'sourceTitle')),
        const SizedBox(height: 12),
        SegmentedButton<_DiscoverView>(
          showSelectedIcon: false,
          expandedInsets: EdgeInsets.zero,
          segments: [
            ButtonSegment(
              value: _DiscoverView.happening,
              icon: const Icon(Icons.event_outlined, size: 18),
              label: Text(tr(context, 'discoverHappening')),
            ),
            ButtonSegment(
              value: _DiscoverView.officialPdfs,
              icon: const Icon(Icons.picture_as_pdf_outlined, size: 18),
              label: Text(tr(context, 'discoverOfficialPdfs')),
            ),
          ],
          selected: {_view},
          onSelectionChanged: (selection) => setState(() => _view = selection.first),
        ),
        const SizedBox(height: 12),
        if (_view == _DiscoverView.happening)
          for (final item in happenings)
            _HappeningCard(
              item: item,
              isTracked: state.trackedHappeningIds.contains(item.id),
              onTrack: (tracked) => state.setHappeningTracked(item.id, tracked),
              onAsk: widget.onAsk == null
                  ? null
                  : () => widget.onAsk!(tr(context, item.askTextKey)),
            )
        else ...[
          TextField(
            controller: _searchController,
            onChanged: _updateQuery,
            decoration: InputDecoration(
              hintText: tr(context, 'searchDocuments'),
              prefixIcon: const Icon(Icons.search_rounded),
              suffixIcon: _searchController.text.isEmpty
                  ? null
                  : IconButton(
                      tooltip: tr(context, 'clear'),
                      onPressed: () {
                        _searchController.clear();
                        setState(() => _query = '');
                      },
                      icon: const Icon(Icons.close_rounded),
                    ),
              isDense: true,
            ),
          ),
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (var index = 0; index < _categories.length; index++) ...[
                  if (index > 0) const SizedBox(width: 8),
                  ChoiceChip(
                    label: Text(tr(context, _categories[index])),
                    selected: _categoryIndex == index,
                    showCheckmark: false,
                    shape: const StadiumBorder(),
                    selectedColor: colors.primary,
                    labelStyle: TextStyle(
                      color: _categoryIndex == index
                          ? colors.onPrimary
                          : colors.onSurfaceVariant,
                    ),
                    side: BorderSide(color: colors.outlineVariant),
                    onSelected: (_) => setState(() => _categoryIndex = index),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 4),
          for (final document in documents)
            _DocumentCard(
              document: document,
              onOpen: () => _openDocument(document),
              onAsk: widget.onAsk == null
                  ? null
                  : () => widget.onAsk!(tr(context, document.titleKey)),
            ),
          if (documents.isEmpty)
            Padding(
              padding: const EdgeInsetsDirectional.only(top: 20),
              child: Text(
                tr(context, 'noDocumentsFound'),
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyMedium
                    ?.copyWith(color: colors.onSurfaceVariant),
              ),
            ),
          const SizedBox(height: 2),
          Text(
            tr(context, 'sourceDisclaimer'),
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: colors.onSurfaceVariant),
          ),
        ],
      ],
    );
  }
}

class _HappeningCard extends StatelessWidget {
  const _HappeningCard({
    required this.item,
    required this.isTracked,
    required this.onTrack,
    required this.onAsk,
  });

  final HappeningSample item;
  final bool isTracked;
  final ValueChanged<bool> onTrack;
  final VoidCallback? onAsk;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final state = context.watch<DaliliAppState>();

    return Card(
      margin: const EdgeInsetsDirectional.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsetsDirectional.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                IconBadge(
                  icon: item.kindKey == 'event'
                      ? Icons.event_outlined
                      : Icons.workspace_premium_outlined,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        tr(context, item.titleKey),
                        style: Theme.of(context).textTheme.titleSmall
                            ?.copyWith(fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 2),
                      Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(text: '${tr(context, item.kindKey)} · '),
                            TextSpan(
                              text: '${item.daysLeft} ${tr(context, 'daysLeft')}',
                              style: item.daysLeft <= 7
                                  ? TextStyle(
                                      color: colors.error,
                                      fontWeight: FontWeight.w600,
                                    )
                                  : null,
                            ),
                          ],
                        ),
                        style: Theme.of(context).textTheme.bodySmall
                            ?.copyWith(color: colors.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              tr(context, item.descriptionKey),
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            if (item.requiredDocuments.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                tr(context, 'requiredDocuments'),
                style: Theme.of(context).textTheme.labelMedium,
              ),
              const SizedBox(height: 5),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final documentId in item.requiredDocuments)
                    _OutlineTag(
                      label:
                          '${state.readyDocumentIds.contains(documentId) ? '✓' : '×'} '
                          '${tr(context, 'document${_capitalize(documentId)}')}',
                      tone: state.readyDocumentIds.contains(documentId)
                          ? colors.tertiary
                          : colors.error,
                    ),
                ],
              ),
            ],
            const SizedBox(height: 8),
            Wrap(
              alignment: WrapAlignment.end,
              spacing: 6,
              runSpacing: 4,
              children: [
                TextButton.icon(
                  onPressed: onAsk,
                  icon: const Icon(Icons.chat_bubble_outline_rounded, size: 18),
                  label: Text(tr(context, 'askAboutThis')),
                ),
                isTracked
                    ? FilledButton.tonalIcon(
                        onPressed: () => onTrack(false),
                        icon: const Icon(Icons.check_rounded, size: 18),
                        label: Text(tr(context, 'inTracker')),
                      )
                    : FilledButton.icon(
                        onPressed: () => onTrack(true),
                        icon: const Icon(Icons.add_rounded, size: 18),
                        label: Text(tr(context, 'addToTracker')),
                      ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _DocumentCard extends StatelessWidget {
  const _DocumentCard({
    required this.document,
    required this.onOpen,
    required this.onAsk,
  });

  final SampleDocument document;
  final VoidCallback onOpen;
  final VoidCallback? onAsk;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Card(
      margin: const EdgeInsetsDirectional.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsetsDirectional.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const IconBadge(icon: Icons.picture_as_pdf_outlined),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    tr(context, document.titleKey),
                    style: Theme.of(context).textTheme.titleSmall
                        ?.copyWith(fontWeight: FontWeight.w600),
                  ),
                ),
                const SizedBox(width: 8),
                _OutlineTag(label: tr(context, 'sample')),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              '${tr(context, document.categoryKey)} · '
              '${document.source.page} ${tr(context, 'pageShort')} · '
              '${tr(context, document.dateKey)}',
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: colors.onSurfaceVariant),
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                TextButton(onPressed: onOpen, child: Text(tr(context, 'open'))),
                const SizedBox(width: 8),
                TextButton(
                  onPressed: onAsk,
                  child: Text(tr(context, 'askAboutThis')),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _OutlineTag extends StatelessWidget {
  const _OutlineTag({required this.label, this.tone});

  final String label;
  final Color? tone;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final color = tone ?? colors.onSurfaceVariant;
    return Container(
      padding: const EdgeInsetsDirectional.symmetric(
        horizontal: 7,
        vertical: 3,
      ),
      decoration: BoxDecoration(
        border: Border.all(color: color),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelSmall
            ?.copyWith(color: color, fontWeight: FontWeight.w500),
      ),
    );
  }
}

String _capitalize(String value) => value[0].toUpperCase() + value.substring(1);
