import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../core/models/product_seo.dart';

const String _storefrontHost = 'ebskrishidukaan.com';

/// Holds the editable state of a product's search engine listing and metafields.
class ProductSeoEditor {
  final TextEditingController metaTitle;
  final TextEditingController metaDescription;
  final TextEditingController urlHandle;
  final TextEditingController overview;
  final TextEditingController youtube;
  final TextEditingController videoDuration;
  final TextEditingController videoUploadDate;

  /// FAQ Schema as FAQPage JSON-LD, like Shopify's "FAQ Schema" metafield.
  final TextEditingController faqJson;

  /// Parsed FAQs; kept in sync with [faqJson].
  List<ProductFaq> faqs;

  /// Set when [faqJson] has text that isn't a usable FAQPage block.
  String? faqJsonError;

  ProductSeoEditor._({
    required this.metaTitle,
    required this.metaDescription,
    required this.urlHandle,
    required this.overview,
    required this.youtube,
    required this.videoDuration,
    required this.videoUploadDate,
    required this.faqJson,
    required this.faqs,
  });

  factory ProductSeoEditor.from(ProductSeo? seo) {
    final s = seo ?? const ProductSeo();
    final faqs = s.faqs.where((f) => f.question.trim().isNotEmpty && f.answer.trim().isNotEmpty).toList();
    return ProductSeoEditor._(
      metaTitle: TextEditingController(text: s.metaTitle),
      metaDescription: TextEditingController(text: s.metaDescription),
      urlHandle: TextEditingController(text: s.urlHandle),
      overview: TextEditingController(text: s.overview),
      youtube: TextEditingController(text: s.youtubeVideoId),
      videoDuration: TextEditingController(
          text: s.videoDuration.isEmpty ? '' : ProductSeo.durationToClock(s.videoDuration)),
      videoUploadDate: TextEditingController(text: s.videoUploadDate),
      faqJson: TextEditingController(text: faqsToJsonLd(faqs)),
      faqs: faqs,
    );
  }

  /// Pretty FAQPage JSON-LD for the given FAQs; empty string when there are none.
  static String faqsToJsonLd(List<ProductFaq> faqs) {
    if (faqs.isEmpty) return '';
    final data = {
      '@context': 'https://schema.org',
      '@type': 'FAQPage',
      'mainEntity': [
        for (final f in faqs)
          {
            '@type': 'Question',
            'name': f.question,
            'acceptedAnswer': {'@type': 'Answer', 'text': f.answer},
          },
      ],
    };
    return const JsonEncoder.withIndent('  ').convert(data);
  }

  /// Re-reads [faqJson] after the user edits or pastes it.
  void parseFaqJson() {
    var raw = faqJson.text.trim();
    if (raw.isEmpty) {
      faqs = [];
      faqJsonError = null;
      return;
    }
    // Accept the JSON wrapped in a <script type="application/ld+json"> tag too.
    raw = raw
        .replaceAll(RegExp(r'<script[^>]*>', caseSensitive: false), '')
        .replaceAll(RegExp(r'</script>', caseSensitive: false), '')
        .trim();
    try {
      final found = ProductSeo.faqsFromJsonLd(jsonDecode(raw));
      if (found.isEmpty) {
        faqJsonError = 'No questions found. It should be a FAQPage block with a "mainEntity" list.';
      } else {
        faqs = found;
        faqJsonError = null;
      }
    } on FormatException {
      faqJsonError = 'This is not valid JSON. Check for a missing comma, quote or bracket.';
    }
  }

  void setFaqs(List<ProductFaq> value) {
    faqs = value;
    faqJson.text = faqsToJsonLd(value);
    faqJsonError = null;
  }

  ProductSeo toSeo() => ProductSeo(
        metaTitle: metaTitle.text.trim(),
        metaDescription: metaDescription.text.trim(),
        urlHandle: ProductSeo.handleize(urlHandle.text),
        overview: overview.text.trim(),
        faqs: faqJson.text.trim().isEmpty ? const [] : faqs,
        youtubeVideoId: youtube.text.trim(),
        videoDuration: videoDuration.text.trim(),
        videoUploadDate: videoUploadDate.text.trim(),
      );

