import 'dart:async';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../core/models/admin_brand.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/network/websocket_service.dart';
import '../../../data/services/brand_admin_api_service.dart';

class BrandsView extends StatefulWidget {
  final bool isWide;

  const BrandsView({super.key, required this.isWide});

  @override
  State<BrandsView> createState() => _BrandsViewState();
}

class _BrandsViewState extends State<BrandsView> {
  final _api = BrandAdminApiService.instance;
  final TextEditingController _searchCtrl = TextEditingController();

  List<AdminBrand> _brands = const [];
  bool _isLoading = true;
  bool _isRefreshing = false;
  String? _error;
  String _searchQuery = '';
  String _visibilityFilter = 'ALL'; // ALL | VISIBLE | HIDDEN | HAS_PRODUCTS
  String _sortBy = 'PRODUCTS'; // PRODUCTS | NAME | VISIBLE
  final Set<String> _updatingBrandIds = {};
  StreamSubscription? _wsSub;

  @override
  void initState() {
    super.initState();
    _loadBrands();
    _searchCtrl.addListener(() {
      final q = _searchCtrl.text.trim();
      if (q != _searchQuery) {
        setState(() => _searchQuery = q);
      }
    });
    _wsSub = WebSocketService().productUpdates.listen((_) {
      if (mounted) {
        _loadBrands(silent: true);
      }
    });
  }

  @override
  void dispose() {
    _wsSub?.cancel();
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadBrands({bool silent = false}) async {
    if (!silent) {
      setState(() {
        _isLoading = _brands.isEmpty;
        _isRefreshing = _brands.isNotEmpty;
        _error = null;
      });
    }
    try {
      final list = await _api.listBrands();
      if (!mounted) return;
      setState(() {
        _brands = list;
        _isLoading = false;
        _isRefreshing = false;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      final msg = e is ApiException ? e.message : 'Failed to load brands: $e';
      setState(() {
        _isLoading = false;
        _isRefreshing = false;
        _error = msg;
      });
    }
  }

  Future<void> _recalculate() async {
    setState(() {
      _isRefreshing = true;
      _error = null;
    });
    try {
      final list = await _api.recalculateBrands();
      if (!mounted) return;
      setState(() {
        _brands = list;
        _isRefreshing = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Brand visibility recalculated from live product statuses',
            style: GoogleFonts.plusJakartaSans(fontSize: 12, fontWeight: FontWeight.w600),
          ),
          backgroundColor: const Color(0xFF059669),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _isRefreshing = false);
      final msg = e is ApiException ? e.message : 'Failed to recalculate brands: $e';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(msg, style: GoogleFonts.plusJakartaSans(fontSize: 12, fontWeight: FontWeight.w600)),
          backgroundColor: const Color(0xFFDC2626),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<void> _toggleAdminEnabled(AdminBrand brand, bool newEnabled) async {
    if (_updatingBrandIds.contains(brand.id)) return;
    if (!newEnabled) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          title: Text(
            'Disable "${brand.name}" on Website?',
            style: GoogleFonts.plusJakartaSans(fontSize: 16, fontWeight: FontWeight.w700),
          ),
          content: Text(
            'This brand will be hidden from the public website even if it has published products. You can re-enable it anytime.',
            style: GoogleFonts.plusJakartaSans(fontSize: 13, height: 1.45),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFDC2626),
                foregroundColor: Colors.white,
              ),
              child: const Text('Disable Brand'),
            ),
          ],
        ),
      );
      if (confirmed != true) return;
    }

