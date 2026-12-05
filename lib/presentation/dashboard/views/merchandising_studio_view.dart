import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../core/models/merchandising.dart';
import '../../../core/models/product.dart';
import '../../../core/network/websocket_service.dart';
import '../../../data/services/merchandising_api_service.dart';
import '../../../logic/product/product_bloc.dart';
import '../widgets/app_product_image.dart';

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

  StreamSubscription<Map<String, dynamic>>? _wsSub;
  Timer? _searchDebounce;

  @override
  void initState() {
    super.initState();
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
    setState(() {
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
        if (e.toString().contains('409') || e.toString().toLowerCase().contains('conflict')) {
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
        if (e.toString().contains('409') || e.toString().toLowerCase().contains('conflict')) {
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
    final catalog = prodState.allCatalogProducts.isNotEmpty ? prodState.allCatalogProducts : prodState.products;
    final existingPos = <String, int>{};
    for (var i = 0; i < _items.length; i++) {
      existingPos[_items[i].productId] = i + 1;
    }
    final picked = <String>{};
    String query = '';

    final confirmed = await showDialog<List<Product>>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          final filtered = catalog.where((p) {
            if (p.isDeleted) return false;
            if (query.isEmpty) return true;
            final hay = '${p.title} ${p.sku} ${p.id} ${p.sellerName}'.toLowerCase();
            return hay.contains(query);
          }).take(80).toList();

          return Dialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            child: SizedBox(
              width: 640,
              height: 540,
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Add Products to ${_selectedSummary?.title ?? _selectedKey}',
                            style: GoogleFonts.plusJakartaSans(fontSize: 16, fontWeight: FontWeight.w800),
                          ),
                        ),
                        IconButton(onPressed: () => Navigator.pop(ctx), icon: const Icon(Icons.close_rounded)),
                      ],
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      autofocus: true,
                      onChanged: (v) => setModalState(() => query = v.trim().toLowerCase()),
                      decoration: InputDecoration(
                        hintText: 'Search by product name, SKU, product ID, or seller...',
                        prefixIcon: const Icon(Icons.search_rounded, size: 18),
                        isDense: true,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Expanded(
                      child: ListView.separated(
                        itemCount: filtered.length,
                        separatorBuilder: (_, _) => const Divider(height: 1),
                        itemBuilder: (_, idx) {
                          final p = filtered[idx];
                          final alreadyPos = existingPos[p.id];
                          final isPicked = picked.contains(p.id);
                          return ListTile(
                            dense: true,
                            leading: AppProductImage(imageUrl: p.thumbnailUrl, width: 38, height: 38, borderRadius: 6),
                            title: Text(p.title, maxLines: 1, overflow: TextOverflow.ellipsis,
                                style: GoogleFonts.plusJakartaSans(fontSize: 12.5, fontWeight: FontWeight.w700)),
                            subtitle: Text('${p.sku} • ₹${p.price.toStringAsFixed(0)} • Stock: ${p.stock}',
                                style: GoogleFonts.plusJakartaSans(fontSize: 11)),
                            trailing: alreadyPos != null
                                ? Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFF059669).withValues(alpha: 0.12),
                                      borderRadius: BorderRadius.circular(999),
                                    ),
                                    child: Text('Already #$alreadyPos',
                                        style: GoogleFonts.plusJakartaSans(
                                            fontSize: 11, fontWeight: FontWeight.w700, color: const Color(0xFF059669))),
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
                    const SizedBox(height: 12),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
                        const SizedBox(width: 8),
                        ElevatedButton.icon(
                          onPressed: picked.isEmpty
                              ? null
                              : () {
                                  final selected = catalog.where((p) => picked.contains(p.id)).toList();
                                  Navigator.pop(ctx, selected);
                                },
                          icon: const Icon(Icons.add_rounded, size: 16),
                          label: Text('Add ${picked.length} Product${picked.length == 1 ? '' : 's'}'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF059669),
                            foregroundColor: Colors.white,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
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

    return Padding(
      padding: EdgeInsets.fromLTRB(widget.isWide ? 20 : 8, 0, widget.isWide ? 20 : 8, 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (widget.isWide) ...[
            SizedBox(
              width: 300,
              child: _buildLocationSidebar(surfaceColor, borderColor, textPrimary, textSecondary),
            ),
            const SizedBox(width: 14),
          ],
          Expanded(
            child: _buildEditorPane(surfaceColor, borderColor, textPrimary, textSecondary, isDark),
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

  Widget _buildLocationSidebar(Color surfaceColor, Color borderColor, Color textPrimary, Color textSecondary) {
    bool matchesSearch(MerchandisingSurfaceSummary s) {
      if (_locationQuery.isEmpty) return true;
      return s.title.toLowerCase().contains(_locationQuery) ||
          s.groupLabel.toLowerCase().contains(_locationQuery) ||
          s.surfaceKey.toLowerCase().contains(_locationQuery);
    }

    // Group sub-collections under their parent collection ID, and sub-categories under their parent category ID
    final subCollectionsByParent = <String, List<MerchandisingSurfaceSummary>>{};
    final subCategoriesByParent = <String, List<MerchandisingSurfaceSummary>>{};
    final topLevelSurfaces = <MerchandisingSurfaceSummary>[];

    for (final s in _surfaces) {
      if (s.surfaceType == 'SUBCOLLECTION' && s.parentRefId != null && s.parentRefId!.isNotEmpty) {
        subCollectionsByParent.putIfAbsent(s.parentRefId!, () => []).add(s);
      } else if (s.surfaceType == 'SUBCATEGORY' && s.parentRefId != null && s.parentRefId!.isNotEmpty) {
        subCategoriesByParent.putIfAbsent(s.parentRefId!, () => []).add(s);
      } else {
        topLevelSurfaces.add(s);
      }
    }

    final grouped = <String, List<MerchandisingSurfaceSummary>>{};
    for (final s in topLevelSurfaces) {
      final children = s.surfaceType == 'COLLECTION'
          ? (subCollectionsByParent[s.refId ?? ''] ?? const <MerchandisingSurfaceSummary>[])
          : (s.surfaceType == 'CATEGORY'
              ? (subCategoriesByParent[s.refId ?? ''] ?? const <MerchandisingSurfaceSummary>[])
              : const <MerchandisingSurfaceSummary>[]);
      final selfMatches = matchesSearch(s);
      final anyChildMatches = children.any(matchesSearch);
      if (!selfMatches && !anyChildMatches) continue;
      grouped.putIfAbsent(s.groupLabel, () => []).add(s);
    }

    // Include any orphan sub-collections/sub-categories whose parent wasn't found
    final renderedKeys = topLevelSurfaces.map((e) => e.refId).whereType<String>().toSet();
    for (final s in _surfaces) {
      final isOrphanSub = (s.surfaceType == 'SUBCOLLECTION' || s.surfaceType == 'SUBCATEGORY') &&
          (s.parentRefId == null || !renderedKeys.contains(s.parentRefId));
      if (isOrphanSub && matchesSearch(s)) {
        grouped.putIfAbsent(s.groupLabel, () => []).add(s);
      }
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
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Website Locations',
                    style: GoogleFonts.plusJakartaSans(fontSize: 13.5, fontWeight: FontWeight.w800, color: textPrimary)),
                const SizedBox(height: 8),
                SizedBox(
                  height: 36,
                  child: TextField(
                    controller: _locationSearchCtrl,
                    style: GoogleFonts.plusJakartaSans(fontSize: 12, color: textPrimary),
                    decoration: InputDecoration(
                      hintText: 'Filter sections, categories, brands...',
                      hintStyle: GoogleFonts.plusJakartaSans(fontSize: 11.5, color: textSecondary),
                      prefixIcon: Icon(Icons.search_rounded, size: 16, color: textSecondary),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 10),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                  ),
                ),
              ],
            ),
          ),
          Divider(height: 1, color: borderColor),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.symmetric(vertical: 6),
              children: grouped.entries.map((entry) {
                return ExpansionTile(
                  initiallyExpanded: entry.key == 'Homepage Sections' ||
                      entry.key == 'Global & Search' ||
                      entry.key == 'Collections' ||
                      _locationQuery.isNotEmpty,
                  tilePadding: const EdgeInsets.symmetric(horizontal: 12),
                  title: Text(
                    '${entry.key} (${entry.value.length})',
                    style: GoogleFonts.plusJakartaSans(fontSize: 11.5, fontWeight: FontWeight.w800, color: textSecondary),
                  ),
                  children: entry.value.expand((s) {
                    final allChildren = s.surfaceType == 'COLLECTION'
                        ? (subCollectionsByParent[s.refId ?? ''] ?? const <MerchandisingSurfaceSummary>[])
                        : (s.surfaceType == 'CATEGORY'
                            ? (subCategoriesByParent[s.refId ?? ''] ?? const <MerchandisingSurfaceSummary>[])
                            : const <MerchandisingSurfaceSummary>[]);
                    final visibleChildren = _locationQuery.isEmpty
                        ? allChildren
                        : (matchesSearch(s) ? allChildren : allChildren.where(matchesSearch).toList());
                    final hasChildren = allChildren.isNotEmpty;
                    final isParentExpanded = _expandedParents.contains(s.surfaceKey) ||
                        (_locationQuery.isNotEmpty && visibleChildren.isNotEmpty) ||
                        visibleChildren.any((c) => c.surfaceKey == _selectedKey);
                    final isSelected = s.surfaceKey == _selectedKey;

                    final rows = <Widget>[
                      InkWell(
                        onTap: () => _selectSurface(s.surfaceKey),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                          color: isSelected ? const Color(0xFF059669).withValues(alpha: 0.12) : null,
                          child: Row(
                            children: [
                              _buildSurfaceThumb(s.imageUrl, size: 22),
                              Expanded(
                                child: Text(
                                  s.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: GoogleFonts.plusJakartaSans(
                                    fontSize: 12,
                                    fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
                                    color: isSelected ? const Color(0xFF059669) : textPrimary,
                                  ),
                                ),
                              ),
                              if (s.hasUnpublishedDraft)
                                Container(
                                  width: 7,
                                  height: 7,
                                  margin: const EdgeInsets.only(right: 6),
                                  decoration: const BoxDecoration(color: Color(0xFFF59E0B), shape: BoxShape.circle),
                                ),
                              if (!s.sectionEnabled)
                                const Padding(
                                  padding: EdgeInsets.only(right: 4),
                                  child: Icon(Icons.visibility_off_outlined, size: 13, color: Color(0xFFDC2626)),
                                ),
                              if (hasChildren)
                                InkWell(
                                  onTap: () => setState(() {
                                    if (isParentExpanded) {
                                      _expandedParents.remove(s.surfaceKey);
                                    } else {
                                      _expandedParents.add(s.surfaceKey);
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
                                          isParentExpanded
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

                    if (isParentExpanded && visibleChildren.isNotEmpty) {
                      for (final child in visibleChildren) {
                        final isChildSelected = child.surfaceKey == _selectedKey;
                        final shortName = child.title.contains('→')
                            ? child.title.split('→').last.trim()
                            : child.title;
                        rows.add(
                          InkWell(
                            onTap: () => _selectSurface(child.surfaceKey),
                            child: Container(
                              padding: const EdgeInsets.fromLTRB(28, 6, 14, 6),
                              color: isChildSelected ? const Color(0xFF059669).withValues(alpha: 0.12) : null,
                              child: Row(
                                children: [
                                  _buildSurfaceThumb(child.imageUrl, size: 20),
                                  Expanded(
                                    child: Text(
                                      shortName,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: GoogleFonts.plusJakartaSans(
                                        fontSize: 11.5,
                                        fontWeight: isChildSelected ? FontWeight.w800 : FontWeight.w500,
                                        color: isChildSelected ? const Color(0xFF059669) : textSecondary,
                                      ),
                                    ),
                                  ),
                                  if (child.hasUnpublishedDraft)
                                    Container(
                                      width: 6,
                                      height: 6,
                                      margin: const EdgeInsets.only(right: 6),
                                      decoration: const BoxDecoration(color: Color(0xFFF59E0B), shape: BoxShape.circle),
                                    ),
                                  if (!child.sectionEnabled)
                                    const Icon(Icons.visibility_off_outlined, size: 12, color: Color(0xFFDC2626)),
                                ],
                              ),
                            ),
                          ),
                        );
                      }
                    }

                    return rows;
                  }).toList(),
                );
              }).toList(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEditorPane(Color surfaceColor, Color borderColor, Color textPrimary, Color textSecondary, bool isDark) {
    final detail = _detail;
    final hasPendingDraft = _hasLocalEdits || (detail?.hasUnpublishedDraft ?? false);

    return Container(
      decoration: BoxDecoration(
        color: surfaceColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: borderColor),
      ),
      child: Column(
        children: [
          // Top Studio Action Header
          Padding(
            padding: const EdgeInsets.all(14),
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 10,
              runSpacing: 10,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (_selectedSummary != null && _selectedSummary!.imageUrl.trim().isNotEmpty)
                          _buildSurfaceThumb(_selectedSummary!.imageUrl, size: 28),
                        Text(
                          _selectedSummary?.title ?? _selectedKey ?? 'Select a Location',
                          style: GoogleFonts.plusJakartaSans(fontSize: 16, fontWeight: FontWeight.w800, color: textPrimary),
                        ),
                        const SizedBox(width: 8),
                        if (hasPendingDraft)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                            decoration: BoxDecoration(
                              color: const Color(0xFFFEF3C7),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text('Unsaved Draft',
                                style: GoogleFonts.plusJakartaSans(
                                    fontSize: 10.5, fontWeight: FontWeight.w800, color: const Color(0xFFB45309))),
                          ),
                      ],
                    ),
                    Text(
                      _isBrandOrderSurface
                          ? '${_items.length} brands • Published v${detail?.publishedVersion ?? 0} • Drag rows to reorder homepage brands'
                          : '${_items.length} products • Published v${detail?.publishedVersion ?? 0} • Drag rows to reorder independently',
                      style: GoogleFonts.plusJakartaSans(fontSize: 11.5, color: textSecondary),
                    ),
                  ],
                ),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (detail != null)
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(detail.sectionEnabled ? 'Section ON' : 'Section OFF',
                              style: GoogleFonts.plusJakartaSans(fontSize: 11.5, fontWeight: FontWeight.w700, color: textSecondary)),
                          Switch(
                            value: detail.sectionEnabled,
                            activeThumbColor: const Color(0xFF059669),
                            onChanged: _isSaving ? null : _toggleSectionEnabled,
                          ),
                        ],
                      ),
                    OutlinedButton.icon(
                      onPressed: _items.isEmpty ? null : _openPreviewModal,
                      icon: const Icon(Icons.visibility_outlined, size: 15),
                      label: const Text('Preview'),
                    ),
                    OutlinedButton.icon(
                      onPressed: _selectedKey == null ? null : _openHistoryModal,
                      icon: const Icon(Icons.history_rounded, size: 15),
                      label: const Text('History'),
                    ),
                    if (hasPendingDraft)
                      TextButton(
                        onPressed: _isSaving ? null : _discardDraft,
                        child: const Text('Discard', style: TextStyle(color: Color(0xFFDC2626))),
                      ),
                    OutlinedButton(
                      onPressed: (_isSaving || !_hasLocalEdits) ? null : _saveDraft,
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
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          // Mobile Location Picker
          if (!widget.isWide)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
              child: DropdownButtonFormField<String>(
                initialValue: _selectedKey,
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: 'Website Location',
                  isDense: true,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                ),
                items: _surfaces
                    .map((s) => DropdownMenuItem(value: s.surfaceKey, child: Text('${s.groupLabel}: ${s.title}', overflow: TextOverflow.ellipsis)))
                    .toList(),
                onChanged: (v) {
                  if (v != null) _selectSurface(v);
                },
              ),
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

          // Search + Bulk Controls Bar
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Wrap(
              spacing: 10,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                SizedBox(
                  width: 260,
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
                      contentPadding: const EdgeInsets.symmetric(horizontal: 10),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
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
                    ),
                  ),
                  OutlinedButton.icon(
                    onPressed: _items.isEmpty ? null : _pushOutOfStockToBottom,
                    icon: const Icon(Icons.low_priority_rounded, size: 15),
                    label: const Text('Push OOS to Bottom'),
                  ),
                ],
                if (_selectedIds.isNotEmpty) ...[
                  OutlinedButton.icon(
                    onPressed: _bulkMoveSelectedToTop,
                    icon: const Icon(Icons.vertical_align_top_rounded, size: 15),
                    label: Text('Move ${_selectedIds.length} to Top'),
                  ),
                  if (!_isBrandOrderSurface)
                    OutlinedButton.icon(
                      onPressed: _bulkRemoveSelected,
                      icon: const Icon(Icons.delete_outline_rounded, size: 15, color: Color(0xFFDC2626)),
                      label: Text('Remove ${_selectedIds.length}', style: const TextStyle(color: Color(0xFFDC2626))),
                    ),
                ],
              ],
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
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                            decoration: BoxDecoration(
                              color: matchesQuery
                                  ? const Color(0xFF059669).withValues(alpha: 0.1)
                                  : (!item.visible
                                      ? (isDark ? const Color(0xFF1E293B) : const Color(0xFFF8FAFC))
                                      : surfaceColor),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: matchesQuery
                                    ? const Color(0xFF059669)
                                    : (item.pinned ? const Color(0xFFF59E0B) : borderColor),
                                width: matchesQuery || item.pinned ? 1.4 : 1,
                              ),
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
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(horizontal: 4),
                                      child: Icon(Icons.drag_indicator_rounded, color: textSecondary, size: 20),
                                    ),
                                  ),
                                Checkbox(
                                  value: isChecked,
                                  activeColor: const Color(0xFF059669),
                                  onChanged: (v) => setState(() {
                                    if (v == true) {
                                      _selectedIds.add(item.productId);
                                    } else {
                                      _selectedIds.remove(item.productId);
                                    }
                                  }),
                                ),
                                InkWell(
                                  onTap: item.pinned ? null : () => _openMoveToPositionDialog(index),
                                  borderRadius: BorderRadius.circular(8),
                                  child: Container(
                                    width: 38,
                                    padding: const EdgeInsets.symmetric(vertical: 4),
                                    alignment: Alignment.center,
                                    decoration: BoxDecoration(
                                      color: item.pinned
                                          ? const Color(0xFFFEF3C7)
                                          : const Color(0xFF059669).withValues(alpha: 0.12),
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Text(
                                      '#${index + 1}',
                                      style: GoogleFonts.jetBrainsMono(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w800,
                                        color: item.pinned ? const Color(0xFFB45309) : const Color(0xFF059669),
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                AppProductImage(imageUrl: item.imageUrl, width: 42, height: 42, borderRadius: 8),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        item.title,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: GoogleFonts.plusJakartaSans(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w700,
                                          color: item.visible ? textPrimary : textSecondary,
                                          decoration: item.visible ? null : TextDecoration.lineThrough,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        _isBrandOrderSurface
                                            ? '${item.sku} • ${item.stock} active product${item.stock == 1 ? '' : 's'}'
                                            : '${item.sku} • ₹${item.price.toStringAsFixed(0)} • ${item.inStock ? 'Stock: ${item.stock}' : 'Out of Stock'}',
                                        style: GoogleFonts.plusJakartaSans(
                                          fontSize: 11,
                                          color: (_isBrandOrderSurface || item.inStock)
                                              ? textSecondary
                                              : const Color(0xFFDC2626),
                                          fontWeight: (_isBrandOrderSurface || item.inStock)
                                              ? FontWeight.w500
                                              : FontWeight.w700,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                IconButton(
                                  onPressed: () => _togglePin(index),
                                  tooltip: item.pinned ? 'Unpin' : 'Pin to Top',
                                  icon: Icon(
                                    item.pinned ? Icons.push_pin_rounded : Icons.push_pin_outlined,
                                    size: 17,
                                    color: item.pinned ? const Color(0xFFD97706) : textSecondary,
                                  ),
                                ),
                                IconButton(
                                  onPressed: (item.pinned || index <= _pinnedCount) ? null : () => _moveItem(index, -1),
                                  tooltip: item.pinned ? 'Pinned — unpin to move' : 'Move Up',
                                  icon: const Icon(Icons.arrow_upward_rounded, size: 17),
                                ),
                                IconButton(
                                  onPressed: (item.pinned || index == _items.length - 1) ? null : () => _moveItem(index, 1),
                                  tooltip: item.pinned ? 'Pinned — unpin to move' : 'Move Down',
                                  icon: const Icon(Icons.arrow_downward_rounded, size: 17),
                                ),
                                IconButton(
                                  onPressed: item.pinned ? null : () => _openMoveToPositionDialog(index),
                                  tooltip: item.pinned ? 'Pinned — unpin to move' : 'Move to Position #',
                                  icon: const Icon(Icons.tag_rounded, size: 17),
                                ),
                                IconButton(
                                  onPressed: () => _toggleItemVisibility(index),
                                  tooltip: item.visible ? 'Hide from this section' : 'Show in this section',
                                  icon: Icon(
                                    item.visible ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                                    size: 17,
                                    color: item.visible ? textSecondary : const Color(0xFFDC2626),
                                  ),
                                ),
                                if (!_isBrandOrderSurface) ...[
                                  IconButton(
                                    onPressed: () => _openPlacementsInspector(item),
                                    tooltip: 'View all placements of this product',
                                    icon: Icon(Icons.layers_outlined, size: 17, color: textSecondary),
                                  ),
                                  IconButton(
                                    onPressed: () => _removeItem(index),
                                    tooltip: 'Remove from this section',
                                    icon: const Icon(Icons.close_rounded, size: 17, color: Color(0xFFDC2626)),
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
}
