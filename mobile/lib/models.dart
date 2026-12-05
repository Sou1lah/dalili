class SourceRef {
  const SourceRef({
    required this.file,
    required this.page,
    this.pageEnd,
    this.issuer,
    this.url,
    this.articleRef,
    this.sectionRef,
    this.trusted = true,
  });

  final String file;
  final int? page;
  final int? pageEnd;
  final String? issuer;
  final String? url;
  final String? articleRef;
  final String? sectionRef;

  /// False when the document's official origin has not been verified yet.
  final bool trusted;

  factory SourceRef.fromApi(Map item) {
    final title = item['title'];
    final file = item['file'];
    final pageStart = item['page_start'] ?? item['page'];
    final pageEnd = item['page_end'];
    return SourceRef(
      file: title is String
          ? title
          : file is String
          ? file
          : 'Source',
      page: pageStart is num ? pageStart.toInt() : null,
      pageEnd: pageEnd is num ? pageEnd.toInt() : null,
      issuer: item['issuer'] is String ? item['issuer'] as String : null,
      url: item['url'] is String ? item['url'] as String : null,
      articleRef: item['article_ref'] is String
          ? item['article_ref'] as String
          : null,
      sectionRef: item['section_ref'] is String
          ? item['section_ref'] as String
          : null,
      trusted: item['trusted'] != false,
    );
  }

  static List<SourceRef> fromApiList(dynamic rawSources) {
    if (rawSources is! List) return const [];
    return List.unmodifiable(
      rawSources.whereType<Map>().map(SourceRef.fromApi),
    );
  }
}

class AskEvent {
  const AskEvent({
    required this.type,
    this.found,
    this.text,
    this.sources = const [],
  });

  final String type;
  final bool? found;
  final String? text;
  final List<SourceRef> sources;
}