  /// Returns a message describing the first problem, or null when everything can be saved.
  String? validate() {
    parseFaqJson();
    if (faqJsonError != null) return 'FAQ Schema: $faqJsonError';
    if (metaTitle.text.trim().length > ProductSeo.maxMetaTitle) {
      return 'Page title can be at most ${ProductSeo.maxMetaTitle} characters.';
    }
    if (metaDescription.text.trim().length > ProductSeo.maxMetaDescription) {
      return 'Meta description can be at most ${ProductSeo.maxMetaDescription} characters.';
    }
    final d = videoDuration.text.trim();
    if (d.isNotEmpty &&
        !RegExp(r'^(\d+:)?\d{1,2}:\d{2}$').hasMatch(d) &&
        !RegExp(r'^PT(\d+H)?(\d+M)?(\d+S)?$', caseSensitive: false).hasMatch(d)) {
      return 'Video duration should look like 2:30 or 1:02:30.';
    }
    return null;
  }

  void dispose() {
    for (final c in [metaTitle, metaDescription, urlHandle, overview, youtube, videoDuration, videoUploadDate, faqJson]) {
      c.dispose();
    }
  }
}

class _Palette {
  final bool dark;
  const _Palette(this.dark);

  Color get text => dark ? Colors.white : const Color(0xFF303030);
  Color get muted => dark ? const Color(0xFF94A3B8) : const Color(0xFF616161);
  Color get subtle => dark ? const Color(0xFF64748B) : const Color(0xFF8A8A8A);
  Color get border => dark ? const Color(0xFF334155) : const Color(0xFFE3E3E3);
  Color get fieldBorder => dark ? const Color(0xFF475569) : const Color(0xFF8A8A8A);
  Color get fieldFill => dark ? const Color(0xFF0F172A) : Colors.white;
  Color get panel => dark ? const Color(0xFF111827) : const Color(0xFFF7F7F7);
  Color get link => dark ? const Color(0xFF8AB4F8) : const Color(0xFF1A0DAB);
  Color get accent => const Color(0xFF005BD3);
}

TextStyle _font(double size, Color color, {FontWeight weight = FontWeight.w400, double? height}) =>
    GoogleFonts.inter(fontSize: size, color: color, fontWeight: weight, height: height);

InputDecoration _fieldDecoration(_Palette c, {String? hint, Widget? prefix, Widget? suffix, bool error = false}) {
  OutlineInputBorder b(Color color, [double w = 1]) =>
      OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide(color: color, width: w));
  final edge = error ? const Color(0xFFD72C0D) : c.fieldBorder;
  return InputDecoration(
    isDense: true,
    filled: true,
    fillColor: c.fieldFill,
    hintText: hint,
    hintStyle: _font(13, c.subtle),
    hintMaxLines: 5,
    prefixIcon: prefix,
    prefixIconConstraints: const BoxConstraints(minWidth: 0, minHeight: 0),
    suffixIcon: suffix,
    counterText: '',
    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
    border: b(edge),
    enabledBorder: b(edge),
    disabledBorder: b(c.border),
    focusedBorder: b(error ? const Color(0xFFD72C0D) : c.accent, 2),
  );
}

Widget _cardHeader(_Palette c, String title, {Widget? trailing}) {
  return Row(
    children: [
      Expanded(child: Text(title, style: _font(14.5, c.text, weight: FontWeight.w600))),
      ?trailing,
    ],
  );
}

// ============================================================================
// SEARCH ENGINE LISTING
// ============================================================================

/// Shopify-style "Search engine listing" card: Google preview, then page title,
/// meta description and URL handle behind the edit button.
class ProductSeoCard extends StatefulWidget {
  final ProductSeoEditor editor;
  final bool isEditing;
  final bool isDark;
  final BoxDecoration decoration;
  final String Function() currentTitle;
  final String Function() currentDescription;
  final String productId;
  final String? previewImageUrl;

  const ProductSeoCard({
    super.key,
    required this.editor,
    required this.isEditing,
    required this.isDark,
    required this.decoration,
    required this.currentTitle,
    required this.currentDescription,
    required this.productId,
    this.previewImageUrl,
  });

  @override
  State<ProductSeoCard> createState() => _ProductSeoCardState();
}

class _ProductSeoCardState extends State<ProductSeoCard> {
  bool _expanded = false;

  ProductSeoEditor get e => widget.editor;
  _Palette get c => _Palette(widget.isDark);

