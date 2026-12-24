import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../core/models/admin_user.dart';
import '../../../core/models/product.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/utils/seller_product_matcher.dart';
import 'app_product_image.dart';
import 'pagination_footer.dart';

enum _OwnerFilter { thisSeller, withoutSeller, otherSellers }

/// Shows the products of one seller and gives the seller more products, with or
/// without a current seller. It has no ordering: that belongs to website sections.
class AssignProductsToSellerPane extends StatefulWidget {
  final List<Product> products;
  final AdminUser seller;

  /// Saves the new seller of one product and returns the saved product.
  final Future<Product> Function(String productId, String sellerId) onAssign;

  /// Called after a run in which at least one product was saved.
  final VoidCallback onAssigned;

  /// Tells the parent when a run starts and ends, so that it can keep this pane open.
  final ValueChanged<bool>? onSavingChanged;

  /// Shown above the title, for example a location picker on small screens.
  final Widget? header;

  /// The server accepts a limited number of product changes a minute.
  final Duration rateLimitDelay;

  const AssignProductsToSellerPane({
    super.key,
    required this.products,
    required this.seller,
    required this.onAssign,
    required this.onAssigned,
    this.onSavingChanged,
    this.header,
    this.rateLimitDelay = const Duration(seconds: 10),
  });

  @override
  State<AssignProductsToSellerPane> createState() => _AssignProductsToSellerPaneState();
}

class _AssignProductsToSellerPaneState extends State<AssignProductsToSellerPane> {
  static const _green = Color(0xFF059669);
  static const _red = Color(0xFFDC2626);
  static const _maxRateLimitRetries = 7;

  final _searchCtrl = TextEditingController();
  final Set<String> _pickedIds = {};

  /// Products saved here that the parent's list does not show yet.
  final Map<String, Product> _saved = {};
  _OwnerFilter _filter = _OwnerFilter.thisSeller;
  String _query = '';

  /// Chosen brand: null for all, [_noBrand] for products without one.
  String? _brandKey;
  String _brandName = '';
  int _page = 1;
  int _rowsPerPage = 20;
  static const _noBrand = '';

  bool _isSaving = false;
  bool _stopRequested = false;
  int _doneCount = 0;
  int _totalCount = 0;
  int? _assignedCount;
  List<String> _failures = const [];

  @override
  void didUpdateWidget(AssignProductsToSellerPane oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_saved.isNotEmpty) {
      for (final p in widget.products) {
        if (_saved[p.id]?.sellerId == p.sellerId) _saved.remove(p.id);
      }
    }
    if (oldWidget.seller.id != widget.seller.id) {
      _pickedIds.clear();
      _searchCtrl.clear();
      _query = '';
      _brandKey = null;
      _page = 1;
      _filter = _OwnerFilter.thisSeller;
      _assignedCount = null;
      _failures = const [];
    }
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  List<Product> get _products => [for (final p in widget.products) _saved[p.id] ?? p];

  bool _isOwned(Product p) => p.sellerId == widget.seller.id;

  /// Picked products that this seller does not have yet.
  List<Product> get _toAssign =>
      _products.where((p) => _pickedIds.contains(p.id) && !_isOwned(p)).toList();

  static String _ownerName(Product p) {
    if (p.sellerId.isEmpty) return 'No seller';
    return p.sellerName.isNotEmpty ? p.sellerName : 'Unknown seller';
  }

  _OwnerFilter _filterOf(Product p) {
    if (p.sellerId.isEmpty) return _OwnerFilter.withoutSeller;
    return _isOwned(p) ? _OwnerFilter.thisSeller : _OwnerFilter.otherSellers;
  }

  List<Product> get _visibleProducts => _products.where((p) {
        if (_filterOf(p) != _filter) return false;
        if (_brandKey != null && SellerProductMatcher.canonicalKey(p.brandName) != _brandKey) return false;
        if (_query.isEmpty) return true;
        return '${p.title} ${p.sku} ${p.brandName} ${_ownerName(p)}'.toLowerCase().contains(_query);
      }).toList();

