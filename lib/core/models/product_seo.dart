import 'package:equatable/equatable.dart';

/// One question/answer pair shown on the product page and sent to Google as FAQPage JSON-LD.
class ProductFaq extends Equatable {
  final String question;
  final String answer;

  const ProductFaq({this.question = '', this.answer = ''});

  factory ProductFaq.fromJson(Map<String, dynamic> json) => ProductFaq(
        question: (json['question'] ?? '').toString(),
        answer: (json['answer'] ?? '').toString(),
      );

  Map<String, dynamic> toJson() => {'question': question, 'answer': answer};

  @override
  List<Object?> get props => [question, answer];
}

/// Search engine listing for a product (page title, meta description, URL handle,
/// overview, FAQs and YouTube video), matching the backend `seo` block.
class ProductSeo extends Equatable {
  static const int maxMetaTitle = 70;
  static const int maxMetaDescription = 160;

  final String metaTitle;
  final String metaDescription;
  final String urlHandle;
  final String overview;
  final List<ProductFaq> faqs;
  final String youtubeVideoId;

  /// ISO 8601 duration from the backend, e.g. "PT2M30S".
  final String videoDuration;

  /// yyyy-MM-dd.
  final String videoUploadDate;

  const ProductSeo({
    this.metaTitle = '',
    this.metaDescription = '',
    this.urlHandle = '',
    this.overview = '',
    this.faqs = const [],
    this.youtubeVideoId = '',
    this.videoDuration = '',
    this.videoUploadDate = '',
  });

  /// Returns null when the backend sent no SEO block, so an unchanged product never overwrites it.
  static ProductSeo? fromJsonOrNull(dynamic json) {
    if (json is! Map) return null;
    final map = Map<String, dynamic>.from(json);
    final rawFaqs = map['faqs'];
    return ProductSeo(
      metaTitle: (map['metaTitle'] ?? '').toString(),
      metaDescription: (map['metaDescription'] ?? '').toString(),
      urlHandle: (map['urlHandle'] ?? '').toString(),
      overview: (map['overview'] ?? '').toString(),
      faqs: rawFaqs is List
          ? rawFaqs.whereType<Map>().map((f) => ProductFaq.fromJson(Map<String, dynamic>.from(f))).toList()
          : const [],
      youtubeVideoId: (map['youtubeVideoId'] ?? '').toString(),
      videoDuration: (map['videoDuration'] ?? '').toString(),
      videoUploadDate: (map['videoUploadDate'] ?? '').toString(),
    );
  }

  Map<String, dynamic> toJson() => {
        'metaTitle': metaTitle,
        'metaDescription': metaDescription,
        'urlHandle': urlHandle,
        'overview': overview,
        'faqs': faqs.map((f) => f.toJson()).toList(),
        'youtubeVideoId': youtubeVideoId,
        'videoDuration': videoDuration,
        'videoUploadDate': videoUploadDate,
      };

  bool get isEmpty =>
      metaTitle.trim().isEmpty &&
      metaDescription.trim().isEmpty &&
      urlHandle.trim().isEmpty &&
      overview.trim().isEmpty &&
      faqs.every((f) => f.question.trim().isEmpty && f.answer.trim().isEmpty) &&
      youtubeVideoId.trim().isEmpty &&
      videoDuration.trim().isEmpty &&
      videoUploadDate.trim().isEmpty;

  /// Same rules as the backend: lowercase letters, numbers and single hyphens.
  static String handleize(String input) {
    return input
        .trim()
        .toLowerCase()
        .replaceAll('&', 'and')
        .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
        .replaceAll(RegExp(r'^-+|-+$'), '');
  }

  /// Turns "PT1H2M30S" into "1:02:30" and "PT2M30S" into "2:30" for the form.
  static String durationToClock(String iso) {
    final m = RegExp(r'^PT(?:(\d+)H)?(?:(\d+)M)?(?:(\d+)S)?$').firstMatch(iso.trim().toUpperCase());
    if (m == null) return iso;
    final h = int.tryParse(m.group(1) ?? '') ?? 0;
    final min = int.tryParse(m.group(2) ?? '') ?? 0;
    final s = int.tryParse(m.group(3) ?? '') ?? 0;
    final ss = s.toString().padLeft(2, '0');
    if (h > 0) return '$h:${min.toString().padLeft(2, '0')}:$ss';
    return '$min:$ss';
  }

  /// Reads FAQs out of a Shopify-style FAQPage JSON-LD block (the "FAQ Schema" metafield).
  /// Returns an empty list when nothing usable is found.
  static List<ProductFaq> faqsFromJsonLd(dynamic decoded) {
    final result = <ProductFaq>[];
    void visit(dynamic node) {
      if (node is List) {
        for (final n in node) {
          visit(n);
        }
        return;
      }
      if (node is! Map) return;
      final type = node['@type'];
      if (type == 'Question') {
        final q = (node['name'] ?? '').toString().trim();
        final accepted = node['acceptedAnswer'];
        final a = accepted is Map
            ? (accepted['text'] ?? '').toString()
            : (accepted is List && accepted.isNotEmpty && accepted.first is Map)
                ? (accepted.first['text'] ?? '').toString()
                : '';
        final cleanA = a.replaceAll(RegExp(r'<[^>]+>'), ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
        if (q.isNotEmpty && cleanA.isNotEmpty) result.add(ProductFaq(question: q, answer: cleanA));
        return;
      }
      if (node['mainEntity'] != null) visit(node['mainEntity']);
      if (node['@graph'] != null) visit(node['@graph']);
    }

    visit(decoded);
    return result;
  }

  @override
  List<Object?> get props =>
      [metaTitle, metaDescription, urlHandle, overview, faqs, youtubeVideoId, videoDuration, videoUploadDate];
}