  List<TextEditingController> get _watched => [e.metaTitle, e.metaDescription, e.urlHandle];

  @override
  void initState() {
    super.initState();
    _expanded = widget.isEditing;
    for (final ctl in _watched) {
      ctl.addListener(_refresh);
    }
  }

  @override
  void didUpdateWidget(covariant ProductSeoCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isEditing && !oldWidget.isEditing) _expanded = true;
    if (!widget.isEditing && oldWidget.isEditing) _expanded = false;
  }

  @override
  void dispose() {
    for (final ctl in _watched) {
      ctl.removeListener(_refresh);
    }
    super.dispose();
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  String _plainDescription() => widget
      .currentDescription()
      .replaceAll(RegExp(r'<[^>]+>'), ' ')
      .replaceAll('&nbsp;', ' ')
      .replaceAll('&amp;', '&')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();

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
    if (plain.isEmpty) return 'Add a description to see how this product might appear in a search engine listing.';
    return plain.length > 160 ? '${plain.substring(0, 157)}...' : plain;
  }

  String get _effectiveHandle => ProductSeo.handleize(e.urlHandle.text);

  String get _previewUrl {
    final handle = _effectiveHandle;
    if (handle.isNotEmpty) return 'https://$_storefrontHost/product/$handle';
    final id = widget.productId;
    final slug = ProductSeo.handleize(widget.currentTitle());
    if (id.isEmpty) return 'https://$_storefrontHost/product/${slug.isEmpty ? '…' : slug}';
    return 'https://$_storefrontHost/product/${slug.isEmpty ? '' : '$slug-'}$id';
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: widget.decoration,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _cardHeader(
            c,
            'Search engine listing',
            trailing: widget.isEditing
                ? IconButton(
                    tooltip: _expanded ? 'Hide fields' : 'Edit search engine listing',
                    onPressed: () => setState(() => _expanded = !_expanded),
                    style: IconButton.styleFrom(backgroundColor: c.panel),
                    icon: Icon(_expanded ? Icons.expand_less_rounded : Icons.edit_outlined, size: 18, color: c.muted),
                  )
                : null,
          ),
          const SizedBox(height: 10),
          _googlePreview(),
          if (_expanded && widget.isEditing) ...[
            const SizedBox(height: 18),
            _pageTitleField(),
            const SizedBox(height: 16),
            _metaDescriptionField(),
            const SizedBox(height: 16),
            _urlHandleField(),
          ],
        ],
      ),
    );
  }

  Widget _googlePreview() {
    final image = widget.previewImageUrl;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: c.panel, borderRadius: BorderRadius.circular(12)),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(_previewTitle,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: _font(17, c.link, weight: FontWeight.w500, height: 1.3)),
                const SizedBox(height: 6),
                Text(_previewDescription,
                    maxLines: 3, overflow: TextOverflow.ellipsis, style: _font(13, c.muted, height: 1.45)),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Container(
                      width: 26,
                      height: 26,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: Colors.white,
                        shape: BoxShape.circle,
                        border: Border.all(color: c.border),
                      ),
                      child: const Icon(Icons.agriculture_rounded, size: 15, color: Color(0xFF059669)),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('EBS Krishi Dukaan', style: _font(12.5, c.text, weight: FontWeight.w500)),
                          Text(_previewUrl,
                              maxLines: 1, overflow: TextOverflow.ellipsis, style: _font(12, c.muted)),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          if (image != null && image.isNotEmpty) ...[
            const SizedBox(width: 16),
            Container(
              width: 104,
              height: 104,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: c.border),
              ),
              clipBehavior: Clip.antiAlias,
              child: Image.network(
                image,
                fit: BoxFit.contain,
                errorBuilder: (context, error, stackTrace) =>
                    Icon(Icons.image_outlined, color: c.subtle, size: 28),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _label(String text) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Text(text, style: _font(13, c.text, weight: FontWeight.w500)),
      );

  Widget _counter(int used, int max) => Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Text('$used of $max characters used',
            style: _font(12, used >= max ? const Color(0xFFB98900) : c.muted)),
      );

  Widget _pageTitleField() {
    final title = widget.currentTitle().trim();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _label('Page title'),
        TextField(
          controller: e.metaTitle,
          maxLength: ProductSeo.maxMetaTitle,
          maxLengthEnforcement: MaxLengthEnforcement.enforced,
          style: _font(13.5, c.text),
          decoration: _fieldDecoration(c, hint: title.isEmpty ? null : title),
        ),
        _counter(e.metaTitle.text.length, ProductSeo.maxMetaTitle),
      ],
    );
  }

  Widget _metaDescriptionField() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _label('Meta description'),
        TextField(
          controller: e.metaDescription,
          maxLength: ProductSeo.maxMetaDescription,
          maxLengthEnforcement: MaxLengthEnforcement.enforced,
          minLines: 4,
          maxLines: 6,
          keyboardType: TextInputType.multiline,
          style: _font(13.5, c.text, height: 1.45),
          decoration: _fieldDecoration(c,
              hint: 'Describe the product for search results, e.g. what it does, the dose and which crops.'),
        ),
        _counter(e.metaDescription.text.length, ProductSeo.maxMetaDescription),
      ],
    );
  }

  Widget _urlHandleField() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(child: _label('URL handle')),
            TextButton(
              onPressed: () {
                final generated = ProductSeo.handleize(widget.currentTitle());
                if (generated.isNotEmpty) e.urlHandle.text = generated;
              },
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                minimumSize: const Size(0, 28),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: Text('Use product title', style: _font(12.5, c.accent, weight: FontWeight.w500)),
            ),
          ],
        ),
        Focus(
          onFocusChange: (hasFocus) {
            if (!hasFocus && e.urlHandle.text.isNotEmpty) {
              final cleaned = ProductSeo.handleize(e.urlHandle.text);
              if (cleaned != e.urlHandle.text) e.urlHandle.text = cleaned;
            }
          },
          child: TextField(
            controller: e.urlHandle,
            maxLength: 120,
            inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[A-Za-z0-9\- ]'))],
            style: _font(13.5, c.text),
            decoration: _fieldDecoration(
              c,
              hint: ProductSeo.handleize(widget.currentTitle()),
              prefix: Padding(
                padding: const EdgeInsets.only(left: 12, right: 2),
                child: Text('product/', style: _font(13.5, c.muted)),
              ),
            ),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          _effectiveHandle.isEmpty ? 'Leave empty to keep the current link: $_previewUrl' : _previewUrl,
          style: _font(12, c.muted),
        ),
      ],
    );
  }
}

