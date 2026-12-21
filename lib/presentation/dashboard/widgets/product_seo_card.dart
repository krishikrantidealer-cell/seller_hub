import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../core/models/product_seo.dart';

/// Holds the editable state of a product's search engine listing.
class ProductSeoEditor {
  final TextEditingController metaTitle;
  final TextEditingController metaDescription;
  final TextEditingController urlHandle;
  final TextEditingController overview;
  final TextEditingController youtube;
  final TextEditingController videoDuration;
  final TextEditingController videoUploadDate;
  final List<ProductFaqControllers> faqs;

  ProductSeoEditor._({
    required this.metaTitle,
    required this.metaDescription,
    required this.urlHandle,
    required this.overview,
    required this.youtube,
    required this.videoDuration,
    required this.videoUploadDate,
    required this.faqs,
  });

  factory ProductSeoEditor.from(ProductSeo? seo) {
    final s = seo ?? const ProductSeo();
    return ProductSeoEditor._(
      metaTitle: TextEditingController(text: s.metaTitle),
      metaDescription: TextEditingController(text: s.metaDescription),
      urlHandle: TextEditingController(text: s.urlHandle),
      overview: TextEditingController(text: s.overview),
      youtube: TextEditingController(text: s.youtubeVideoId),
      videoDuration: TextEditingController(
          text: s.videoDuration.isEmpty ? '' : ProductSeo.durationToClock(s.videoDuration)),
      videoUploadDate: TextEditingController(text: s.videoUploadDate),
      faqs: s.faqs.map((f) => ProductFaqControllers(f.question, f.answer)).toList(),
    );
  }

  ProductSeo toSeo() => ProductSeo(
        metaTitle: metaTitle.text.trim(),
        metaDescription: metaDescription.text.trim(),
        urlHandle: ProductSeo.handleize(urlHandle.text),
        overview: overview.text.trim(),
        faqs: faqs
            .map((f) => ProductFaq(question: f.question.text.trim(), answer: f.answer.text.trim()))
            .where((f) => f.question.isNotEmpty || f.answer.isNotEmpty)
            .toList(),
        youtubeVideoId: youtube.text.trim(),
        videoDuration: videoDuration.text.trim(),
        videoUploadDate: videoUploadDate.text.trim(),
      );

  /// Returns a message when a FAQ has only a question or only an answer.
  String? validate() {
    for (final f in faqs) {
      final q = f.question.text.trim();
      final a = f.answer.text.trim();
      if ((q.isEmpty) != (a.isEmpty)) {
        return 'Each FAQ needs both a question and an answer.';
      }
    }
    return null;
  }

  void dispose() {
    for (final c in [metaTitle, metaDescription, urlHandle, overview, youtube, videoDuration, videoUploadDate]) {
      c.dispose();
    }
    for (final f in faqs) {
      f.dispose();
    }
  }
}

class ProductFaqControllers {
  final TextEditingController question;
  final TextEditingController answer;

  ProductFaqControllers(String q, String a)
      : question = TextEditingController(text: q),
        answer = TextEditingController(text: a);

  void dispose() {
    question.dispose();
    answer.dispose();
  }
}

/// "Search engine listing" card, modelled on Shopify's product page section,
/// plus FAQ, product video and overview fields.
class ProductSeoCard extends StatefulWidget {
  final ProductSeoEditor editor;
  final bool isEditing;
  final bool isDark;
  final BoxDecoration decoration;
  final String Function() currentTitle;
  final String Function() currentDescription;
  final String productId;

  static const String storefrontHost = 'ebskrishidukaan.com';

  const ProductSeoCard({
    super.key,
    required this.editor,
    required this.isEditing,
    required this.isDark,
    required this.decoration,
    required this.currentTitle,
    required this.currentDescription,
    required this.productId,
  });

  @override
  State<ProductSeoCard> createState() => _ProductSeoCardState();
}

class _ProductSeoCardState extends State<ProductSeoCard> {
  ProductSeoEditor get e => widget.editor;