  void _search() => setState(() {
        _query = _searchCtrl.text.trim().toLowerCase();
        _page = 1;
      });

  void _setBrand(String? key, [String name = '']) => setState(() {
        _brandKey = key;
        _brandName = name;
        _page = 1;
      });

  Future<void> _chooseBrand(List<BrandCount> brands, int total) async {
    final chosen = await showDialog<BrandCount>(
      context: context,
      builder: (_) => _BrandPickerDialog(brands: brands, total: total, selectedKey: _brandKey),
    );
    if (chosen == null || !mounted) return;
    _setBrand(chosen.key == _BrandPickerDialog.allBrands.key ? null : chosen.key, chosen.name);
  }

  Future<bool> _confirm(AdminUser seller, List<Product> products) async {
    final movedFrom = <String, int>{};
    for (final p in products.where((p) => p.sellerId.isNotEmpty)) {
      movedFrom.update(_ownerName(p), (n) => n + 1, ifAbsent: () => 1);
    }
    final isDealer = seller.pricingModel == 'DEALER_COMMISSION';

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          'Assign ${_countLabel(products.length)} to ${seller.displayName}?',
          style: GoogleFonts.plusJakartaSans(fontSize: 16, fontWeight: FontWeight.w800),
        ),
        content: SizedBox(
          width: 420,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (movedFrom.isEmpty)
                const Text('These products have no seller yet.')
              else ...[
                const Text('These products will move away from their current seller:'),
                const SizedBox(height: 6),
                for (final entry in movedFrom.entries) Text('• ${entry.key}: ${_countLabel(entry.value)}'),
                const SizedBox(height: 10),
                const Text('Orders already placed stay with the earlier seller.'),
              ],
              if (isDealer) ...[
                const SizedBox(height: 12),
                Text(
                  '${seller.displayName} is a dealer commission seller. The prices and stock of these products '
                  'will be reset to 0, and they will be taken off the website until you enter new ones.',
                  style: const TextStyle(color: _red, fontWeight: FontWeight.w600),
                ),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(backgroundColor: _green, foregroundColor: Colors.white),
            child: const Text('Yes, assign'),
          ),
        ],
      ),
    );
    return confirmed ?? false;
  }

  Future<Product> _assignWithRetry(String productId, String sellerId) async {
    for (var attempt = 0;; attempt++) {
      try {
        return await widget.onAssign(productId, sellerId);
      } on ApiException catch (e) {
        if (e.statusCode != 429 || attempt >= _maxRateLimitRetries || _stopRequested) rethrow;
        await Future<void>.delayed(widget.rateLimitDelay);
      }
    }
  }

  Future<void> _submit() async {
    final seller = widget.seller;
    final targets = _toAssign;
    // The pane can be closed during the run, so these are kept from the start.
    final onSavingChanged = widget.onSavingChanged;
    final onAssigned = widget.onAssigned;
    if (targets.isEmpty || _isSaving) return;
    if (!await _confirm(seller, targets) || !mounted) return;

    setState(() {
      _isSaving = true;
      _stopRequested = false;
      _doneCount = 0;
      _totalCount = targets.length;
      _assignedCount = null;
      _failures = const [];
    });
    onSavingChanged?.call(true);

    final failures = <String>[];
    var savedCount = 0;
    for (final product in targets) {
      if (_stopRequested) break;
      try {
        final saved = await _assignWithRetry(product.id, seller.id);
        savedCount++;
        _pickedIds.remove(product.id);
        _saved[product.id] = saved;
      } catch (e) {
        failures.add('${product.title}: $e');
      }
      if (!mounted) break;
      setState(() => _doneCount++);
    }

    if (savedCount > 0) onAssigned();
    onSavingChanged?.call(false);
    if (!mounted) return;
    setState(() {
      _isSaving = false;
      _assignedCount = savedCount;
      _failures = failures;
    });
  }

  static String _countLabel(int count) => '$count product${count == 1 ? '' : 's'}';

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final surfaceColor = isDark ? const Color(0xFF161E2E) : Colors.white;
    final borderColor = isDark ? const Color(0xFF1F2937) : const Color(0xFFE2E8F0);
    final textPrimary = isDark ? Colors.white : const Color(0xFF0F172A);
    final textSecondary = isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);

    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: surfaceColor,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: borderColor),
      ),
      // The ticks and ripples of the rows are painted on this.
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildHeader(textPrimary, textSecondary),
            Divider(height: 1, color: borderColor),
            _buildToolbar(borderColor, textPrimary, textSecondary),
            _buildBrandRow(borderColor, textPrimary, textSecondary),
            Divider(height: 1, color: borderColor),
            Expanded(child: _buildList(borderColor, textPrimary, textSecondary)),
            if (_failures.isNotEmpty) _buildFailures(),
            if (_isSaving || _toAssign.isNotEmpty || (_assignedCount ?? 0) > 0) ...[
              Divider(height: 1, color: borderColor),
              _buildFooter(textSecondary),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildHeader(Color textPrimary, Color textSecondary) {
    final seller = widget.seller;
    final phone = seller.phoneNumber.isEmpty ? '' : ' • ${seller.phoneNumber}';
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (widget.header != null) ...[widget.header!, const SizedBox(height: 14)],
          Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: _green.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: _green.withValues(alpha: 0.25)),
                ),
                child: const Icon(Icons.storefront_rounded, size: 19, color: _green),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Two sellers can have near-identical names, so the phone number tells them apart.
                    Text(
                      '${seller.displayName}$phone',
                      style: GoogleFonts.plusJakartaSans(fontSize: 17, fontWeight: FontWeight.w800, color: textPrimary),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      SellerProductMatcher.summary(_products.where(_isOwned)),
                      style: GoogleFonts.plusJakartaSans(fontSize: 12.5, fontWeight: FontWeight.w700, color: _green),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      'Assigning a product here saves straight away and moves its brand along. The order on the website does not change.',
                      style: GoogleFonts.plusJakartaSans(fontSize: 12, color: textSecondary),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildToolbar(Color borderColor, Color textPrimary, Color textSecondary) {
    final counts = <_OwnerFilter, int>{};
    for (final p in _products) {
      counts.update(_filterOf(p), (n) => n + 1, ifAbsent: () => 1);
    }
    const filters = [
      (_OwnerFilter.thisSeller, 'With this seller'),
      (_OwnerFilter.withoutSeller, 'No seller yet'),
      (_OwnerFilter.otherSellers, 'With other sellers'),
    ];

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
      child: Wrap(
        spacing: 10,
        runSpacing: 10,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          for (final (value, label) in filters)
            ChoiceChip(
              label: Text('$label (${counts[value] ?? 0})'),
              selected: _filter == value,
              showCheckmark: false,
              selectedColor: _green,
              labelStyle: GoogleFonts.plusJakartaSans(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: _filter == value ? Colors.white : textSecondary,
              ),
              onSelected: _isSaving ? null : (_) => setState(() {
                        _filter = value;
                        _brandKey = null;
                        _page = 1;
                      }),
            ),
          SizedBox(
            width: 280,
            child: TextField(
              controller: _searchCtrl,
              enabled: !_isSaving,
              style: GoogleFonts.plusJakartaSans(fontSize: 13, color: textPrimary),
              textInputAction: TextInputAction.search,
              onSubmitted: (_) => _search(),
              // The search runs from the button or Enter. Emptying the box shows everything again.
              onChanged: (v) => v.trim().isEmpty && _query.isNotEmpty ? _search() : setState(() {}),
              decoration: InputDecoration(
                isDense: true,
                hintText: 'Search product, SKU, brand or seller',
                hintStyle: GoogleFonts.plusJakartaSans(fontSize: 12, color: textSecondary),
                prefixIcon: Icon(Icons.search_rounded, size: 18, color: textSecondary),
                suffixIcon: _searchCtrl.text.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Clear search',
                        icon: const Icon(Icons.close_rounded, size: 16),
                        onPressed: _isSaving
                            ? null
                            : () {
                                _searchCtrl.clear();
                                _search();
                              },
                      ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: BorderSide(color: borderColor),
                ),
              ),
            ),
          ),
          ElevatedButton(
            onPressed: _isSaving ? null : _search,
            style: ElevatedButton.styleFrom(
              backgroundColor: _green,
              foregroundColor: Colors.white,
              elevation: 0,
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            ),
            child: Text('Search', style: GoogleFonts.plusJakartaSans(fontSize: 12.5, fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );
  }

  /// The brands in the open list with their product counts. Choosing one shows only that brand,
  /// so a whole brand can be ticked at once. One seller has few brands, so those are all shown;
  /// the other lists can have dozens and use a searchable list.
  Widget _buildBrandRow(Color borderColor, Color textPrimary, Color textSecondary) {
    final listed = _products.where((p) => _filterOf(p) == _filter).toList();
    final brands = SellerProductMatcher.brandCounts(listed);
    final withoutBrand = listed.length - brands.fold<int>(0, (sum, b) => sum + b.count);
    if (_filter != _OwnerFilter.thisSeller) {
      final selectable = _visibleProducts.where((p) => !_isOwned(p)).toList();
      final allSelected = selectable.isNotEmpty && selectable.every((p) => _pickedIds.contains(p.id));
      return Padding(
        padding: const EdgeInsets.fromLTRB(18, 0, 18, 12),
        child: Wrap(
          spacing: 6,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (brands.isNotEmpty || _brandKey != null)
              OutlinedButton.icon(
                onPressed: _isSaving
                    ? null
                    : () => _chooseBrand([
                          ...brands,
                          if (withoutBrand > 0) (key: _noBrand, name: 'No brand', count: withoutBrand),
                        ], listed.length),
                icon: const Icon(Icons.sell_outlined, size: 15),
                label: Text(
                  _brandKey == null ? 'Choose a brand (${brands.length})' : 'Brand: $_brandName',
                  style: GoogleFonts.plusJakartaSans(fontSize: 12, fontWeight: FontWeight.w700),
                ),
                style: OutlinedButton.styleFrom(
                  foregroundColor: _brandKey == null ? textPrimary : _green,
                  backgroundColor: _brandKey == null ? null : _green.withValues(alpha: 0.12),
                  side: BorderSide(color: _brandKey == null ? borderColor : _green),
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                ),
              ),
            if (_brandKey != null)
              TextButton(
                onPressed: _isSaving ? null : () => _setBrand(null),
                child: const Text('Show all brands'),
              ),
            TextButton.icon(
              onPressed: selectable.isEmpty || _isSaving
                  ? null
                  : () => setState(() {
                        final ids = selectable.map((p) => p.id);
                        allSelected ? _pickedIds.removeAll(ids) : _pickedIds.addAll(ids);
                      }),
              icon: Icon(allSelected ? Icons.deselect_rounded : Icons.select_all_rounded, size: 16),
              label: Text(allSelected ? 'Deselect all' : 'Select all (${selectable.length})'),
            ),
          ],
        ),
      );
    }
    if (brands.isEmpty) return const SizedBox.shrink();
    final options = <(String?, String)>[
      (null, 'All brands (${brands.length})'),
      for (final b in brands) (b.key, '${b.name} (${b.count})'),
      if (withoutBrand > 0) (_noBrand, 'No brand ($withoutBrand)'),
    ];

    return ConstrainedBox(
      constraints: const BoxConstraints(maxHeight: 112),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(18, 0, 18, 12),
        child: Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final (key, label) in options)
              InkWell(
                onTap: _isSaving ? null : () => _setBrand(key),
                borderRadius: BorderRadius.circular(6),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                  decoration: BoxDecoration(
                    color: _brandKey == key ? _green.withValues(alpha: 0.12) : null,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: _brandKey == key ? _green : borderColor),
                  ),
                  child: Text(
                    label,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: _brandKey == key ? _green : textPrimary,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmpty(Color textPrimary, Color textSecondary) {
    final sellerHasNone = _filter == _OwnerFilter.thisSeller && _query.isEmpty && _brandKey == null;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              sellerHasNone ? 'This seller has no products yet.' : 'No products found here.',
              textAlign: TextAlign.center,
              style: GoogleFonts.plusJakartaSans(fontSize: 14, fontWeight: FontWeight.w700, color: textPrimary),
            ),
            if (sellerHasNone) ...[
              const SizedBox(height: 6),
              Text(
                'Open "No seller yet" or "With other sellers", tick products and press Assign.',
                textAlign: TextAlign.center,
                style: GoogleFonts.plusJakartaSans(fontSize: 12.5, color: textSecondary),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildList(Color borderColor, Color textPrimary, Color textSecondary) {
    final products = _visibleProducts;
    if (products.isEmpty) return _buildEmpty(textPrimary, textSecondary);
    final totalPages = (products.length / _rowsPerPage).ceil();
    // Assigning products can empty the last page.
    final page = _page.clamp(1, totalPages);
    final start = (page - 1) * _rowsPerPage;
    final rows = products.skip(start).take(_rowsPerPage).toList();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Column(
      children: [
        Expanded(child: _buildRows(rows, page, borderColor, textPrimary, textSecondary)),
        Divider(height: 1, color: borderColor),
        LayoutBuilder(
          builder: (_, box) => PaginationFooter(
            totalItems: products.length,
            totalPages: totalPages,
            currentPage: page,
            rowsPerPage: _rowsPerPage,
            rowsPerPageOptions: const [10, 20, 50, 100],
            startIndex: start,
            endIndex: start + rows.length,
            isDark: isDark,
            surfaceColor: isDark ? const Color(0xFF161E2E) : Colors.white,
            borderColor: borderColor,
            isWide: box.maxWidth >= 700,
            onPageChanged: (v) => setState(() => _page = v),
            onRowsPerPageChanged: (v) => setState(() {
              _rowsPerPage = v;
              _page = 1;
            }),
          ),
        ),
      ],
    );
  }

  Widget _buildRows(List<Product> products, int page, Color borderColor, Color textPrimary, Color textSecondary) {
    return ListView.separated(
      // A new key starts every page at the top.
      key: ValueKey('$_filter $_brandKey $_query $_rowsPerPage $page'),
      padding: const EdgeInsets.symmetric(horizontal: 14),
      itemCount: products.length,
      separatorBuilder: (_, _) => Divider(height: 1, color: borderColor),
      itemBuilder: (_, index) {
        final p = products[index];
        final owned = _isOwned(p);
        final hasSeller = p.sellerId.isNotEmpty;
        final row = Row(
          children: [
            AppProductImage(
              imageUrl: p.thumbnailUrl,
              fallbackUrls: p.candidateImageUrls,
              width: 44,
              height: 44,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    p.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.plusJakartaSans(fontSize: 13, fontWeight: FontWeight.w700, color: textPrimary),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    [
                      if (p.brandName.isNotEmpty) p.brandName,
                      if (!owned) 'Seller: ${_ownerName(p)}' else if (p.sku.isNotEmpty) 'SKU: ${p.sku}',
                    ].join(' • '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: owned || hasSeller ? textSecondary : const Color(0xFFB45309),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Text(
              '₹${p.displayRate.toStringAsFixed(0)}',
              style: GoogleFonts.plusJakartaSans(fontSize: 13, fontWeight: FontWeight.w800, color: _green),
            ),
          ],
        );
        if (owned) {
          return Padding(
            key: ValueKey(p.id),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
            child: row,
          );
        }
        return CheckboxListTile(
          key: ValueKey(p.id),
          dense: true,
          controlAffinity: ListTileControlAffinity.leading,
          activeColor: _green,
          value: _pickedIds.contains(p.id),
          onChanged: _isSaving
              ? null
              : (v) => setState(() => v == true ? _pickedIds.add(p.id) : _pickedIds.remove(p.id)),
          title: row,
        );
      },
    );
  }

  Widget _buildFailures() {
    return Container(
      constraints: const BoxConstraints(maxHeight: 110),
      color: _red.withValues(alpha: 0.08),
      padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 10),
      child: SingleChildScrollView(
        child: Text(
          '${_countLabel(_failures.length)} could not be assigned and stayed ticked:\n${_failures.join('\n')}',
          style: GoogleFonts.plusJakartaSans(fontSize: 12, fontWeight: FontWeight.w600, color: _red),
        ),
      ),
    );
  }

  Widget _buildFooter(Color textSecondary) {
    final count = _toAssign.length;
    final hint = _isSaving
        ? 'Assigning $_doneCount of $_totalCount. Large batches pause now and then, so keep this page open.'
        : count > 0
            ? '${_countLabel(count)} selected'
            : 'Assigned ${_countLabel(_assignedCount ?? 0)} to ${widget.seller.displayName}.';
    return Padding(
      padding: const EdgeInsets.fromLTRB(22, 12, 22, 14),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  hint,
                  style: GoogleFonts.plusJakartaSans(fontSize: 12.5, fontWeight: FontWeight.w700, color: textSecondary),
                ),
                if (_isSaving) ...[
                  const SizedBox(height: 8),
                  LinearProgressIndicator(value: _doneCount / _totalCount, color: _green),
                ],
              ],
            ),
          ),
          const SizedBox(width: 16),
          if (_isSaving)
            TextButton(
              onPressed: _stopRequested ? null : () => setState(() => _stopRequested = true),
              child: Text(_stopRequested ? 'Stopping...' : 'Stop'),
            )
          else if (count > 0)
            ElevatedButton.icon(
              onPressed: _submit,
              icon: const Icon(Icons.check_rounded, size: 16),
              label: Text('Assign ${_countLabel(count)}'),
              style: ElevatedButton.styleFrom(
                backgroundColor: _green,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
              ),
            ),
        ],
      ),
    );
  }
}