// ============================================================================
// PRODUCT METAFIELDS
// ============================================================================

/// Shopify-style "Product metafields" list: FAQ Schema, video details, YouTube id and overview.
class ProductMetafieldsCard extends StatefulWidget {
  final ProductSeoEditor editor;
  final bool isEditing;
  final bool isDark;
  final BoxDecoration decoration;

  const ProductMetafieldsCard({
    super.key,
    required this.editor,
    required this.isEditing,
    required this.isDark,
    required this.decoration,
  });

  @override
  State<ProductMetafieldsCard> createState() => _ProductMetafieldsCardState();
}

class _ProductMetafieldsCardState extends State<ProductMetafieldsCard> {
  final Set<String> _revealed = {};

  ProductSeoEditor get e => widget.editor;
  _Palette get c => _Palette(widget.isDark);

  bool _show(String key, TextEditingController ctl) => ctl.text.trim().isNotEmpty || _revealed.contains(key);

  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[
      _row('FAQ Schema', _faqValue(), alignTop: true),
      _row('Video Duration', _textValue('duration', e.videoDuration, hint: 'e.g. 2:30')),
      _row('Video Upload Date', _dateValue()),
      _row('YouTube Video ID', _textValue('youtube', e.youtube, hint: 'Video ID or YouTube link')),
      _row('Overview',
          _textValue('overview', e.overview, hint: 'Short summary shown above the description', maxLines: 4),
          alignTop: true),
    ];
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: widget.decoration,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _cardHeader(c, 'Product metafields'),
          const SizedBox(height: 10),
          Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: c.border),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Column(
              children: [
                for (var i = 0; i < rows.length; i++) ...[
                  if (i > 0) Divider(height: 1, color: c.border),
                  rows[i],
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _row(String label, Widget value, {bool alignTop = false}) {
    return LayoutBuilder(builder: (context, constraints) {
      final narrow = constraints.maxWidth < 520;
      final labelWidget = Padding(
        padding: EdgeInsets.only(top: alignTop && !narrow ? 10 : 0),
        child: Text(label, style: _font(13, c.text, weight: FontWeight.w500)),
      );
      if (narrow) {
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [labelWidget, const SizedBox(height: 8), value],
          ),
        );
      }
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
          crossAxisAlignment: alignTop ? CrossAxisAlignment.start : CrossAxisAlignment.center,
          children: [
            SizedBox(width: 200, child: labelWidget),
            const SizedBox(width: 12),
            Expanded(child: value),
          ],
        ),
      );
    });
  }

  Widget _addChip(VoidCallback onTap) {
    return Align(
      alignment: Alignment.centerLeft,
      child: OutlinedButton.icon(
        onPressed: onTap,
        icon: Icon(Icons.add_rounded, size: 16, color: c.muted),
        label: Text('Add', style: _font(12.5, c.text, weight: FontWeight.w500)),
        style: OutlinedButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          minimumSize: const Size(0, 30),
          side: BorderSide(color: c.border),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        ),
      ),
    );
  }

  Widget _readOnly(String text) {
    if (text.trim().isEmpty) return Text('—', style: _font(13, c.subtle));
    return SelectableText(text, style: _font(13, c.text, height: 1.4));
  }

  Widget _textValue(String key, TextEditingController ctl, {required String hint, int maxLines = 1}) {
    if (!widget.isEditing) return _readOnly(ctl.text);
    if (!_show(key, ctl)) return _addChip(() => setState(() => _revealed.add(key)));
    return TextField(
      controller: ctl,
      autofocus: _revealed.contains(key) && ctl.text.isEmpty,
      minLines: 1,
      maxLines: maxLines,
      style: _font(13.5, c.text),
      decoration: _fieldDecoration(c, hint: hint),
    );
  }

  Widget _dateValue() {
    final ctl = e.videoUploadDate;
    if (!widget.isEditing) return _readOnly(ctl.text);
    if (!_show('date', ctl)) {
      return _addChip(() async {
        setState(() => _revealed.add('date'));
        await _pickDate();
      });
    }
    return TextField(
      controller: ctl,
      readOnly: true,
      onTap: _pickDate,
      style: _font(13.5, c.text),
      decoration: _fieldDecoration(
        c,
        hint: 'Pick a date',
        suffix: ctl.text.isEmpty
            ? Icon(Icons.calendar_today_outlined, size: 16, color: c.muted)
            : IconButton(
                tooltip: 'Clear',
                icon: Icon(Icons.close_rounded, size: 16, color: c.muted),
                onPressed: () => setState(() => ctl.clear()),
              ),
      ),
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

  Widget _faqValue() {
    if (!widget.isEditing) {
      if (e.faqs.isEmpty) return _readOnly('');
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _jsonBox(readOnly: true),
          const SizedBox(height: 6),
          Text('${e.faqs.length} question${e.faqs.length == 1 ? '' : 's'}', style: _font(12, c.muted)),
        ],
      );
    }
    if (!_show('faq', e.faqJson)) {
      return Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 8,
        children: [
          _addChip(() => setState(() => _revealed.add('faq'))),
          TextButton(
            onPressed: _openQuestionEditor,
            child: Text('Add questions one by one', style: _font(12.5, c.accent, weight: FontWeight.w500)),
          ),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _jsonBox(readOnly: false),
        const SizedBox(height: 6),
        Row(
          children: [
            Expanded(
              child: Text(
                e.faqJsonError ??
                    (e.faqs.isEmpty
                        ? 'Paste the FAQ Schema JSON from Shopify, or add questions one by one.'
                        : '${e.faqs.length} question${e.faqs.length == 1 ? '' : 's'} found'),
                style: _font(12, e.faqJsonError != null ? const Color(0xFFD72C0D) : c.muted),
              ),
            ),
            TextButton.icon(
              onPressed: _openQuestionEditor,
              icon: Icon(Icons.edit_note_rounded, size: 18, color: c.accent),
              label: Text('Edit as questions', style: _font(12.5, c.accent, weight: FontWeight.w500)),
            ),
          ],
        ),
      ],
    );
  }

  Widget _jsonBox({required bool readOnly}) {
    return TextField(
      controller: e.faqJson,
      readOnly: readOnly,
      autofocus: !readOnly && e.faqJson.text.isEmpty && _revealed.contains('faq'),
      minLines: 4,
      maxLines: 10,
      keyboardType: TextInputType.multiline,
      onChanged: (_) => setState(e.parseFaqJson),
      style: GoogleFonts.robotoMono(fontSize: 12, color: c.text, height: 1.4),
      decoration: _fieldDecoration(
        c,
        hint: '{\n  "@context": "https://schema.org",\n  "@type": "FAQPage",\n  "mainEntity": [ ... ]\n}',
        error: !readOnly && e.faqJsonError != null,
      ).copyWith(fillColor: c.panel),
    );
  }

  Future<void> _openQuestionEditor() async {
    final result = await showDialog<List<ProductFaq>>(
      context: context,
      builder: (ctx) => _FaqQuestionDialog(initial: e.faqs, palette: c),
    );
    if (result == null || !mounted) return;
    setState(() {
      e.setFaqs(result);
      if (result.isNotEmpty) _revealed.add('faq');
    });
  }
}

