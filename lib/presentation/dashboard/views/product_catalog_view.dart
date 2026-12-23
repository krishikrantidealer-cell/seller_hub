import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:seller_hub/core/di/injection_container.dart';
import 'package:seller_hub/core/models/admin_brand.dart';
import 'package:seller_hub/core/models/product.dart';
import 'package:seller_hub/core/models/seller.dart';
import 'package:seller_hub/core/router/route_names.dart';
import 'package:seller_hub/data/services/brand_admin_api_service.dart';
import 'package:seller_hub/logic/auth/auth_bloc.dart';
import 'package:seller_hub/presentation/dashboard/widgets/pagination_footer.dart';
import 'package:seller_hub/presentation/dashboard/widgets/product_mobile_card.dart';
import 'package:seller_hub/presentation/dashboard/widgets/product_table_row.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:seller_hub/core/models/category.dart';
import 'package:seller_hub/logic/category/category_bloc.dart';
import 'package:seller_hub/logic/category/category_state.dart';
import 'package:seller_hub/logic/product/product_bloc.dart';
import 'package:seller_hub/logic/product/product_event.dart';
import 'package:seller_hub/logic/product/product_state.dart';
import 'package:seller_hub/logic/admin_user/seller_bloc.dart';
import 'package:seller_hub/logic/admin_user/admin_user_event.dart';
import 'package:seller_hub/logic/admin_user/admin_user_state.dart';

class _BrandFilterOption {
  final String key;
  final String label;
  final String? logoUrl;
  final String canonicalKey;
  final int productCount;

  const _BrandFilterOption({
    required this.key,
    required this.label,
    this.logoUrl,
    this.canonicalKey = '',
    required this.productCount,
  });
}

class _SellerFilterOption {
  final String key;
  final String label;
  final String? sellerId;
  final String? sellerCode;
  final String? logoUrl;
  final Set<String> aliases;
  final bool nonBranded;
  final int productCount;

  const _SellerFilterOption({
    required this.key,
    required this.label,
    this.sellerId,
    this.sellerCode,
    this.logoUrl,
    this.aliases = const {},
    this.nonBranded = false,
    required this.productCount,
  });
}

class ProductCatalogView extends StatefulWidget {
  final List<Product> products;
  final List<SellerProfile> sellers;
  final List<CategoryItem>? categories;
  final String initialSellerFilter;
  final bool isWide;
  final void Function(Product product, {bool editMode}) onOpenProductDetails;
  final VoidCallback onOpenAddProduct;
  final ValueChanged<Product>? onProductUpdated;

  const ProductCatalogView({
    super.key,
    required this.products,
    required this.sellers,
    this.categories,
    this.initialSellerFilter = 'All Sellers',
    required this.isWide,
    required this.onOpenProductDetails,
    required this.onOpenAddProduct,
    this.onProductUpdated,
  });

  @override
  State<ProductCatalogView> createState() => _ProductCatalogViewState();
}

class _ProductCatalogViewState extends State<ProductCatalogView> {
  final TextEditingController _searchController = TextEditingController();
  late String _selectedSellerFilter;
  String _selectedBrandFilter = 'All Brands';
  List<AdminBrand> _brands = BrandAdminApiService.instance.cachedBrands;
  String _searchQuery = '';
  String _selectedCategoryFilter = 'All';
  String _selectedStockFilter = 'All Stock';
  String _selectedAvailabilityFilter = 'All Status';
  final Set<String> _updatingStatusProductIds = {};
  bool _isBulkUpdatingStatus = false;
  bool _isSyncingMerchant = false;

