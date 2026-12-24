import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/utils/seller_product_matcher.dart';
import '../../../core/models/admin_user.dart';
import '../../../core/models/merchandising.dart';
import '../../../core/models/product.dart';
import '../../../core/network/websocket_service.dart';
import '../../../data/services/merchandising_api_service.dart';
import '../../../domain/repositories/product_repository.dart';
import '../../../logic/admin_user/seller_bloc.dart';
import '../../../logic/product/product_bloc.dart';
import '../../../logic/product/product_event.dart';
import '../widgets/app_product_image.dart';
import '../widgets/assign_products_to_seller_pane.dart';
import '../widgets/seller_picture.dart';

/// Centralized 2-Pane Merchandising Studio for controlling product placement,
/// independent ordering, pinning, visibility, draft/publish, and rollback across
/// every website surface (Homepage, Categories, Subcategories, Collections,
/// Subcollections, Brands, and Search Boosts).
class MerchandisingStudioView extends StatefulWidget {
  final bool isWide;

  const MerchandisingStudioView({
    super.key,
    required this.isWide,
  });

  @override
  State<MerchandisingStudioView> createState() => _MerchandisingStudioViewState();
}

class _MerchandisingStudioViewState extends State<MerchandisingStudioView> {
  final _api = MerchandisingApiService.instance;
  final TextEditingController _locationSearchCtrl = TextEditingController();
  final TextEditingController _itemSearchCtrl = TextEditingController();

  List<MerchandisingSurfaceSummary> _surfaces = [];
  bool _loadingSurfaces = true;
  String? _surfacesError;

  String? _selectedKey;

  /// Set while "Assign to Seller" is open for a seller. The website location stays
  /// loaded behind it, so its unsaved changes are kept.
  String? _selectedSellerId;
  bool _isAssigning = false;
  MerchandisingSurfaceDetail? _detail;
  List<MerchandisingPlacementItem> _items = [];
  List<MerchandisingPlacementItem> _lastConfirmedItems = [];
  bool _loadingDetail = false;
  bool _isSaving = false;
  bool _hasLocalEdits = false;
  bool _remoteUpdatePending = false;
  String? _remoteUpdatedBy;

  String _locationQuery = '';
  String _itemQuery = '';
  final Set<String> _selectedIds = {};
  final Set<String> _expandedParents = {};

  late final ProductBloc _productBloc;
  StreamSubscription<Map<String, dynamic>>? _wsSub;
  Timer? _searchDebounce;

  @override
  void initState() {
    super.initState();
    _productBloc = context.read<ProductBloc>();
    _locationSearchCtrl.addListener(() {
      setState(() => _locationQuery = _locationSearchCtrl.text.trim().toLowerCase());
    });
    _itemSearchCtrl.addListener(() {
      _searchDebounce?.cancel();
      _searchDebounce = Timer(const Duration(milliseconds: 180), () {
        if (mounted) {
          setState(() => _itemQuery = _itemSearchCtrl.text.trim().toLowerCase());
        }
      });
    });

    _wsSub = WebSocketService().merchandisingUpdates.listen((msg) {
      final ev = msg['event']?.toString() ?? '';
      final data = msg['data'] is Map ? Map<String, dynamic>.from(msg['data'] as Map) : const <String, dynamic>{};
      final key = data['surfaceKey']?.toString();
      if (!mounted) return;
      if (key != null && key == _selectedKey && !_isSaving) {
        if (_hasLocalEdits) {
          setState(() {
            _remoteUpdatePending = true;
            _remoteUpdatedBy = data['updatedByName']?.toString() ?? 'another admin';
          });
        } else if (ev == 'merchandising:published' || ev == 'merchandising:draft_updated') {
          _loadDetail(key, silent: true);
        }
      }
      _loadSurfaces(silent: true);
    });

    _loadSurfaces();
  }

