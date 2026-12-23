import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../core/models/admin_user.dart';
import '../../../core/models/product.dart';
import '../../../core/network/api_exception.dart';
import 'app_product_image.dart';

enum _OwnerFilter { all, withoutSeller, withSeller }

/// Assigns catalog products to a seller, or moves them from one seller to another.
class AssignProductsToSellerDialog extends StatefulWidget {
  final List<Product> products;
  final List<AdminUser> sellers;

  /// Saves the new seller of one product and returns the saved product.
  final Future<Product> Function(String productId, String sellerId) onAssign;

  /// Called after a run in which at least one product was saved.
  final VoidCallback onAssigned;

  /// The server accepts a limited number of product changes a minute.
  final Duration rateLimitDelay;

  const AssignProductsToSellerDialog({
    super.key,
    required this.products,
    required this.sellers,
    required this.onAssign,
    required this.onAssigned,
    this.rateLimitDelay = const Duration(seconds: 10),
  });

  @override
  State<AssignProductsToSellerDialog> createState() => _AssignProductsToSellerDialogState();
}

class _AssignProductsToSellerDialogState extends State<AssignProductsToSellerDialog> {
  static const _green = Color(0xFF059669);
  static const _red = Color(0xFFDC2626);
  static const _maxRateLimitRetries = 7;

  late List<Product> _products = List.of(widget.products);
  final Set<String> _pickedIds = {};
  AdminUser? _seller;
  _OwnerFilter _filter = _OwnerFilter.all;
  String _query = '';

  bool _isSaving = false;
  bool _stopRequested = false;
  int _doneCount = 0;
  int _totalCount = 0;
  List<String> _failures = const [];

  bool _isOwnedBySelectedSeller(Product p) => _seller != null && p.sellerId == _seller!.id;

  /// Picked products that the selected seller does not have yet.
  List<Product> get _toAssign =>
      _products.where((p) => _pickedIds.contains(p.id) && !_isOwnedBySelectedSeller(p)).toList();

  static String _ownerName(Product p) {
    if (p.sellerId.isEmpty) return 'No seller';
    return p.sellerName.isNotEmpty ? p.sellerName : 'Unknown seller';
  }

  List<Product> get _visibleProducts => _products.where((p) {
        if (_filter == _OwnerFilter.withoutSeller && p.sellerId.isNotEmpty) return false;
        if (_filter == _OwnerFilter.withSeller && p.sellerId.isEmpty) return false;
        if (_query.isEmpty) return true;
        return '${p.title} ${p.sku} ${p.brandName} ${_ownerName(p)}'.toLowerCase().contains(_query);
      }).toList();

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
    final seller = _seller;
    final targets = _toAssign;
    if (seller == null || targets.isEmpty || _isSaving) return;
    if (!await _confirm(seller, targets) || !mounted) return;

    setState(() {
      _isSaving = true;
      _stopRequested = false;
      _doneCount = 0;
      _totalCount = targets.length;
      _failures = const [];
    });

    final failures = <String>[];
    var savedCount = 0;
    for (final product in targets) {
      if (_stopRequested) break;
      try {
        final saved = await _assignWithRetry(product.id, seller.id);
        savedCount++;
        _pickedIds.remove(product.id);
        _products = [for (final p in _products) p.id == product.id ? saved : p];
      } catch (e) {
        failures.add('${product.title}: $e');
      }
      if (!mounted) break;
      setState(() => _doneCount++);
    }

