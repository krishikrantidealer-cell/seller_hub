import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../core/constants/api_endpoints.dart';
import '../../../core/models/collection.dart';
import '../../../core/models/product.dart';
import '../../../logic/collection/collection_bloc.dart';
import '../../../logic/collection/collection_event.dart';
import '../../../logic/collection/collection_state.dart';
import '../../../logic/order/order_bloc.dart';
import '../widgets/app_product_image.dart';
import '../widgets/create_collection_dialog.dart';
import '../widgets/edit_collection_dialog.dart';
import '../widgets/add_sub_collection_dialog.dart';
import 'assign_products_view.dart';
import '../../../logic/product/product_bloc.dart';
import '../../../logic/product/product_event.dart';
import '../../../logic/product/product_state.dart';

class CollectionsView extends StatefulWidget {
  final bool isWide;

  const CollectionsView({
    super.key,
    required this.isWide,
  });

  @override
  State<CollectionsView> createState() => _CollectionsViewState();
}

class _CollectionsViewState extends State<CollectionsView> {
  final TextEditingController _searchController = TextEditingController();
  final Set<String> _expandedCollectionIds = {};
  final Set<String> _selectedCollectionIds = {};
  final Map<String, Set<String>> _selectedSubCollectionIds = {};
  String _searchQuery = '';
  bool _isCreatingCollection = false;
  CollectionItem? _editingCollection;