  Future<void> _syncToGoogleMerchant() async {
    if (_isSyncingMerchant) return;
    setState(() => _isSyncingMerchant = true);
    try {
      final resp = await InjectionContainer.instance.apiClient.post(
        '/api/v1/admin/products/merchant-sync',
        requiresAuth: true,
      );
      if (!mounted) return;
      final data = resp['data'] is Map ? Map<String, dynamic>.from(resp['data'] as Map) : const <String, dynamic>{};
      final status = data['status']?.toString() ?? 'DONE';
      final synced = data['syncedVariants'] ?? 0;
      final deleted = data['deletedVariants'] ?? 0;
      final failed = (data['failedVariants'] as num?)?.toInt() ?? 0;
      final lastError = data['lastError']?.toString();
      final customMsg = data['message']?.toString();
      final msg = lastError != null && lastError.isNotEmpty
          ? 'Merchant Sync ($status): $synced synced, $failed failed • $lastError'
          : (status == 'STARTED' || status == 'IN_PROGRESS') && customMsg != null && customMsg.isNotEmpty
              ? customMsg
              : 'Google Merchant Sync ($status): $synced synced, $deleted removed';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(msg),
          backgroundColor: failed == 0 ? const Color(0xFF059669) : const Color(0xFFD97706),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Google Merchant Sync failed: $e'),
          backgroundColor: const Color(0xFFDC2626),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) setState(() => _isSyncingMerchant = false);
    }
  }

  // Multi-Selection & Sorting State
  final Set<String> _selectedProductCodes = {};
  String _sortColumn = 'default';
  bool _sortAscending = true;

  // Memoized Filter & Sort Cache for High Performance
  List<Product>? _memoizedCatalogRef;
  String _memoizedSearchQuery = '';
  String _memoizedCategoryFilter = '';
  String _memoizedSellerFilter = '';
  String _memoizedBrandFilter = '';
  String _memoizedStockFilter = '';
  String _memoizedAvailabilityFilter = '';
  String _memoizedSortColumn = '';
  bool _memoizedSortAscending = true;
  int _memoizedCategoryCount = 0;
  int _memoizedSellerCount = 0;
  int _memoizedBrandCount = 0;
  List<Product> _memoizedFilteredProducts = [];

  // Pagination State
  int _currentPage = 1;
  int _rowsPerPage = 20;
  final List<int> _rowsPerPageOptions = const [5, 10, 20, 50, 100];
  final ScrollController _categoryFilterScrollController = ScrollController();

  Future<void> _loadBrands({int attempt = 0}) async {
    try {
      final list = await BrandAdminApiService.instance.listBrands();
      if (!mounted) return;
      if (list.isEmpty && attempt < 2) {
        Future.delayed(const Duration(milliseconds: 900), () {
          if (mounted) _loadBrands(attempt: attempt + 1);
        });
        return;
      }
      setState(() => _brands = list);
    } catch (_) {
      if (mounted && attempt < 2) {
        Future.delayed(const Duration(milliseconds: 900), () {
          if (mounted) _loadBrands(attempt: attempt + 1);
        });
      }
    }
  }

  List<CategoryItem> _resolveLevel0Categories(CategoryState? catState) {
    if (widget.categories != null && widget.categories!.isNotEmpty) {
      final roots = widget.categories!
          .where((c) => c.level == 0 || c.parentId == null || c.parentId!.isEmpty)
          .toList();
      if (roots.isNotEmpty) return roots;
      return widget.categories!;
    }
    if (catState != null && catState.rootCategories.isNotEmpty) {
      return catState.rootCategories;
    }
    if (catState != null && catState.allCategories.isNotEmpty) {
      final roots = catState.allCategories
          .where((c) => c.level == 0 || c.parentId == null || c.parentId!.isEmpty)
          .toList();
      if (roots.isNotEmpty) return roots;
    }
    return const [];
  }

  List<String> _buildCategoryFilterOptions(List<CategoryItem> level0Categories) {
    final list = <String>['All'];
    if (level0Categories.isNotEmpty) {
      for (final c in level0Categories) {
        final name = c.name.trim();
        if (name.isNotEmpty && !list.contains(name)) {
          list.add(name);
        }
      }
    } else {
      for (final p in widget.products) {
        final cat = p.resolvedCategory.trim();
        if (cat.isNotEmpty && !list.contains(cat)) {
          list.add(cat);
        }
      }
      for (final fallback in const [
        'Insecticides',
        'Seeds',
        'Fertilizers',
        'Fungicides',
        'Bio Stimulants',
        'Herbicides',
      ]) {
        if (!list.contains(fallback)) {
          list.add(fallback);
        }
      }
    }
    return list;
  }

  bool _matchesCategory(
    Product p,
    String selectedFilter,
    List<CategoryItem> level0Categories,
    Map<String, CategoryItem> categoryById,
  ) {
    if (selectedFilter == 'All') return true;

    final filterLower = selectedFilter.toLowerCase().trim();

    // 1. Direct name match on product.category or resolvedCategory
    if (p.category.trim().toLowerCase() == filterLower) return true;
    if (p.resolvedCategory.trim().toLowerCase() == filterLower) return true;

    // 2. Check if selected filter corresponds to a Level 0 category item
    final root = level0Categories
        .where((c) => c.name.trim().toLowerCase() == filterLower)
        .firstOrNull;
    if (root != null) {
      // Collect all category IDs assigned to this product (primary + multi-selected subcategories)
      final productCatIds = <String>{
        if (p.categoryId.isNotEmpty) p.categoryId,
        ...p.subCategoryIds.where((id) => id.isNotEmpty),
      };

      // Direct ID match
      if (productCatIds.contains(root.id)) return true;

      // Check if any of the product's category/subcategory IDs belong to root's hierarchy
      for (final catId in productCatIds) {
        for (final child in root.children) {
          if (child.id == catId) return true;
          for (final leaf in child.children) {
            if (leaf.id == catId) return true;
          }
        }

        final item = categoryById[catId];
        if (item != null) {
          if (item.parentId == root.id) return true;
          final parent = categoryById[item.parentId];
          if (parent != null && parent.parentId == root.id) return true;
        }
      }

      // Fallback: name match against root's direct/leaf category names
      final prodCatLower = p.category.trim().toLowerCase();
      if (prodCatLower.isNotEmpty) {
        for (final child in root.children) {
          if (child.name.trim().toLowerCase() == prodCatLower) return true;
          for (final leaf in child.children) {
            if (leaf.name.trim().toLowerCase() == prodCatLower) return true;
          }
        }
      }
    }

    return false;
  }

  @override
  void initState() {
    super.initState();
    _selectedSellerFilter = widget.initialSellerFilter;
    _loadBrands();
    _searchController.addListener(() {
      final q = _searchController.text.trim();
      if (_searchQuery != q) {
        setState(() {
          _searchQuery = q;
          _currentPage = 1;
        });
      }
    });

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        try {
          final pBloc = context.read<ProductBloc>();
          if (pBloc.state.allCatalogProducts.isEmpty &&
              pBloc.state.status != ProductStatus.loading &&
              !pBloc.state.isBackgroundSyncing) {
            pBloc.add(const FetchAllCatalogProducts());
          }
          final sellerBloc = context.read<SellerBloc>();
          if (sellerBloc.state.users.isEmpty && sellerBloc.state.status != AdminUserStatus.loading) {
            sellerBloc.add(const InitializeAdminUsers());
          }
        } catch (_) {}
      }
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    _categoryFilterScrollController.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant ProductCatalogView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialSellerFilter != widget.initialSellerFilter) {
      setState(() {
        _selectedSellerFilter = widget.initialSellerFilter;
        _currentPage = 1;
      });
    }
  }

  List<SellerProfile> _getActiveSellers([SellerBloc? sellerBloc]) {
    if (sellerBloc != null && sellerBloc.sellerProfiles.isNotEmpty) {
      return sellerBloc.sellerProfiles;
    }
    return widget.sellers;
  }

  String _resolveSellerName(Product p, [List<SellerProfile>? sellersList]) {
    final sellers = sellersList ?? _getActiveSellers();
    // 1. Primary match: lookup by sellerId or sellerCode in active real sellers
    if (p.sellerId.isNotEmpty) {
      for (final s in sellers) {
        if (s.id == p.sellerId || s.sellerCode == p.sellerId) {
          if (s.tradeName.trim().isNotEmpty) return s.tradeName.trim();
          if (s.companyName.trim().isNotEmpty) return s.companyName.trim();
        }
      }
    }
    // 2. Secondary match: sellerName or vendor name from product if available and meaningful
    final sellerNameCandidate = p.sellerName.isNotEmpty ? p.sellerName : p.vendor;
    if (sellerNameCandidate.isNotEmpty) {
      return sellerNameCandidate;
    }
    // 3. Fallback: formatted seller ID or Unassigned
    if (p.sellerId.isNotEmpty) {
      final snippet = p.sellerId.length > 8 ? p.sellerId.substring(0, 8) : p.sellerId;
      return 'Seller ($snippet)';
    }
    return 'Unassigned';
  }

  String _resolveSellerPhoneNumber(Product p, [List<SellerProfile>? sellersList, SellerBloc? sellerBloc]) {
    if (p.sellerId.isEmpty) return '';

    // 1. Primary match: lookup in active sellers list
    final sellers = sellersList ?? _getActiveSellers();
    for (final s in sellers) {
      if (s.id == p.sellerId || s.sellerCode == p.sellerId) {
        if (s.phoneNumber.trim().isNotEmpty) return s.phoneNumber.trim();
      }
    }

    // 2. Secondary match: lookup in SellerBloc user accounts
    if (sellerBloc != null) {
      for (final u in sellerBloc.state.users) {
        if (u.id == p.sellerId && u.phoneNumber.trim().isNotEmpty) {
          return u.phoneNumber.trim();
        }
      }
    }

    // 3. Fallback: widget.sellers
    for (final s in widget.sellers) {
      if (s.id == p.sellerId && s.phoneNumber.trim().isNotEmpty) {
        return s.phoneNumber.trim();
      }
    }

    return '';
  }

  Color _getCategoryColor(String category) {
    switch (category.toLowerCase()) {
      case 'insecticides':
        return const Color(0xFFD97706);
      case 'fertilizers':
        return const Color(0xFF059669);
      case 'seeds':
        return const Color(0xFF0284C7);
      case 'fungicides':
        return const Color(0xFF7C3AED);
      case 'bio stimulants':
        return const Color(0xFF0D9488);
      case 'herbicides':
        return const Color(0xFFE11D48);
      default:
        return const Color(0xFF059669);
    }
  }

  String _canonicalBrandKey(String raw) {
    final compact = raw.toLowerCase().replaceAll(RegExp(r'\s+'), ' ').trim();
    if (compact.isEmpty) return '';
    if (compact.contains('ebs') || compact.contains('essential bio')) return 'ebs';
    if (compact == 'bayer' || compact == 'bayer cropscience ltd' || compact == 'bayer crop science ltd') return 'bayer';
    if (compact == 'syngenta' || compact == 'syngenta india ltd') return 'syngenta';
    if (compact == 'adama' || compact == 'adama india private limited') return 'adama';
    return compact
        .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
        .replaceAll(RegExp(r'^-+|-+$'), '');
  }

  bool _matchesSellerOption(
    Product p,
    _SellerFilterOption opt,
    List<SellerProfile> activeSellers,
  ) {
    if (opt.key == 'All Sellers') return true;
    bool isSameSeller = false;
    if (opt.sellerId != null && opt.sellerId!.isNotEmpty && p.sellerId == opt.sellerId) {
      isSameSeller = true;
    } else if (opt.sellerCode != null && opt.sellerCode!.isNotEmpty && p.sellerId == opt.sellerCode) {
      isSameSeller = true;
    } else {
      final candidates = <String>[
        p.sellerName,
        p.vendor,
        _resolveSellerName(p, activeSellers),
      ];
      for (final raw in candidates) {
        final norm = _canonicalBrandKey(raw);
        if (norm.isNotEmpty && opt.aliases.contains(norm)) {
          isSameSeller = true;
          break;
        }
      }
    }
    return isSameSeller;
  }

  List<_SellerFilterOption> _buildSellerOptions(
    List<SellerProfile> activeSellers,
    List<Product> catalog,
    int totalCount,
  ) {
    final list = <_SellerFilterOption>[
      _SellerFilterOption(
        key: 'All Sellers',
        label: 'All Sellers',
        productCount: totalCount,
      ),
    ];
    final seenKeys = <String>{'All Sellers'};
    final seenIds = <String>{};

    for (final s in activeSellers) {
      final name = s.tradeName.trim().isNotEmpty
          ? s.tradeName.trim()
          : (s.companyName.trim().isNotEmpty ? s.companyName.trim() : s.contactPerson.trim());
      if (name.isEmpty) continue;
      String key = s.id.isNotEmpty ? s.id : name;
      if (seenKeys.contains(key)) {
        key = '${name}_${s.id}';
      }
      seenKeys.add(key);
      if (s.id.isNotEmpty) seenIds.add(s.id);
      if (s.sellerCode.isNotEmpty) seenIds.add(s.sellerCode);

      final aliases = <String>{
        for (final candidate in [name, s.tradeName, s.companyName, s.contactPerson])
          if (_canonicalBrandKey(candidate).isNotEmpty) _canonicalBrandKey(candidate),
      };
      final draftOpt = _SellerFilterOption(
        key: key,
        label: name,
        sellerId: s.id,
        sellerCode: s.sellerCode,
        logoUrl: s.shopImage,
        aliases: aliases,
        nonBranded: s.nonBranded,
        productCount: 0,
      );
      final count = catalog.where((p) => _matchesSellerOption(p, draftOpt, activeSellers)).length;
      list.add(_SellerFilterOption(
        key: key,
        label: name,
        sellerId: s.id,
        sellerCode: s.sellerCode,
        logoUrl: s.shopImage,
        aliases: aliases,
        nonBranded: s.nonBranded,
        productCount: count,
      ));
    }

    // User requirement: In the All Sellers dropdown, show seller count not product count
    final totalDistinctSellers = list.length - 1;
    list[0] = _SellerFilterOption(
      key: 'All Sellers',
      label: 'All Sellers',
      productCount: totalDistinctSellers,
    );

    return list;
  }

  bool _matchesBrandOption(Product p, _BrandFilterOption opt) {
    if (opt.key == 'All Brands') return true;
    final pBrand = _canonicalBrandKey(p.brandName);
    if (pBrand.isEmpty) return false;
    return pBrand == opt.canonicalKey ||
        p.brandName.trim().toLowerCase() == opt.label.trim().toLowerCase();
  }

  List<_BrandFilterOption> _buildBrandOptions(
    List<AdminBrand> adminBrands,
    List<Product> catalog,
  ) {
    final countsByCanonical = <String, int>{};
    final rawNameByCanonical = <String, String>{};
    for (final p in catalog) {
      final raw = p.brandName.trim();
      final key = _canonicalBrandKey(raw);
      if (key.isEmpty) continue;
      countsByCanonical[key] = (countsByCanonical[key] ?? 0) + 1;
      rawNameByCanonical.putIfAbsent(key, () => raw);
    }

    final list = <_BrandFilterOption>[];
    final seenCanonical = <String>{};

    for (final b in adminBrands) {
      final name = b.name.trim();
      if (name.isEmpty) continue;
      final canonical = _canonicalBrandKey(name);
      if (canonical.isEmpty || !seenCanonical.add(canonical)) continue;
      list.add(_BrandFilterOption(
        key: b.id.isNotEmpty ? b.id : name,
        label: name,
        logoUrl: b.logoUrl,
        canonicalKey: canonical,
        productCount: countsByCanonical[canonical] ?? b.totalProducts,
      ));
    }

    if (adminBrands.isEmpty) {
      for (final entry in rawNameByCanonical.entries) {
        if (!seenCanonical.add(entry.key)) continue;
        list.add(_BrandFilterOption(
          key: entry.value,
          label: entry.value,
          canonicalKey: entry.key,
          productCount: countsByCanonical[entry.key] ?? 0,
        ));
      }
    }

    list.sort((a, b) => a.label.toLowerCase().compareTo(b.label.toLowerCase()));

    return [
      _BrandFilterOption(
        key: 'All Brands',
        label: 'All Brands',
        productCount: list.length,
      ),
      ...list,
    ];
  }

  void _confirmPermanentDelete(BuildContext context, Product product) {
    showDialog(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: Row(
          children: [
            const Icon(Icons.warning_amber_rounded, color: Color(0xFFDC2626), size: 22),
            const SizedBox(width: 8),
            Text(
              'Permanently Delete Product?',
              style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.w700),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Are you sure you want to permanently delete "${product.title}" (${product.productCode.isNotEmpty ? product.productCode : product.sku}) from the catalog?',
              style: GoogleFonts.plusJakartaSans(fontSize: 13, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xFFFEF2F2),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: const Color(0xFFFECACA)),
              ),
              child: Text(
                'Endpoint: DELETE /api/v1/admin/products/${product.id}/permanent\n\n'
                'Warning: This action is permanent and IRREVERSIBLE. All variants, pricing, inventory mappings, and images will be permanently purged from the database.',
                style: GoogleFonts.plusJakartaSans(fontSize: 11.5, color: const Color(0xFF991B1B)),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.of(dialogCtx).pop();
              final targetId = product.id.isNotEmpty ? product.id : product.productCode;

              // Instantly update selection state (0ms)
              setState(() {
                try {
                  widget.products.removeWhere(
                    (p) =>
                        (p.id.isNotEmpty && p.id == targetId) ||
                        p.productCode == targetId ||
                        p.sku == targetId,
                  );
                } catch (_) {}
                _selectedProductCodes.remove(product.productCode);
              });

              ProductBloc? bloc;
              try {
                bloc = context.read<ProductBloc>();
              } catch (_) {}

              if (bloc != null) {
                bloc.add(
                  DeleteProductPermanently(
                    targetId,
                    productCode: product.productCode,
                    sku: product.sku,
                    onSuccess: () {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            '${product.title} permanently deleted.',
                            style: GoogleFonts.plusJakartaSans(fontSize: 12, fontWeight: FontWeight.w600),
                          ),
                          backgroundColor: const Color(0xFF059669),
                          behavior: SnackBarBehavior.floating,
                        ),
                      );
                    },
                    onError: (msg) {
                      setState(() {
                        if (!widget.products.contains(product)) {
                          widget.products.add(product);
                        }
                      });
                      final isAuth = msg.toLowerCase().contains('authentication') ||
                          msg.toLowerCase().contains('unauthorized') ||
                          msg.toLowerCase().contains('forbidden');
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            isAuth
                                ? 'Authentication required: Please sign in as an Admin to delete products.'
                                : 'Failed to delete: $msg',
                            style: GoogleFonts.plusJakartaSans(fontSize: 12, fontWeight: FontWeight.w600),
                          ),
                          backgroundColor: const Color(0xFFDC2626),
                          behavior: SnackBarBehavior.floating,
                          action: isAuth
                              ? SnackBarAction(
                                  label: 'Sign In',
                                  textColor: Colors.amberAccent,
                                  onPressed: () => context.go(RouteNames.login),
                                )
                              : null,
                        ),
                      );
                    },
                  ),
                );
              }
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFDC2626),
              foregroundColor: Colors.white,
            ),
            child: const Text('Delete Permanently'),
          ),
        ],
      ),
    );
  }

  void _confirmBulkPermanentDelete(BuildContext context) {
    final selectedCount = _selectedProductCodes.length;
    if (selectedCount == 0) return;

    final selectedProducts = widget.products
        .where((p) => _selectedProductCodes.contains(p.productCode) || _selectedProductCodes.contains(p.id))
        .toList();

    final totalSelectedSkus = selectedProducts.fold<int>(
      0,
      (sum, p) => sum + (p.variants.isNotEmpty ? p.variants.length : 1),
    );

    showDialog(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: Row(
          children: [
            const Icon(Icons.warning_amber_rounded, color: Color(0xFFDC2626), size: 22),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Delete $selectedCount Products?',
                style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Are you sure you want to permanently delete $selectedCount selected products ($totalSelectedSkus SKUs) from the catalog?',
              style: GoogleFonts.plusJakartaSans(fontSize: 13, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 10),
            Container(
              constraints: const BoxConstraints(maxHeight: 120),
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: Theme.of(context).brightness == Brightness.dark
                    ? const Color(0xFF1E293B)
                    : const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: Colors.grey.withValues(alpha: 0.2)),
              ),
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ...selectedProducts.take(8).map((p) => Padding(
                          padding: const EdgeInsets.symmetric(vertical: 2),
                          child: Text(
                            '• ${p.title} (${p.productCode.isNotEmpty ? p.productCode : p.sku})',
                            style: GoogleFonts.plusJakartaSans(fontSize: 11, fontWeight: FontWeight.w500),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        )),
                    if (selectedProducts.length > 8)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          '+ ${selectedProducts.length - 8} more products...',
                          style: GoogleFonts.plusJakartaSans(fontSize: 10.5, fontStyle: FontStyle.italic, color: Colors.grey),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xFFFEF2F2),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: const Color(0xFFFECACA)),
              ),
              child: Text(
                'Warning: This action is permanent and IRREVERSIBLE. All variants, pricing, inventory mappings, and images for these $selectedCount products will be permanently purged from the database.',
                style: GoogleFonts.plusJakartaSans(fontSize: 11.5, color: const Color(0xFF991B1B)),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.of(dialogCtx).pop();

              final targets = selectedProducts.map((p) => p.id.isNotEmpty ? p.id : p.productCode).toList();
              final backupList = List<Product>.from(selectedProducts);

              // Instantly update selection and table state (0ms)
              setState(() {
                try {
                  widget.products.removeWhere((p) =>
                      _selectedProductCodes.contains(p.productCode) ||
                      _selectedProductCodes.contains(p.id) ||
                      targets.contains(p.id) ||
                      targets.contains(p.productCode));
                } catch (_) {}
                _selectedProductCodes.clear();
              });

              ProductBloc? bloc;
              try {
                bloc = context.read<ProductBloc>();
              } catch (_) {}

              if (bloc != null) {
                bloc.add(
                  DeleteMultipleProductsPermanently(
                    targets,
                    onSuccess: (count) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            '$count products permanently deleted.',
                            style: GoogleFonts.plusJakartaSans(fontSize: 12, fontWeight: FontWeight.w600),
                          ),
                          backgroundColor: const Color(0xFF059669),
                          behavior: SnackBarBehavior.floating,
                        ),
                      );
                    },
                    onError: (msg) {
                      setState(() {
                        for (final p in backupList) {
                          if (!widget.products.contains(p)) {
                            widget.products.add(p);
                          }
                        }
                      });
                      final isAuth = msg.toLowerCase().contains('authentication') ||
                          msg.toLowerCase().contains('unauthorized') ||
                          msg.toLowerCase().contains('forbidden');
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            isAuth
                                ? 'Authentication required: Please sign in as an Admin to delete products.'
                                : 'Failed to delete: $msg',
                            style: GoogleFonts.plusJakartaSans(fontSize: 12, fontWeight: FontWeight.w600),
                          ),
                          backgroundColor: const Color(0xFFDC2626),
                          behavior: SnackBarBehavior.floating,
                          action: isAuth
                              ? SnackBarAction(
                                  label: 'Sign In',
                                  textColor: Colors.amberAccent,
                                  onPressed: () => context.go(RouteNames.login),
                                )
                              : null,
                        ),
                      );
                    },
                  ),
                );
              }
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFDC2626),
              foregroundColor: Colors.white,
            ),
            child: Text('Delete All $selectedCount Products'),
          ),
        ],
      ),
    );
  }

  void _toggleProductAvailability(Product p) {
    final newAvailable = !p.isAvailable;
    final targetId = p.id.isNotEmpty ? p.id : p.productCode;

    // Optimistically update local UI state immediately
    setState(() {
      final idx = widget.products.indexWhere(
        (item) => (p.id.isNotEmpty && item.id == p.id) || item.productCode == p.productCode,
      );
      if (idx != -1) {
        final updated = p.copyWith(isAvailable: newAvailable);
        widget.products[idx] = updated;
        widget.onProductUpdated?.call(updated);
      }
    });

    ProductBloc? bloc;
    try {
      bloc = context.read<ProductBloc>();
    } catch (_) {}

    if (bloc != null) {
      bloc.add(
        ToggleProductAvailability(
          productId: targetId,
          isAvailable: newAvailable,
          onSuccess: (updatedProduct) {
            setState(() {
              final idx = widget.products.indexWhere(
                (item) => (item.id.isNotEmpty && item.id == updatedProduct.id) || item.productCode == updatedProduct.productCode,
              );
              if (idx != -1) {
                widget.products[idx] = updatedProduct;
              }
            });
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  '${p.title} availability set to ${newAvailable ? 'Available' : 'Unavailable'}',
                  style: GoogleFonts.plusJakartaSans(fontSize: 12, fontWeight: FontWeight.w600),
                ),
                duration: const Duration(seconds: 2),
                backgroundColor: newAvailable ? const Color(0xFF059669) : const Color(0xFF64748B),
                behavior: SnackBarBehavior.floating,
              ),
            );
          },
          onError: (err) {
            // Revert optimistic update on failure
            setState(() {
              final idx = widget.products.indexWhere(
                (item) => (p.id.isNotEmpty && item.id == p.id) || item.productCode == p.productCode,
              );
              if (idx != -1) {
                widget.products[idx] = p;
                widget.onProductUpdated?.call(p);
              }
            });
            final isAuthError = err.toLowerCase().contains('authentication') ||
                err.toLowerCase().contains('unauthorized') ||
                err.toLowerCase().contains('forbidden');
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  isAuthError
                      ? 'Authentication required: Please sign in as an Admin to update product availability.'
                      : 'Failed to update availability: $err',
                  style: GoogleFonts.plusJakartaSans(fontSize: 12, fontWeight: FontWeight.w600),
                ),
                backgroundColor: const Color(0xFFDC2626),
                behavior: SnackBarBehavior.floating,
                action: isAuthError
                    ? SnackBarAction(
                        label: 'Sign In',
                        textColor: Colors.amberAccent,
                        onPressed: () => context.go(RouteNames.login),
                      )
                    : null,
              ),
            );
          },
        ),
      );
    }
  }

  Future<void> _confirmBulkStatusChange(String targetStatus) async {
    if (_selectedProductCodes.isEmpty || _isBulkUpdatingStatus) return;
    final selectedProducts = widget.products
        .where((p) => _selectedProductCodes.contains(p.productCode) || _selectedProductCodes.contains(p.id))
        .toList();
    final targetIds = selectedProducts
        .map((p) => p.id.isNotEmpty ? p.id : p.productCode)
        .where((id) => id.isNotEmpty)
        .toList();
    if (targetIds.isEmpty) return;

    final isDraft = targetStatus == 'DRAFT';
    final isArchive = targetStatus == 'ARCHIVED';
    if (isDraft || isArchive) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(
            isArchive
                ? 'Archive ${targetIds.length} selected product${targetIds.length > 1 ? 's' : ''}?'
                : 'Move ${targetIds.length} selected product${targetIds.length > 1 ? 's' : ''} to Draft?',
            style: GoogleFonts.plusJakartaSans(fontSize: 16, fontWeight: FontWeight.w700),
          ),
          content: Text(
            'All selected products will immediately become unavailable on your public website. '
            'Their images, variants, SKU, and order history will remain preserved and can be published again anytime.',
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
                backgroundColor: isArchive ? const Color(0xFF64748B) : const Color(0xFFD97706),
                foregroundColor: Colors.white,
              ),
              child: Text(isArchive ? 'Archive All' : 'Move All to Draft'),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
    }

    setState(() => _isBulkUpdatingStatus = true);
    final bloc = context.read<ProductBloc>();
    bloc.add(
      BulkUpdateProductStatus(
        productIds: targetIds,
        status: targetStatus,
        onSuccess: (updatedList) {
          if (!mounted) return;
          final byId = <String, Product>{};
          for (final u in updatedList) {
            if (u.id.isNotEmpty) byId[u.id] = u;
            if (u.productCode.isNotEmpty) byId[u.productCode] = u;
          }
          setState(() {
            _isBulkUpdatingStatus = false;
            for (var i = 0; i < widget.products.length; i++) {
              final cur = widget.products[i];
              final replacement = byId[cur.id] ?? byId[cur.productCode];
              if (replacement != null) {
                widget.products[i] = replacement;
              }
            }
            _selectedProductCodes.clear();
          });
          final label = targetStatus == 'PUBLISHED'
              ? 'Published'
              : (targetStatus == 'ARCHIVED' ? 'Archived' : 'Draft');
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                '${updatedList.length} product${updatedList.length == 1 ? '' : 's'} moved to $label',
                style: GoogleFonts.plusJakartaSans(fontSize: 12, fontWeight: FontWeight.w600),
              ),
              backgroundColor: targetStatus == 'PUBLISHED' ? const Color(0xFF059669) : const Color(0xFF64748B),
              behavior: SnackBarBehavior.floating,
            ),
          );
        },
        onError: (err) {
          if (!mounted) return;
          setState(() => _isBulkUpdatingStatus = false);
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'Bulk status update failed: $err',
                style: GoogleFonts.plusJakartaSans(fontSize: 12, fontWeight: FontWeight.w600),
              ),
              backgroundColor: const Color(0xFFDC2626),
              behavior: SnackBarBehavior.floating,
            ),
          );
        },
      ),
    );
  }

  Future<void> _confirmAndChangeProductStatus(Product p, String targetStatus) async {
    final targetId = p.id.isNotEmpty ? p.id : p.productCode;
    if (targetId.isEmpty || _updatingStatusProductIds.contains(p.id)) return;

    final currentNormalized = p.status.trim().toUpperCase();
    final isCurrentlyPublished = currentNormalized == 'ACTIVE' || currentNormalized == 'PUBLISHED';
    final isMovingToHidden = targetStatus == 'DRAFT' || targetStatus == 'ARCHIVED';

    if (isCurrentlyPublished && isMovingToHidden) {
      final isArchive = targetStatus == 'ARCHIVED';
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(
            isArchive ? 'Archive this product?' : 'Move this product to Draft?',
            style: GoogleFonts.plusJakartaSans(fontSize: 16, fontWeight: FontWeight.w700),
          ),
          content: Text(
            'This product will immediately become unavailable on your public website. '
            'Your product information, images, variants, SKU, and order history will remain preserved and can be published again later.',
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
                backgroundColor: isArchive ? const Color(0xFF64748B) : const Color(0xFFD97706),
                foregroundColor: Colors.white,
              ),
              child: Text(isArchive ? 'Archive' : 'Move to Draft'),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
    }

    setState(() => _updatingStatusProductIds.add(p.id));
    final bloc = context.read<ProductBloc>();
    bloc.add(
      UpdateProductStatus(
        productId: targetId,
        status: targetStatus,
        onSuccess: (updatedProduct) {
          if (!mounted) return;
          setState(() {
            _updatingStatusProductIds.remove(p.id);
            final idx = widget.products.indexWhere(
              (item) => (item.id.isNotEmpty && item.id == updatedProduct.id) || item.productCode == updatedProduct.productCode,
            );
            if (idx != -1) {
              widget.products[idx] = updatedProduct;
            }
          });
          final label = targetStatus == 'PUBLISHED'
              ? 'Published'
              : (targetStatus == 'ARCHIVED' ? 'Archived' : 'Draft');
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                '${p.title} moved to $label',
                style: GoogleFonts.plusJakartaSans(fontSize: 12, fontWeight: FontWeight.w600),
              ),
              backgroundColor: targetStatus == 'PUBLISHED' ? const Color(0xFF059669) : const Color(0xFF64748B),
              behavior: SnackBarBehavior.floating,
            ),
          );
        },
        onError: (err) {
          if (!mounted) return;
          setState(() => _updatingStatusProductIds.remove(p.id));
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'Failed to update status: $err',
                style: GoogleFonts.plusJakartaSans(fontSize: 12, fontWeight: FontWeight.w600),
              ),
              backgroundColor: const Color(0xFFDC2626),
              behavior: SnackBarBehavior.floating,
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final surfaceColor = isDark ? const Color(0xFF161E2E) : Colors.white;
    final borderColor = isDark ? const Color(0xFF1F2937) : const Color(0xFFE2E8F0);

    ProductBloc? productBloc;
    try {
      productBloc = context.watch<ProductBloc>();
    } catch (_) {}
    final productState = productBloc?.state ?? const ProductState();
    final isLoading = productState.status == ProductStatus.loading &&
        productState.allCatalogProducts.isEmpty &&
        widget.products.isEmpty;
    final hasError = productState.status == ProductStatus.error;

    // Use complete catalog list across all pages when available, otherwise widget.products
    final catalog = productState.allCatalogProducts.isNotEmpty
        ? productState.allCatalogProducts
        : widget.products;

    final totalCatalogCount = productState.totalProducts > 0
        ? productState.totalProducts
        : (productState.allCatalogProducts.isNotEmpty ? productState.allCatalogProducts.length : catalog.length);

    SellerBloc? sellerBloc;
    try {
      sellerBloc = context.watch<SellerBloc>();
    } catch (_) {}

    CategoryBloc? categoryBloc;
    try {
      categoryBloc = context.watch<CategoryBloc>();
    } catch (_) {}

    final level0Categories = _resolveLevel0Categories(categoryBloc?.state);
    final categoryById = categoryBloc?.state.categoryById ?? const {};
    final categoryOptions = _buildCategoryFilterOptions(level0Categories);

    final activeSellers = _getActiveSellers(sellerBloc);
    final sellerOptions = _buildSellerOptions(activeSellers, catalog, totalCatalogCount);

    final activeSellerOption = sellerOptions.firstWhere(
      (opt) =>
          opt.key == _selectedSellerFilter ||
          (opt.sellerId != null && opt.sellerId == _selectedSellerFilter) ||
          opt.label.toLowerCase() == _selectedSellerFilter.toLowerCase(),
      orElse: () => sellerOptions.first,
    );

    final brandOptions = _buildBrandOptions(_brands, catalog);
    // Products of a non-branded seller have no brand, so the brand filter is hidden and off.
    final showBrandFilter = !activeSellerOption.nonBranded;
    final activeBrandOption = brandOptions.firstWhere(
      (opt) =>
          showBrandFilter &&
          (opt.key == _selectedBrandFilter ||
              opt.label.toLowerCase() == _selectedBrandFilter.toLowerCase()),
      orElse: () => brandOptions.first,
    );

    // High Performance Memoized Filter & Sort
    final categoryCount = level0Categories.length;
    final sellerCount = activeSellers.length;
    final brandCount = _brands.length;

    final isCacheValid = identical(catalog, _memoizedCatalogRef) &&
        _searchQuery == _memoizedSearchQuery &&
        _selectedCategoryFilter == _memoizedCategoryFilter &&
        _selectedSellerFilter == _memoizedSellerFilter &&
        _selectedBrandFilter == _memoizedBrandFilter &&
        _selectedStockFilter == _memoizedStockFilter &&
        _selectedAvailabilityFilter == _memoizedAvailabilityFilter &&
        _sortColumn == _memoizedSortColumn &&
        _sortAscending == _memoizedSortAscending &&
        categoryCount == _memoizedCategoryCount &&
        sellerCount == _memoizedSellerCount &&
        brandCount == _memoizedBrandCount;

    List<Product> filtered;
    if (isCacheValid) {
      filtered = _memoizedFilteredProducts;
    } else {
      final query = _searchQuery.toLowerCase().trim();
      final searchWords = query.isEmpty
          ? const <String>[]
          : query.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();

      final isAllSellers = activeSellerOption.key == 'All Sellers';
      final isAllBrands = activeBrandOption.key == 'All Brands';

      filtered = catalog.where((p) {
        // 1. Publication / Availability filter
        if (_selectedAvailabilityFilter == 'Available' && !p.isAvailable) return false;
        if (_selectedAvailabilityFilter == 'Hidden' && p.isAvailable) return false;
        if (_selectedAvailabilityFilter == 'Published' &&
            !const {'ACTIVE', 'PUBLISHED'}.contains(p.status.trim().toUpperCase())) return false;
        if (_selectedAvailabilityFilter == 'Draft' &&
            !const {'DRAFT', 'INACTIVE'}.contains(p.status.trim().toUpperCase())) return false;
        if (_selectedAvailabilityFilter == 'Archived' &&
            p.status.trim().toUpperCase() != 'ARCHIVED') return false;

        // 2. Stock filter (fast numeric check)
        if (_selectedStockFilter == 'In Stock' && p.stock <= 50) return false;
        if (_selectedStockFilter == 'Low Stock' && (p.stock <= 0 || p.stock > 50)) return false;
        if (_selectedStockFilter == 'Out of Stock' && p.stock != 0) return false;

        // 3. Seller filter
        if (!isAllSellers && !_matchesSellerOption(p, activeSellerOption, activeSellers)) {
          return false;
        }

        // 3b. Brand filter
        if (!isAllBrands && !_matchesBrandOption(p, activeBrandOption)) {
          return false;
        }

        // 4. Category filter
        if (!_matchesCategory(p, _selectedCategoryFilter, level0Categories, categoryById)) return false;

        // 5. Search query words match
        if (searchWords.isNotEmpty) {
          for (final word in searchWords) {
            if (p.title.toLowerCase().contains(word) ||
                p.brandName.toLowerCase().contains(word) ||
                p.sku.toLowerCase().contains(word) ||
                p.productCode.toLowerCase().contains(word) ||
                p.technicalName.toLowerCase().contains(word) ||
                p.category.toLowerCase().contains(word) ||
                p.sellerName.toLowerCase().contains(word) ||
                p.vendor.toLowerCase().contains(word)) {
              continue;
            }
            final foundInDeep = p.assignedCollections.any((c) => c.toLowerCase().contains(word)) ||
                p.variants.any((v) =>
                    v.sku.toLowerCase().contains(word) ||
                    v.label.toLowerCase().contains(word) ||
                    '${v.packSize}${v.unit}'.toLowerCase().contains(word));
            if (!foundInDeep) return false;
          }
        }

        return true;
      }).toList();

      // Apply active column sorting
      if (_sortColumn != 'default') {
        filtered.sort((a, b) {
          int cmp = 0;
          switch (_sortColumn) {
            case 'title':
              cmp = a.title.toLowerCase().compareTo(b.title.toLowerCase());
              break;
            case 'sku':
              cmp = a.productCode.toLowerCase().compareTo(b.productCode.toLowerCase());
              break;
            case 'seller':
              cmp = _resolveSellerName(a, activeSellers).toLowerCase().compareTo(_resolveSellerName(b, activeSellers).toLowerCase());
              break;
            case 'category':
              cmp = a.category.toLowerCase().compareTo(b.category.toLowerCase());
              break;
            case 'price':
              cmp = a.displayRate.compareTo(b.displayRate);
              break;
            case 'stock':
              cmp = a.stock.compareTo(b.stock);
              break;
            case 'status':
              cmp = (a.isAvailable ? 1 : 0).compareTo(b.isAvailable ? 1 : 0);
              break;
            default:
              cmp = 0;
          }
          return _sortAscending ? cmp : -cmp;
        });
      }

      // Update memoization cache
      _memoizedCatalogRef = catalog;
      _memoizedSearchQuery = _searchQuery;
      _memoizedCategoryFilter = _selectedCategoryFilter;
      _memoizedSellerFilter = _selectedSellerFilter;
      _memoizedBrandFilter = _selectedBrandFilter;
      _memoizedStockFilter = _selectedStockFilter;
      _memoizedAvailabilityFilter = _selectedAvailabilityFilter;
      _memoizedSortColumn = _sortColumn;
      _memoizedSortAscending = _sortAscending;
      _memoizedCategoryCount = categoryCount;
      _memoizedSellerCount = sellerCount;
      _memoizedBrandCount = brandCount;
      _memoizedFilteredProducts = filtered;
    }

    final hasActiveFilters = activeSellerOption.key != 'All Sellers' ||
        activeBrandOption.key != 'All Brands' ||
        _selectedCategoryFilter != 'All' ||
        _selectedStockFilter != 'All Stock' ||
        _selectedAvailabilityFilter != 'All Status' ||
        _searchQuery.isNotEmpty;

    // Server vs Client Pagination calculations
    final isServerPaginated = !hasActiveFilters &&
        productState.allCatalogProducts.isEmpty &&
        productState.pageData.totalElements > 0 &&
        (productState.pageData.totalElements > catalog.length || productState.totalPages > 1);

    final activeRowsPerPage = isServerPaginated ? productState.pageSize : _rowsPerPage;
    final totalItems = isServerPaginated ? productState.totalProducts : filtered.length;
    final totalPages = isServerPaginated
        ? productState.totalPages
        : (totalItems > 0 ? (totalItems / activeRowsPerPage).ceil() : 1);
    final safePage = isServerPaginated
        ? (productState.currentPage + 1).clamp(1, totalPages)
        : _currentPage.clamp(1, totalPages);
    final startIndex = isServerPaginated
        ? (productState.currentPage * productState.pageSize)
        : (totalItems == 0 ? 0 : (safePage - 1) * activeRowsPerPage);
    final endIndex = isServerPaginated
        ? (startIndex + filtered.length).clamp(0, totalItems)
        : (totalItems == 0 ? 0 : (startIndex + activeRowsPerPage > totalItems ? totalItems : startIndex + activeRowsPerPage));
    final paginatedProducts = isServerPaginated
        ? filtered
        : (totalItems == 0 ? <Product>[] : filtered.sublist(startIndex, endIndex));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Multi-Tenant Action & Filter Bar
        Row(
          children: [
            // Search Input Field
            Expanded(
              child: SizedBox(
                height: 36,
                child: TextField(
                  controller: _searchController,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: isDark ? Colors.white : const Color(0xFF0F172A),
                  ),
                  decoration: InputDecoration(
                    hintText: 'Search by SKU, Title, Technical Name, Category, HSN or Seller...',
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
                                _currentPage = 1;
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
              ),
            ),
            const SizedBox(width: 8),

            // Seller Filter Dropdown
            Container(
              height: 36,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              decoration: BoxDecoration(
                color: surfaceColor,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: borderColor),
              ),
              child: DropdownButtonHideUnderline(
                child: DropdownButton<String>(
                  value: _selectedAvailabilityFilter,
                  icon: const Icon(Icons.keyboard_arrow_down_rounded, size: 18),
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: isDark ? Colors.white : const Color(0xFF0F172A),
                  ),
                  dropdownColor: surfaceColor,
                  borderRadius: BorderRadius.circular(8),
                  items: const [
                    DropdownMenuItem(value: 'All Status', child: Text('All Status')),
                    DropdownMenuItem(value: 'Published', child: Text('Published')),
                    DropdownMenuItem(value: 'Draft', child: Text('Draft')),
                    DropdownMenuItem(value: 'Archived', child: Text('Archived')),
                    DropdownMenuItem(value: 'Available', child: Text('In Stock / Available')),
                    DropdownMenuItem(value: 'Hidden', child: Text('Unavailable')),
                  ],
                  onChanged: (val) {
                    if (val != null) {
                      setState(() {
                        _selectedAvailabilityFilter = val;
                        _currentPage = 1;
                      });
                    }
                  },
                ),
              ),
            ),
            const SizedBox(width: 8),

            // Seller Filter Dropdown (actual)
            Container(
              height: 36,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              decoration: BoxDecoration(
                color: surfaceColor,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: borderColor),
              ),
              child: DropdownButtonHideUnderline(
                child: DropdownButton<String>(
                  value: activeSellerOption.key,
                  icon: const Icon(Icons.keyboard_arrow_down_rounded, size: 18),
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: isDark ? Colors.white : const Color(0xFF0F172A),
                  ),
                  dropdownColor: surfaceColor,
                  borderRadius: BorderRadius.circular(8),
                  items: sellerOptions.map((opt) {
                    final isAll = opt.key == 'All Sellers';
                    return DropdownMenuItem<String>(
                      value: opt.key,
                      child: SelectionContainer.disabled(
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (!isAll && opt.logoUrl != null && opt.logoUrl!.trim().isNotEmpty)
                              Container(
                                width: 20,
                                height: 20,
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(5),
                                  border: Border.all(color: const Color(0xFFE2E8F0)),
                                ),
                                clipBehavior: Clip.antiAlias,
                                padding: const EdgeInsets.all(1.5),
                                child: Image.network(
                                  opt.logoUrl!.trim(),
                                  fit: BoxFit.contain,
                                  errorBuilder: (_, __, ___) => const Icon(
                                    Icons.business_rounded,
                                    size: 13,
                                    color: Color(0xFF059669),
                                  ),
                                ),
                              )
                            else
                              Icon(
                                isAll ? Icons.storefront_rounded : Icons.business_rounded,
                                size: 15,
                                color: const Color(0xFF059669),
                              ),
                            const SizedBox(width: 7),
                            ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 160),
                              child: Text(
                                opt.label.length > 22 ? '${opt.label.substring(0, 21)}...' : opt.label,
                                overflow: TextOverflow.clip,
                                maxLines: 1,
                                softWrap: false,
                              ),
                            ),
                          if (opt.nonBranded) ...[
                            const SizedBox(width: 6),
                            const Text(
                              'Non-branded',
                              style: TextStyle(
                                fontSize: 10,
                                color: Color(0xFFD97706),
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                          if (opt.sellerId != null && opt.sellerId!.isNotEmpty && !isAll) ...[
                            const SizedBox(width: 6),
                            Tooltip(
                              message: 'Seller ID: ${opt.sellerId}',
                              child: Text(
                                '(ID: ${opt.sellerId!.length > 8 ? '${opt.sellerId!.substring(0, 8)}...' : opt.sellerId})',
                                style: TextStyle(
                                  fontSize: 10,
                                  color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                          ],
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                            decoration: BoxDecoration(
                              color: isDark ? const Color(0xFF1E293B) : const Color(0xFFF1F5F9),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: isDark ? const Color(0xFF334155) : const Color(0xFFCBD5E1),
                                width: 0.8,
                              ),
                            ),
                            child: Text(
                              '${opt.productCount}',
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                color: const Color(0xFF059669),
                              ),
                            ),
                          ),
                        ],
                        ),
                      ),
                    );
                  }).toList(),
                  onChanged: (val) {
                    if (val != null) {
                      setState(() {
                        _selectedSellerFilter = val;
                        if (sellerOptions.any((o) => o.key == val && o.nonBranded)) {
                          _selectedBrandFilter = 'All Brands';
                        }
                        _currentPage = 1;
                      });
                    }
                  },
                ),
              ),
            ),
            const SizedBox(width: 8),

            // Brand Filter Dropdown
            if (showBrandFilter) Container(
              height: 36,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              decoration: BoxDecoration(
                color: surfaceColor,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: borderColor),
              ),
              child: DropdownButtonHideUnderline(
                child: DropdownButton<String>(
                  value: activeBrandOption.key,
                  icon: const Icon(Icons.keyboard_arrow_down_rounded, size: 18),
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: isDark ? Colors.white : const Color(0xFF0F172A),
                  ),
                  dropdownColor: surfaceColor,
                  borderRadius: BorderRadius.circular(8),
                  items: brandOptions.map((opt) {
                    final isAll = opt.key == 'All Brands';
                    return DropdownMenuItem<String>(
                      value: opt.key,
                      child: SelectionContainer.disabled(
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (!isAll && opt.logoUrl != null && opt.logoUrl!.trim().isNotEmpty)
                              Container(
                                width: 20,
                                height: 20,
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(5),
                                  border: Border.all(color: const Color(0xFFE2E8F0)),
                                ),
                                clipBehavior: Clip.antiAlias,
                                padding: const EdgeInsets.all(1.5),
                                child: Image.network(
                                  opt.logoUrl!.trim(),
                                  fit: BoxFit.contain,
                                  errorBuilder: (_, _, _) => const Icon(
                                    Icons.verified_rounded,
                                    size: 13,
                                    color: Color(0xFF2563EB),
                                  ),
                                ),
                              )
                            else
                              const Icon(
                                Icons.verified_rounded,
                                size: 15,
                                color: Color(0xFF2563EB),
                              ),
                            const SizedBox(width: 7),
                            ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 160),
                              child: Text(
                                opt.label.length > 22 ? '${opt.label.substring(0, 21)}...' : opt.label,
                                overflow: TextOverflow.clip,
                                maxLines: 1,
                                softWrap: false,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                              decoration: BoxDecoration(
                                color: isDark ? const Color(0xFF1E293B) : const Color(0xFFF1F5F9),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: isDark ? const Color(0xFF334155) : const Color(0xFFCBD5E1),
                                  width: 0.8,
                                ),
                              ),
                              child: Text(
                                '${opt.productCount}',
                                style: GoogleFonts.plusJakartaSans(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                  color: const Color(0xFF2563EB),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  }).toList(),
                  onChanged: (val) {
                    if (val != null) {
                      setState(() {
                        _selectedBrandFilter = val;
                        _currentPage = 1;
                      });
                    }
                  },
                ),
              ),
            ),
            const SizedBox(width: 8),

            // Refresh Button
            Tooltip(
              message: 'Refresh Catalog & Images',
              child: InkWell(
                onTap: () {
                  final bloc = context.read<ProductBloc>();
                  bloc.add(FetchProducts(
                    page: productState.currentPage,
                    size: productState.pageSize,
                    isRefresh: true,
                  ));
                  bloc.add(const FetchAllCatalogProducts());
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        'Refreshing catalog from backend...',
                        style: GoogleFonts.plusJakartaSans(fontSize: 12, fontWeight: FontWeight.w600),
                      ),
                      duration: const Duration(seconds: 1),
                      behavior: SnackBarBehavior.floating,
                    ),
                  );
                },
                borderRadius: BorderRadius.circular(8),
                child: Container(
                  height: 36,
                  width: 36,
                  decoration: BoxDecoration(
                    color: surfaceColor,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: borderColor),
                  ),
                  child: Icon(
                    Icons.refresh_rounded,
                    size: 16,
                    color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),

            if (context.read<AuthBloc>().state.session?.isAdmin == true) ...[
              Tooltip(
                message: 'Sync all active products to Google Merchant Center',
                child: SizedBox(
                  height: 36,
                  child: OutlinedButton.icon(
                    onPressed: _isSyncingMerchant ? null : _syncToGoogleMerchant,
                    icon: _isSyncingMerchant
                        ? const SizedBox(
                            width: 13,
                            height: 13,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.cloud_sync_outlined, size: 15),
                    label: Text(
                      _isSyncingMerchant ? 'Syncing...' : 'Sync Merchant',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: isDark ? Colors.white : const Color(0xFF0F172A),
                      backgroundColor: surfaceColor,
                      side: BorderSide(color: borderColor),
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
            ],

            // Add Product Button
            SizedBox(
              height: 36,
              child: ElevatedButton.icon(
                onPressed: widget.onOpenAddProduct,
                icon: const Icon(Icons.add_rounded, size: 15),
                label: Text(
                  'Add Product',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF059669),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  elevation: 0,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                ),
              ),
            ),
          ],
        ),

        if (isLoading) ...[
          const SizedBox(height: 6),
          const ClipRRect(
            borderRadius: BorderRadius.all(Radius.circular(2)),
            child: LinearProgressIndicator(
              minHeight: 2.5,
              backgroundColor: Color(0x1A059669),
              color: Color(0xFF059669),
            ),
          ),
        ],

        if (hasError && productState.errorMessage != null) ...[
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: const Color(0xFFFEF2F2),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: const Color(0xFFFCA5A5)),
            ),
            child: Row(
              children: [
                const Icon(Icons.error_outline_rounded, size: 16, color: Color(0xFFDC2626)),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    productState.errorMessage!,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: const Color(0xFFB91C1C),
                    ),
                  ),
                ),
                TextButton(
                  onPressed: () => productBloc?.add(FetchProducts(
                    page: productState.currentPage,
                    size: productState.pageSize,
                  )),
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: Text(
                    'Retry',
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
        ],

        const SizedBox(height: 10),

        // Active Filter Banner (when any filter is active)
        if (hasActiveFilters) ...[
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: const Color(0xFF3B82F6).withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: const Color(0xFF3B82F6).withValues(alpha: 0.25)),
            ),
            child: Row(
              children: [
                const Icon(Icons.filter_alt_rounded, size: 16, color: Color(0xFF2563EB)),
                const SizedBox(width: 8),
                Expanded(
                  child: Text.rich(
                    TextSpan(
                      text: 'Active Filters: ',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF475569),
                      ),
                      children: [
                        if (activeSellerOption.key != 'All Sellers')
                          TextSpan(
                            text: 'Seller: ${activeSellerOption.label} • ',
                            style: GoogleFonts.plusJakartaSans(
                              fontWeight: FontWeight.w800,
                              color: isDark ? Colors.white : const Color(0xFF0F172A),
                            ),
                          ),
                        if (activeBrandOption.key != 'All Brands')
                          TextSpan(
                            text: 'Brand: ${activeBrandOption.label} • ',
                            style: GoogleFonts.plusJakartaSans(
                              fontWeight: FontWeight.w800,
                              color: isDark ? Colors.white : const Color(0xFF0F172A),
                            ),
                          ),
                        if (_selectedCategoryFilter != 'All')
                          TextSpan(
                            text: 'Category: $_selectedCategoryFilter • ',
                            style: GoogleFonts.plusJakartaSans(
                              fontWeight: FontWeight.w800,
                              color: isDark ? Colors.white : const Color(0xFF0F172A),
                            ),
                          ),
                        if (_selectedStockFilter != 'All Stock')
                          TextSpan(
                            text: 'Stock: $_selectedStockFilter • ',
                            style: GoogleFonts.plusJakartaSans(
                              fontWeight: FontWeight.w800,
                              color: isDark ? Colors.white : const Color(0xFF0F172A),
                            ),
                          ),
                        if (_selectedAvailabilityFilter != 'All Status')
                          TextSpan(
                            text: 'Status: $_selectedAvailabilityFilter • ',
                            style: GoogleFonts.plusJakartaSans(
                              fontWeight: FontWeight.w800,
                              color: isDark ? Colors.white : const Color(0xFF0F172A),
                            ),
                          ),
                        if (_searchQuery.isNotEmpty)
                          TextSpan(
                            text: 'Query: "$_searchQuery" • ',
                            style: GoogleFonts.plusJakartaSans(
                              fontWeight: FontWeight.w800,
                              color: isDark ? Colors.white : const Color(0xFF0F172A),
                            ),
                          ),
                        TextSpan(
                          text: '(${filtered.length} products found)',
                          style: GoogleFonts.plusJakartaSans(
                            color: const Color(0xFF2563EB),
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                InkWell(
                  onTap: () {
                    _searchController.clear();
                    setState(() {
                      _selectedSellerFilter = 'All Sellers';
                      _selectedBrandFilter = 'All Brands';
                      _selectedCategoryFilter = 'All';
                      _selectedStockFilter = 'All Stock';
                      _selectedAvailabilityFilter = 'All Status';
                      _searchQuery = '';
                      _currentPage = 1;
                    });
                  },
                  borderRadius: BorderRadius.circular(6),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.close_rounded, size: 14, color: Color(0xFF2563EB)),
                        const SizedBox(width: 4),
                        Text(
                          'Reset Filters',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: const Color(0xFF2563EB),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
        ],

        // Refined Category Filter Strip
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: surfaceColor,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: borderColor),
          ),
          child: Row(
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.filter_list_rounded,
                    size: 14,
                    color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    'By Category',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.2,
                      color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                    ),
                  ),
                ],
              ),
              Container(
                width: 1,
                height: 18,
                margin: const EdgeInsets.symmetric(horizontal: 10),
                color: borderColor,
              ),
              Expanded(
                child: Listener(
                  onPointerSignal: (event) {
                    if (event is PointerScrollEvent && _categoryFilterScrollController.hasClients) {
                      final delta = event.scrollDelta.dx != 0
                          ? event.scrollDelta.dx
                          : event.scrollDelta.dy;
                      final target = (_categoryFilterScrollController.offset + delta).clamp(
                        0.0,
                        _categoryFilterScrollController.position.maxScrollExtent,
                      );
                      _categoryFilterScrollController.jumpTo(target);
                    }
                  },
                  child: ScrollConfiguration(
                    behavior: ScrollConfiguration.of(context).copyWith(
                      dragDevices: {
                        PointerDeviceKind.touch,
                        PointerDeviceKind.mouse,
                        PointerDeviceKind.trackpad,
                      },
                    ),
                    child: SingleChildScrollView(
                      controller: _categoryFilterScrollController,
                      scrollDirection: Axis.horizontal,
                      physics: const BouncingScrollPhysics(),
                      child: Row(
                        children: categoryOptions.map((cat) {
                          final isSelected = _selectedCategoryFilter == cat;
                          final catItem = level0Categories
                              .where((c) => c.name.trim().toLowerCase() == cat.trim().toLowerCase())
                              .firstOrNull;
                          final hasEmoji = catItem != null && catItem.isEmojiIcon;
                          final labelText = hasEmoji ? '${catItem.effectiveIcon} $cat' : cat;
                          final catCount = cat == 'All'
                              ? totalCatalogCount
                              : catalog
                                  .where((p) => _matchesCategory(p, cat, level0Categories, categoryById))
                                  .length;

                          return Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: FilterChip(
                              showCheckmark: false,
                              elevation: 0,
                              pressElevation: 0,
                              surfaceTintColor: Colors.transparent,
                              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              shape: const StadiumBorder(),
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                              labelPadding: EdgeInsets.zero,
                              label: FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.center,
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      labelText,
                                      style: GoogleFonts.plusJakartaSans(
                                        fontSize: 12,
                                        fontWeight: isSelected ? FontWeight.w700 : FontWeight.w600,
                                        color: isSelected
                                            ? Colors.white
                                            : (isDark
                                                ? const Color(0xFFE2E8F0)
                                                : const Color(0xFF334155)),
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                                      decoration: BoxDecoration(
                                        color: isSelected
                                            ? Colors.white.withValues(alpha: 0.22)
                                            : (isDark
                                                ? Colors.white.withValues(alpha: 0.08)
                                                : const Color(0xFFE2E8F0)),
                                        borderRadius: BorderRadius.circular(999),
                                      ),
                                      child: Text(
                                        '$catCount',
                                        style: GoogleFonts.plusJakartaSans(
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.w700,
                                          color: isSelected
                                              ? Colors.white
                                              : (isDark
                                                  ? const Color(0xFF94A3B8)
                                                  : const Color(0xFF475569)),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              selected: isSelected,
                              selectedColor: const Color(0xFF059669),
                              backgroundColor: isDark
                                  ? const Color(0xFF0F172A).withValues(alpha: 0.45)
                                  : const Color(0xFFF8FAFC),
                              side: BorderSide(
                                color: isSelected ? const Color(0xFF059669) : borderColor,
                                width: 1,
                              ),
                              onSelected: (_) => setState(() {
                                _selectedCategoryFilter = cat;
                                _currentPage = 1;
                              }),
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),

        const SizedBox(height: 12),

        // High-Density Responsive Product Table Container
        Container(
          decoration: BoxDecoration(
            color: surfaceColor,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: borderColor),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Catalog Header Title Strip
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Row(
                        children: [
                          Flexible(
                            child: Text(
                              'Agricultural Catalog & Master Inventory',
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 14,
                                fontWeight: FontWeight.w800,
                                color: isDark ? Colors.white : const Color(0xFF0F172A),
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Builder(
                            builder: (context) {
                              final totalSkus = filtered.fold<int>(
                                0,
                                (sum, p) => sum + (p.variants.isNotEmpty ? p.variants.length : 1),
                              );
                              return Container(
                                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF059669).withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  '${filtered.length} Products • $totalSkus SKUs',
                                  style: GoogleFonts.plusJakartaSans(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w800,
                                    color: const Color(0xFF059669),
                                  ),
                                ),
                              );
                            },
                          ),
                          if (_sortColumn != 'default') ...[
                            const SizedBox(width: 8),
                            InkWell(
                              onTap: () => setState(() {
                                _sortColumn = 'default';
                                _sortAscending = true;
                              }),
                              borderRadius: BorderRadius.circular(6),
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                decoration: BoxDecoration(
                                  color: isDark ? const Color(0xFF1E293B) : const Color(0xFFF1F5F9),
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(
                                    color: const Color(0xFF059669).withValues(alpha: 0.4),
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      _sortAscending ? Icons.arrow_upward_rounded : Icons.arrow_downward_rounded,
                                      size: 11,
                                      color: const Color(0xFF059669),
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      'Sorted by ${_sortColumn.toUpperCase()} • Reset',
                                      style: GoogleFonts.plusJakartaSans(
                                        fontSize: 10,
                                        fontWeight: FontWeight.w700,
                                        color: const Color(0xFF059669),
                                      ),
                                    ),
                                    const SizedBox(width: 3),
                                    const Icon(Icons.close_rounded, size: 11, color: Color(0xFF059669)),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    if (widget.isWide)
                      Text(
                        'Multi-Tenant Marketplace Catalog',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: isDark ? const Color(0xFF64748B) : const Color(0xFF94A3B8),
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                  ],
                ),
              ),

              Divider(height: 1, color: borderColor),

              // Bulk Actions Bar (When items are selected)
              if (_selectedProductCodes.isNotEmpty) ...[
                Container(
                  color: isDark ? const Color(0xFF064E3B).withValues(alpha: 0.3) : const Color(0xFFECFDF5),
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          color: const Color(0xFF059669).withValues(alpha: 0.15),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(Icons.check_rounded, size: 14, color: Color(0xFF059669)),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '${_selectedProductCodes.length} product${_selectedProductCodes.length > 1 ? 's' : ''} selected',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: isDark ? const Color(0xFF34D399) : const Color(0xFF065F46),
                        ),
                      ),
                      const Spacer(),
                      if (_isBulkUpdatingStatus) ...[
                        const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          'Updating status...',
                          style: GoogleFonts.plusJakartaSans(fontSize: 11, fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(width: 8),
                      ] else ...[
                        TextButton.icon(
                          onPressed: () => _confirmBulkStatusChange('PUBLISHED'),
                          icon: const Icon(Icons.public_rounded, size: 14, color: Color(0xFF059669)),
                          label: Text(
                            'Publish',
                            style: GoogleFonts.plusJakartaSans(fontSize: 11, fontWeight: FontWeight.w700, color: const Color(0xFF059669)),
                          ),
                          style: TextButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                        ),
                        const SizedBox(width: 4),
                        TextButton.icon(
                          onPressed: () => _confirmBulkStatusChange('DRAFT'),
                          icon: const Icon(Icons.edit_note_rounded, size: 15, color: Color(0xFFD97706)),
                          label: Text(
                            'Move to Draft',
                            style: GoogleFonts.plusJakartaSans(fontSize: 11, fontWeight: FontWeight.w700, color: const Color(0xFFD97706)),
                          ),
                          style: TextButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                        ),
                        const SizedBox(width: 4),
                        TextButton.icon(
                          onPressed: () => _confirmBulkStatusChange('ARCHIVED'),
                          icon: const Icon(Icons.inventory_2_outlined, size: 14, color: Color(0xFF64748B)),
                          label: Text(
                            'Archive',
                            style: GoogleFonts.plusJakartaSans(fontSize: 11, fontWeight: FontWeight.w700, color: const Color(0xFF64748B)),
                          ),
                          style: TextButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                        ),
                        const SizedBox(width: 6),
                      ],
                      TextButton.icon(
                        onPressed: () {
                          setState(() {
                            for (final code in _selectedProductCodes) {
                              final idx = widget.products.indexWhere((p) => p.productCode == code);
                              if (idx != -1) {
                                final updated = widget.products[idx].copyWith(isAvailable: true);
                                widget.products[idx] = updated;
                                widget.onProductUpdated?.call(updated);
                              }
                            }
                          });
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                '${_selectedProductCodes.length} products marked as Active',
                                style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.w600),
                              ),
                              backgroundColor: const Color(0xFF059669),
                              duration: const Duration(seconds: 2),
                              behavior: SnackBarBehavior.floating,
                            ),
                          );
                        },
                        icon: const Icon(Icons.visibility_rounded, size: 14, color: Color(0xFF059669)),
                        label: Text(
                          'Mark Active',
                          style: GoogleFonts.plusJakartaSans(fontSize: 11, fontWeight: FontWeight.w700, color: const Color(0xFF059669)),
                        ),
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                      ),
                      const SizedBox(width: 6),
                      TextButton.icon(
                        onPressed: () {
                          setState(() {
                            for (final code in _selectedProductCodes) {
                              final idx = widget.products.indexWhere((p) => p.productCode == code);
                              if (idx != -1) {
                                final updated = widget.products[idx].copyWith(isAvailable: false);
                                widget.products[idx] = updated;
                                widget.onProductUpdated?.call(updated);
                              }
                            }
                          });
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                '${_selectedProductCodes.length} products marked as Hidden',
                                style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.w600),
                              ),
                              backgroundColor: const Color(0xFF475569),
                              duration: const Duration(seconds: 2),
                              behavior: SnackBarBehavior.floating,
                            ),
                          );
                        },
                        icon: const Icon(Icons.visibility_off_rounded, size: 14, color: Color(0xFFEF4444)),
                        label: Text(
                          'Mark Hidden',
                          style: GoogleFonts.plusJakartaSans(fontSize: 11, fontWeight: FontWeight.w700, color: const Color(0xFFEF4444)),
                        ),
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                      ),
                      const SizedBox(width: 6),
                      TextButton.icon(
                        onPressed: () => _confirmBulkPermanentDelete(context),
                        icon: const Icon(Icons.delete_forever_rounded, size: 14, color: Color(0xFFDC2626)),
                        label: Text(
                          'Delete (${_selectedProductCodes.length})',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: const Color(0xFFDC2626),
                          ),
                        ),
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                      ),
                      const SizedBox(width: 6),
                      TextButton(
                        onPressed: () => setState(() => _selectedProductCodes.clear()),
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        child: Text(
                          'Clear',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Divider(height: 1, color: borderColor),
              ],

              // Table Column Headers (For Wide/Desktop screens)
              if (widget.isWide)
                Container(
                  color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  child: Row(
                    children: [
                      // Select All Checkbox
                      SizedBox(
                        width: 24,
                        child: Checkbox(
                          value: paginatedProducts.isEmpty
                              ? false
                              : (paginatedProducts.every((p) => _selectedProductCodes.contains(p.productCode))
                                  ? true
                                  : (paginatedProducts.any((p) => _selectedProductCodes.contains(p.productCode))
                                      ? null
                                      : false)),
                          tristate: true,
                          visualDensity: VisualDensity.compact,
                          materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          activeColor: const Color(0xFF059669),
                          onChanged: (val) {
                            setState(() {
                              if (val == true) {
                                for (final p in paginatedProducts) {
                                  _selectedProductCodes.add(p.productCode);
                                }
                              } else {
                                for (final p in paginatedProducts) {
                                  _selectedProductCodes.remove(p.productCode);
                                }
                              }
                            });
                          },
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        flex: 6,
                        child: Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: _buildSortableColHeader('title', 'PRODUCT & COMPOSITION', isDark),
                        ),
                      ),
                      Expanded(
                        flex: 2,
                        child: Padding(
                          padding: const EdgeInsets.only(right: 12),
                          child: _buildSortableColHeader('sku', 'PRODUCT CODE / HSN', isDark),
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        flex: 2,
                        child: Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: _buildSortableColHeader('seller', 'SELLER / VENDOR', isDark),
                        ),
                      ),
                      Expanded(
                        flex: 2,
                        child: Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: _buildSortableColHeader('category', 'CATEGORY & PACK', isDark),
                        ),
                      ),
                      Expanded(
                        flex: 2,
                        child: Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: _buildSortableColHeader('price', 'PRICE / MRP', isDark),
                        ),
                      ),
                      Expanded(
                        flex: 2,
                        child: Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: _buildSortableColHeader('stock', 'STOCK LEVEL', isDark),
                        ),
                      ),
                      SizedBox(
                        width: 110,
                        child: _buildSortableColHeader('status', 'AVAILABILITY', isDark),
                      ),
                      const SizedBox(width: 12),
                      SizedBox(
                        width: 116,
                        child: _buildColHeader('STATUS', isDark),
                      ),
                      const SizedBox(width: 12),
                      SizedBox(
                        width: 88,
                        child: _buildColHeader('ACTIONS', isDark, alignRight: true),
                      ),
                    ],
                  ),
                ),

              if (widget.isWide) Divider(height: 1, color: borderColor),

              if (filtered.isEmpty)
                Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 48),
                    child: isLoading
                        ? Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const SizedBox(
                                width: 28,
                                height: 28,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.5,
                                  color: Color(0xFF059669),
                                ),
                              ),
                              const SizedBox(height: 14),
                              Text(
                                'Loading products from catalog...',
                                style: GoogleFonts.plusJakartaSans(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  color: isDark ? Colors.white : const Color(0xFF0F172A),
                                ),
                              ),
                            ],
                          )
                        : hasError
                            ? Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Container(
                                    padding: const EdgeInsets.all(12),
                                    decoration: const BoxDecoration(
                                      color: Color(0xFFFEF2F2),
                                      shape: BoxShape.circle,
                                    ),
                                    child: const Icon(
                                      Icons.cloud_off_rounded,
                                      size: 30,
                                      color: Color(0xFFDC2626),
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                  Text(
                                    productState.errorMessage ?? 'Connection timed out',
                                    style: GoogleFonts.plusJakartaSans(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                      color: isDark ? Colors.white : const Color(0xFF0F172A),
                                    ),
                                    textAlign: TextAlign.center,
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    'Cloud backend may have been on standby.\nTap Retry now that the service is active.',
                                    style: GoogleFonts.plusJakartaSans(
                                      fontSize: 11.5,
                                      color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                                    ),
                                    textAlign: TextAlign.center,
                                  ),
                                  const SizedBox(height: 16),
                                  ElevatedButton.icon(
                                    onPressed: () => productBloc?.add(FetchProducts(
                                      page: productState.currentPage,
                                      size: productState.pageSize,
                                      isRefresh: true,
                                    )),
                                    icon: const Icon(Icons.refresh_rounded, size: 16),
                                    label: Text(
                                      'Retry Connection',
                                      style: GoogleFonts.plusJakartaSans(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: const Color(0xFF059669),
                                      foregroundColor: Colors.white,
                                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                    ),
                                  ),
                                ],
                              )
                            : Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.search_off_rounded,
                                    size: 36,
                                    color: isDark ? const Color(0xFF64748B) : const Color(0xFF94A3B8),
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    hasActiveFilters
                                        ? 'No products matching your search criteria'
                                        : 'No products found in catalog',
                                    style: GoogleFonts.plusJakartaSans(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                      color: isDark ? Colors.white : const Color(0xFF0F172A),
                                    ),
                                  ),
                                ],
                              ),
                  ),
                )
              else
                ListView.separated(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: paginatedProducts.length,
                  separatorBuilder: (context, index) => Divider(height: 1, color: borderColor),
                  itemBuilder: (context, index) {
                    final p = paginatedProducts[index];
                    final isSelected = _selectedProductCodes.contains(p.productCode);
                    final sellerName = _resolveSellerName(p, activeSellers);
                    final sellerPhone = _resolveSellerPhoneNumber(p, activeSellers, sellerBloc);
                    final catColor = _getCategoryColor(p.category);

                    return widget.isWide
                        ? ProductTableRow(
                            key: ValueKey(p.id.isNotEmpty ? p.id : p.productCode),
                            product: p,
                            isSelected: isSelected,
                            sellerName: sellerName,
                            sellerPhoneNumber: sellerPhone,
                            categoryColor: catColor,
                            isDark: isDark,
                            borderColor: borderColor,
                            onTap: () => widget.onOpenProductDetails(p, editMode: false),
                            onToggleSelect: (selected) {
                              setState(() {
                                if (selected) {
                                  _selectedProductCodes.add(p.productCode);
                                } else {
                                  _selectedProductCodes.remove(p.productCode);
                                }
                              });
                            },
                            onSelectSeller: (name) => setState(() {
                              _selectedSellerFilter = name;
                              _currentPage = 1;
                            }),
                            onToggleStatus: () => _toggleProductAvailability(p),
                            onToggleAvailability: () => _toggleProductAvailability(p),
                            onChangePublicationStatus: (newStatus) => _confirmAndChangeProductStatus(p, newStatus),
                            isUpdatingStatus: _updatingStatusProductIds.contains(p.id),
                            onDelete: () => _confirmPermanentDelete(context, p),
                            onView: () => widget.onOpenProductDetails(p, editMode: false),
                            onEdit: () => widget.onOpenProductDetails(p, editMode: true),
                          )
                        : ProductMobileCard(
                            product: p,
                            isSelected: isSelected,
                            sellerName: sellerName,
                            categoryColor: catColor,
                            isDark: isDark,
                            borderColor: borderColor,
                            onTap: () => widget.onOpenProductDetails(p, editMode: false),
                            onToggleSelect: (selected) {
                              setState(() {
                                if (selected) {
                                  _selectedProductCodes.add(p.productCode);
                                } else {
                                  _selectedProductCodes.remove(p.productCode);
                                }
                              });
                            },
                            onSelectSeller: (name) => setState(() {
                              _selectedSellerFilter = name;
                              _currentPage = 1;
                            }),
                            onChangePublicationStatus: (newStatus) => _confirmAndChangeProductStatus(p, newStatus),
                            isUpdatingStatus: _updatingStatusProductIds.contains(p.id),
                            onDelete: () => _confirmPermanentDelete(context, p),
                            onView: () => widget.onOpenProductDetails(p, editMode: false),
                            onEdit: () => widget.onOpenProductDetails(p, editMode: true),
                          );
                  },
                ),

              // Enterprise Pagination Footer
              if (filtered.isNotEmpty)
                PaginationFooter(
                  totalItems: totalItems,
                  totalPages: totalPages,
                  currentPage: safePage,
                  rowsPerPage: activeRowsPerPage,
                  rowsPerPageOptions: _rowsPerPageOptions,
                  startIndex: startIndex,
                  endIndex: endIndex,
                  isDark: isDark,
                  surfaceColor: surfaceColor,
                  borderColor: borderColor,
                  isWide: widget.isWide,
                  onPageChanged: (newPage) {
                    if (isServerPaginated && productBloc != null) {
                      productBloc.add(FetchProducts(
                        page: newPage - 1,
                        size: activeRowsPerPage,
                      ));
                    } else {
                      setState(() => _currentPage = newPage);
                    }
                  },
                  onRowsPerPageChanged: (newRows) {
                    setState(() {
                      _rowsPerPage = newRows;
                      _currentPage = 1;
                    });
                    if (isServerPaginated && productBloc != null) {
                      productBloc.add(FetchProducts(
                        page: 0,
                        size: newRows,
                      ));
                    }
                  },
                ),
            ],
          ),
        ),
      ],
    );
  }

  // Sortable Column Header Widget with indicator
  Widget _buildSortableColHeader(
    String colKey,
    String title,
    bool isDark, {
    bool alignRight = false,
  }) {
    final isSorted = _sortColumn == colKey;
    final tooltipMsg = isSorted
        ? (_sortAscending ? 'Sorted Ascending (Click for Descending)' : 'Sorted Descending (Click to reset to original order)')
        : 'Click to sort';

    return Tooltip(
      message: tooltipMsg,
      waitDuration: const Duration(milliseconds: 300),
      child: InkWell(
        onTap: () {
          setState(() {
            if (_sortColumn == colKey) {
              if (_sortAscending) {
                _sortAscending = false;
              } else {
                // 3rd click: Reset to default original order
                _sortColumn = 'default';
                _sortAscending = true;
              }
            } else {
              _sortColumn = colKey;
              _sortAscending = true;
            }
          });
        },
      borderRadius: BorderRadius.circular(4),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(
          mainAxisAlignment: alignRight ? MainAxisAlignment.end : MainAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: Text(
                title,
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 10,
                  fontWeight: isSorted ? FontWeight.w900 : FontWeight.w800,
                  letterSpacing: 0.6,
                  color: isSorted
                      ? const Color(0xFF059669)
                      : (isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B)),
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: 3),
            Icon(
              isSorted
                  ? (_sortAscending ? Icons.arrow_upward_rounded : Icons.arrow_downward_rounded)
                  : Icons.unfold_more_rounded,
              size: 11,
              color: isSorted
                  ? const Color(0xFF059669)
                  : (isDark ? const Color(0xFF475569) : const Color(0xFF94A3B8)),
            ),
          ],
        ),
      ),
    ),
  );
}

  // Column Header Widget with alignment
  Widget _buildColHeader(String title, bool isDark, {bool alignRight = false}) {
    return Align(
      alignment: alignRight ? Alignment.centerRight : Alignment.centerLeft,
      child: Text(
        title,
        style: GoogleFonts.plusJakartaSans(
          fontSize: 10,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.6,
          color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
        ),
      ),
    );
  }


}