    if (savedCount > 0) widget.onAssigned();
    if (!mounted) return;
    if (failures.isEmpty && !_stopRequested) {
      Navigator.of(context).pop(savedCount);
      return;
    }
    setState(() {
      _isSaving = false;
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
    final screenSize = MediaQuery.sizeOf(context);

    return PopScope(
      canPop: !_isSaving,
      child: Dialog(
        backgroundColor: surfaceColor,
        insetPadding: const EdgeInsets.all(20),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: borderColor),
        ),
        child: SizedBox(
          width: screenSize.width.clamp(0.0, 960.0),
          height: (screenSize.height * 0.88).clamp(0.0, 820.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildHeader(textPrimary, textSecondary),
              Divider(height: 1, color: borderColor),
              _buildToolbar(textPrimary, textSecondary),
              Divider(height: 1, color: borderColor),
              Expanded(child: _buildList(borderColor, textPrimary, textSecondary)),
              if (_failures.isNotEmpty) _buildFailures(),
              Divider(height: 1, color: borderColor),
              _buildFooter(textSecondary),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(Color textPrimary, Color textSecondary) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(22, 16, 14, 14),
      child: Row(
        children: [
          const Icon(Icons.storefront_rounded, color: _green, size: 24),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Assign Products to a Seller',
                  style: GoogleFonts.plusJakartaSans(fontSize: 16.5, fontWeight: FontWeight.w800, color: textPrimary),
                ),
                Text(
                  'Choose a seller, then tick the products to give them. This saves straight away and does not change website sections.',
                  style: GoogleFonts.plusJakartaSans(fontSize: 12, color: textSecondary),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Close',
            onPressed: _isSaving ? null : () => Navigator.of(context).pop(),
            icon: Icon(Icons.close_rounded, color: textSecondary),
          ),
        ],
      ),
    );
  }

  Widget _buildToolbar(Color textPrimary, Color textSecondary) {
    final selectable = _visibleProducts.where((p) => !_isOwnedBySelectedSeller(p)).toList();
    final allSelected = selectable.isNotEmpty && selectable.every((p) => _pickedIds.contains(p.id));
    final withoutSeller = _products.where((p) => p.sellerId.isEmpty).length;
    final filters = [
      (_OwnerFilter.all, 'All (${_products.length})'),
      (_OwnerFilter.withoutSeller, 'No seller ($withoutSeller)'),
      (_OwnerFilter.withSeller, 'Has a seller (${_products.length - withoutSeller})'),
    ];

    return Padding(
      padding: const EdgeInsets.fromLTRB(22, 14, 22, 12),
      child: Wrap(
        spacing: 10,
        runSpacing: 12,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          DropdownMenu<AdminUser>(
            width: 320,
            menuHeight: 320,
            enabled: !_isSaving,
            enableFilter: true,
            requestFocusOnTap: true,
            label: const Text('Seller'),
            hintText: 'Type a seller name',
            leadingIcon: const Icon(Icons.storefront_rounded, size: 18),
            textStyle: GoogleFonts.plusJakartaSans(fontSize: 13, color: textPrimary),
            dropdownMenuEntries: [
              for (final s in widget.sellers)
                DropdownMenuEntry(
                  value: s,
                  // Two sellers can have near-identical names, so the phone number tells them apart.
                  label: s.phoneNumber.isEmpty ? s.displayName : '${s.displayName} • ${s.phoneNumber}',
                ),
            ],
            onSelected: (s) => setState(() => _seller = s),
          ),
          SizedBox(
            width: 320,
            child: TextField(
              enabled: !_isSaving,
              style: GoogleFonts.plusJakartaSans(fontSize: 13, color: textPrimary),
              onChanged: (v) => setState(() => _query = v.trim().toLowerCase()),
              decoration: const InputDecoration(
                hintText: 'Search product, SKU, brand or seller',
                prefixIcon: Icon(Icons.search_rounded, size: 18),
                border: OutlineInputBorder(),
              ),
            ),
          ),
          for (final (value, label) in filters)
            ChoiceChip(
              label: Text(label),
              selected: _filter == value,
              showCheckmark: false,
              selectedColor: _green,
              labelStyle: GoogleFonts.plusJakartaSans(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: _filter == value ? Colors.white : textSecondary,
              ),
              onSelected: _isSaving ? null : (_) => setState(() => _filter = value),
            ),
          TextButton.icon(
            onPressed: selectable.isEmpty || _isSaving
                ? null
                : () => setState(() {
                      final ids = selectable.map((p) => p.id);
                      allSelected ? _pickedIds.removeAll(ids) : _pickedIds.addAll(ids);
                    }),
            icon: Icon(allSelected ? Icons.deselect_rounded : Icons.select_all_rounded, size: 16),
            label: Text(allSelected ? 'Deselect these' : 'Select these (${selectable.length})'),
          ),
        ],
      ),
    );
  }

  Widget _buildList(Color borderColor, Color textPrimary, Color textSecondary) {
    final products = _visibleProducts;
    if (products.isEmpty) {
      return Center(
        child: Text(
          'No products match your search.',
          style: GoogleFonts.plusJakartaSans(fontSize: 14, fontWeight: FontWeight.w700, color: textPrimary),
        ),
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.symmetric(horizontal: 14),
      itemCount: products.length,
      separatorBuilder: (_, _) => Divider(height: 1, color: borderColor),
      itemBuilder: (_, index) {
        final p = products[index];
        final owned = _isOwnedBySelectedSeller(p);
        final hasSeller = p.sellerId.isNotEmpty;
        return CheckboxListTile(
          key: ValueKey(p.id),
          dense: true,
          controlAffinity: ListTileControlAffinity.leading,
          activeColor: _green,
          value: owned || _pickedIds.contains(p.id),
          onChanged: owned || _isSaving
              ? null
              : (v) => setState(() => v == true ? _pickedIds.add(p.id) : _pickedIds.remove(p.id)),
          title: Row(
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
                      owned ? 'Already with ${_ownerName(p)}' : 'Seller: ${_ownerName(p)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: owned ? _green : (hasSeller ? textSecondary : const Color(0xFFB45309)),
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
          ),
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
        ? 'Assigning $_doneCount of $_totalCount. Large batches pause now and then, so keep this open.'
        : _seller == null
            ? 'Choose a seller first'
            : '${_countLabel(count)} selected';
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
          else
            ElevatedButton.icon(
              onPressed: _seller == null || count == 0 ? null : _submit,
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