class _FaqQuestionDialog extends StatefulWidget {
  final List<ProductFaq> initial;
  final _Palette palette;

  const _FaqQuestionDialog({required this.initial, required this.palette});

  @override
  State<_FaqQuestionDialog> createState() => _FaqQuestionDialogState();
}

class _FaqQuestionDialogState extends State<_FaqQuestionDialog> {
  late final List<(TextEditingController, TextEditingController)> _rows;
  String? _error;

  _Palette get c => widget.palette;

  @override
  void initState() {
    super.initState();
    _rows = widget.initial
        .map((f) => (TextEditingController(text: f.question), TextEditingController(text: f.answer)))
        .toList();
    if (_rows.isEmpty) _rows.add((TextEditingController(), TextEditingController()));
  }

  @override
  void dispose() {
    for (final (q, a) in _rows) {
      q.dispose();
      a.dispose();
    }
    super.dispose();
  }

  void _save() {
    final out = <ProductFaq>[];
    for (final (q, a) in _rows) {
      final qt = q.text.trim();
      final at = a.text.trim();
      if (qt.isEmpty && at.isEmpty) continue;
      if (qt.isEmpty || at.isEmpty) {
        setState(() => _error = 'Each FAQ needs both a question and an answer.');
        return;
      }
      out.add(ProductFaq(question: qt, answer: at));
    }
    Navigator.pop(context, out);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('FAQ questions', style: _font(16, c.text, weight: FontWeight.w600)),
      content: SizedBox(
        width: 620,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var i = 0; i < _rows.length; i++)
                Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: c.border),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text('Question ${i + 1}', style: _font(12.5, c.muted, weight: FontWeight.w600)),
                          const Spacer(),
                          IconButton(
                            tooltip: 'Move up',
                            visualDensity: VisualDensity.compact,
                            onPressed: i == 0
                                ? null
                                : () => setState(() {
                                      final row = _rows.removeAt(i);
                                      _rows.insert(i - 1, row);
                                    }),
                            icon: const Icon(Icons.arrow_upward_rounded, size: 16),
                          ),
                          IconButton(
                            tooltip: 'Remove',
                            visualDensity: VisualDensity.compact,
                            onPressed: () => setState(() {
                              final (q, a) = _rows.removeAt(i);
                              q.dispose();
                              a.dispose();
                            }),
                            icon: const Icon(Icons.delete_outline_rounded, size: 18, color: Color(0xFFD72C0D)),
                          ),
                        ],
                      ),
                      TextField(
                        controller: _rows[i].$1,
                        maxLength: 300,
                        style: _font(13.5, c.text),
                        decoration: _fieldDecoration(c, hint: 'e.g. What is the dose per acre?'),
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: _rows[i].$2,
                        maxLength: 3000,
                        minLines: 2,
                        maxLines: 5,
                        style: _font(13.5, c.text),
                        decoration: _fieldDecoration(c, hint: 'Answer'),
                      ),
                    ],
                  ),
                ),
              TextButton.icon(
                onPressed: () => setState(() => _rows.add((TextEditingController(), TextEditingController()))),
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('Add question'),
              ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(_error!, style: _font(12.5, const Color(0xFFD72C0D))),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(onPressed: _save, child: const Text('Done')),
      ],
    );
  }
}