  Color get _text => widget.isDark ? Colors.white : const Color(0xFF0F172A);
  Color get _muted => widget.isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);
  Color get _fieldBorder => widget.isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0);

  @override
  void initState() {
    super.initState();
    for (final c in [e.metaTitle, e.metaDescription, e.urlHandle]) {
      c.addListener(_refresh);
    }
  }

  @override
  void didUpdateWidget(covariant ProductSeoCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.editor != widget.editor) {
      for (final c in [oldWidget.editor.metaTitle, oldWidget.editor.metaDescription, oldWidget.editor.urlHandle]) {
        c.removeListener(_refresh);
      }
      for (final c in [e.metaTitle, e.metaDescription, e.urlHandle]) {
        c.addListener(_refresh);
      }
    }
  }

  @override
  void dispose() {
    for (final c in [e.metaTitle, e.metaDescription, e.urlHandle]) {
      c.removeListener(_refresh);
    }
    super.dispose();
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  String _plainDescription() {
    return widget
        .currentDescription()
        .replaceAll(RegExp(r'<[^>]+>'), ' ')
        .replaceAll('&nbsp;', ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  String get _previewTitle {
    final t = e.metaTitle.text.trim();
    if (t.isNotEmpty) return t;
    final title = widget.currentTitle().trim();
    return title.isEmpty ? 'Product title' : '$title | EBS Krishi Dukaan';
  }

  String get _previewDescription {
    final d = e.metaDescription.text.trim();
    if (d.isNotEmpty) return d;
    final plain = _plainDescription();
    if (plain.isEmpty) return 'Add a meta description to control the text Google shows under your title.';
    return plain.length > 160 ? '${plain.substring(0, 157)}...' : plain;
  }

  String get _previewUrl {
    final handle = ProductSeo.handleize(e.urlHandle.text.isNotEmpty ? e.urlHandle.text : widget.currentTitle());
    final id = widget.productId;
    if (handle.isEmpty) return 'https://${ProductSeoCard.storefrontHost}/product/${id.isEmpty ? '...' : id}';
    return 'https://${ProductSeoCard.storefrontHost}/product/$handle${id.isEmpty ? '' : '-$id'}';
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: widget.decoration,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _header(Icons.travel_explore_rounded, 'Search engine listing',
              'How this product appears on Google, WhatsApp and Facebook links.'),
          const SizedBox(height: 12),
          _googlePreview(),
          const SizedBox(height: 14),
          _label('Page title'),
          _textField(e.metaTitle,
              hint: 'e.g. Nitrobenzene 35% Flowering Booster – Flowie Booster NB 35%',
              maxLength: ProductSeo.maxMetaTitle),
          _counter(e.metaTitle.text.length, ProductSeo.maxMetaTitle),
          const SizedBox(height: 10),
          _label('Meta description'),
          _textField(e.metaDescription,
              hint: 'e.g. Flowering stimulant for more flowers & less flower drop. Dose 35–40 ml per 15 L pump...',
              maxLength: ProductSeo.maxMetaDescription,
              maxLines: 3),
          _counter(e.metaDescription.text.length, ProductSeo.maxMetaDescription),
          const SizedBox(height: 10),
          _label('URL handle'),
          Row(
            children: [
              Expanded(
                child: Focus(
                  onFocusChange: (hasFocus) {
                    if (!hasFocus && e.urlHandle.text.isNotEmpty) {
                      final cleaned = ProductSeo.handleize(e.urlHandle.text);
                      if (cleaned != e.urlHandle.text) e.urlHandle.text = cleaned;
                    }
                  },
                  child: _textField(e.urlHandle,
                      hint: 'nitrobenzene-35-flowering-booster-flowie', prefix: 'product/', maxLength: 120),
                ),
              ),
              if (widget.isEditing) ...[
                const SizedBox(width: 8),
                TextButton.icon(
                  onPressed: () {
                    final generated = ProductSeo.handleize(widget.currentTitle());
                    if (generated.isNotEmpty) e.urlHandle.text = generated;
                  },
                  icon: const Icon(Icons.auto_fix_high_rounded, size: 16),
                  label: Text('From title', style: GoogleFonts.plusJakartaSans(fontSize: 12, fontWeight: FontWeight.w700)),
                ),
              ],
            ],
          ),
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(_previewUrl, style: GoogleFonts.plusJakartaSans(fontSize: 11.5, color: _muted)),
          ),
          const SizedBox(height: 18),
          Divider(color: _fieldBorder),
          const SizedBox(height: 10),
          _header(Icons.short_text_rounded, 'Overview', 'A short summary shown above the full description.'),
          const SizedBox(height: 8),
          _textField(e.overview,
              hint: 'e.g. Flowie Booster improves flowering and fruit set in cotton, chilli, tomato and soybean.',
              maxLength: 3000,
              maxLines: 3),
          const SizedBox(height: 18),
          Divider(color: _fieldBorder),
          const SizedBox(height: 10),
          _faqSection(),
          const SizedBox(height: 18),
          Divider(color: _fieldBorder),
          const SizedBox(height: 10),
          _videoSection(),
        ],
      ),
    );
  }

  Widget _header(IconData icon, String title, String subtitle) {
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(7),
          decoration: BoxDecoration(
            color: const Color(0xFF2563EB).withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(icon, color: const Color(0xFF2563EB), size: 17),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title,
                  style: GoogleFonts.plusJakartaSans(fontSize: 14.5, fontWeight: FontWeight.w800, color: _text)),
              Text(subtitle, style: GoogleFonts.plusJakartaSans(fontSize: 11.5, color: _muted)),
            ],
          ),
        ),
      ],
    );
  }

  Widget _googlePreview() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: widget.isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _fieldBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('EBS Krishi Dukaan',
              style: GoogleFonts.plusJakartaSans(fontSize: 12, fontWeight: FontWeight.w600, color: _text)),
          Text(_previewUrl,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.plusJakartaSans(fontSize: 11.5, color: _muted)),
          const SizedBox(height: 4),
          Text(_previewTitle,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.plusJakartaSans(
                  fontSize: 16, fontWeight: FontWeight.w600, color: const Color(0xFF1A0DAB))),
          const SizedBox(height: 2),
          Text(_previewDescription,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.plusJakartaSans(fontSize: 12.5, color: _muted, height: 1.4)),
        ],
      ),
    );
  }

  Widget _label(String text) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Text(text,
            style: GoogleFonts.plusJakartaSans(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: widget.isDark ? const Color(0xFFCBD5E1) : const Color(0xFF475569))),
      );

  Widget _counter(int used, int max) => Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Text('$used of $max characters used',
            style: GoogleFonts.plusJakartaSans(
                fontSize: 11.5, color: used > max ? const Color(0xFFDC2626) : _muted)),
      );

  Widget _textField(
    TextEditingController controller, {
    required String hint,
    int? maxLength,
    int maxLines = 1,
    String? prefix,
    Widget? suffix,
    bool readOnly = false,
    VoidCallback? onTap,
  }) {
    return TextField(
      controller: controller,
      readOnly: !widget.isEditing || readOnly,
      onTap: widget.isEditing ? onTap : null,
      maxLines: maxLines,
      minLines: 1,
      inputFormatters: maxLength != null ? [LengthLimitingTextInputFormatter(maxLength)] : null,
      style: GoogleFonts.plusJakartaSans(fontSize: 13, color: _text),
      decoration: InputDecoration(
        isDense: true,
        hintText: widget.isEditing ? hint : '—',
        hintStyle: GoogleFonts.plusJakartaSans(fontSize: 12.5, color: _muted.withValues(alpha: 0.7)),
        prefixText: prefix,
        prefixStyle: GoogleFonts.plusJakartaSans(fontSize: 13, color: _muted),
        suffixIcon: suffix,
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: _fieldBorder)),
        enabledBorder:
            OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: _fieldBorder)),
        focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: Color(0xFF2563EB), width: 1.4)),
      ),
    );
  }

  // ---------------- FAQ ----------------

  Widget _faqSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _header(Icons.quiz_outlined, 'FAQs',
            'Shown on the product page and sent to Google as FAQ schema. ${e.faqs.length} added.'),
        const SizedBox(height: 10),
        if (e.faqs.isEmpty)
          Text(widget.isEditing ? 'No FAQs yet. Add questions farmers often ask.' : 'No FAQs.',
              style: GoogleFonts.plusJakartaSans(fontSize: 12.5, color: _muted)),
        for (var i = 0; i < e.faqs.length; i++) _faqRow(i),
        if (widget.isEditing) ...[
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: () => setState(() => e.faqs.add(ProductFaqControllers('', ''))),
                icon: const Icon(Icons.add_rounded, size: 16),
                label: Text('Add FAQ', style: GoogleFonts.plusJakartaSans(fontSize: 12.5, fontWeight: FontWeight.w700)),
              ),
              TextButton.icon(
                onPressed: _importFaqJson,
                icon: const Icon(Icons.data_object_rounded, size: 16),
                label: Text('Paste FAQ schema JSON (from Shopify)',
                    style: GoogleFonts.plusJakartaSans(fontSize: 12.5, fontWeight: FontWeight.w700)),
              ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _faqRow(int i) {
    final f = e.faqs[i];
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: _fieldBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text('FAQ ${i + 1}',
                  style: GoogleFonts.plusJakartaSans(fontSize: 12, fontWeight: FontWeight.w700, color: _muted)),
              const Spacer(),
              if (widget.isEditing) ...[
                IconButton(
                  tooltip: 'Move up',
                  visualDensity: VisualDensity.compact,
                  onPressed: i == 0
                      ? null
                      : () => setState(() {
                            final item = e.faqs.removeAt(i);
                            e.faqs.insert(i - 1, item);
                          }),
                  icon: const Icon(Icons.arrow_upward_rounded, size: 16),
                ),
                IconButton(
                  tooltip: 'Remove',
                  visualDensity: VisualDensity.compact,
                  onPressed: () => setState(() => e.faqs.removeAt(i).dispose()),
                  icon: const Icon(Icons.delete_outline_rounded, size: 18, color: Color(0xFFDC2626)),
                ),
              ],
            ],
          ),
          const SizedBox(height: 6),
          _textField(f.question, hint: 'Question, e.g. What is the dose per acre?', maxLength: 300),
          const SizedBox(height: 8),
          _textField(f.answer, hint: 'Answer', maxLength: 3000, maxLines: 4),
        ],
      ),
    );
  }

  Future<void> _importFaqJson() async {
    final input = TextEditingController();
    final pasted = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Paste FAQ schema JSON'),
        content: SizedBox(
          width: 560,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Copy the "FAQ Schema" metafield from Shopify and paste it here. '
                  'The questions and answers will be added below.'),
              const SizedBox(height: 10),
              TextField(
                controller: input,
                maxLines: 12,
                decoration: const InputDecoration(
                  border: OutlineInputBorder(),
                  hintText: '{ "@context": "https://schema.org", "@type": "FAQPage", "mainEntity": [...] }',
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, input.text), child: const Text('Import')),
        ],
      ),
    );
    input.dispose();
    if (pasted == null || pasted.trim().isEmpty || !mounted) return;

    var raw = pasted.trim();
    // Accept the JSON wrapped in a <script type="application/ld+json"> tag too.
    raw = raw.replaceAll(RegExp(r'<script[^>]*>', caseSensitive: false), '').replaceAll(RegExp(r'</script>', caseSensitive: false), '');
    List<ProductFaq> found;
    try {
      found = ProductSeo.faqsFromJsonLd(jsonDecode(raw));
    } catch (_) {
      found = const [];
    }
    if (!mounted) return;
    if (found.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No questions found. Check that the JSON is a complete FAQPage block.')),
      );
      return;
    }
    setState(() {
      // Replace empty placeholder rows, then append.
      e.faqs.removeWhere((f) {
        final empty = f.question.text.trim().isEmpty && f.answer.text.trim().isEmpty;
        if (empty) f.dispose();
        return empty;
      });
      for (final f in found) {
        e.faqs.add(ProductFaqControllers(f.question, f.answer));
      }
    });
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Imported ${found.length} FAQs.')));
  }

  // ---------------- Video ----------------

  Widget _videoSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _header(Icons.play_circle_outline_rounded, 'Product video (YouTube)',
            'Shown on the product page. Add the upload date so Google can show the video in search.'),
        const SizedBox(height: 10),
        _label('YouTube link or video ID'),
        _textField(e.youtube, hint: 'e.g. https://www.youtube.com/watch?v=dQw4w9WgXcQ', maxLength: 300),
        const SizedBox(height: 10),
        LayoutBuilder(builder: (context, constraints) {
          final narrow = constraints.maxWidth < 460;
          final duration = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _label('Video duration'),
              _textField(e.videoDuration, hint: 'e.g. 2:30', maxLength: 20),
            ],
          );
          final date = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _label('Video upload date'),
              _textField(
                e.videoUploadDate,
                hint: 'Pick a date',
                readOnly: true,
                onTap: _pickDate,
                suffix: widget.isEditing && e.videoUploadDate.text.isNotEmpty
                    ? IconButton(
                        tooltip: 'Clear',
                        icon: const Icon(Icons.close_rounded, size: 16),
                        onPressed: () => setState(() => e.videoUploadDate.clear()),
                      )
                    : const Icon(Icons.calendar_month_outlined, size: 16),
              ),
            ],
          );
          if (narrow) {
            return Column(children: [duration, const SizedBox(height: 10), date]);
          }
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: duration),
              const SizedBox(width: 12),
              Expanded(child: date),
            ],
          );
        }),
      ],
    );
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final initial = DateTime.tryParse(e.videoUploadDate.text) ?? now;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial.isAfter(now) ? now : initial,
      firstDate: DateTime(2005),
      lastDate: now,
    );
    if (picked == null || !mounted) return;
    final y = picked.year.toString().padLeft(4, '0');
    final m = picked.month.toString().padLeft(2, '0');
    final d = picked.day.toString().padLeft(2, '0');
    setState(() => e.videoUploadDate.text = '$y-$m-$d');
  }
}