  @override
  void initState() {
    super.initState();
    _searchController.addListener(() {
      setState(() {
        _searchQuery = _searchController.text.trim().toLowerCase();
      });
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _toggleCollectionSelection(String id) {
    setState(() {
      if (_selectedCollectionIds.contains(id)) {
        _selectedCollectionIds.remove(id);
      } else {
        _selectedCollectionIds.add(id);
      }
    });
  }

  void _selectAllCollections(List<CollectionItem> items) {
    final allIds = items.map((c) => c.id).toSet();
    setState(() {
      if (_selectedCollectionIds.containsAll(allIds) && allIds.isNotEmpty) {
        _selectedCollectionIds.removeAll(allIds);
      } else {
        _selectedCollectionIds.addAll(allIds);
      }
    });
  }

  void _clearCollectionSelection() {
    setState(() {
      _selectedCollectionIds.clear();
    });
  }

  void _toggleSubCollectionSelection(String collectionId, String subCollectionId) {
    setState(() {
      final set = _selectedSubCollectionIds.putIfAbsent(collectionId, () => <String>{});
      if (set.contains(subCollectionId)) {
        set.remove(subCollectionId);
      } else {
        set.add(subCollectionId);
      }
    });
  }

  void _selectAllSubCollections(String collectionId, List<SubCollectionItem> subs) {
    final subIds = subs.map((s) => s.id).toSet();
    setState(() {
      final set = _selectedSubCollectionIds.putIfAbsent(collectionId, () => <String>{});
      if (set.containsAll(subIds) && subIds.isNotEmpty) {
        set.removeAll(subIds);
      } else {
        set.addAll(subIds);
      }
    });
  }

  void _clearSubCollectionSelection(String collectionId) {
    setState(() {
      _selectedSubCollectionIds[collectionId]?.clear();
    });
  }

  void _confirmBulkDeleteCollections(BuildContext context) {
    if (_selectedCollectionIds.isEmpty) return;
    final count = _selectedCollectionIds.length;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final surfaceColor = isDark ? const Color(0xFF161E2E) : Colors.white;

    showDialog(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        backgroundColor: surfaceColor,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: const Color(0xFFDC2626).withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Icon(Icons.delete_sweep_rounded, color: Color(0xFFDC2626), size: 22),
            ),
            const SizedBox(width: 12),
            Text(
              'Delete $count Collections',
              style: GoogleFonts.plusJakartaSans(
                fontWeight: FontWeight.w800,
                fontSize: 18,
                color: isDark ? Colors.white : const Color(0xFF0F172A),
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Are you sure you want to permanently delete $count selected collections?',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: isDark ? const Color(0xFFE2E8F0) : const Color(0xFF1E293B),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'All selected collections and their nested sub-collections will be permanently removed from the database. Any catalog products assigned to these collections will be unassigned. This operation cannot be undone.',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 12.5,
                color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
              ),
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: const Color(0xFFDC2626).withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: const Color(0xFFDC2626).withValues(alpha: 0.2)),
              ),
              child: Text(
                'DELETE /api/v1/admin/collections ($count items)',
                style: GoogleFonts.jetBrainsMono(
                  fontSize: 11,
                  color: const Color(0xFFDC2626),
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(),
            child: Text(
              'Cancel',
              style: GoogleFonts.plusJakartaSans(
                fontWeight: FontWeight.w700,
                color: const Color(0xFF64748B),
              ),
            ),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFDC2626),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            ),
            onPressed: () {
              final toDelete = _selectedCollectionIds.toList();
              Navigator.of(dialogCtx).pop();
              _clearCollectionSelection();
              context.read<CollectionBloc>().add(BulkDeleteCollections(toDelete));
            },
            child: Text(
              'Delete $count Permanently',
              style: GoogleFonts.plusJakartaSans(
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _confirmBulkDeleteSubCollections(BuildContext context, CollectionItem collection) {
    final selectedSubs = _selectedSubCollectionIds[collection.id];
    if (selectedSubs == null || selectedSubs.isEmpty) return;
    final count = selectedSubs.length;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final surfaceColor = isDark ? const Color(0xFF161E2E) : Colors.white;

    showDialog(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        backgroundColor: surfaceColor,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: const Color(0xFFEF4444).withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Icon(Icons.delete_sweep_rounded, color: Color(0xFFEF4444), size: 22),
            ),
            const SizedBox(width: 12),
            Text(
              'Delete $count Sub-Collections',
              style: GoogleFonts.plusJakartaSans(
                fontWeight: FontWeight.w800,
                fontSize: 18,
                color: isDark ? Colors.white : const Color(0xFF0F172A),
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Are you sure you want to permanently delete $count selected sub-collections from "${collection.name}"?',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: isDark ? const Color(0xFFE2E8F0) : const Color(0xFF1E293B),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'These sub-collections will be permanently removed, and any assigned products will have these sub-collection tags detached.',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 12.5,
                color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
              ),
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: const Color(0xFFEF4444).withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: const Color(0xFFEF4444).withValues(alpha: 0.2)),
              ),
              child: Text(
                'DELETE /api/v1/admin/collections/${collection.id}/subcollections ($count items)',
                style: GoogleFonts.jetBrainsMono(
                  fontSize: 11,
                  color: const Color(0xFFEF4444),
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(),
            child: Text(
              'Cancel',
              style: GoogleFonts.plusJakartaSans(
                fontWeight: FontWeight.w700,
                color: const Color(0xFF64748B),
              ),
            ),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFEF4444),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            ),
            onPressed: () {
              final toDelete = selectedSubs.toList();
              Navigator.of(dialogCtx).pop();
              _clearSubCollectionSelection(collection.id);
              context.read<CollectionBloc>().add(BulkDeleteSubCollections(
                    collectionId: collection.id,
                    subCollectionIds: toDelete,
                  ));
            },
            child: Text(
              'Delete $count',
              style: GoogleFonts.plusJakartaSans(
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _toggleExpanded(String id) {
    setState(() {
      if (_expandedCollectionIds.contains(id)) {
        _expandedCollectionIds.remove(id);
      } else {
        _expandedCollectionIds.add(id);
      }
    });
  }

  void _openCreateCollectionDialog(BuildContext context) {
    setState(() {
      _isCreatingCollection = true;
      _editingCollection = null;
    });
  }

  void _openEditCollectionDialog(BuildContext context, CollectionItem item) {
    setState(() {
      _editingCollection = item;
      _isCreatingCollection = false;
    });
  }

  void _openReorderSubCollectionsDialog(BuildContext context, CollectionItem item) {
    final subs = List<SubCollectionItem>.from(item.subCollections);
    if (subs.length < 2) return;
    bool saving = false;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) => AlertDialog(
          title: Text('Arrange Sub-Collections — ${item.name}'),
          content: SizedBox(
            width: 480,
            height: 440,
            child: ReorderableListView.builder(
              buildDefaultDragHandles: false,
              itemCount: subs.length,
              onReorderItem: (oldIdx, newIdx) {
                if (saving || oldIdx == newIdx) return;
                setDlgState(() {
                  final moved = subs.removeAt(oldIdx);
                  subs.insert(newIdx, moved);
                });
              },
              itemBuilder: (_, index) {
                final sub = subs[index];
                return ListTile(
                  key: ValueKey(sub.id),
                  leading: ReorderableDragStartListener(
                    index: index,
                    child: const Icon(Icons.drag_indicator_rounded),
                  ),
                  title: Text('#${index + 1}  ${sub.name}', style: const TextStyle(fontWeight: FontWeight.w600)),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: 'Move Up',
                        onPressed: (saving || index == 0)
                            ? null
                            : () => setDlgState(() {
                                  final m = subs.removeAt(index);
                                  subs.insert(index - 1, m);
                                }),
                        icon: const Icon(Icons.arrow_upward_rounded, size: 18),
                      ),
                      IconButton(
                        tooltip: 'Move Down',
                        onPressed: (saving || index == subs.length - 1)
                            ? null
                            : () => setDlgState(() {
                                  final m = subs.removeAt(index);
                                  subs.insert(index + 1, m);
                                }),
                        icon: const Icon(Icons.arrow_downward_rounded, size: 18),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
          actions: [
            TextButton(onPressed: saving ? null : () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: saving
                  ? null
                  : () async {
                      setDlgState(() => saving = true);
                      try {
                        final api = context.read<OrderBloc>().apiClient;
                        await api.put(
                          ApiEndpoints.adminSubCollectionsReorder(item.id),
                          body: {'orderedIds': subs.map((s) => s.id).toList()},
                          requiresAuth: true,
                        );
                        if (!ctx.mounted) return;
                        context.read<CollectionBloc>().add(const FetchCollections());
                        Navigator.pop(ctx);
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('Sub-collections reordered & synced live!'),
                            backgroundColor: Color(0xFF059669),
                          ),
                        );
                      } catch (e) {
                        setDlgState(() => saving = false);
                        if (ctx.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text('Failed to reorder: $e'), backgroundColor: const Color(0xFFDC2626)),
                          );
                        }
                      }
                    },
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF059669), foregroundColor: Colors.white),
              child: Text(saving ? 'Saving...' : 'Save Order Live'),
            ),
          ],
        ),
      ),
    );
  }

  void _openAddSubCollectionDialog(BuildContext context, CollectionItem item) {
    showDialog(
      context: context,
      builder: (ctx) => AddSubCollectionDialog(collection: item),
    );
  }

  void _openAssignProductsDialog(BuildContext context, CollectionItem item) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (ctx) => AssignProductsView(collection: item),
      ),
    );
  }

  Future<void> _pickAndUploadCollectionImage(BuildContext context, CollectionItem item) async {
    final bloc = context.read<CollectionBloc>();
    final messenger = ScaffoldMessenger.of(context);
    try {
      final files = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['png', 'jpg', 'jpeg', 'webp'],
      );
      if (files.isNotEmpty) {
        final file = files.first;
        final bytes = await file.readAsBytes();
        if (bytes.isNotEmpty) {
          bloc.add(
            UploadCollectionItemImage(
              collectionId: item.id,
              fileBytes: bytes,
              fileName: file.name,
            ),
          );
          messenger.showSnackBar(
            SnackBar(
              content: Text('Uploading image for "${item.name}"...'),
              duration: const Duration(seconds: 2),
              backgroundColor: const Color(0xFF059669),
            ),
          );
        }
      }
    } catch (e) {
      debugPrint('Collection image pick error: $e');
    }
  }

  Future<void> _pickAndUploadSubCollectionImage(
    BuildContext context,
    CollectionItem parentItem,
    SubCollectionItem sub,
  ) async {
    final bloc = context.read<CollectionBloc>();
    final messenger = ScaffoldMessenger.of(context);
    try {
      final files = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['png', 'jpg', 'jpeg', 'webp'],
      );
      if (files.isNotEmpty) {
        final file = files.first;
        final bytes = await file.readAsBytes();
        if (bytes.isNotEmpty) {
          bloc.add(
            UploadSubCollectionItemImage(
              collectionId: parentItem.id,
              subCollectionId: sub.id,
              fileBytes: bytes,
              fileName: file.name,
            ),
          );
          messenger.showSnackBar(
            SnackBar(
              content: Text('Uploading image for "${sub.name}"...'),
              duration: const Duration(seconds: 2),
              backgroundColor: const Color(0xFF7C3AED),
            ),
          );
        }
      }
    } catch (e) {
      debugPrint('Sub-collection image pick error: $e');
    }
  }

  void _confirmDeleteCollection(BuildContext context, CollectionItem item) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final surfaceColor = isDark ? const Color(0xFF161E2E) : Colors.white;

    showDialog(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        backgroundColor: surfaceColor,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: const Color(0xFFDC2626).withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Icon(Icons.delete_forever_rounded, color: Color(0xFFDC2626), size: 22),
            ),
            const SizedBox(width: 12),
            Text(
              'Delete Collection',
              style: GoogleFonts.plusJakartaSans(
                fontWeight: FontWeight.w800,
                fontSize: 18,
                color: isDark ? Colors.white : const Color(0xFF0F172A),
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Are you sure you want to permanently delete "${item.name}"?',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: isDark ? const Color(0xFFE2E8F0) : const Color(0xFF1E293B),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'This collection and all its sub-collections will be permanently deleted from the database. All assigned products will have this collection detached. This action cannot be undone.',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 12.5,
                color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
              ),
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: const Color(0xFFDC2626).withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: const Color(0xFFDC2626).withValues(alpha: 0.2)),
              ),
              child: Text(
                'DELETE /api/v1/admin/collections/${item.id}',
                style: GoogleFonts.jetBrainsMono(
                  fontSize: 11,
                  color: const Color(0xFFDC2626),
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(),
            child: Text(
              'Cancel',
              style: GoogleFonts.plusJakartaSans(
                fontWeight: FontWeight.w700,
                color: const Color(0xFF64748B),
              ),
            ),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFDC2626),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            ),
            onPressed: () {
              Navigator.of(dialogCtx).pop();
              context.read<CollectionBloc>().add(DeleteCollectionPermanently(item.id));
            },
            child: Text(
              'Delete',
              style: GoogleFonts.plusJakartaSans(
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _confirmDeleteSubCollection(BuildContext context, CollectionItem collection, SubCollectionItem sub) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final surfaceColor = isDark ? const Color(0xFF161E2E) : Colors.white;

    showDialog(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        backgroundColor: surfaceColor,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: const Color(0xFFEF4444).withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Icon(Icons.delete_outline_rounded, color: Color(0xFFEF4444), size: 22),
            ),
            const SizedBox(width: 12),
            Text(
              'Delete Sub-Collection',
              style: GoogleFonts.plusJakartaSans(
                fontWeight: FontWeight.w800,
                fontSize: 18,
                color: isDark ? Colors.white : const Color(0xFF0F172A),
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Are you sure you want to delete sub-collection "${sub.name}" from "${collection.name}"?',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: isDark ? const Color(0xFFE2E8F0) : const Color(0xFF1E293B),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'This sub-collection will be removed, and all products tagged with it will have their sub-collection assignment removed.',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 12.5,
                color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
              ),
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: const Color(0xFFEF4444).withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: const Color(0xFFEF4444).withValues(alpha: 0.2)),
              ),
              child: Text(
                'DELETE /api/v1/admin/collections/${collection.id}/subcollections/${sub.id}',
                style: GoogleFonts.jetBrainsMono(
                  fontSize: 11,
                  color: const Color(0xFFEF4444),
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(),
            child: Text(
              'Cancel',
              style: GoogleFonts.plusJakartaSans(
                fontWeight: FontWeight.w700,
                color: const Color(0xFF64748B),
              ),
            ),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFEF4444),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            ),
            onPressed: () {
              Navigator.of(dialogCtx).pop();
              context.read<CollectionBloc>().add(DeleteSubCollection(
                collectionId: collection.id,
                subCollectionId: sub.id,
              ));
            },
            child: Text(
              'Delete',
              style: GoogleFonts.plusJakartaSans(
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ],
      ),
    );
  }

  IconData _getCollectionIcon(String name, String slug) {
    final lower = (name + slug).toLowerCase();
    if (lower.contains('crop')) return Icons.eco_rounded;
    if (lower.contains('pest') || lower.contains('disease')) return Icons.pest_control_rounded;
    if (lower.contains('best') || lower.contains('seller')) return Icons.star_rounded;
    if (lower.contains('new') || lower.contains('arrival')) return Icons.auto_awesome_rounded;
    if (lower.contains('offer') || lower.contains('deal')) return Icons.local_offer_rounded;
    return Icons.folder_special_rounded;
  }

  Color _getCollectionColor(String name, String slug) {
    final lower = (name + slug).toLowerCase();
    if (lower.contains('crop')) return const Color(0xFF10B981);
    if (lower.contains('pest') || lower.contains('disease')) return const Color(0xFFEF4444);
    if (lower.contains('best') || lower.contains('seller')) return const Color(0xFFF59E0B);
    if (lower.contains('new') || lower.contains('arrival')) return const Color(0xFF8B5CF6);
    return const Color(0xFF0284C7);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final surfaceColor = isDark ? const Color(0xFF161E2E) : Colors.white;
    final borderColor = isDark ? const Color(0xFF1F2937) : const Color(0xFFE2E8F0);
    final cardBgColor = isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC);

    return MultiBlocListener(
      listeners: [
        BlocListener<CollectionBloc, CollectionState>(
          listenWhen: (prev, curr) =>
              prev.deactivatedCollection != curr.deactivatedCollection &&
              curr.deactivatedCollection != null,
          listener: (context, state) {
            final deactivated = state.deactivatedCollection!;
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  'Collection "${deactivated.name}" deactivated successfully.',
                  style: GoogleFonts.plusJakartaSans(
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
                backgroundColor: const Color(0xFFEF4444),
                behavior: SnackBarBehavior.floating,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                margin: const EdgeInsets.all(20),
              ),
            );
          },
        ),
        BlocListener<CollectionBloc, CollectionState>(
          listenWhen: (prev, curr) =>
              prev.deactivateError != curr.deactivateError &&
              curr.deactivateError != null,
          listener: (context, state) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  'Failed to deactivate collection: ${state.deactivateError}',
                  style: GoogleFonts.plusJakartaSans(
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
                backgroundColor: const Color(0xFFEF4444),
                behavior: SnackBarBehavior.floating,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                margin: const EdgeInsets.all(20),
              ),
            );
          },
        ),
      ],
      child: BlocBuilder<ProductBloc, ProductState>(
        builder: (context, prodState) {
          if (_isCreatingCollection) {
            return CreateCollectionDialog(
              onClose: () => setState(() => _isCreatingCollection = false),
            );
          }
          if (_editingCollection != null) {
            return EditCollectionDialog(
              collection: _editingCollection!,
              onClose: () => setState(() => _editingCollection = null),
            );
          }

          return BlocBuilder<CollectionBloc, CollectionState>(
            builder: (context, state) {
              final allItems = state.collections;
              final filteredItems = allItems.where((c) {
                if (_searchQuery.isEmpty) return true;
                final matchName = c.name.toLowerCase().contains(_searchQuery);
                final matchSlug = c.slug.toLowerCase().contains(_searchQuery);
                final matchDesc = c.description.toLowerCase().contains(_searchQuery);
                final matchSubs = c.subCollections.any((s) =>
                    s.name.toLowerCase().contains(_searchQuery) ||
                    s.slug.toLowerCase().contains(_searchQuery));
                return matchName || matchSlug || matchDesc || matchSubs;
              }).toList();

              final allProds = prodState.allCatalogProducts.isNotEmpty
                  ? prodState.allCatalogProducts
                  : prodState.products;
              final productsByCollection = <String, List<Product>>{};
              for (final p in allProds) {
                for (final cid in p.assignedCollections) {
                  (productsByCollection[cid] ??= <Product>[]).add(p);
                }
              }

              final subNameStyle = GoogleFonts.plusJakartaSans(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: isDark ? Colors.white : const Color(0xFF0F172A),
              );
              final subMetaActiveStyle = GoogleFonts.plusJakartaSans(
                fontSize: 10,
                fontWeight: FontWeight.w600,
                color: const Color(0xFF059669),
              );
              final subMetaMutedStyle = GoogleFonts.plusJakartaSans(
                fontSize: 10,
                fontWeight: FontWeight.w600,
                color: isDark ? const Color(0xFF64748B) : const Color(0xFF94A3B8),
              );

              return CustomScrollView(
                key: const PageStorageKey('catalog_collections_scroll'),
                physics: const ClampingScrollPhysics(),
                slivers: [
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(20, 16, 20, 14),
                    sliver: SliverToBoxAdapter(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // 1. Sleek Compact Header
                          _buildHeader(context, state, isDark, borderColor, filteredItems),
                          const SizedBox(height: 14),
                          // 2. Compact Overview Metrics Row
                          _buildMetricsRow(state, prodState, isDark, surfaceColor, borderColor),
                          const SizedBox(height: 14),
                          // 3. Compact Search Bar
                          _buildSearchBar(isDark, surfaceColor, borderColor),
                          if (_selectedCollectionIds.isNotEmpty) ...[
                            const SizedBox(height: 14),
                            _buildCollectionBulkActionBar(context, isDark, borderColor),
                          ],
                        ],
                      ),
                    ),
                  ),
                  if (state.status == CollectionStatus.loading && allItems.isEmpty)
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                      sliver: SliverToBoxAdapter(child: _buildLoadingState(isDark)),
                    )
                  else if (state.status == CollectionStatus.error && allItems.isEmpty)
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                      sliver: SliverToBoxAdapter(
                        child: _buildErrorState(
                          context,
                          state.errorMessage ?? 'Failed to load collections',
                          isDark,
                          surfaceColor,
                          borderColor,
                        ),
                      ),
                    )
                  else if (filteredItems.isEmpty)
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                      sliver: SliverToBoxAdapter(
                        child: _buildEmptyState(isDark, surfaceColor, borderColor),
                      ),
                    )
                  else
                    for (var i = 0; i < filteredItems.length; i++)
                      SliverPadding(
                        padding: EdgeInsets.fromLTRB(
                          20,
                          0,
                          20,
                          i == filteredItems.length - 1 ? 24 : 10,
                        ),
                        sliver: _buildCollectionSliver(
                          filteredItems[i],
                          productsByCollection,
                          _expandedCollectionIds.contains(filteredItems[i].id) ||
                              (_searchQuery.isNotEmpty &&
                                  filteredItems[i].subCollections.isNotEmpty),
                          isDark,
                          surfaceColor,
                          borderColor,
                          cardBgColor,
                          subNameStyle,
                          subMetaActiveStyle,
                          subMetaMutedStyle,
                        ),
                      ),
                ],
              );
            },
          );
        },
      ),
    );
  }

  Widget _buildCollectionBulkActionBar(BuildContext context, bool isDark, Color borderColor) {
    final count = _selectedCollectionIds.length;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFFDC2626).withValues(alpha: isDark ? 0.15 : 0.08),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFDC2626).withValues(alpha: 0.3)),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: const Color(0xFFDC2626).withValues(alpha: 0.15),
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.check_box_rounded, color: Color(0xFFDC2626), size: 18),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              '$count ${count == 1 ? 'collection' : 'collections'} selected',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: isDark ? const Color(0xFFFCA5A5) : const Color(0xFFB91C1C),
              ),
            ),
          ),
          TextButton(
            onPressed: _clearCollectionSelection,
            child: Text(
              'Clear Selection',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: isDark ? const Color(0xFFCBD5E1) : const Color(0xFF64748B),
              ),
            ),
          ),
          const SizedBox(width: 8),
          FilledButton.icon(
            onPressed: () => _confirmBulkDeleteCollections(context),
            icon: const Icon(Icons.delete_forever_rounded, size: 16),
            label: Text('Delete Selected ($count)'),
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFDC2626),
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
              textStyle: GoogleFonts.plusJakartaSans(
                fontSize: 12,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeader(BuildContext context, CollectionState state, bool isDark, Color borderColor, List<CollectionItem> filteredItems) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFF059669), Color(0xFF10B981)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(10),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFF059669).withValues(alpha: 0.25),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: const Icon(
                  Icons.collections_bookmark_rounded,
                  color: Colors.white,
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Storefront Collections & Taxonomy',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: isDark ? Colors.white : const Color(0xFF0F172A),
                        letterSpacing: -0.3,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      'Organize products into store shelves so buyers find them easily.',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 12,
                        color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 12),
        Wrap(
          spacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            OutlinedButton.icon(
              onPressed: () => _selectAllCollections(filteredItems),
              icon: Icon(
                _selectedCollectionIds.isNotEmpty ? Icons.deselect_rounded : Icons.select_all_rounded,
                size: 16,
              ),
              label: Text(
                _selectedCollectionIds.isNotEmpty ? 'Deselect All' : 'Select All',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
              style: OutlinedButton.styleFrom(
                foregroundColor: const Color(0xFF059669),
                side: BorderSide(color: borderColor),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                minimumSize: const Size(0, 36),
              ),
            ),
            OutlinedButton.icon(
              onPressed: () {
                context.read<CollectionBloc>().add(const FetchCollections(isRefresh: true));
                context.read<ProductBloc>().add(const FetchAllCatalogProducts());
              },
              icon: const Icon(Icons.sync_rounded, size: 16),
              label: Text(
                'Sync Collections',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
              style: OutlinedButton.styleFrom(
                foregroundColor: const Color(0xFF059669),
                side: BorderSide(color: borderColor),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                minimumSize: const Size(0, 36),
              ),
            ),
            ElevatedButton.icon(
              onPressed: () => _openCreateCollectionDialog(context),
              icon: const Icon(Icons.add_rounded, size: 17),
              label: Text(
                'Create Collection',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF059669),
                foregroundColor: Colors.white,
                elevation: 0,
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                minimumSize: const Size(0, 36),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildMetricsRow(CollectionState state, ProductState prodState, bool isDark, Color surfaceColor, Color borderColor) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isCompact = constraints.maxWidth < 640;
        final count = state.totalCollections;
        final subCount = state.totalSubCollections;
        final activeCount = state.activeCollectionsCount;
        final allProds = prodState.allCatalogProducts.isNotEmpty
            ? prodState.allCatalogProducts
            : prodState.products;
        final totalAssignedCount = allProds.where((p) => p.assignedCollections.isNotEmpty).length;
        final mappedProducts = prodState.isBackgroundSyncing
            ? (totalAssignedCount > state.totalMappedProducts ? totalAssignedCount : state.totalMappedProducts)
            : (totalAssignedCount > 0 ? totalAssignedCount : state.totalMappedProducts);

        final items = [
          _buildCompactMetricItem(
            title: 'Total Collections',
            value: '$count',
            icon: Icons.folder_rounded,
            color: const Color(0xFF2563EB),
            isDark: isDark,
            surfaceColor: surfaceColor,
            borderColor: borderColor,
          ),
          _buildCompactMetricItem(
            title: 'Sub-Collections',
            value: '$subCount',
            icon: Icons.account_tree_rounded,
            color: const Color(0xFF7C3AED),
            isDark: isDark,
            surfaceColor: surfaceColor,
            borderColor: borderColor,
          ),
          _buildCompactMetricItem(
            title: 'Live Published',
            value: '$activeCount',
            icon: Icons.check_circle_rounded,
            color: const Color(0xFF059669),
            isDark: isDark,
            surfaceColor: surfaceColor,
            borderColor: borderColor,
          ),
          _buildCompactMetricItem(
            title: 'Mapped Products',
            value: '$mappedProducts',
            icon: Icons.inventory_2_rounded,
            color: const Color(0xFFD97706),
            isDark: isDark,
            surfaceColor: surfaceColor,
            borderColor: borderColor,
          ),
        ];

        if (isCompact) {
          return GridView.count(
            crossAxisCount: 2,
            crossAxisSpacing: 8,
            mainAxisSpacing: 8,
            childAspectRatio: 3.2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            children: items,
          );
        }

        return Row(
          children: items
              .map((it) => Expanded(child: Padding(padding: const EdgeInsets.only(right: 8), child: it)))
              .toList(),
        );
      },
    );
  }

  Widget _buildCompactMetricItem({
    required String title,
    required String value,
    required IconData icon,
    required Color color,
    required bool isDark,
    required Color surfaceColor,
    required Color borderColor,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: surfaceColor,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: borderColor),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Icon(icon, color: color, size: 16),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  value,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: isDark ? Colors.white : const Color(0xFF0F172A),
                    height: 1.1,
                  ),
                ),
                Text(
                  title,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSearchBar(bool isDark, Color surfaceColor, Color borderColor) {
    return SizedBox(
      height: 40,
      child: TextField(
        controller: _searchController,
        style: GoogleFonts.plusJakartaSans(
          fontSize: 12.5,
          fontWeight: FontWeight.w600,
          color: isDark ? Colors.white : const Color(0xFF0F172A),
        ),
        decoration: InputDecoration(
          hintText: 'Search collections by title, slug, or child categories (e.g. Rice, Pest)...',
          hintStyle: GoogleFonts.plusJakartaSans(
            fontSize: 12,
            fontWeight: FontWeight.w400,
            color: isDark ? const Color(0xFF64748B) : const Color(0xFF94A3B8),
          ),
          prefixIcon: Icon(
            Icons.search_rounded,
            size: 17,
            color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
          ),
          suffixIcon: _searchQuery.isNotEmpty
              ? IconButton(
                  icon: const Icon(Icons.close_rounded, size: 16),
                  tooltip: 'Clear search',
                  color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                  onPressed: () {
                    _searchController.clear();
                    setState(() {
                      _searchQuery = '';
                    });
                  },
                )
              : null,
          filled: true,
          fillColor: surfaceColor,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(8),
            borderSide: BorderSide(color: borderColor),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(8),
            borderSide: BorderSide(color: borderColor),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(8),
            borderSide: const BorderSide(color: Color(0xFF059669), width: 1.4),
          ),
          contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        ),
      ),
    );
  }

  Widget _buildCollectionSliver(
    CollectionItem item,
    Map<String, List<Product>> productsByCollection,
    bool isExpanded,
    bool isDark,
    Color surfaceColor,
    Color borderColor,
    Color cardBgColor,
    TextStyle subNameStyle,
    TextStyle subMetaActiveStyle,
    TextStyle subMetaMutedStyle,
  ) {
    final hasSubs = item.subCollections.isNotEmpty;
    final assignedProductsMap = <String, Product>{};
    for (final p in productsByCollection[item.id] ?? const <Product>[]) {
      assignedProductsMap[p.id] = p;
    }
    for (final sub in item.subCollections) {
      for (final p in productsByCollection[sub.id] ?? const <Product>[]) {
        assignedProductsMap[p.id] = p;
      }
    }
    final assigned = assignedProductsMap.values.toList();
    final liveProductCount = assigned.length;
    final isSyncingProducts = context.read<ProductBloc>().state.isBackgroundSyncing;
    final displayProductCount = isSyncingProducts
        ? (liveProductCount > item.productCount ? liveProductCount : item.productCount)
        : (liveProductCount > 0 ? liveProductCount : item.productCount);
    final themeColor = _getCollectionColor(item.name, item.slug);
    final themeIcon = _getCollectionIcon(item.name, item.slug);

    final headerWidget = Material(
      color: surfaceColor,
      borderRadius: isExpanded
          ? const BorderRadius.vertical(top: Radius.circular(12))
          : BorderRadius.circular(12),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _toggleExpanded(item.id),
        borderRadius: isExpanded
            ? const BorderRadius.vertical(top: Radius.circular(12))
            : BorderRadius.circular(12),
        hoverColor: isDark
            ? const Color(0xFF1E293B).withValues(alpha: 0.6)
            : const Color(0xFFF1F5F9),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
                  // Collection Selection Checkbox
                  SizedBox(
                    width: 24,
                    height: 24,
                    child: Checkbox(
                      value: _selectedCollectionIds.contains(item.id),
                      activeColor: const Color(0xFFDC2626),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
                      onChanged: (_) => _toggleCollectionSelection(item.id),
                    ),
                  ),
                  const SizedBox(width: 8),

                  // Collection Theme Icon or Image
                  ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: SizedBox(
                      width: 38,
                      height: 38,
                      child: item.image != null && item.image!.isNotEmpty
                          ? AppProductImage(
                              imageUrl: item.image!,
                              width: 38,
                              height: 38,
                              borderRadius: 10,
                              fit: BoxFit.cover,
                            )
                          : Container(
                              color: themeColor.withValues(alpha: 0.12),
                              child: Center(
                                child: Icon(themeIcon, color: themeColor, size: 20),
                              ),
                            ),
                    ),
                  ),

                  const SizedBox(width: 12),

                  // Title & Friendly Description
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Wrap(
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 8,
                          runSpacing: 4,
                          children: [
                            Text(
                              item.name,
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                                color: isDark ? Colors.white : const Color(0xFF0F172A),
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                              decoration: BoxDecoration(
                                color: isDark ? const Color(0xFF1E293B) : const Color(0xFFF1F5F9),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Text(
                                '/${item.slug}',
                                style: GoogleFonts.jetBrainsMono(
                                  fontSize: 10.5,
                                  color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                                ),
                              ),
                            ),
                            if (item.bannerTitle != null && item.bannerTitle!.isNotEmpty)
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF2563EB).withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                child: Text(
                                  'Banner: ${item.bannerTitle}',
                                  style: GoogleFonts.plusJakartaSans(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w700,
                                    color: const Color(0xFF2563EB),
                                  ),
                                ),
                              ),
                          ],
                        ),
                        if (item.description.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            item.description,
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 11.5,
                              color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ],
                    ),
                  ),

                  const SizedBox(width: 10),

                  // Compact Status & Action Controls
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    alignment: WrapAlignment.end,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      // Sub-Collections badge
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: const Color(0xFF7C3AED).withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: const Color(0xFF7C3AED).withValues(alpha: 0.2)),
                        ),
                        child: Text(
                          '${item.subCollections.length} Sub-Collections',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: const Color(0xFF7C3AED),
                          ),
                        ),
                      ),

                      // Products count badge
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: const Color(0xFF059669).withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: const Color(0xFF059669).withValues(alpha: 0.2)),
                        ),
                        child: Text(
                          '$displayProductCount Products',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: const Color(0xFF059669),
                          ),
                        ),
                      ),

                      // Active / Inactive Badge
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                        decoration: BoxDecoration(
                          color: (item.isActive ? const Color(0xFF10B981) : const Color(0xFFEF4444)).withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(5),
                        ),
                        child: Text(
                          item.isActive ? 'Active' : 'Inactive',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w800,
                            color: item.isActive ? const Color(0xFF10B981) : const Color(0xFFEF4444),
                          ),
                        ),
                      ),

                      // Assign Products Button
                      IconButton(
                        icon: const Icon(Icons.playlist_add_rounded, size: 20),
                        tooltip: 'Assign Products',
                        color: const Color(0xFF059669),
                        onPressed: () => _openAssignProductsDialog(context, item),
                      ),

                      // Upload / Change Collection Image
                      IconButton(
                        icon: const Icon(Icons.add_photo_alternate_outlined, size: 18),
                        tooltip: 'Upload / Change Collection Image',
                        color: const Color(0xFF059669),
                        onPressed: () => _pickAndUploadCollectionImage(context, item),
                      ),

                      // Edit button
                      IconButton(
                        icon: const Icon(Icons.edit_outlined, size: 18),
                        tooltip: 'Edit Collection',
                        color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                        onPressed: () => _openEditCollectionDialog(context, item),
                      ),

                      // Delete Collection button (Permanent delete)
                      IconButton(
                        icon: const Icon(Icons.delete_outline_rounded, size: 18),
                        tooltip: 'Delete Collection',
                        color: const Color(0xFFDC2626),
                        onPressed: () => _confirmDeleteCollection(context, item),
                      ),

                      // Expand Chevron
                      Icon(
                        isExpanded ? Icons.keyboard_arrow_up_rounded : Icons.keyboard_arrow_down_rounded,
                        color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                        size: 20,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );

    if (!isExpanded) {
      return SliverToBoxAdapter(
        child: Container(
          decoration: BoxDecoration(
            color: surfaceColor,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: borderColor),
          ),
          child: headerWidget,
        ),
      );
    }

    return DecoratedSliver(
      decoration: BoxDecoration(
        color: cardBgColor,
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: themeColor.withValues(alpha: 0.08),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      sliver: SliverMainAxisGroup(
        slivers: [
          SliverToBoxAdapter(child: headerWidget),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 0),
            sliver: SliverToBoxAdapter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Sub-Collections Header
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.account_tree_outlined, size: 15, color: Color(0xFF7C3AED)),
                          const SizedBox(width: 6),
                          Text(
                            'Mapped Sub-Collections & Category Taxonomy',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                              color: isDark ? const Color(0xFFCBD5E1) : const Color(0xFF334155),
                            ),
                          ),
                        ],
                      ),
                      Row(
                        children: [
                          if (hasSubs)
                            TextButton(
                              onPressed: () => _selectAllSubCollections(item.id, item.subCollections),
                              style: TextButton.styleFrom(
                                foregroundColor: const Color(0xFF7C3AED),
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                minimumSize: const Size(0, 30),
                              ),
                              child: Text(
                                ((_selectedSubCollectionIds[item.id]?.length ?? 0) == item.subCollections.length)
                                    ? 'Deselect All'
                                    : 'Select All',
                                style: GoogleFonts.plusJakartaSans(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          if (hasSubs)
                            TextButton.icon(
                              onPressed: () => _openReorderSubCollectionsDialog(context, item),
                              icon: const Icon(Icons.reorder_rounded, size: 15),
                              label: Text(
                                'Arrange Sub-Collections',
                                style: GoogleFonts.plusJakartaSans(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              style: TextButton.styleFrom(
                                foregroundColor: const Color(0xFF059669),
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                minimumSize: const Size(0, 30),
                              ),
                            ),
                          TextButton.icon(
                            onPressed: () => _openAddSubCollectionDialog(context, item),
                            icon: const Icon(Icons.add_rounded, size: 15),
                            label: Text(
                              'Add Sub-Collection',
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            style: TextButton.styleFrom(
                              foregroundColor: const Color(0xFF7C3AED),
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                              minimumSize: const Size(0, 30),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),

                  // Sub-collection bulk action strip
                  if (hasSubs && (_selectedSubCollectionIds[item.id]?.isNotEmpty ?? false)) ...[
                    Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: const Color(0xFFEF4444).withValues(alpha: isDark ? 0.15 : 0.08),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: const Color(0xFFEF4444).withValues(alpha: 0.3)),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.check_box_rounded, color: Color(0xFFEF4444), size: 16),
                          const SizedBox(width: 8),
                          Text(
                            '${_selectedSubCollectionIds[item.id]!.length} sub-collections selected',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: isDark ? const Color(0xFFFCA5A5) : const Color(0xFFB91C1C),
                            ),
                          ),
                          const Spacer(),
                          TextButton(
                            onPressed: () => _clearSubCollectionSelection(item.id),
                            child: Text(
                              'Clear',
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: isDark ? const Color(0xFFCBD5E1) : const Color(0xFF64748B),
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          FilledButton.icon(
                            onPressed: () => _confirmBulkDeleteSubCollections(context, item),
                            icon: const Icon(Icons.delete_sweep_rounded, size: 14),
                            label: Text('Delete (${_selectedSubCollectionIds[item.id]!.length})'),
                            style: FilledButton.styleFrom(
                              backgroundColor: const Color(0xFFEF4444),
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                              minimumSize: const Size(0, 28),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                              textStyle: GoogleFonts.plusJakartaSans(
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],

                  if (!hasSubs)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Text(
                        'No sub-collections mapped. Products are assigned directly to this collection.',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 12,
                          fontStyle: FontStyle.italic,
                          color: isDark ? const Color(0xFF64748B) : const Color(0xFF94A3B8),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          if (hasSubs)
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              sliver: SliverGrid.builder(
                gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                  maxCrossAxisExtent: 260,
                  mainAxisExtent: 52,
                  crossAxisSpacing: 8,
                  mainAxisSpacing: 8,
                ),
                itemCount: item.subCollections.length,
                itemBuilder: (context, subIdx) {
                  return _buildSubCollectionPill(
                    item,
                    item.subCollections[subIdx],
                    productsByCollection,
                    isDark,
                    surfaceColor,
                    borderColor,
                    subNameStyle,
                    subMetaActiveStyle,
                    subMetaMutedStyle,
                  );
                },
              ),
            ),
          SliverPadding(
            padding: const EdgeInsets.all(14),
            sliver: SliverToBoxAdapter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.inventory_2_outlined, size: 15, color: Color(0xFF059669)),
                      const SizedBox(width: 6),
                      Text(
                        'Assigned Catalog Products ($displayProductCount)',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: isDark ? const Color(0xFFCBD5E1) : const Color(0xFF334155),
                        ),
                      ),
                      if (isSyncingProducts) ...[
                        const SizedBox(width: 8),
                        const SizedBox(
                          width: 11,
                          height: 11,
                          child: CircularProgressIndicator(
                            strokeWidth: 1.8,
                            color: Color(0xFF059669),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 8),
                  if (assigned.isEmpty)
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      decoration: BoxDecoration(
                        color: surfaceColor,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: borderColor),
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.info_outline_rounded, size: 16, color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B)),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              'No products assigned yet. Click "Assign Products" to link items to this shelf.',
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 11.5,
                                color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                              ),
                            ),
                          ),
                        ],
                      ),
                    )
                  else
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: assigned.map((p) {
                        return Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                          decoration: BoxDecoration(
                            color: surfaceColor,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: borderColor),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              ClipRRect(
                                borderRadius: BorderRadius.circular(4),
                                child: SizedBox(
                                  width: 22,
                                  height: 22,
                                  child: AppProductImage(imageUrl: p.image, width: 22, height: 22),
                                ),
                              ),
                              const SizedBox(width: 6),
                              SelectionContainer.disabled(
                                child: ConstrainedBox(
                                  constraints: const BoxConstraints(maxWidth: 160),
                                  child: Text(
                                    p.title.length > 22 ? '${p.title.substring(0, 21)}...' : p.title,
                                    style: GoogleFonts.plusJakartaSans(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w700,
                                      color: isDark ? Colors.white : const Color(0xFF0F172A),
                                    ),
                                    maxLines: 1,
                                    softWrap: false,
                                    overflow: TextOverflow.clip,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              Text(
                                '₹${p.price.toStringAsFixed(0)}',
                                style: GoogleFonts.plusJakartaSans(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800,
                                  color: const Color(0xFF059669),
                                ),
                              ),
                            ],
                          ),
                        );
                      }).toList(),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSubCollectionPill(
    CollectionItem parentItem,
    SubCollectionItem sub,
    Map<String, List<Product>> productsByCollection,
    bool isDark,
    Color surfaceColor,
    Color borderColor,
    TextStyle nameStyle,
    TextStyle metaActiveStyle,
    TextStyle metaMutedStyle,
  ) {
    final liveSubCount = productsByCollection[sub.id]?.length ?? 0;
    final displaySubCount = liveSubCount > 0 ? liveSubCount : sub.productCount;
    final isSubSelected = _selectedSubCollectionIds[parentItem.id]?.contains(sub.id) ?? false;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        color: surfaceColor,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: isSubSelected ? const Color(0xFFEF4444) : borderColor,
          width: isSubSelected ? 1.5 : 1.0,
        ),
      ),
      child: Row(
        children: [
          // Sub-collection Selection Checkbox
          SizedBox(
            width: 20,
            height: 20,
            child: Checkbox(
              value: isSubSelected,
              activeColor: const Color(0xFFEF4444),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
              onChanged: (_) => _toggleSubCollectionSelection(parentItem.id, sub.id),
            ),
          ),
          const SizedBox(width: 6),

          // Sub-collection Image or Default Icon
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: SizedBox(
              width: 32,
              height: 32,
              child: sub.image != null && sub.image!.isNotEmpty
                  ? AppProductImage(
                      imageUrl: sub.image!,
                      width: 32,
                      height: 32,
                      borderRadius: 6,
                      fit: BoxFit.cover,
                    )
                  : Container(
                      color: isDark ? const Color(0xFF1E293B) : const Color(0xFFE2E8F0),
                      child: const Center(
                        child: Icon(Icons.grass_rounded, size: 16, color: Color(0xFF059669)),
                      ),
                    ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  sub.name,
                  style: nameStyle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  '$displaySubCount SKUs • /${sub.slug}',
                  style: displaySubCount > 0 ? metaActiveStyle : metaMutedStyle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          // Upload / Change subcollection image button
          InkWell(
            borderRadius: BorderRadius.circular(4),
            onTap: () => _pickAndUploadSubCollectionImage(context, parentItem, sub),
            child: const SizedBox(
              width: 24,
              height: 24,
              child: Icon(
                Icons.add_photo_alternate_outlined,
                size: 15,
                color: Color(0xFF7C3AED),
              ),
            ),
          ),
          const SizedBox(width: 2),
          // Delete subcollection button
          InkWell(
            borderRadius: BorderRadius.circular(4),
            onTap: () => _confirmDeleteSubCollection(context, parentItem, sub),
            child: SizedBox(
              width: 24,
              height: 24,
              child: Icon(
                Icons.close_rounded,
                size: 14,
                color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLoadingState(bool isDark) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          children: [
            const CircularProgressIndicator(strokeWidth: 2.5, color: Color(0xFF059669)),
            const SizedBox(height: 12),
            Text(
              'Loading collections...',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 12.5,
                color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildErrorState(BuildContext context, String message, bool isDark, Color surfaceColor, Color borderColor) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: surfaceColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: borderColor),
      ),
      child: Center(
        child: Column(
          children: [
            const Icon(Icons.cloud_off_rounded, size: 40, color: Color(0xFFEF4444)),
            const SizedBox(height: 10),
            Text(
              'Unable to Load Collections',
              style: GoogleFonts.plusJakartaSans(fontSize: 15, fontWeight: FontWeight.w800, color: isDark ? Colors.white : const Color(0xFF0F172A)),
            ),
            const SizedBox(height: 4),
            Text(
              message,
              style: GoogleFonts.plusJakartaSans(fontSize: 12, color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B)),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 14),
            ElevatedButton.icon(
              onPressed: () => context.read<CollectionBloc>().add(const FetchCollections(isRefresh: true)),
              icon: const Icon(Icons.refresh_rounded, size: 15),
              label: const Text('Retry Fetch'),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF059669),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyState(bool isDark, Color surfaceColor, Color borderColor) {
    return Container(
      padding: const EdgeInsets.all(28),
      decoration: BoxDecoration(
        color: surfaceColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: borderColor),
      ),
      child: Center(
        child: Column(
          children: [
            Icon(Icons.search_off_rounded, size: 40, color: isDark ? const Color(0xFF64748B) : const Color(0xFF94A3B8)),
            const SizedBox(height: 10),
            Text(
              'No collections matching "$_searchQuery"',
              style: GoogleFonts.plusJakartaSans(fontSize: 14, fontWeight: FontWeight.w700, color: isDark ? Colors.white : const Color(0xFF0F172A)),
            ),
            const SizedBox(height: 4),
            Text(
              'Try clearing your search query or check spelling.',
              style: GoogleFonts.plusJakartaSans(fontSize: 12, color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B)),
            ),
          ],
        ),
      ),
    );
  }
}