/// A searchable list of brands. Returns the chosen brand, or [allBrands].
class _BrandPickerDialog extends StatefulWidget {
  static const BrandCount allBrands = (key: '*', name: 'All brands', count: 0);

  final List<BrandCount> brands;
  final int total;
  final String? selectedKey;

  const _BrandPickerDialog({required this.brands, required this.total, required this.selectedKey});

  @override
  State<_BrandPickerDialog> createState() => _BrandPickerDialogState();
}

class _BrandPickerDialogState extends State<_BrandPickerDialog> {
  static const _green = Color(0xFF059669);
  String _query = '';

  Widget _row(String name, int count, bool isSelected, BrandCount value) => ListTile(
        dense: true,
        selected: isSelected,
        selectedColor: _green,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        title: Text(name, style: GoogleFonts.plusJakartaSans(fontSize: 13, fontWeight: FontWeight.w700)),
        trailing: Text(
          '$count product${count == 1 ? '' : 's'}',
          style: GoogleFonts.plusJakartaSans(fontSize: 12, fontWeight: FontWeight.w600),
        ),
        onTap: () => Navigator.pop(context, value),
      );

  @override
  Widget build(BuildContext context) {
    final brands = widget.brands.where((b) => b.name.toLowerCase().contains(_query)).toList();
    return AlertDialog(
      title: Text('Choose a brand', style: GoogleFonts.plusJakartaSans(fontSize: 16, fontWeight: FontWeight.w800)),
      content: SizedBox(
        width: 420,
        height: 460,
        child: Column(
          children: [
            TextField(
              autofocus: true,
              style: GoogleFonts.plusJakartaSans(fontSize: 13),
              onChanged: (v) => setState(() => _query = v.trim().toLowerCase()),
              decoration: InputDecoration(
                isDense: true,
                hintText: 'Search brand',
                prefixIcon: const Icon(Icons.search_rounded, size: 18),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
              ),
            ),
            const SizedBox(height: 10),
            Expanded(
              child: brands.isEmpty
                  ? const Center(child: Text('No brand found.'))
                  : ListView(
                      children: [
                        if (_query.isEmpty)
                          _row('All brands', widget.total, widget.selectedKey == null, _BrandPickerDialog.allBrands),
                        for (final b in brands) _row(b.name, b.count, widget.selectedKey == b.key, b),
                      ],
                    ),
            ),
          ],
        ),
      ),
      actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel'))],
    );
  }
}