  @override
  void dispose() {
    _wsSub?.cancel();
    _searchDebounce?.cancel();
    _locationSearchCtrl.dispose();
    _itemSearchCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadSurfaces({bool silent = false}) async {
    if (!silent) {
      setState(() {
        _loadingSurfaces = true;
        _surfacesError = null;
      });
    }
    try {
      final list = await _api.listSurfaces();
      if (!mounted) return;
      setState(() {
        _surfaces = list;
        _loadingSurfaces = false;
      });
      if (_selectedKey == null && list.isNotEmpty) {
        final preferred = list.firstWhere(
          (s) => s.groupLabel == 'Homepage Sections',
          orElse: () => list.first,
        );
        _selectSurface(preferred.surfaceKey);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadingSurfaces = false;
        _surfacesError = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  Future<void> _selectSurface(String key) async {
    if (_blockedByAssigning()) return;
    if (_selectedSellerId != null && key == _selectedKey) {
      setState(() => _selectedSellerId = null);
      return;
    }
    setState(() {
      _selectedSellerId = null;
      _selectedKey = key;
      _selectedIds.clear();
      _hasLocalEdits = false;
      _remoteUpdatePending = false;
    });
    await _loadDetail(key);
  }

  Future<void> _loadDetail(String key, {bool silent = false}) async {
    if (!silent) {
      setState(() => _loadingDetail = true);
    }
    try {
      final d = await _api.getSurfaceDetail(key, mode: 'draft');
      if (!mounted || _selectedKey != key) return;
      setState(() {
        _detail = d;
        _items = List<MerchandisingPlacementItem>.from(d.placements);
        _lastConfirmedItems = List<MerchandisingPlacementItem>.from(d.placements);
        _loadingDetail = false;
        _hasLocalEdits = false;
        _remoteUpdatePending = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _loadingDetail = false);
      _showToast('Failed to load location: $e', isError: true);
    }
  }

  MerchandisingSurfaceSummary? get _selectedSummary {
    if (_selectedKey == null) return null;
    for (final s in _surfaces) {
      if (s.surfaceKey == _selectedKey) return s;
    }
    return null;
  }

  bool get _isBrandOrderSurface => _selectedKey == 'home:brands';

  int get _pinnedCount => _items.where((e) => e.pinned).length;

  void _renumberAndMarkDirty(List<MerchandisingPlacementItem> next) {
    final pinned = next.where((e) => e.pinned).toList();
    final regular = next.where((e) => !e.pinned).toList();
    final merged = [...pinned, ...regular];
    final renumbered = <MerchandisingPlacementItem>[];
    for (var i = 0; i < merged.length; i++) {
      renumbered.add(merged[i].copyWith(position: i + 1));
    }
    setState(() {
      _items = renumbered;
      _hasLocalEdits = true;
    });
  }

  void _onReorderItem(int oldIndex, int newIndex) {
    if (oldIndex == newIndex || oldIndex < 0 || newIndex < 0 || oldIndex >= _items.length || newIndex >= _items.length) {
      return;
    }
    if (_items[oldIndex].pinned) {
      return;
    }
    final minUnpinnedIndex = _pinnedCount;
    final clampedNewIndex = newIndex < minUnpinnedIndex ? minUnpinnedIndex : newIndex;
    if (oldIndex == clampedNewIndex) {
      return;
    }
    final next = List<MerchandisingPlacementItem>.from(_items);
    final moved = next.removeAt(oldIndex);
    next.insert(clampedNewIndex, moved);
    _renumberAndMarkDirty(next);
  }

  void _moveItem(int index, int delta) {
    if (index < 0 || index >= _items.length || _items[index].pinned) return;
    final target = index + delta;
    if (target < _pinnedCount || target >= _items.length) return;
    final next = List<MerchandisingPlacementItem>.from(_items);
    final moved = next.removeAt(index);
    next.insert(target, moved);
    _renumberAndMarkDirty(next);
  }

  void _togglePin(int index) {
    final next = List<MerchandisingPlacementItem>.from(_items);
    final item = next[index];
    next[index] = item.copyWith(pinned: !item.pinned);
    _renumberAndMarkDirty(next);
  }

  void _toggleItemVisibility(int index) {
    final next = List<MerchandisingPlacementItem>.from(_items);
    final item = next[index];
    next[index] = item.copyWith(visible: !item.visible);
    _renumberAndMarkDirty(next);
  }

  void _removeItem(int index) {
    final next = List<MerchandisingPlacementItem>.from(_items);
    final removed = next.removeAt(index);
    _selectedIds.remove(removed.productId);
    _renumberAndMarkDirty(next);
  }

  void _pushOutOfStockToBottom() {
    final inStock = _items.where((e) => e.inStock).toList();
    final oos = _items.where((e) => !e.inStock).toList();
    _renumberAndMarkDirty([...inStock, ...oos]);
  }

  void _bulkMoveSelectedToTop() {
    if (_selectedIds.isEmpty) return;
    final selected = _items.where((e) => _selectedIds.contains(e.productId)).toList();
    final rest = _items.where((e) => !_selectedIds.contains(e.productId)).toList();
    _renumberAndMarkDirty([...selected, ...rest]);
    setState(() => _selectedIds.clear());
  }

  void _bulkRemoveSelected() {
    if (_selectedIds.isEmpty) return;
    final rest = _items.where((e) => !_selectedIds.contains(e.productId)).toList();
    setState(() => _selectedIds.clear());
    _renumberAndMarkDirty(rest);
  }

  Future<void> _openMoveToPositionDialog(int currentIndex) async {
    if (currentIndex < 0 || currentIndex >= _items.length) return;
    if (_items[currentIndex].pinned) {
      _showToast('Unpin this item first to change its position.');
      return;
    }
    final minPos = _pinnedCount + 1;
    final ctrl = TextEditingController(text: '${currentIndex + 1}');
    final target = await showDialog<int>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Move "${_items[currentIndex].title}"', maxLines: 1, overflow: TextOverflow.ellipsis),
        content: TextField(
          controller: ctrl,
          keyboardType: TextInputType.number,
          autofocus: true,
          decoration: InputDecoration(
            labelText: 'New Position ($minPos to ${_items.length})',
            border: const OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () {
              final v = int.tryParse(ctrl.text.trim());
              if (v != null && v >= minPos && v <= _items.length) {
                Navigator.pop(ctx, v - 1);
              }
            },
            child: const Text('Move'),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (target != null && target != currentIndex) {
      final next = List<MerchandisingPlacementItem>.from(_items);
      final moved = next.removeAt(currentIndex);
      next.insert(target, moved);
      _renumberAndMarkDirty(next);
    }
  }

  Future<void> _saveDraft() async {
    final key = _selectedKey;
    final detail = _detail;
    if (key == null || detail == null || _isSaving) return;
    setState(() => _isSaving = true);
    try {
      final updated = await _api.saveDraft(
        surfaceKey: key,
        surfaceType: _selectedSummary?.surfaceType ?? detail.surfaceType,
        title: _selectedSummary?.title ?? detail.title,
        expectedVersion: detail.version,
        placements: _items,
      );
      if (!mounted) return;
      setState(() {
        _detail = updated;
        _items = List.from(updated.placements);
        _lastConfirmedItems = List.from(updated.placements);
        _hasLocalEdits = false;
        _remoteUpdatePending = false;
        _isSaving = false;
      });
      _loadSurfaces(silent: true);
      _showToast('Draft saved for ${_selectedSummary?.title ?? key}');
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isSaving = false;
        if ((e is ApiException && e.statusCode == 409) || e.toString().toLowerCase().contains('conflict')) {
          _remoteUpdatePending = true;
        } else {
          _items = List.from(_lastConfirmedItems);
        }
      });
      _showToast('Could not save draft: $e', isError: true);
    }
  }

  Future<void> _publishLive() async {
    final key = _selectedKey;
    final detail = _detail;
    if (key == null || detail == null || _isSaving) return;
    setState(() => _isSaving = true);
    try {
      final updated = await _api.publish(
        surfaceKey: key,
        surfaceType: _selectedSummary?.surfaceType ?? detail.surfaceType,
        title: _selectedSummary?.title ?? detail.title,
        expectedVersion: detail.version,
        placements: _items,
      );
      if (!mounted) return;
      setState(() {
        _detail = updated;
        _items = List.from(updated.placements);
        _lastConfirmedItems = List.from(updated.placements);
        _hasLocalEdits = false;
        _remoteUpdatePending = false;
        _isSaving = false;
      });
      _loadSurfaces(silent: true);
      _showToast('Published live to website (v${updated.publishedVersion})!');
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isSaving = false;
        if ((e is ApiException && e.statusCode == 409) || e.toString().toLowerCase().contains('conflict')) {
          _remoteUpdatePending = true;
        }
      });
      _showToast('Publish failed: $e', isError: true);
    }
  }

  Future<void> _discardDraft() async {
    final key = _selectedKey;
    if (key == null || _isSaving) return;
    setState(() => _isSaving = true);
    try {
      final updated = await _api.discardDraft(key);
      if (!mounted) return;
      setState(() {
        _detail = updated;
        _items = List.from(updated.placements);
        _lastConfirmedItems = List.from(updated.placements);
        _hasLocalEdits = false;
        _isSaving = false;
      });
      _loadSurfaces(silent: true);
      _showToast('Reverted to last published arrangement');
    } catch (e) {
      if (!mounted) return;
      setState(() => _isSaving = false);
      _showToast('Discard failed: $e', isError: true);
    }
  }

  Future<void> _toggleSectionEnabled(bool enabled) async {
    final key = _selectedKey;
    if (key == null || _isSaving) return;
    setState(() => _isSaving = true);
    try {
      final updated = await _api.updateVisibility(key, sectionEnabled: enabled);
      if (!mounted) return;
      setState(() {
        _detail = updated;
        _isSaving = false;
      });
      _loadSurfaces(silent: true);
      _showToast(enabled ? 'Section enabled on website' : 'Section hidden on website');
    } catch (e) {
      if (!mounted) return;
      setState(() => _isSaving = false);
      _showToast('Failed to update section visibility: $e', isError: true);
    }
  }

  Future<void> _openAddProductsModal() async {
    final prodState = context.read<ProductBloc>().state;
    final catalog = (prodState.allCatalogProducts.isNotEmpty
            ? prodState.allCatalogProducts
            : prodState.products)
        .where((p) => !p.isDeleted)
        .toList();
    final existingPos = <String, int>{};
    for (var i = 0; i < _items.length; i++) {
      existingPos[_items[i].productId] = i + 1;
    }
    final picked = <String>{};
    String query = '';
    String availabilityFilter = 'ALL'; // ALL | AVAILABLE | SELECTED
    int currentPage = 0;
    int pageSize = 25;

    final confirmed = await showDialog<List<Product>>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          final isDark = Theme.of(ctx).brightness == Brightness.dark;
          final surfaceColor = isDark ? const Color(0xFF161E2E) : Colors.white;
          final borderColor = isDark ? const Color(0xFF1F2937) : const Color(0xFFE2E8F0);
          final textPrimary = isDark ? Colors.white : const Color(0xFF0F172A);
          final textSecondary = isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);

          final filtered = catalog.where((p) {
            if (availabilityFilter == 'AVAILABLE' && existingPos.containsKey(p.id)) {
              return false;
            }
            if (availabilityFilter == 'SELECTED' && !picked.contains(p.id)) {
              return false;
            }
            if (query.isEmpty) return true;
            final hay =
                '${p.title} ${p.sku} ${p.id} ${p.sellerName} ${p.brandName}'.toLowerCase();
            return hay.contains(query);
          }).toList();

          final totalItems = filtered.length;
          final effectivePageSize = pageSize <= 0 ? (totalItems == 0 ? 1 : totalItems) : pageSize;
          final totalPages = totalItems == 0 ? 1 : (totalItems / effectivePageSize).ceil();
          final safePage = currentPage.clamp(0, totalPages - 1);
          final startIdx = totalItems == 0 ? 0 : safePage * effectivePageSize;
          final endIdx = totalItems == 0
              ? 0
              : (startIdx + effectivePageSize).clamp(0, totalItems);
          final pageItems = filtered.sublist(startIdx, endIdx);
          final selectableOnPage =
              pageItems.where((p) => !existingPos.containsKey(p.id)).toList();
          final allPageSelected = selectableOnPage.isNotEmpty &&
              selectableOnPage.every((p) => picked.contains(p.id));

          final screenSize = MediaQuery.sizeOf(ctx);
          final dialogWidth = (screenSize.width * 0.90).clamp(640.0, 1140.0);
          final dialogHeight = (screenSize.height * 0.88).clamp(520.0, 820.0);

          return Dialog(
            backgroundColor: surfaceColor,
            insetPadding: const EdgeInsets.all(20),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(color: borderColor),
            ),
            child: SizedBox(
              width: dialogWidth,
              height: dialogHeight,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Header
                  Container(
                    padding: const EdgeInsets.fromLTRB(22, 18, 16, 14),
                    decoration: BoxDecoration(
                      border: Border(bottom: BorderSide(color: borderColor)),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            color: const Color(0xFF059669).withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Icon(
                            Icons.playlist_add_rounded,
                            color: Color(0xFF059669),
                            size: 20,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Add Products to ${_selectedSummary?.title ?? _selectedKey}',
                                style: GoogleFonts.plusJakartaSans(
                                  fontSize: 16.5,
                                  fontWeight: FontWeight.w800,
                                  color: textPrimary,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${catalog.length} total products in catalog • ${existingPos.length} already in this section • ${picked.length} selected',
                                style: GoogleFonts.plusJakartaSans(
                                  fontSize: 12,
                                  color: textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          onPressed: () => Navigator.pop(ctx),
                          icon: Icon(Icons.close_rounded, color: textSecondary),
                        ),
                      ],
                    ),
                  ),

                  // Search & Filter Toolbar
                  Padding(
                    padding: const EdgeInsets.fromLTRB(22, 14, 22, 10),
                    child: Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        SizedBox(
                          width: 360,
                          height: 40,
                          child: TextField(
                            autofocus: true,
                            style: GoogleFonts.plusJakartaSans(fontSize: 13, color: textPrimary),
                            onChanged: (v) => setModalState(() {
                              query = v.trim().toLowerCase();
                              currentPage = 0;
                            }),
                            decoration: InputDecoration(
                              hintText: 'Search by product name, SKU, ID, brand, or seller...',
                              hintStyle: GoogleFonts.plusJakartaSans(fontSize: 12.5, color: textSecondary),
                              prefixIcon: Icon(Icons.search_rounded, size: 18, color: textSecondary),
                              isDense: true,
                              contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                            ),
                          ),
                        ),
                        for (final opt in [
                          ('ALL', 'All (${catalog.length})'),
                          ('AVAILABLE', 'Not Added (${catalog.where((p) => !existingPos.containsKey(p.id)).length})'),
                          ('SELECTED', 'Selected (${picked.length})'),
                        ])
                          ChoiceChip(
                            label: Text(opt.$2),
                            selected: availabilityFilter == opt.$1,
                            showCheckmark: false,
                            selectedColor: const Color(0xFF059669),
                            labelStyle: GoogleFonts.plusJakartaSans(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: availabilityFilter == opt.$1 ? Colors.white : textSecondary,
                            ),
                            onSelected: (_) => setModalState(() {
                              availabilityFilter = opt.$1;
                              currentPage = 0;
                            }),
                          ),
                        if (selectableOnPage.isNotEmpty)
                          OutlinedButton.icon(
                            onPressed: () => setModalState(() {
                              if (allPageSelected) {
                                for (final p in selectableOnPage) {
                                  picked.remove(p.id);
                                }
                              } else {
                                for (final p in selectableOnPage) {
                                  picked.add(p.id);
                                }
                              }
                            }),
                            icon: Icon(
                              allPageSelected ? Icons.deselect_rounded : Icons.select_all_rounded,
                              size: 16,
                            ),
                            label: Text(allPageSelected ? 'Deselect Page' : 'Select Page (${selectableOnPage.length})'),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: textPrimary,
                              side: BorderSide(color: borderColor),
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                              textStyle: GoogleFonts.plusJakartaSans(fontSize: 12, fontWeight: FontWeight.w700),
                            ),
                          ),
                        if (picked.isNotEmpty)
                          TextButton(
                            onPressed: () => setModalState(() => picked.clear()),
                            child: Text(
                              'Clear Selected',
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: const Color(0xFFDC2626),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),

                  // Product List
                  Expanded(
                    child: pageItems.isEmpty
                        ? Center(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.search_off_rounded, size: 40, color: textSecondary),
                                const SizedBox(height: 8),
                                Text(
                                  'No products match your filter.',
                                  style: GoogleFonts.plusJakartaSans(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
                                    color: textPrimary,
                                  ),
                                ),
                              ],
                            ),
                          )
                        : ListView.separated(
                            padding: const EdgeInsets.symmetric(horizontal: 22),
                            itemCount: pageItems.length,
                            separatorBuilder: (_, _) => Divider(height: 1, color: borderColor),
                            itemBuilder: (_, idx) {
                              final p = pageItems[idx];
                              final alreadyPos = existingPos[p.id];
                              final isPicked = picked.contains(p.id);
                              final rowNumber = startIdx + idx + 1;
                              return ListTile(
                                dense: true,
                                contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                leading: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    SizedBox(
                                      width: 30,
                                      child: Text(
                                        '#$rowNumber',
                                        style: GoogleFonts.plusJakartaSans(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w700,
                                          color: textSecondary,
                                        ),
                                      ),
                                    ),
                                    AppProductImage(
                                      imageUrl: p.thumbnailUrl,
                                      width: 42,
                                      height: 42,
                                      borderRadius: 8,
                                    ),
                                  ],
                                ),
                                title: Text(
                                  p.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: GoogleFonts.plusJakartaSans(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    color: textPrimary,
                                  ),
                                ),
                                subtitle: Text(
                                  [
                                    p.sku,
                                    if (p.brandName.isNotEmpty) p.brandName,
                                    '₹${p.price.toStringAsFixed(0)}',
                                    'Stock: ${p.stock}',
                                  ].join(' • '),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: GoogleFonts.plusJakartaSans(
                                    fontSize: 11.5,
                                    color: textSecondary,
                                  ),
                                ),
                                trailing: alreadyPos != null
                                    ? Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFF059669).withValues(alpha: 0.12),
                                          borderRadius: BorderRadius.circular(999),
                                        ),
                                        child: Text(
                                          'Already #$alreadyPos',
                                          style: GoogleFonts.plusJakartaSans(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w700,
                                            color: const Color(0xFF059669),
                                          ),
                                        ),
                                      )
                                    : Checkbox(
                                        value: isPicked,
                                        activeColor: const Color(0xFF059669),
                                        onChanged: (v) => setModalState(() {
                                          if (v == true) {
                                            picked.add(p.id);
                                          } else {
                                            picked.remove(p.id);
                                          }
                                        }),
                                      ),
                                onTap: alreadyPos != null
                                    ? null
                                    : () => setModalState(() {
                                          if (isPicked) {
                                            picked.remove(p.id);
                                          } else {
                                            picked.add(p.id);
                                          }
                                        }),
                              );
                            },
                          ),
                  ),

                  // Pagination & Action Footer
                  Container(
                    padding: const EdgeInsets.fromLTRB(22, 12, 22, 16),
                    decoration: BoxDecoration(
                      border: Border(top: BorderSide(color: borderColor)),
                    ),
                    child: Row(
                      children: [
                        // Left: Pagination controls
                        Expanded(
                          child: Wrap(
                            spacing: 10,
                            runSpacing: 8,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(
                                totalItems == 0
                                    ? '0 products'
                                    : 'Showing ${startIdx + 1}–$endIdx of $totalItems',
                                style: GoogleFonts.plusJakartaSans(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: textSecondary,
                                ),
                              ),
                              DropdownButtonHideUnderline(
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(color: borderColor),
                                  ),
                                  child: DropdownButton<int>(
                                    value: pageSize,
                                    isDense: true,
                                    style: GoogleFonts.plusJakartaSans(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                      color: textPrimary,
                                    ),
                                    items: const [
                                      DropdownMenuItem(value: 25, child: Text('25 / page')),
                                      DropdownMenuItem(value: 50, child: Text('50 / page')),
                                      DropdownMenuItem(value: 100, child: Text('100 / page')),
                                      DropdownMenuItem(value: 0, child: Text('Show All')),
                                    ],
                                    onChanged: (v) {
                                      if (v == null) return;
                                      setModalState(() {
                                        pageSize = v;
                                        currentPage = 0;
                                      });
                                    },
                                  ),
                                ),
                              ),
                              if (totalPages > 1)
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    IconButton(
                                      tooltip: 'First page',
                                      visualDensity: VisualDensity.compact,
                                      onPressed: safePage > 0
                                          ? () => setModalState(() => currentPage = 0)
                                          : null,
                                      icon: const Icon(Icons.first_page_rounded, size: 18),
                                    ),
                                    IconButton(
                                      tooltip: 'Previous page',
                                      visualDensity: VisualDensity.compact,
                                      onPressed: safePage > 0
                                          ? () => setModalState(() => currentPage = safePage - 1)
                                          : null,
                                      icon: const Icon(Icons.chevron_left_rounded, size: 18),
                                    ),
                                    Padding(
                                      padding: const EdgeInsets.symmetric(horizontal: 6),
                                      child: Text(
                                        'Page ${safePage + 1} / $totalPages',
                                        style: GoogleFonts.plusJakartaSans(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w700,
                                          color: textPrimary,
                                        ),
                                      ),
                                    ),
                                    IconButton(
                                      tooltip: 'Next page',
                                      visualDensity: VisualDensity.compact,
                                      onPressed: safePage < totalPages - 1
                                          ? () => setModalState(() => currentPage = safePage + 1)
                                          : null,
                                      icon: const Icon(Icons.chevron_right_rounded, size: 18),
                                    ),
                                    IconButton(
                                      tooltip: 'Last page',
                                      visualDensity: VisualDensity.compact,
                                      onPressed: safePage < totalPages - 1
                                          ? () => setModalState(() => currentPage = totalPages - 1)
                                          : null,
                                      icon: const Icon(Icons.last_page_rounded, size: 18),
                                    ),
                                  ],
                                ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 12),
                        // Right: Cancel & Add buttons
                        TextButton(
                          onPressed: () => Navigator.pop(ctx),
                          child: const Text('Cancel'),
                        ),
                        const SizedBox(width: 8),
                        ElevatedButton.icon(
                          onPressed: picked.isEmpty
                              ? null
                              : () {
                                  final selected =
                                      catalog.where((p) => picked.contains(p.id)).toList();
                                  Navigator.pop(ctx, selected);
                                },
                          icon: const Icon(Icons.add_rounded, size: 16),
                          label: Text(
                            'Add ${picked.length} Product${picked.length == 1 ? '' : 's'}',
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF059669),
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );

    if (confirmed != null && confirmed.isNotEmpty) {
      final additions = confirmed.map((p) => MerchandisingPlacementItem(
            productId: p.id,
            position: 0,
            pinned: false,
            visible: true,
            title: p.title,
            sku: p.sku,
            brandName: p.brandName,
            sellerName: p.sellerName,
            status: p.status,
            isAvailable: p.isAvailable,
            imageUrl: p.thumbnailUrl,
            price: p.price,
            mrp: p.printedMrp,
            stock: p.stock,
            inStock: p.stock > 0 && p.isAvailable,
          ));
      _renumberAndMarkDirty([...additions, ..._items]);
      _showToast('Added ${confirmed.length} product(s) to top of list — click Publish Live to apply');
    }
  }

  /// Leaving the seller while products are being saved would stop the run halfway.
  bool _blockedByAssigning() {
    if (_isAssigning) _showToast('Products are still being assigned. Wait, or press Stop first.', isError: true);
    return _isAssigning;
  }

  void _selectSeller(String sellerId) {
    if (sellerId == _selectedSellerId || _blockedByAssigning()) return;
    setState(() => _selectedSellerId = sellerId);
  }

  List<AdminUser> _activeSellers() => context
      .watch<SellerBloc>()
      .state
      .users
      .where((s) => !s.isDeleted && !s.isBlocked)
      .toList()
    ..sort((a, b) => a.displayName.toLowerCase().compareTo(b.displayName.toLowerCase()));

  List<Product> _catalogProducts() {
    final state = context.watch<ProductBloc>().state;
    final catalog = state.allCatalogProducts.isNotEmpty ? state.allCatalogProducts : state.products;
    return catalog.where((p) => !p.isDeleted && p.id.isNotEmpty).toList();
  }

  Future<void> _openHistoryModal() async {
    final key = _selectedKey;
    if (key == null) return;
    final snaps = await _api.listSnapshots(key);
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        child: SizedBox(
          width: 520,
          height: 440,
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.history_rounded, color: Color(0xFF059669)),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text('Publish History (${snaps.length})',
                          style: GoogleFonts.plusJakartaSans(fontSize: 16, fontWeight: FontWeight.w800)),
                    ),
                    IconButton(onPressed: () => Navigator.pop(ctx), icon: const Icon(Icons.close_rounded)),
                  ],
                ),
                const Divider(),
                if (snaps.isEmpty)
                  const Expanded(child: Center(child: Text('No published versions yet for this location.')))
                else
                  Expanded(
                    child: ListView.separated(
                      itemCount: snaps.length,
                      separatorBuilder: (_, _) => const Divider(height: 1),
                      itemBuilder: (_, idx) {
                        final s = snaps[idx];
                        return ListTile(
                          title: Text('Version v${s.publishedVersion} • ${s.itemCount} products',
                              style: GoogleFonts.plusJakartaSans(fontSize: 13, fontWeight: FontWeight.w700)),
                          subtitle: Text('${s.publishedByName} • ${s.createdAt ?? ''}',
                              style: GoogleFonts.plusJakartaSans(fontSize: 11)),
                          trailing: OutlinedButton(
                            onPressed: () async {
                              Navigator.pop(ctx);
                              try {
                                final restored = await _api.revertSnapshot(key, s.publishedVersion, publishNow: true);
                                if (!mounted) return;
                                setState(() {
                                  _detail = restored;
                                  _items = List.from(restored.placements);
                                  _lastConfirmedItems = List.from(restored.placements);
                                  _hasLocalEdits = false;
                                });
                                _loadSurfaces(silent: true);
                                _showToast('Restored v${s.publishedVersion} and published live!');
                              } catch (e) {
                                _showToast('Revert failed: $e', isError: true);
                              }
                            },
                            child: const Text('Restore Live'),
                          ),
                        );
                      },
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _openPlacementsInspector(MerchandisingPlacementItem item) async {
    final placements = await _api.getProductPlacements(item.productId);
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Placements: ${item.title}', maxLines: 1, overflow: TextOverflow.ellipsis),
        content: SizedBox(
          width: 440,
          child: placements.isEmpty
              ? const Text('This product is not yet published in any custom merchandising location.')
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  children: placements.map((p) {
                    return ListTile(
                      dense: true,
                      leading: CircleAvatar(
                        radius: 14,
                        backgroundColor: const Color(0xFF059669).withValues(alpha: 0.14),
                        child: Text('#${p['position']}',
                            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Color(0xFF059669))),
                      ),
                      title: Text(p['title']?.toString() ?? p['surfaceKey']?.toString() ?? ''),
                      subtitle: Text(p['surfaceType']?.toString() ?? ''),
                      trailing: p['pinned'] == true
                          ? const Icon(Icons.push_pin_rounded, size: 15, color: Color(0xFFD97706))
                          : null,
                    );
                  }).toList(),
                ),
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close'))],
      ),
    );
  }

  Future<void> _openPreviewModal() async {
    final visibleInStock = _items.where((e) => e.visible && e.inStock).toList();
    final visibleOos = _items.where((e) => e.visible && !e.inStock).toList();
    final previewItems = [...visibleInStock, ...visibleOos];

    await showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        child: SizedBox(
          width: 780,
          height: 540,
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.visibility_rounded, color: Color(0xFF059669)),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Storefront Preview — ${_selectedSummary?.title ?? _selectedKey} (${previewItems.length} visible)',
                        style: GoogleFonts.plusJakartaSans(fontSize: 15, fontWeight: FontWeight.w800),
                      ),
                    ),
                    IconButton(onPressed: () => Navigator.pop(ctx), icon: const Icon(Icons.close_rounded)),
                  ],
                ),
                const Divider(),
                Expanded(
                  child: GridView.builder(
                    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 4,
                      childAspectRatio: 0.78,
                      crossAxisSpacing: 10,
                      mainAxisSpacing: 10,
                    ),
                    itemCount: previewItems.length,
                    itemBuilder: (_, idx) {
                      final p = previewItems[idx];
                      return Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: const Color(0xFFE2E8F0)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: p.pinned ? const Color(0xFFFEF3C7) : const Color(0xFFF1F5F9),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text('#${idx + 1}',
                                      style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800)),
                                ),
                                if (!p.inStock)
                                  const Text('OOS',
                                      style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: Color(0xFFDC2626))),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Expanded(
                              child: Center(
                                child: AppProductImage(imageUrl: p.imageUrl, width: 90, height: 90, borderRadius: 8),
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(p.title, maxLines: 2, overflow: TextOverflow.ellipsis,
                                style: GoogleFonts.plusJakartaSans(fontSize: 11, fontWeight: FontWeight.w700)),
                            Text(
                              _isBrandOrderSurface
                                  ? '${p.stock} product${p.stock == 1 ? '' : 's'}'
                                  : '₹${p.price.toStringAsFixed(0)}',
                              style: GoogleFonts.plusJakartaSans(
                                  fontSize: 12, fontWeight: FontWeight.w800, color: const Color(0xFF059669)),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _showToast(String message, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message, style: GoogleFonts.plusJakartaSans(fontSize: 12.5, fontWeight: FontWeight.w600)),
        backgroundColor: isError ? const Color(0xFFDC2626) : const Color(0xFF059669),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        margin: const EdgeInsets.all(20),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final surfaceColor = isDark ? const Color(0xFF161E2E) : Colors.white;
    final borderColor = isDark ? const Color(0xFF1F2937) : const Color(0xFFE2E8F0);
    final textPrimary = isDark ? Colors.white : const Color(0xFF0F172A);
    final textSecondary = isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);

    if (_loadingSurfaces) {
      return const Center(child: CircularProgressIndicator(color: Color(0xFF059669)));
    }
    if (_surfacesError != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Failed to load merchandising surfaces: $_surfacesError'),
            const SizedBox(height: 12),
            ElevatedButton(onPressed: _loadSurfaces, child: const Text('Retry')),
          ],
        ),
      );
    }

    final sellers = _activeSellers();
    final catalog = _catalogProducts();
    AdminUser? seller;
    for (final s in sellers) {
      if (s.id == _selectedSellerId) seller = s;
    }

    return Padding(
      padding: EdgeInsets.fromLTRB(widget.isWide ? 20 : 8, 0, widget.isWide ? 20 : 8, 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (widget.isWide) ...[
            SizedBox(
              width: 300,
              child: _buildLocationSidebar(sellers, catalog, surfaceColor, borderColor, textPrimary, textSecondary),
            ),
            const SizedBox(width: 14),
          ],
          Expanded(
            child: seller == null
                ? _buildEditorPane(sellers, surfaceColor, borderColor, textPrimary, textSecondary, isDark)
                : AssignProductsToSellerPane(
                    seller: seller,
                    products: catalog,
                    header: widget.isWide ? null : _buildLocationPicker(sellers),
                    onAssign: (productId, sellerId) =>
                        context.read<ProductRepository>().assignSeller(productId: productId, sellerId: sellerId),
                    onAssigned: () => _productBloc.add(const FetchAllCatalogProducts()),
                    onSavingChanged: (saving) {
                      if (mounted) setState(() => _isAssigning = saving);
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildSurfaceThumb(String imageUrl, {double size = 22}) {
    if (imageUrl.trim().isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: AppProductImage(
        imageUrl: imageUrl.trim(),
        width: size,
        height: size,
        borderRadius: 6,
        fit: BoxFit.cover,
      ),
    );
  }

  Widget _buildLocationSidebar(
    List<AdminUser> sellers,
    List<Product> catalog,
    Color surfaceColor,
    Color borderColor,
    Color textPrimary,
    Color textSecondary,
  ) {
    bool matchesSearch(MerchandisingSurfaceSummary s) {
      if (_locationQuery.isEmpty) return true;
      return s.title.toLowerCase().contains(_locationQuery) ||
          s.groupLabel.toLowerCase().contains(_locationQuery) ||
          s.surfaceKey.toLowerCase().contains(_locationQuery);
    }

    // Build parent -> children map for BOTH Collections->SubCollections and Categories->SubCategories (multi-level)
    final byRefId = <String, MerchandisingSurfaceSummary>{};
    for (final s in _surfaces) {
      if ((s.surfaceType == 'COLLECTION' || s.surfaceType == 'CATEGORY' || s.surfaceType == 'SUBCATEGORY') &&
          s.refId != null &&
          s.refId!.isNotEmpty) {
        byRefId[s.refId!] = s;
      }
    }

    final childrenByParentRef = <String, List<MerchandisingSurfaceSummary>>{};
    final rootSurfaces = <MerchandisingSurfaceSummary>[];

    for (final s in _surfaces) {
      final isChildType = s.surfaceType == 'SUBCOLLECTION' || s.surfaceType == 'SUBCATEGORY';
      final parentRef = s.parentRefId;
      if (isChildType && parentRef != null && parentRef.isNotEmpty && byRefId.containsKey(parentRef)) {
        childrenByParentRef.putIfAbsent(parentRef, () => []).add(s);
      } else {
        rootSurfaces.add(s);
      }
    }

    bool subtreeMatches(MerchandisingSurfaceSummary node) {
      if (matchesSearch(node)) return true;
      final ref = node.refId;
      if (ref == null || ref.isEmpty) return false;
      final kids = childrenByParentRef[ref];
      if (kids == null) return false;
      return kids.any(subtreeMatches);
    }

    bool subtreeContainsKey(MerchandisingSurfaceSummary node, String? targetKey) {
      if (targetKey == null) return false;
      if (node.surfaceKey == targetKey) return true;
      final ref = node.refId;
      if (ref == null || ref.isEmpty) return false;
      final kids = childrenByParentRef[ref];
      if (kids == null) return false;
      return kids.any((c) => subtreeContainsKey(c, targetKey));
    }

    final grouped = <String, List<MerchandisingSurfaceSummary>>{};
    for (final s in rootSurfaces) {
      if (!subtreeMatches(s)) continue;
      grouped.putIfAbsent(s.groupLabel, () => []).add(s);
    }

    final searching = _locationQuery.isNotEmpty;

    List<Widget> buildNodeRows(MerchandisingSurfaceSummary node, int depth) {
      final ref = node.refId ?? '';
      final allChildren = ref.isNotEmpty
          ? (childrenByParentRef[ref] ?? const <MerchandisingSurfaceSummary>[])
          : const <MerchandisingSurfaceSummary>[];
      final visibleChildren = _locationQuery.isEmpty
          ? allChildren
          : (matchesSearch(node) ? allChildren : allChildren.where(subtreeMatches).toList());
      final hasChildren = allChildren.isNotEmpty;
      final isExpanded = _expandedParents.contains(node.surfaceKey) ||
          (_locationQuery.isNotEmpty && visibleChildren.isNotEmpty) ||
          visibleChildren.any((c) => subtreeContainsKey(c, _selectedKey));
      final isSelected = _selectedSellerId == null && node.surfaceKey == _selectedKey;
      final displayTitle = (depth > 0 && node.title.contains('→'))
          ? node.title.split('→').last.trim()
          : node.title;
      final leftPad = 14.0 + (depth * 14.0);

      final rows = <Widget>[
        InkWell(
          onTap: () => _selectSurface(node.surfaceKey),
          borderRadius: BorderRadius.circular(8),
          child: Container(
            margin: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
            padding: EdgeInsets.fromLTRB(leftPad - 4, 7, 10, 7),
            decoration: BoxDecoration(
              color: isSelected
                  ? const Color(0xFF059669).withValues(alpha: 0.12)
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(8),
              border: isSelected
                  ? Border.all(color: const Color(0xFF059669).withValues(alpha: 0.3))
                  : null,
            ),
            child: Row(
              children: [
                if (node.imageUrl.trim().isNotEmpty)
                  _buildSurfaceThumb(node.imageUrl, size: depth == 0 ? 22 : 18)
                else
                  Container(
                    width: depth == 0 ? 22 : 18,
                    height: depth == 0 ? 22 : 18,
                    margin: const EdgeInsets.only(right: 8),
                    decoration: BoxDecoration(
                      color: isSelected
                          ? const Color(0xFF059669).withValues(alpha: 0.18)
                          : borderColor.withValues(alpha: 0.35),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Icon(
                      _iconForSurface(node),
                      size: depth == 0 ? 13 : 11,
                      color: isSelected ? const Color(0xFF059669) : textSecondary,
                    ),
                  ),
                Expanded(
                  child: Text(
                    displayTitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: depth == 0 ? 12 : 11.5,
                      fontWeight: isSelected ? FontWeight.w800 : (depth == 0 ? FontWeight.w600 : FontWeight.w500),
                      color: isSelected ? const Color(0xFF059669) : (depth == 0 ? textPrimary : textSecondary),
                    ),
                  ),
                ),
                if (node.hasUnpublishedDraft)
                  Container(
                    width: 6,
                    height: 6,
                    margin: const EdgeInsets.only(right: 6),
                    decoration: const BoxDecoration(color: Color(0xFFF59E0B), shape: BoxShape.circle),
                  ),
                if (!node.sectionEnabled)
                  const Padding(
                    padding: EdgeInsets.only(right: 4),
                    child: Icon(Icons.visibility_off_outlined, size: 13, color: Color(0xFFDC2626)),
                  ),
                if (hasChildren)
                  InkWell(
                    onTap: () => setState(() {
                      if (isExpanded) {
                        _expandedParents.remove(node.surfaceKey);
                      } else {
                        _expandedParents.add(node.surfaceKey);
                      }
                    }),
                    borderRadius: BorderRadius.circular(12),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: borderColor.withValues(alpha: 0.45),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            '${allChildren.length}',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              color: textSecondary,
                            ),
                          ),
                          const SizedBox(width: 2),
                          Icon(
                            isExpanded
                                ? Icons.keyboard_arrow_up_rounded
                                : Icons.keyboard_arrow_down_rounded,
                            size: 14,
                            color: textSecondary,
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ];

      if (isExpanded && visibleChildren.isNotEmpty) {
        for (final child in visibleChildren) {
          rows.addAll(buildNodeRows(child, depth + 1));
        }
      }
      return rows;
    }

    return Container(
      decoration: BoxDecoration(
        color: surfaceColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: borderColor),
      ),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: const Color(0xFF059669).withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Icon(Icons.location_on_outlined, size: 15, color: Color(0xFF059669)),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Website Locations',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w800,
                          color: textPrimary,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                SizedBox(
                  height: 36,
                  child: TextField(
                    controller: _locationSearchCtrl,
                    style: GoogleFonts.plusJakartaSans(fontSize: 12, color: textPrimary),
                    decoration: InputDecoration(
                      hintText: 'Filter sections, brands, sellers...',
                      hintStyle: GoogleFonts.plusJakartaSans(fontSize: 11.5, color: textSecondary),
                      prefixIcon: Icon(Icons.search_rounded, size: 16, color: textSecondary),
                      filled: true,
                      fillColor: Theme.of(context).brightness == Brightness.dark
                          ? const Color(0xFF0F172A)
                          : const Color(0xFFF8FAFC),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 10),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                        borderSide: BorderSide(color: borderColor),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                        borderSide: const BorderSide(color: Color(0xFF059669), width: 1.3),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          Divider(height: 1, color: borderColor),
          Expanded(
            // The rows paint their ripples on this.
            child: Material(
              type: MaterialType.transparency,
              child: ListView(
                padding: const EdgeInsets.symmetric(vertical: 6),
                children: [
                  ...grouped.entries.map((entry) {
                    return Theme(
                      data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
                      child: ExpansionTile(
                        // Closed until clicked. The key opens them while searching, so matches can be seen.
                        key: ValueKey('${entry.key}_$searching'),
                        initiallyExpanded: searching,
                        tilePadding: const EdgeInsets.symmetric(horizontal: 12),
                        childrenPadding: const EdgeInsets.only(bottom: 4),
                        title: Text(
                          '${entry.key} (${entry.value.length})',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.2,
                            color: textSecondary,
                          ),
                        ),
                        children: entry.value.expand((s) => buildNodeRows(s, 0)).toList(),
                      ),
                    );
                  }),
                  _buildSellerGroup(sellers, catalog, borderColor, textPrimary, textSecondary),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Sellers sit under the website locations but have no order of their own.
  Widget _buildSellerGroup(
    List<AdminUser> sellers,
    List<Product> catalog,
    Color borderColor,
    Color textPrimary,
    Color textSecondary,
  ) {
    const green = Color(0xFF059669);
    const title = 'Assign to Seller';
    final visible = title.toLowerCase().contains(_locationQuery)
        ? sellers
        : sellers.where((s) => '${s.displayName} ${s.phoneNumber}'.toLowerCase().contains(_locationQuery)).toList();
    if (visible.isEmpty) return const SizedBox.shrink();

    final productsBySeller = <String, List<Product>>{};
    for (final p in catalog) {
      productsBySeller.putIfAbsent(p.sellerId, () => []).add(p);
    }

    Widget row(AdminUser seller) {
      final isSelected = seller.id == _selectedSellerId;
      return InkWell(
        key: ValueKey('seller_${seller.id}'),
        onTap: () => _selectSeller(seller.id),
        borderRadius: BorderRadius.circular(8),
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
          padding: const EdgeInsets.fromLTRB(10, 7, 10, 7),
          decoration: BoxDecoration(
            color: isSelected ? green.withValues(alpha: 0.12) : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
            border: isSelected ? Border.all(color: green.withValues(alpha: 0.3)) : null,
          ),
          child: Row(
            children: [
              Padding(
                padding: const EdgeInsets.only(right: 9),
                child: SellerPicture(
                  url: seller.shopImage,
                  size: 30,
                  radius: 7,
                  iconColor: isSelected ? green : textSecondary,
                  background: isSelected ? green.withValues(alpha: 0.18) : borderColor.withValues(alpha: 0.35),
                  border: Border.all(color: borderColor),
                ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      seller.displayName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 12,
                        fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
                        color: isSelected ? green : textPrimary,
                      ),
                    ),
                    Text(
                      SellerProductMatcher.summary(productsBySeller[seller.id] ?? const []),
                      style: GoogleFonts.plusJakartaSans(fontSize: 10.5, color: textSecondary),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Theme(
      data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
      child: ExpansionTile(
        key: ValueKey('${title}_${_locationQuery.isNotEmpty}'),
        initiallyExpanded: _locationQuery.isNotEmpty,
        tilePadding: const EdgeInsets.symmetric(horizontal: 12),
        childrenPadding: const EdgeInsets.only(bottom: 4),
        title: Text(
          '$title (${visible.length})',
          style: GoogleFonts.plusJakartaSans(
            fontSize: 11.5,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.2,
            color: textSecondary,
          ),
        ),
        children: visible.map(row).toList(),
      ),
    );
  }

  /// Small screens have no sidebar, so locations and sellers share one dropdown.
  Widget _buildLocationPicker(List<AdminUser> sellers) {
    const sellerPrefix = 'seller:';
    final sellerOpen = sellers.any((s) => s.id == _selectedSellerId);
    final selected = sellerOpen ? '$sellerPrefix$_selectedSellerId' : _selectedKey;
    return DropdownButtonFormField<String>(
      key: ValueKey(selected),
      initialValue: selected,
      isExpanded: true,
      decoration: InputDecoration(
        labelText: 'Website Location or Seller',
        isDense: true,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
      ),
      items: [
        for (final s in _surfaces)
          DropdownMenuItem(
            value: s.surfaceKey,
            child: Text('${s.groupLabel}: ${s.title}', overflow: TextOverflow.ellipsis),
          ),
        for (final s in sellers)
          DropdownMenuItem(
            value: '$sellerPrefix${s.id}',
            child: Text('Assign to Seller: ${s.displayName}', overflow: TextOverflow.ellipsis),
          ),
      ],
      onChanged: _isAssigning ? null : (v) {
        if (v == null) return;
        v.startsWith(sellerPrefix) ? _selectSeller(v.substring(sellerPrefix.length)) : _selectSurface(v);
      },
    );
  }

  IconData _iconForSurface(MerchandisingSurfaceSummary node) {
    if (node.surfaceKey.contains('brands')) return Icons.verified_rounded;
    if (node.surfaceKey.contains('new-arrivals') || node.title.toLowerCase().contains('new arrival')) {
      return Icons.auto_awesome_rounded;
    }
    if (node.surfaceKey.contains('buy-1-get-1') || node.title.toLowerCase().contains('buy 1')) {
      return Icons.local_offer_rounded;
    }
    if (node.surfaceKey.contains('seasonal')) return Icons.wb_sunny_outlined;
    if (node.groupLabel == 'Collections') return Icons.collections_bookmark_outlined;
    if (node.groupLabel == 'Categories') return Icons.category_outlined;
    if (node.groupLabel == 'Brands') return Icons.storefront_rounded;
    return Icons.public_rounded;
  }

  Widget _buildEditorPane(List<AdminUser> sellers, Color surfaceColor, Color borderColor, Color textPrimary, Color textSecondary, bool isDark) {
    final detail = _detail;
    final hasPendingDraft = _hasLocalEdits || (detail?.hasUnpublishedDraft ?? false);
    final pinnedCount = _items.where((i) => i.pinned).length;
    final hiddenCount = _items.where((i) => !i.visible).length;
    final visibleCount = _items.length - hiddenCount;

    return Container(
      decoration: BoxDecoration(
        color: surfaceColor,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: borderColor),
        boxShadow: isDark
            ? const []
            : const [
                BoxShadow(
                  color: Color(0x080F172A),
                  blurRadius: 12,
                  offset: Offset(0, 3),
                ),
              ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Top Studio Action Header
          Container(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 14),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF0F172A).withValues(alpha: 0.45) : const Color(0xFFF8FAFC),
              borderRadius: const BorderRadius.vertical(top: Radius.circular(14)),
            ),
            child: SizedBox(
              width: double.infinity,
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 12,
                runSpacing: 12,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (_selectedSummary != null && _selectedSummary!.imageUrl.trim().isNotEmpty)
                        _buildSurfaceThumb(_selectedSummary!.imageUrl, size: 38)
                      else
                        Container(
                          width: 38,
                          height: 38,
                          margin: const EdgeInsets.only(right: 10),
                          decoration: BoxDecoration(
                            color: const Color(0xFF059669).withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: const Color(0xFF059669).withValues(alpha: 0.25)),
                          ),
                          child: Icon(
                            _selectedSummary != null ? _iconForSurface(_selectedSummary!) : Icons.tune_rounded,
                            size: 19,
                            color: const Color(0xFF059669),
                          ),
                        ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (_selectedSummary != null)
                                Container(
                                  margin: const EdgeInsets.only(right: 8),
                                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF059669).withValues(alpha: 0.12),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    _selectedSummary!.groupLabel.toUpperCase(),
                                    style: GoogleFonts.plusJakartaSans(
                                      fontSize: 9.5,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: 0.5,
                                      color: const Color(0xFF059669),
                                    ),
                                  ),
                                ),
                              Text(
                                _selectedSummary?.title ?? _selectedKey ?? 'Select a Location',
                                style: GoogleFonts.plusJakartaSans(
                                  fontSize: 17,
                                  fontWeight: FontWeight.w800,
                                  color: textPrimary,
                                ),
                              ),
                              if (hasPendingDraft) ...[
                                const SizedBox(width: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFFEF3C7),
                                    borderRadius: BorderRadius.circular(999),
                                    border: Border.all(color: const Color(0xFFF59E0B).withValues(alpha: 0.4)),
                                  ),
                                  child: Text(
                                    'Unsaved Draft',
                                    style: GoogleFonts.plusJakartaSans(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w800,
                                      color: const Color(0xFFB45309),
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 3),
                          Text(
                            _isBrandOrderSurface
                                ? '${_items.length} brands • Published v${detail?.publishedVersion ?? 0} • Drag rows or use # to reorder homepage brands'
                                : '${_items.length} products • Published v${detail?.publishedVersion ?? 0} • Drag rows or use # to reorder independently',
                            style: GoogleFonts.plusJakartaSans(fontSize: 12, color: textSecondary),
                          ),
                        ],
                      ),
                    ],
                  ),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      if (detail != null)
                        Container(
                          padding: const EdgeInsets.only(left: 10, right: 4, top: 2, bottom: 2),
                          decoration: BoxDecoration(
                            color: detail.sectionEnabled
                                ? const Color(0xFF059669).withValues(alpha: 0.1)
                                : const Color(0xFFDC2626).withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: detail.sectionEnabled
                                  ? const Color(0xFF059669).withValues(alpha: 0.3)
                                  : const Color(0xFFDC2626).withValues(alpha: 0.3),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                detail.sectionEnabled ? 'Section ON' : 'Section OFF',
                                style: GoogleFonts.plusJakartaSans(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w800,
                                  color: detail.sectionEnabled ? const Color(0xFF059669) : const Color(0xFFDC2626),
                                ),
                              ),
                              const SizedBox(width: 4),
                              SizedBox(
                                height: 28,
                                child: Switch(
                                  value: detail.sectionEnabled,
                                  activeThumbColor: const Color(0xFF059669),
                                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                  onChanged: _isSaving ? null : _toggleSectionEnabled,
                                ),
                              ),
                            ],
                          ),
                        ),
                      OutlinedButton.icon(
                        onPressed: _items.isEmpty ? null : _openPreviewModal,
                        icon: const Icon(Icons.visibility_outlined, size: 15),
                        label: const Text('Preview'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: textPrimary,
                          backgroundColor: surfaceColor,
                          side: BorderSide(color: borderColor),
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
                        ),
                      ),
                      OutlinedButton.icon(
                        onPressed: _selectedKey == null ? null : _openHistoryModal,
                        icon: const Icon(Icons.history_rounded, size: 15),
                        label: const Text('History'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: textPrimary,
                          backgroundColor: surfaceColor,
                          side: BorderSide(color: borderColor),
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
                        ),
                      ),
                      if (hasPendingDraft)
                        TextButton(
                          onPressed: _isSaving ? null : _discardDraft,
                          child: const Text('Discard', style: TextStyle(color: Color(0xFFDC2626))),
                        ),
                      OutlinedButton(
                        onPressed: (_isSaving || !_hasLocalEdits) ? null : _saveDraft,
                        style: OutlinedButton.styleFrom(
                          side: BorderSide(color: borderColor),
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
                        ),
                        child: const Text('Save Draft'),
                      ),
                      ElevatedButton.icon(
                        onPressed: (_isSaving || _selectedKey == null) ? null : _publishLive,
                        icon: _isSaving
                            ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                            : const Icon(Icons.rocket_launch_rounded, size: 15),
                        label: const Text('Publish Live'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF059669),
                          foregroundColor: Colors.white,
                          elevation: 0,
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),

          // Mobile Location Picker
          if (!widget.isWide)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
              child: _buildLocationPicker(sellers),
            ),

          if (_remoteUpdatePending)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              color: const Color(0xFFFEF3C7),
              child: Row(
                children: [
                  const Icon(Icons.sync_problem_rounded, size: 16, color: Color(0xFFB45309)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'This location was just updated by ${_remoteUpdatedBy ?? "another admin"}. Reload to avoid overwriting.',
                      style: GoogleFonts.plusJakartaSans(fontSize: 12, fontWeight: FontWeight.w700, color: const Color(0xFF92400E)),
                    ),
                  ),
                  TextButton(
                    onPressed: _selectedKey == null ? null : () => _loadDetail(_selectedKey!),
                    child: const Text('Reload Latest'),
                  ),
                ],
              ),
            ),

          Divider(height: 1, color: borderColor),

          // Search + Bulk Controls + Summary Bar
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: SizedBox(
              width: double.infinity,
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                spacing: 10,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Wrap(
                    spacing: 10,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      SizedBox(
                        width: 280,
                        height: 36,
                        child: TextField(
                          controller: _itemSearchCtrl,
                          style: GoogleFonts.plusJakartaSans(fontSize: 12, color: textPrimary),
                          decoration: InputDecoration(
                            hintText: _isBrandOrderSurface
                                ? 'Highlight brand by name...'
                                : 'Highlight product by name, SKU, ID...',
                            hintStyle: GoogleFonts.plusJakartaSans(fontSize: 11.5, color: textSecondary),
                            prefixIcon: Icon(Icons.search_rounded, size: 16, color: textSecondary),
                            suffixIcon: _itemQuery.isNotEmpty
                                ? IconButton(
                                    onPressed: () => _itemSearchCtrl.clear(),
                                    icon: Icon(Icons.close_rounded, size: 15, color: textSecondary),
                                    padding: EdgeInsets.zero,
                                  )
                                : null,
                            filled: true,
                            fillColor: Theme.of(context).brightness == Brightness.dark
                          ? const Color(0xFF0F172A)
                          : const Color(0xFFF8FAFC),
                            contentPadding: const EdgeInsets.symmetric(horizontal: 10),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(8),
                              borderSide: BorderSide(color: borderColor),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(8),
                              borderSide: const BorderSide(color: Color(0xFF059669), width: 1.3),
                            ),
                          ),
                        ),
                      ),
                      if (!_isBrandOrderSurface) ...[
                        ElevatedButton.icon(
                          onPressed: _selectedKey == null ? null : _openAddProductsModal,
                          icon: const Icon(Icons.add_rounded, size: 16),
                          label: const Text('Add Products'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF0F172A),
                            foregroundColor: Colors.white,
                            elevation: 0,
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                          ),
                        ),
                        OutlinedButton.icon(
                          onPressed: _items.isEmpty ? null : _pushOutOfStockToBottom,
                          icon: const Icon(Icons.low_priority_rounded, size: 15),
                          label: const Text('Push OOS to Bottom'),
                          style: OutlinedButton.styleFrom(
                            side: BorderSide(color: borderColor),
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                          ),
                        ),
                      ],
                      if (_selectedIds.isNotEmpty) ...[
                        OutlinedButton.icon(
                          onPressed: _bulkMoveSelectedToTop,
                          icon: const Icon(Icons.vertical_align_top_rounded, size: 15),
                          label: Text('Move ${_selectedIds.length} to Top'),
                          style: OutlinedButton.styleFrom(
                            side: BorderSide(color: borderColor),
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                          ),
                        ),
                        if (!_isBrandOrderSurface)
                          OutlinedButton.icon(
                            onPressed: _bulkRemoveSelected,
                            icon: const Icon(Icons.delete_outline_rounded, size: 15, color: Color(0xFFDC2626)),
                            label: Text('Remove ${_selectedIds.length}', style: const TextStyle(color: Color(0xFFDC2626))),
                            style: OutlinedButton.styleFrom(
                              side: const BorderSide(color: Color(0xFFFCA5A5)),
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                            ),
                          ),
                      ],
                    ],
                  ),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      _buildMiniStatPill('Visible: $visibleCount', const Color(0xFF059669), isDark),
                      if (pinnedCount > 0) _buildMiniStatPill('Pinned: $pinnedCount', const Color(0xFFD97706), isDark),
                      if (hiddenCount > 0) _buildMiniStatPill('Hidden: $hiddenCount', const Color(0xFFDC2626), isDark),
                    ],
                  ),
                ],
              ),
            ),
          ),

          Divider(height: 1, color: borderColor),

          // Reorderable Product List
          Expanded(
            child: _loadingDetail
                ? const Center(child: CircularProgressIndicator(color: Color(0xFF059669)))
                : _items.isEmpty
                    ? Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.layers_clear_outlined, size: 42, color: textSecondary),
                            const SizedBox(height: 8),
                            Text('No products placed in this location yet.',
                                style: GoogleFonts.plusJakartaSans(fontSize: 13.5, fontWeight: FontWeight.w700, color: textPrimary)),
                            const SizedBox(height: 10),
                            ElevatedButton.icon(
                              onPressed: _openAddProductsModal,
                              icon: const Icon(Icons.add_rounded, size: 16),
                              label: const Text('Add Products'),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFF059669),
                                foregroundColor: Colors.white,
                              ),
                            ),
                          ],
                        ),
                      )
                    : ReorderableListView.builder(
                        buildDefaultDragHandles: false,
                        padding: const EdgeInsets.all(12),
                        itemCount: _items.length,
                        onReorderItem: _onReorderItem,
                        itemBuilder: (context, index) {
                          final item = _items[index];
                          final matchesQuery = _itemQuery.isNotEmpty &&
                              ('${item.title} ${item.sku} ${item.productId} ${item.sellerName}')
                                  .toLowerCase()
                                  .contains(_itemQuery);
                          final isChecked = _selectedIds.contains(item.productId);

                          return Container(
                            key: ValueKey('merch_${_selectedKey}_${item.productId}'),
                            margin: const EdgeInsets.only(bottom: 8),
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                            decoration: BoxDecoration(
                              color: matchesQuery
                                  ? const Color(0xFF059669).withValues(alpha: 0.09)
                                  : (!item.visible
                                      ? (isDark ? const Color(0xFF1E293B).withValues(alpha: 0.6) : const Color(0xFFF8FAFC))
                                      : surfaceColor),
                              borderRadius: BorderRadius.circular(11),
                              border: Border.all(
                                color: matchesQuery
                                    ? const Color(0xFF059669)
                                    : (item.pinned
                                        ? const Color(0xFFF59E0B)
                                        : borderColor),
                                width: matchesQuery || item.pinned ? 1.4 : 1,
                              ),
                              boxShadow: isDark
                                  ? const []
                                  : const [
                                      BoxShadow(
                                        color: Color(0x050F172A),
                                        blurRadius: 6,
                                        offset: Offset(0, 2),
                                      ),
                                    ],
                            ),
                            child: Row(
                              children: [
                                if (item.pinned)
                                  const Tooltip(
                                    message: 'Pinned — unpin to reorder',
                                    child: Padding(
                                      padding: EdgeInsets.symmetric(horizontal: 4),
                                      child: Icon(Icons.lock_rounded, color: Color(0xFFD97706), size: 18),
                                    ),
                                  )
                                else
                                  ReorderableDragStartListener(
                                    index: index,
                                    child: MouseRegion(
                                      cursor: SystemMouseCursors.grab,
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(horizontal: 4),
                                        child: Icon(Icons.drag_indicator_rounded, color: textSecondary, size: 20),
                                      ),
                                    ),
                                  ),
                                Checkbox(
                                  value: isChecked,
                                  activeColor: const Color(0xFF059669),
                                  visualDensity: VisualDensity.compact,
                                  onChanged: (v) => setState(() {
                                    if (v == true) {
                                      _selectedIds.add(item.productId);
                                    } else {
                                      _selectedIds.remove(item.productId);
                                    }
                                  }),
                                ),
                                const SizedBox(width: 4),
                                Tooltip(
                                  message: item.pinned ? 'Pinned position' : 'Click to jump to position #',
                                  child: InkWell(
                                    onTap: item.pinned ? null : () => _openMoveToPositionDialog(index),
                                    borderRadius: BorderRadius.circular(8),
                                    child: Container(
                                      constraints: const BoxConstraints(minWidth: 40),
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                                      alignment: Alignment.center,
                                      decoration: BoxDecoration(
                                        color: item.pinned
                                            ? const Color(0xFFFEF3C7)
                                            : (index < 3
                                                ? const Color(0xFF059669).withValues(alpha: 0.14)
                                                : (isDark ? const Color(0xFF1E293B) : const Color(0xFFF1F5F9))),
                                        borderRadius: BorderRadius.circular(8),
                                        border: Border.all(
                                          color: item.pinned
                                              ? const Color(0xFFF59E0B).withValues(alpha: 0.4)
                                              : (index < 3
                                                  ? const Color(0xFF059669).withValues(alpha: 0.3)
                                                  : borderColor),
                                        ),
                                      ),
                                      child: Text(
                                        '#${index + 1}',
                                        style: GoogleFonts.jetBrainsMono(
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w800,
                                          color: item.pinned
                                              ? const Color(0xFFB45309)
                                              : (index < 3 ? const Color(0xFF059669) : textPrimary),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Container(
                                  width: 44,
                                  height: 44,
                                  padding: _isBrandOrderSurface ? const EdgeInsets.all(4) : EdgeInsets.zero,
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    borderRadius: BorderRadius.circular(9),
                                    border: Border.all(color: borderColor),
                                  ),
                                  child: AppProductImage(
                                    imageUrl: item.imageUrl,
                                    width: _isBrandOrderSurface ? 36 : 44,
                                    height: _isBrandOrderSurface ? 36 : 44,
                                    borderRadius: 7,
                                    fit: _isBrandOrderSurface ? BoxFit.contain : BoxFit.cover,
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Flexible(
                                            child: Text(
                                              item.title,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: GoogleFonts.plusJakartaSans(
                                                fontSize: 13.5,
                                                fontWeight: FontWeight.w700,
                                                color: item.visible ? textPrimary : textSecondary,
                                                decoration: item.visible ? null : TextDecoration.lineThrough,
                                              ),
                                            ),
                                          ),
                                          if (item.pinned) ...[
                                            const SizedBox(width: 8),
                                            _buildMiniStatPill('PINNED', const Color(0xFFD97706), isDark),
                                          ],
                                          if (!item.visible) ...[
                                            const SizedBox(width: 8),
                                            _buildMiniStatPill('HIDDEN', const Color(0xFFDC2626), isDark),
                                          ],
                                        ],
                                      ),
                                      const SizedBox(height: 4),
                                      Wrap(
                                        spacing: 6,
                                        runSpacing: 4,
                                        crossAxisAlignment: WrapCrossAlignment.center,
                                        children: [
                                          if (item.sku.trim().isNotEmpty)
                                            Container(
                                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                              decoration: BoxDecoration(
                                                color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF1F5F9),
                                                borderRadius: BorderRadius.circular(5),
                                              ),
                                              child: Text(
                                                item.sku,
                                                style: GoogleFonts.jetBrainsMono(
                                                  fontSize: 10.5,
                                                  fontWeight: FontWeight.w700,
                                                  color: textSecondary,
                                                ),
                                              ),
                                            ),
                                          if (_isBrandOrderSurface)
                                            Text(
                                              '${item.stock} active product${item.stock == 1 ? '' : 's'}',
                                              style: GoogleFonts.plusJakartaSans(
                                                fontSize: 11.5,
                                                fontWeight: FontWeight.w600,
                                                color: item.stock > 0 ? const Color(0xFF059669) : textSecondary,
                                              ),
                                            )
                                          else ...[
                                            Text(
                                              '₹${item.price.toStringAsFixed(0)}',
                                              style: GoogleFonts.plusJakartaSans(
                                                fontSize: 11.5,
                                                fontWeight: FontWeight.w700,
                                                color: textPrimary,
                                              ),
                                            ),
                                            Text(
                                              '• ${item.inStock ? 'Stock: ${item.stock}' : 'Out of Stock'}',
                                              style: GoogleFonts.plusJakartaSans(
                                                fontSize: 11.5,
                                                fontWeight: item.inStock ? FontWeight.w600 : FontWeight.w700,
                                                color: item.inStock ? textSecondary : const Color(0xFFDC2626),
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 8),
                                _buildRowActionBtn(
                                  icon: item.pinned ? Icons.push_pin_rounded : Icons.push_pin_outlined,
                                  tooltip: item.pinned ? 'Unpin' : 'Pin to Top',
                                  color: item.pinned ? const Color(0xFFD97706) : textSecondary,
                                  bgColor: item.pinned ? const Color(0xFFFEF3C7) : null,
                                  borderColor: borderColor,
                                  isDark: isDark,
                                  onTap: () => _togglePin(index),
                                ),
                                const SizedBox(width: 4),
                                _buildRowActionBtn(
                                  icon: Icons.arrow_upward_rounded,
                                  tooltip: item.pinned ? 'Pinned — unpin to move' : 'Move Up',
                                  color: textSecondary,
                                  borderColor: borderColor,
                                  isDark: isDark,
                                  onTap: (item.pinned || index <= _pinnedCount) ? null : () => _moveItem(index, -1),
                                ),
                                const SizedBox(width: 4),
                                _buildRowActionBtn(
                                  icon: Icons.arrow_downward_rounded,
                                  tooltip: item.pinned ? 'Pinned — unpin to move' : 'Move Down',
                                  color: textSecondary,
                                  borderColor: borderColor,
                                  isDark: isDark,
                                  onTap: (item.pinned || index == _items.length - 1) ? null : () => _moveItem(index, 1),
                                ),
                                const SizedBox(width: 4),
                                _buildRowActionBtn(
                                  icon: Icons.tag_rounded,
                                  tooltip: item.pinned ? 'Pinned — unpin to move' : 'Move to Position #',
                                  color: textSecondary,
                                  borderColor: borderColor,
                                  isDark: isDark,
                                  onTap: item.pinned ? null : () => _openMoveToPositionDialog(index),
                                ),
                                const SizedBox(width: 4),
                                _buildRowActionBtn(
                                  icon: item.visible ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                                  tooltip: item.visible ? 'Hide from this section' : 'Show in this section',
                                  color: item.visible ? textSecondary : const Color(0xFFDC2626),
                                  bgColor: item.visible ? null : const Color(0xFFFEE2E2),
                                  borderColor: borderColor,
                                  isDark: isDark,
                                  onTap: () => _toggleItemVisibility(index),
                                ),
                                if (!_isBrandOrderSurface) ...[
                                  const SizedBox(width: 4),
                                  _buildRowActionBtn(
                                    icon: Icons.layers_outlined,
                                    tooltip: 'View all placements of this product',
                                    color: textSecondary,
                                    borderColor: borderColor,
                                    isDark: isDark,
                                    onTap: () => _openPlacementsInspector(item),
                                  ),
                                  const SizedBox(width: 4),
                                  _buildRowActionBtn(
                                    icon: Icons.close_rounded,
                                    tooltip: 'Remove from this section',
                                    color: const Color(0xFFDC2626),
                                    borderColor: borderColor,
                                    isDark: isDark,
                                    onTap: () => _removeItem(index),
                                  ),
                                ],
                              ],
                            ),
                          );
                        },
                      ),
          ),
        ],
      ),
    );
  }

  Widget _buildMiniStatPill(String text, Color color, bool isDark) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: isDark ? 0.2 : 0.1),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.28)),
      ),
      child: Text(
        text,
        style: GoogleFonts.plusJakartaSans(
          fontSize: 10.5,
          fontWeight: FontWeight.w800,
          color: color,
        ),
      ),
    );
  }

  Widget _buildRowActionBtn({
    required IconData icon,
    required String tooltip,
    required Color color,
    Color? bgColor,
    required Color borderColor,
    required bool isDark,
    required VoidCallback? onTap,
  }) {
    final disabled = onTap == null;
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          width: 30,
          height: 30,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: bgColor ?? (isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC)),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: borderColor.withValues(alpha: disabled ? 0.4 : 0.9)),
          ),
          child: Icon(
            icon,
            size: 16,
            color: disabled ? color.withValues(alpha: 0.3) : color,
          ),
        ),
      ),
    );
  }
}