    setState(() => _updatingBrandIds.add(brand.id));
    try {
      final updated = await _api.updateBrandVisibility(
        brandId: brand.id,
        adminEnabled: newEnabled,
      );
      if (!mounted) return;
      setState(() {
        _updatingBrandIds.remove(brand.id);
        final idx = _brands.indexWhere((b) => b.id == updated.id);
        if (idx != -1) {
          final next = List<AdminBrand>.from(_brands);
          next[idx] = updated;
          _brands = next;
        }
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            newEnabled
                ? '${updated.name} enabled (${updated.effectiveVisible ? "Visible on website" : "Hidden until >= 1 published product"})'
                : '${updated.name} disabled and hidden from website',
            style: GoogleFonts.plusJakartaSans(fontSize: 12, fontWeight: FontWeight.w600),
          ),
          backgroundColor: updated.effectiveVisible ? const Color(0xFF059669) : const Color(0xFF64748B),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _updatingBrandIds.remove(brand.id));
      final msg = e is ApiException ? e.message : 'Failed to update brand visibility: $e';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(msg, style: GoogleFonts.plusJakartaSans(fontSize: 12, fontWeight: FontWeight.w600)),
          backgroundColor: const Color(0xFFDC2626),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  List<AdminBrand> get _filteredBrands {
    final q = _searchQuery.toLowerCase();
    final list = _brands.where((b) {
      if (_visibilityFilter == 'VISIBLE' && !b.effectiveVisible) return false;
      if (_visibilityFilter == 'HIDDEN' && b.effectiveVisible) return false;
      if (_visibilityFilter == 'HAS_PRODUCTS' && b.totalProducts == 0) return false;
      if (q.isNotEmpty) {
        return b.name.toLowerCase().contains(q) || b.slug.toLowerCase().contains(q);
      }
      return true;
    }).toList();

    list.sort((a, b) {
      if (_sortBy == 'PRODUCTS') {
        final cmp = b.totalProducts.compareTo(a.totalProducts);
        if (cmp != 0) return cmp;
        return b.publishedProducts.compareTo(a.publishedProducts);
      }
      if (_sortBy == 'VISIBLE') {
        if (a.effectiveVisible != b.effectiveVisible) {
          return a.effectiveVisible ? -1 : 1;
        }
        return b.publishedProducts.compareTo(a.publishedProducts);
      }
      return a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });
    return list;
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final surfaceColor = isDark ? const Color(0xFF161E2E) : Colors.white;
    final subtleBg = isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC);
    final borderColor = isDark ? const Color(0xFF1F2937) : const Color(0xFFE2E8F0);
    final textPrimary = isDark ? Colors.white : const Color(0xFF0F172A);
    final textSecondary = isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);

    final visibleCount = _brands.where((b) => b.effectiveVisible).length;
    final hiddenCount = _brands.length - visibleCount;
    final withProductsCount = _brands.where((b) => b.totalProducts > 0).length;
    final withLogosCount = _brands.where((b) => (b.logoUrl ?? '').trim().isNotEmpty).length;
    final filtered = _filteredBrands;

    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(widget.isWide ? 24 : 12, 4, widget.isWide ? 24 : 12, 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Top KPI Summary Strip
          LayoutBuilder(
            builder: (context, constraints) {
              final cols = constraints.maxWidth > 900 ? 4 : (constraints.maxWidth > 520 ? 2 : 1);
              final cardWidth = (constraints.maxWidth - (cols - 1) * 12) / cols;
              return Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  _kpiCard(
                    width: cardWidth,
                    title: 'Total Brands',
                    value: '${_brands.length}',
                    subtitle: '$withProductsCount with products',
                    icon: Icons.verified_rounded,
                    accent: const Color(0xFF2563EB),
                    surfaceColor: surfaceColor,
                    borderColor: borderColor,
                    textPrimary: textPrimary,
                    textSecondary: textSecondary,
                  ),
                  _kpiCard(
                    width: cardWidth,
                    title: 'Live on Website',
                    value: '$visibleCount',
                    subtitle: 'Admin ON & >= 1 published',
                    icon: Icons.public_rounded,
                    accent: const Color(0xFF059669),
                    surfaceColor: surfaceColor,
                    borderColor: borderColor,
                    textPrimary: textPrimary,
                    textSecondary: textSecondary,
                  ),
                  _kpiCard(
                    width: cardWidth,
                    title: 'Hidden Brands',
                    value: '$hiddenCount',
                    subtitle: '0 published or disabled',
                    icon: Icons.visibility_off_rounded,
                    accent: const Color(0xFFD97706),
                    surfaceColor: surfaceColor,
                    borderColor: borderColor,
                    textPrimary: textPrimary,
                    textSecondary: textSecondary,
                  ),
                  _kpiCard(
                    width: cardWidth,
                    title: 'Brand Logos Ready',
                    value: '$withLogosCount',
                    subtitle: 'Displayed on storefront',
                    icon: Icons.image_outlined,
                    accent: const Color(0xFF7C3AED),
                    surfaceColor: surfaceColor,
                    borderColor: borderColor,
                    textPrimary: textPrimary,
                    textSecondary: textSecondary,
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 14),

          // Filter & Search Toolbar
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: surfaceColor,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: borderColor),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            color: const Color(0xFF059669).withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Icon(Icons.auto_awesome_rounded, color: Color(0xFF059669), size: 18),
                        ),
                        const SizedBox(width: 10),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Automatic Brand Visibility Control',
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                                color: textPrimary,
                              ),
                            ),
                            Text(
                              'Brands appear on ebskrishidukaan.com only when Admin Enabled is ON and Published > 0.',
                              style: GoogleFonts.plusJakartaSans(fontSize: 12, color: textSecondary),
                            ),
                          ],
                        ),
                      ],
                    ),
                    ElevatedButton.icon(
                      onPressed: _isRefreshing ? null : _recalculate,
                      icon: _isRefreshing
                          ? const SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                            )
                          : const Icon(Icons.sync_rounded, size: 16),
                      label: Text(
                        _isRefreshing ? 'Syncing...' : 'Sync & Recalculate',
                        style: GoogleFonts.plusJakartaSans(fontSize: 12, fontWeight: FontWeight.w700),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF059669),
                        foregroundColor: Colors.white,
                        elevation: 0,
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    SizedBox(
                      width: widget.isWide ? 300 : double.infinity,
                      height: 38,
                      child: TextField(
                        controller: _searchCtrl,
                        style: GoogleFonts.plusJakartaSans(fontSize: 13, color: textPrimary),
                        decoration: InputDecoration(
                          hintText: 'Search brand name or slug...',
                          hintStyle: GoogleFonts.plusJakartaSans(fontSize: 12, color: textSecondary),
                          prefixIcon: Icon(Icons.search_rounded, size: 18, color: textSecondary),
                          filled: true,
                          fillColor: subtleBg,
                          contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(9),
                            borderSide: BorderSide(color: borderColor),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(9),
                            borderSide: BorderSide(color: borderColor),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(9),
                            borderSide: const BorderSide(color: Color(0xFF059669), width: 1.4),
                          ),
                        ),
                      ),
                    ),
                    _filterPill('ALL', 'All (${_brands.length})', Icons.apps_rounded, isDark, borderColor, textPrimary),
                    _filterPill('VISIBLE', 'Visible ($visibleCount)', Icons.visibility_rounded, isDark, borderColor, textPrimary),
                    _filterPill('HIDDEN', 'Hidden ($hiddenCount)', Icons.visibility_off_rounded, isDark, borderColor, textPrimary),
                    _filterPill('HAS_PRODUCTS', 'Active Catalog ($withProductsCount)', Icons.inventory_2_outlined, isDark, borderColor, textPrimary),
                    Container(
                      height: 36,
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      decoration: BoxDecoration(
                        color: subtleBg,
                        borderRadius: BorderRadius.circular(9),
                        border: Border.all(color: borderColor),
                      ),
                      child: DropdownButtonHideUnderline(
                        child: DropdownButton<String>(
                          value: _sortBy,
                          icon: Icon(Icons.sort_rounded, size: 16, color: textSecondary),
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: textPrimary,
                          ),
                          dropdownColor: surfaceColor,
                          borderRadius: BorderRadius.circular(10),
                          items: const [
                            DropdownMenuItem(value: 'PRODUCTS', child: Text('Sort: Most Products')),
                            DropdownMenuItem(value: 'VISIBLE', child: Text('Sort: Visible First')),
                            DropdownMenuItem(value: 'NAME', child: Text('Sort: Name A–Z')),
                          ],
                          onChanged: (v) {
                            if (v != null) setState(() => _sortBy = v);
                          },
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          if (_error != null)
            Container(
              margin: const EdgeInsets.only(bottom: 14),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFEF4444).withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: const Color(0xFFEF4444).withValues(alpha: 0.3)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.error_outline_rounded, color: Color(0xFFDC2626), size: 18),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _error!,
                      style: GoogleFonts.plusJakartaSans(fontSize: 12, fontWeight: FontWeight.w600, color: const Color(0xFFB91C1C)),
                    ),
                  ),
                  TextButton(onPressed: _loadBrands, child: const Text('Retry')),
                ],
              ),
            ),

          if (_isLoading)
            _buildSkeletonList(surfaceColor, borderColor)
          else if (filtered.isEmpty)
            Container(
              padding: const EdgeInsets.all(40),
              decoration: BoxDecoration(
                color: surfaceColor,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: borderColor),
              ),
              child: Column(
                children: [
                  Icon(Icons.verified_outlined, size: 36, color: textSecondary),
                  const SizedBox(height: 8),
                  Text(
                    'No matching brands found.',
                    style: GoogleFonts.plusJakartaSans(fontSize: 14, fontWeight: FontWeight.w700, color: textPrimary),
                  ),
                ],
              ),
            )
          else
            Container(
              decoration: BoxDecoration(
                color: surfaceColor,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: borderColor),
              ),
              child: Column(
                children: [
                  if (widget.isWide)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                      decoration: BoxDecoration(
                        color: subtleBg,
                        borderRadius: const BorderRadius.vertical(top: Radius.circular(14)),
                        border: Border(bottom: BorderSide(color: borderColor)),
                      ),
                      child: Row(
                        children: [
                          Expanded(flex: 4, child: _colHeader('BRAND & LOGO', textSecondary)),
                          Expanded(flex: 3, child: _colHeader('CATALOG BREAKDOWN', textSecondary)),
                          Expanded(flex: 1, child: _colHeader('TOTAL', textSecondary)),
                          Expanded(flex: 2, child: _colHeader('ADMIN CONTROL', textSecondary)),
                          Expanded(flex: 2, child: _colHeader('WEBSITE STATUS', textSecondary)),
                        ],
                      ),
                    ),
                  ...filtered.map(
                    (brand) => _buildBrandRow(brand, isDark, subtleBg, borderColor, textPrimary, textSecondary),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _filterPill(
    String value,
    String label,
    IconData icon,
    bool isDark,
    Color borderColor,
    Color textPrimary,
  ) {
    final selected = _visibilityFilter == value;
    return InkWell(
      onTap: () => setState(() => _visibilityFilter = value),
      borderRadius: BorderRadius.circular(9),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: selected
              ? const Color(0xFF059669)
              : (isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC)),
          borderRadius: BorderRadius.circular(9),
          border: Border.all(
            color: selected ? const Color(0xFF059669) : borderColor,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 14,
              color: selected ? Colors.white : (isDark ? const Color(0xFF94A3B8) : const Color(0xFF475569)),
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: GoogleFonts.plusJakartaSans(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: selected ? Colors.white : textPrimary,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _kpiCard({
    required double width,
    required String title,
    required String value,
    required String subtitle,
    required IconData icon,
    required Color accent,
    required Color surfaceColor,
    required Color borderColor,
    required Color textPrimary,
    required Color textSecondary,
  }) {
    return Container(
      width: width,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: surfaceColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: borderColor),
      ),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, size: 20, color: accent),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: GoogleFonts.plusJakartaSans(fontSize: 11, fontWeight: FontWeight.w600, color: textSecondary),
                ),
                Text(
                  value,
                  style: GoogleFonts.plusJakartaSans(fontSize: 20, fontWeight: FontWeight.w800, color: textPrimary),
                ),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.plusJakartaSans(fontSize: 10.5, color: textSecondary),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBrandAvatar(AdminBrand brand, bool isDark, Color borderColor) {
    final logo = (brand.logoUrl ?? '').trim();
    final initials = brand.name.trim().isNotEmpty
        ? brand.name
            .trim()
            .split(RegExp(r'\s+'))
            .take(2)
            .map((w) => w.isNotEmpty ? w[0].toUpperCase() : '')
            .join()
        : 'B';

    return Container(
      width: 44,
      height: 44,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: borderColor),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: logo.isNotEmpty
          ? Padding(
              padding: const EdgeInsets.all(4),
              child: Image.network(
                logo,
                fit: BoxFit.contain,
                errorBuilder: (_, __, ___) => _monogramAvatar(initials, brand.isOurBrand),
              ),
            )
          : _monogramAvatar(initials, brand.isOurBrand),
    );
  }

  Widget _monogramAvatar(String initials, bool isOurBrand) {
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: isOurBrand
              ? const [Color(0xFF059669), Color(0xFF047857)]
              : const [Color(0xFF334155), Color(0xFF1E293B)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      alignment: Alignment.center,
      child: Text(
        initials,
        style: GoogleFonts.plusJakartaSans(
          fontSize: 13,
          fontWeight: FontWeight.w800,
          color: Colors.white,
        ),
      ),
    );
  }

  Widget _buildBrandRow(
    AdminBrand brand,
    bool isDark,
    Color subtleBg,
    Color borderColor,
    Color textPrimary,
    Color textSecondary,
  ) {
    final isUpdating = _updatingBrandIds.contains(brand.id);
    final hiddenReason = !brand.adminEnabled
        ? 'Admin Disabled'
        : (brand.publishedProducts == 0 ? '0 Published' : 'Hidden');

    final visibilityBadge = Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: brand.effectiveVisible
            ? const Color(0xFF10B981).withValues(alpha: 0.12)
            : (!brand.adminEnabled
                ? const Color(0xFFEF4444).withValues(alpha: 0.10)
                : const Color(0xFFF59E0B).withValues(alpha: 0.12)),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: brand.effectiveVisible
              ? const Color(0xFF10B981).withValues(alpha: 0.4)
              : (!brand.adminEnabled
                  ? const Color(0xFFEF4444).withValues(alpha: 0.35)
                  : const Color(0xFFF59E0B).withValues(alpha: 0.4)),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            brand.effectiveVisible ? Icons.public_rounded : Icons.visibility_off_rounded,
            size: 13,
            color: brand.effectiveVisible
                ? const Color(0xFF059669)
                : (!brand.adminEnabled ? const Color(0xFFDC2626) : const Color(0xFFD97706)),
          ),
          const SizedBox(width: 5),
          Text(
            brand.effectiveVisible ? 'Visible on Site' : hiddenReason,
            style: GoogleFonts.plusJakartaSans(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: brand.effectiveVisible
                  ? const Color(0xFF059669)
                  : (!brand.adminEnabled ? const Color(0xFFDC2626) : const Color(0xFFD97706)),
            ),
          ),
        ],
      ),
    );

    final pubRatio = brand.totalProducts > 0
        ? (brand.publishedProducts / brand.totalProducts).clamp(0.0, 1.0)
        : 0.0;

    final breakdownWidget = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(
            value: pubRatio,
            minHeight: 6,
            backgroundColor: isDark ? const Color(0xFF1E293B) : const Color(0xFFE2E8F0),
            valueColor: AlwaysStoppedAnimation<Color>(
              brand.publishedProducts > 0 ? const Color(0xFF10B981) : const Color(0xFF94A3B8),
            ),
          ),
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            _countTag('${brand.publishedProducts} Pub', const Color(0xFF059669), isDark),
            _countTag('${brand.draftProducts} Draft', const Color(0xFFD97706), isDark),
            _countTag('${brand.archivedProducts} Arch', textSecondary, isDark),
          ],
        ),
      ],
    );

    if (!widget.isWide) {
      return Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(border: Border(bottom: BorderSide(color: borderColor))),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                _buildBrandAvatar(brand, isDark, borderColor),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        brand.name,
                        style: GoogleFonts.plusJakartaSans(fontSize: 14, fontWeight: FontWeight.w700, color: textPrimary),
                      ),
                      Text(
                        '/${brand.slug} • ${brand.totalProducts} total',
                        style: GoogleFonts.plusJakartaSans(fontSize: 11, color: textSecondary),
                      ),
                    ],
                  ),
                ),
                visibilityBadge,
              ],
            ),
            const SizedBox(height: 10),
            breakdownWidget,
            const SizedBox(height: 8),
            Row(
              children: [
                Text('Admin Enabled', style: GoogleFonts.plusJakartaSans(fontSize: 12, fontWeight: FontWeight.w600, color: textSecondary)),
                const Spacer(),
                if (isUpdating)
                  const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                else
                  Switch(
                    value: brand.adminEnabled,
                    activeColor: const Color(0xFF059669),
                    onChanged: (v) => _toggleAdminEnabled(brand, v),
                  ),
              ],
            ),
          ],
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
      decoration: BoxDecoration(border: Border(bottom: BorderSide(color: borderColor))),
      child: Row(
        children: [
          Expanded(
            flex: 4,
            child: Row(
              children: [
                _buildBrandAvatar(brand, isDark, borderColor),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              brand.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                                color: textPrimary,
                              ),
                            ),
                          ),
                          if (brand.isOurBrand) ...[
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: const Color(0xFF059669).withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(5),
                              ),
                              child: Text(
                                'OUR BRAND',
                                style: GoogleFonts.plusJakartaSans(
                                  fontSize: 9,
                                  fontWeight: FontWeight.w800,
                                  color: const Color(0xFF059669),
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '/${brand.slug}${brand.sellerCode != null && brand.sellerCode!.isNotEmpty ? ' • ${brand.sellerCode}' : ''}',
                        style: GoogleFonts.plusJakartaSans(fontSize: 11, color: textSecondary),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            flex: 3,
            child: Padding(
              padding: const EdgeInsets.only(right: 20),
              child: breakdownWidget,
            ),
          ),
          Expanded(
            flex: 1,
            child: Text(
              '${brand.totalProducts}',
              style: GoogleFonts.plusJakartaSans(fontSize: 14, fontWeight: FontWeight.w800, color: textPrimary),
            ),
          ),
          Expanded(
            flex: 2,
            child: Align(
              alignment: Alignment.centerLeft,
              child: isUpdating
                  ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                  : Switch(
                      value: brand.adminEnabled,
                      activeColor: const Color(0xFF059669),
                      onChanged: (v) => _toggleAdminEnabled(brand, v),
                    ),
            ),
          ),
          Expanded(
            flex: 2,
            child: Align(alignment: Alignment.centerLeft, child: visibilityBadge),
          ),
        ],
      ),
    );
  }

  Widget _countTag(String label, Color color, bool isDark) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: isDark ? 0.16 : 0.1),
        borderRadius: BorderRadius.circular(5),
      ),
      child: Text(
        label,
        style: GoogleFonts.plusJakartaSans(fontSize: 10, fontWeight: FontWeight.w700, color: color),
      ),
    );
  }

  Widget _buildSkeletonList(Color surfaceColor, Color borderColor) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: surfaceColor,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: borderColor),
      ),
      child: Column(
        children: List.generate(
          6,
          (_) => Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Row(
              children: [
                Container(width: 44, height: 44, decoration: BoxDecoration(color: borderColor, borderRadius: BorderRadius.circular(10))),
                const SizedBox(width: 12),
                Expanded(
                  flex: 3,
                  child: Container(height: 16, decoration: BoxDecoration(color: borderColor, borderRadius: BorderRadius.circular(4))),
                ),
                const SizedBox(width: 16),
                Expanded(
                  flex: 2,
                  child: Container(height: 16, decoration: BoxDecoration(color: borderColor, borderRadius: BorderRadius.circular(4))),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _colHeader(String label, Color color) => Text(
        label,
        style: GoogleFonts.plusJakartaSans(fontSize: 11, fontWeight: FontWeight.w800, color: color, letterSpacing: 0.4),
      );
}
