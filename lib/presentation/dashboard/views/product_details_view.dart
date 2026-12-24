import 'dart:async';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import '../../../core/models/admin_brand.dart';
import '../../../core/models/admin_user.dart';
import '../../../core/models/category.dart';
import '../../../core/models/collection.dart';
import '../../../core/models/product.dart';
import '../../../core/utils/file_download_helper.dart';
import '../../../core/utils/product_save_checks.dart';
import '../../../data/services/brand_admin_api_service.dart';
import '../../../logic/admin_user/seller_bloc.dart';
import '../../../logic/auth/auth_bloc.dart';
import '../../../logic/category/category_bloc.dart';
import '../../../logic/category/category_event.dart';
import '../../../logic/collection/collection_bloc.dart';
import '../../../logic/collection/collection_event.dart';
import '../../../logic/product/product_bloc.dart';
import '../../../logic/product/product_event.dart';
import '../widgets/app_product_image.dart';
import '../widgets/app_html_editor.dart';
import '../widgets/product_save_warnings_dialog.dart';
import '../widgets/product_seo_card.dart';
import '../widgets/technical_name_selector.dart';
import '../widgets/variant_label_selector.dart';
import '../widgets/variant_live_pricing.dart';

class ProductImageUploadItem {
  final String name;
  final List<int> bytes;

  const ProductImageUploadItem({required this.name, required this.bytes});
}

class ProductDetailsView extends StatefulWidget {
  final Product product;
  final VoidCallback onBack;
  final FutureOr<bool> Function(Product updatedProduct)? onProductUpdated;
  final FutureOr<bool> Function(Product newProduct, [List<ProductImageUploadItem>? pendingImages])? onProductCreated;
  final bool startInEditMode;
  final bool isCreateMode;

  const ProductDetailsView({
    super.key,
    required this.product,
    required this.onBack,
    this.onProductUpdated,
    this.onProductCreated,
    this.startInEditMode = false,
    this.isCreateMode = false,
  });

  @override
  State<ProductDetailsView> createState() => _ProductDetailsViewState();
}

class _ProductDetailsViewState extends State<ProductDetailsView> {
  late Product _currentProduct;
  late bool _isEditing;

  // Form Controllers for editing
  late TextEditingController _titleController;
  late TextEditingController _brandNameController;
  late TextEditingController _techNameController;
  late TextEditingController _productCodeController;
  late TextEditingController _hsnCodeController;
  late TextEditingController _vendorController;
  late TextEditingController _categoryController;
  late TextEditingController _collectionsController;
  late TextEditingController _subCollectionsController;
  late TextEditingController _descriptionController;
  ProductSeoEditor? _seoEditor;
  late TextEditingController _techContentController;
  late TextEditingController _featuresController;
  late TextEditingController _benefitsController;
  late TextEditingController _modeOfActionController;
  late TextEditingController _suitableCropController;
  late TextEditingController _targetPestsController;
  late TextEditingController _targetDiseasesController;
  late TextEditingController _dosageController;
  late TextEditingController _appMethodController;
  late TextEditingController _variantSkuController;
  late TextEditingController _variantController;
  late TextEditingController _packSizeController;
  late TextEditingController _unitController;
  late TextEditingController _packQuantityController;
  late TextEditingController _displayRateController;
  late TextEditingController _printedMrpController;
  late TextEditingController _courierChargesController;
  late TextEditingController _codChargeController;
  late TextEditingController _paymentMethodController;
  late TextEditingController _commissionController;
  late TextEditingController _gstController;
  late TextEditingController _shippedByController;
  late TextEditingController _shippingThroughController;
  late TextEditingController _swgController;
  late TextEditingController _stockController;
  late TextEditingController _ratingsController;
  late TextEditingController _refundPolicyController;
  late TextEditingController _weightController;
  late TextEditingController _weightUnitController;
  late TextEditingController _dimLengthController;
  late TextEditingController _dimWidthController;
  late TextEditingController _dimHeightController;
  String _selectedDimensionUnit = 'cm';
  double _defaultTechnicalCommission = 0.0;
  double _dealerCommission = 0.0;

  /// The open pack as it was loaded, and what its fields showed then. Fields round what they
  /// show, so a field that still shows its loaded text keeps the exact stored number.
  ProductVariant? _loadedPack;
  final Map<TextEditingController, String> _loadedTexts = {};
  String? _loadedDimensionUnit;
  String? _loadedGstText;
  String? _loadedRatingsText;

  double get _activeDefaultCommission =>
      !_editIsMarketplace ? _dealerCommission : _defaultTechnicalCommission;

  String _selectedSellerId = '';
  String _selectedSellerName = '';
  String _selectedCategoryId = '';
  String _selectedCategoryName = '';
  String _selectedMainCategoryId = '';
  String _selectedMainCategoryName = '';
  List<String> _selectedSubCategoryIds = [];
  List<String> _selectedSubCategoryNames = [];
  List<String> _selectedCollectionIds = [];
  List<String> _selectedCollectionNames = [];
  List<String> _selectedSubCollectionIds = [];
  List<String> _selectedSubCollectionNames = [];

  final List<ProductImageUploadItem> _pendingImages = [];
  final Set<String> _pendingDeleteImageIds = {};
  int _activePreviewImageIndex = 0;
  bool _isDownloadingImage = false;

  late bool _editIsAvailable;
  late bool _editIsMarketplace;
  // late bool _editIsFeatured; // isFeatured temporarily commented out

  int _selectedVariantIndex = 0;
  List<ProductVariant> _workingVariants = [];
  final ScrollController _variantScrollController = ScrollController();
  bool _isSaving = false;
  DateTime? _lastSaveClickTime;
  bool _pointerDownOnSave = false;
  bool _collectionsHydrated = false;

  List<AdminBrand> _brands = BrandAdminApiService.instance.cachedBrands;

  @override
  void initState() {
    super.initState();
    _currentProduct = widget.product;
    _isEditing = widget.startInEditMode || widget.isCreateMode;
    _initControllers(_currentProduct);
    _loadBrands();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      try {
        final catBloc = context.read<CategoryBloc>();
        if (catBloc.state.allCategories.isEmpty) {
          catBloc.add(const FetchCategories());
        } else {
          _hydrateCategory(catBloc.state.allCategories);
        }
      } catch (_) {}
      try {
        final colBloc = context.read<CollectionBloc>();
        if (colBloc.state.collections.isEmpty) {
          colBloc.add(const FetchCollections());
        } else {
          _hydrateCollections(colBloc.state.collections);
        }
      } catch (_) {}
    });
  }

  void _hydrateCategory(List<CategoryItem> categories) {
    if ((_selectedCategoryId.isEmpty && _selectedSubCategoryIds.isEmpty) ||
        _selectedMainCategoryId.isNotEmpty) {
      return;
    }
    final targetIds = <String>{
      ..._selectedSubCategoryIds,
      if (_selectedCategoryId.isNotEmpty) _selectedCategoryId,
    };
    final matchedItems = categories.where((c) => targetIds.contains(c.id)).toList();
    if (matchedItems.isEmpty) return;

    String resolvedMainId = '';
    String resolvedMainName = '';
    final resolvedSubIds = <String>[];
    final resolvedSubNames = <String>[];

    for (final item in matchedItems) {
      if (item.level == 1 && item.parentId != null && item.parentId!.isNotEmpty) {
        if (resolvedMainId.isEmpty) {
          final parent = categories.where((c) => c.id == item.parentId).firstOrNull;
          resolvedMainId = parent?.id ?? '';
          resolvedMainName = parent?.name ?? '';
        }
        if (!resolvedSubIds.contains(item.id)) {
          resolvedSubIds.add(item.id);
          resolvedSubNames.add(item.name);
        }
      } else if (item.level == 0 && resolvedMainId.isEmpty) {
        resolvedMainId = item.id;
        resolvedMainName = item.name;
      }
    }

    if (!mounted) return;
    setState(() {
      _selectedMainCategoryId = resolvedMainId;
      _selectedMainCategoryName = resolvedMainName;
      _selectedSubCategoryIds = resolvedSubIds;
      _selectedSubCategoryNames = resolvedSubNames;
      _selectedCategoryName = resolvedSubNames.isNotEmpty
          ? (resolvedMainName.isNotEmpty
              ? '$resolvedMainName > ${resolvedSubNames.join(", ")}'
              : resolvedSubNames.join(', '))
          : resolvedMainName;
      _categoryController.text = _selectedCategoryName;
    });
  }

  void _hydrateCollections(List<CollectionItem> collections) {
    if (_collectionsHydrated || collections.isEmpty) return;
    _collectionsHydrated = true;

    final allIds = <String>{
      ..._currentProduct.assignedCollections,
      ..._currentProduct.collectionIds,
      ..._selectedCollectionIds,
      ..._selectedSubCollectionIds,
      ..._currentProduct.subCollectionIds,
    };

    if (allIds.isEmpty && _selectedCollectionNames.isEmpty && _selectedSubCollectionNames.isEmpty) {
      return;
    }

    final resolvedColIds = <String>[];
    final resolvedColNames = <String>[];
    final resolvedSubIds = <String>[];
    final resolvedSubNames = <String>[];

    for (final col in collections) {
      final colMatched = allIds.contains(col.id) || _selectedCollectionNames.contains(col.name);
      bool hasMatchedSub = false;
      for (final sub in col.subCollections) {
        if (allIds.contains(sub.id) || _selectedSubCollectionNames.contains(sub.name)) {
          hasMatchedSub = true;
          if (!resolvedSubIds.contains(sub.id)) {
            resolvedSubIds.add(sub.id);
            resolvedSubNames.add(sub.name);
          }
        }
      }

      if (colMatched || hasMatchedSub) {
        if (!resolvedColIds.contains(col.id)) {
          resolvedColIds.add(col.id);
          resolvedColNames.add(col.name);
        }
      }
    }

    if (!mounted) return;
    setState(() {
      _selectedCollectionIds = resolvedColIds;
      _selectedCollectionNames = resolvedColNames;
      _collectionsController.text = resolvedColNames.join(', ');
      _selectedSubCollectionIds = resolvedSubIds;
      _selectedSubCollectionNames = resolvedSubNames;
      _subCollectionsController.text = resolvedSubNames.join(', ');
    });
  }

  void _initControllers(Product p) {
    // Dispose the previous editor after this frame, once its card has unmounted.
    final previousSeoEditor = _seoEditor;
    if (previousSeoEditor != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => previousSeoEditor.dispose());
    }
    _seoEditor = ProductSeoEditor.from(p.seo);
    if (widget.isCreateMode) {
      _workingVariants = [
        const ProductVariant(
          id: 'var_default_1',
          displayOrder: 1,
          isDefault: true,
          label: '',
          unit: '',
          packSize: 0,
          packQuantity: 0,
          packUnit: 'bottle',
          shippedBy: '',
          displayRate: 0.0,
          printedMrp: 0.0,
          discountRs: 0.0,
          gstPercentage: 0.0,
          discountPercentage: 0.0,
          stock: 0,
          pricePerBaseUnit: 0.0,
        ),
      ];
      _selectedVariantIndex = 0;

      _titleController = TextEditingController();
      _brandNameController = TextEditingController();
      _techNameController = TextEditingController();
      _productCodeController = TextEditingController();
      _hsnCodeController = TextEditingController();
      _vendorController = TextEditingController();
      _categoryController = TextEditingController();
      _collectionsController = TextEditingController();
      _subCollectionsController = TextEditingController();
      _descriptionController = TextEditingController();
      _techContentController = TextEditingController();
      _featuresController = TextEditingController();
      _benefitsController = TextEditingController();
      _modeOfActionController = TextEditingController();
      _suitableCropController = TextEditingController();
      _targetPestsController = TextEditingController();
      _targetDiseasesController = TextEditingController();
      _dosageController = TextEditingController();
      _appMethodController = TextEditingController();
      _variantSkuController = TextEditingController();
      _variantController = TextEditingController();
      _packSizeController = TextEditingController();
      _unitController = TextEditingController();
      _packQuantityController = TextEditingController();
      _displayRateController = TextEditingController();
      _printedMrpController = TextEditingController();
      _courierChargesController = TextEditingController();
      _codChargeController = TextEditingController(text: '60');
      _paymentMethodController = TextEditingController();
      _commissionController = TextEditingController();
      _gstController = TextEditingController();
      _shippedByController = TextEditingController(text: 'essentialbiocropscience');
      _shippingThroughController = TextEditingController();
      _swgController = TextEditingController();
      _stockController = TextEditingController();
      _ratingsController = TextEditingController();
      _refundPolicyController = TextEditingController();
      _weightController = TextEditingController();
      _weightUnitController = TextEditingController();
      _dimLengthController = TextEditingController();
      _dimWidthController = TextEditingController();
      _dimHeightController = TextEditingController();
      _selectedDimensionUnit = 'cm';

      _selectedSellerId = p.sellerId;
      _selectedSellerName = p.sellerName.isNotEmpty ? p.sellerName : p.vendor;
      _selectedCategoryId = p.categoryId;
      _selectedCategoryName = p.category;
      _selectedMainCategoryId = '';
      _selectedMainCategoryName = '';
      _selectedSubCategoryIds = List<String>.from(p.subCategoryIds);
      _selectedSubCategoryNames = [];
      _selectedCollectionIds = List<String>.from(p.collectionIds);
      if (p.collections.isNotEmpty) {
        _selectedCollectionNames = p.collections
            .split(',')
            .map((e) => e.trim())
            .where((e) => e.isNotEmpty)
            .toList();
      } else {
        _selectedCollectionNames = [];
      }
      if (_selectedCollectionIds.isEmpty && p.assignedCollections.isNotEmpty) {
        _selectedCollectionIds = List<String>.from(p.assignedCollections);
      }
      _selectedSubCollectionIds = List<String>.from(p.subCollectionIds);
      _selectedSubCollectionNames = p.subCollections.isNotEmpty
          ? p.subCollections.split(',').map((e) => e.trim()).where((e) => e.isNotEmpty).toList()
          : [];

      _editIsAvailable = true;
      _editIsMarketplace = p.isMarketplace;
      return;
    }

    _workingVariants = List.from(p.variants);
    final defIdx = _workingVariants.indexWhere((v) => v.isDefault);
    _selectedVariantIndex = defIdx != -1 ? defIdx : 0;
    final initialVar = _workingVariants.isNotEmpty ? _workingVariants[_selectedVariantIndex] : null;

    _titleController = TextEditingController(text: p.title);
    _brandNameController = TextEditingController(text: p.brandName);
    _techNameController = TextEditingController(text: p.technicalName);
    _productCodeController = TextEditingController(text: p.productCode);
    _hsnCodeController = TextEditingController(text: p.hsnCode);
    _vendorController = TextEditingController(text: p.sellerName.isNotEmpty ? p.sellerName : p.vendor);
    _categoryController = TextEditingController(text: p.category);
    _collectionsController = TextEditingController(text: p.collections);
    _subCollectionsController = TextEditingController(text: p.subCollections);
    _descriptionController = TextEditingController(text: p.description);
    _techContentController = TextEditingController(text: p.technicalContent);
    _featuresController = TextEditingController(text: p.features);
    _benefitsController = TextEditingController(text: p.benefits);
    _modeOfActionController = TextEditingController(text: p.modeOfAction);
    _suitableCropController = TextEditingController(text: p.suitableCrop);
    _targetPestsController = TextEditingController(text: p.targetPests);
    _targetDiseasesController = TextEditingController(text: p.targetDiseases);
    _dosageController = TextEditingController(text: p.dosage);
    _appMethodController = TextEditingController(text: p.applicationMethod);
    _variantSkuController = TextEditingController(text: initialVar?.sku ?? '');
    _variantController = TextEditingController(text: initialVar?.label ?? p.variant);
    _packSizeController = TextEditingController(text: (initialVar != null ? initialVar.packSize : (int.tryParse(p.packSize) ?? 1)).toString());
    _unitController = TextEditingController(text: initialVar?.unit ?? p.unit);
    _packQuantityController = TextEditingController(text: (initialVar?.packQuantity ?? 0).toString());
    final initRate = initialVar?.displayRate ?? p.displayRate;
    final initMrp = initialVar?.printedMrp ?? p.printedMrp;
    _displayRateController = TextEditingController(text: _amountText(initRate));
    _printedMrpController = TextEditingController(text: _amountText(initMrp));
    _courierChargesController = TextEditingController(
      text: _amountText(initialVar?.courierCharges ?? 0),
    );
    _codChargeController = TextEditingController(
      text: _amountText(initialVar != null && initialVar.codCharge > 0
          ? initialVar.codCharge
          : LivePriceCalculation.fixedCodAndBankCharge),
    );
    _paymentMethodController = TextEditingController(
      text: kPaymentMethodOptions.contains(initialVar?.paymentMethod)
          ? initialVar!.paymentMethod
          : '',
    );
    _shippingThroughController = TextEditingController(
      text: kShippingThroughOptions.contains(initialVar?.shippingThrough)
          ? initialVar!.shippingThrough
          : '',
    );
    _defaultTechnicalCommission =
        (initialVar != null && initialVar.commissionPercentage > 0)
            ? initialVar.commissionPercentage
            : 0.0;
    _commissionController = TextEditingController(
      text: _amountText(_defaultTechnicalCommission),
    );
    _gstController = TextEditingController(text: (initialVar?.gstPercentage ?? p.gst).round().toString());
    _shippedByController = TextEditingController(
      text: (initialVar?.shippedBy == 'essentialbiocropscience')
          ? initialVar!.shippedBy
          : 'essentialbiocropscience',
    );
    _swgController = TextEditingController(
      text: (initialVar != null && initialVar.swg > 0)
          ? _amountText(initialVar.swg)
          : p.swg,
    );
    _stockController = TextEditingController(text: (initialVar?.stock ?? p.stock).toString());
    _ratingsController = TextEditingController(text: p.ratings > 0 ? p.ratings.toStringAsFixed(1) : '');
    _refundPolicyController = TextEditingController(text: p.refundPolicy);
    final initWeight = (initialVar != null && initialVar.productWeight > 0)
        ? initialVar.productWeight
        : p.productWeight;
    _weightController = TextEditingController(
      text: _amountText(initWeight),
    );
    _weightUnitController = TextEditingController(text: 'g');
    final initDims = (initialVar != null && initialVar.dimensions.length > 0)
        ? initialVar.dimensions
        : p.productDimensions;
    _dimLengthController = TextEditingController(
      text: _amountText(initDims.length),
    );
    _dimWidthController = TextEditingController(
      text: _amountText(initDims.width),
    );
    _dimHeightController = TextEditingController(
      text: _amountText(initDims.height),
    );
    final rawDimUnit = initDims.unit.trim().toLowerCase();
    _selectedDimensionUnit =
        const ['cm', 'inch', 'mm'].contains(rawDimUnit) ? rawDimUnit : 'cm';

    _selectedSellerId = p.sellerId;
    _selectedSellerName = p.sellerName.isNotEmpty ? p.sellerName : p.vendor;
    _selectedCategoryId = p.categoryId;
    _selectedCategoryName = p.category;
    _selectedMainCategoryId = '';
    _selectedMainCategoryName = '';
    _selectedSubCategoryIds = List<String>.from(p.subCategoryIds);
    _selectedSubCategoryNames = [];
    _collectionsHydrated = false;
    _selectedCollectionIds = List<String>.from(p.collectionIds);
    if (p.collections.isNotEmpty) {
      _selectedCollectionNames = p.collections
          .split(',')
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList();
    } else {
      _selectedCollectionNames = [];
    }
    if (_selectedCollectionIds.isEmpty && p.assignedCollections.isNotEmpty) {
      _selectedCollectionIds = List<String>.from(p.assignedCollections);
    }
    _selectedSubCollectionIds = List<String>.from(p.subCollectionIds);
    _selectedSubCollectionNames = p.subCollections.isNotEmpty
        ? p.subCollections.split(',').map((e) => e.trim()).where((e) => e.isNotEmpty).toList()
        : [];
    _editIsAvailable = p.isAvailable;
    _editIsMarketplace = p.isMarketplace;
    if (_selectedSellerId.isNotEmpty) {
      try {
        final sellerState = context.read<SellerBloc>().state;
        final matchedSeller = sellerState.users.where((s) => s.id == _selectedSellerId).firstOrNull;
        if (matchedSeller != null) {
          if (matchedSeller.pricingModel == 'DEALER_COMMISSION') {
            _showDealerCommission(matchedSeller);
          } else {
            _editIsMarketplace = true;
            _dealerCommission = 0.0;
          }
        }
      } catch (_) {}
    }
    _rememberLoadedPack(initialVar);
    _loadedGstText = _gstController.text;
    _loadedRatingsText = _ratingsController.text;
    // _editIsFeatured = p.isFeatured;
  }

  void _resetControllers() {
    _initControllers(_currentProduct);
  }

  /// The amount without rounding rupees; empty when there is none.
  String _amountText(double amount) {
    if (amount <= 0) return '';
    return amount.toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '');
  }

  void _rememberLoadedPack(ProductVariant? pack) {
    _loadedPack = pack;
    _loadedTexts.clear();
    if (pack == null) return;
    for (final c in [
      _displayRateController,
      _printedMrpController,
      _courierChargesController,
      _codChargeController,
      _commissionController,
      _swgController,
      _weightController,
      _dimLengthController,
      _dimWidthController,
      _dimHeightController,
    ]) {
      _loadedTexts[c] = c.text;
    }
    _loadedDimensionUnit = _selectedDimensionUnit;
  }

  /// Makes the shown amounts count even where they equal what was loaded, because a new price
  /// was just worked out from them.
  void _useShownAmounts(List<TextEditingController> fields) => fields.forEach(_loadedTexts.remove);

  bool _isUntouched(TextEditingController field) => _loadedTexts[field] == field.text;

  double _amountOf(TextEditingController field, double Function(ProductVariant) stored) =>
      _isUntouched(field) ? stored(_loadedPack!) : (double.tryParse(field.text.trim()) ?? 0.0);

  /// Opens a dealer's product in dealer mode without working out any amount again.
  void _showDealerCommission(AdminUser seller) {
    final untouched = _isUntouched(_commissionController);
    _editIsMarketplace = false;
    _dealerCommission = seller.commissionPercentage;
    _commissionController.text = _dealerCommission > 0 ? _amountText(_dealerCommission) : '0';
    if (untouched) _loadedTexts[_commissionController] = _commissionController.text;
  }

  void _syncCurrentVariantFromControllers() {
    if (_workingVariants.isEmpty || _selectedVariantIndex >= _workingVariants.length) return;
    final cur = _workingVariants[_selectedVariantIndex];
    final disp = _amountOf(_displayRateController, (v) => v.displayRate);
    final mrp = _amountOf(_printedMrpController, (v) => v.printedMrp);
    final courier = _amountOf(_courierChargesController, (v) => v.courierCharges);
    final cod = _amountOf(_codChargeController, (v) => v.codCharge);
    final commission = _amountOf(_commissionController, (v) => v.commissionPercentage);
    // A pack without a weight shows the product's weight, which then becomes the pack's.
    final weight = (_loadedPack?.productWeight ?? 0) > 0
        ? _amountOf(_weightController, (v) => v.productWeight)
        : (double.tryParse(_weightController.text.trim()) ?? 0.0);
    final sameDimensions = _selectedDimensionUnit == _loadedDimensionUnit &&
        [_dimLengthController, _dimWidthController, _dimHeightController].every(_isUntouched);
    final st = int.tryParse(_stockController.text.trim()) ?? 0;
    final psDouble = double.tryParse(_packSizeController.text.trim()) ?? 0.0;
    final ps = psDouble > 0 ? (psDouble < 1 ? 1 : psDouble.round()) : 0;
    final pq = int.tryParse(_packQuantityController.text.trim()) ?? 0;
    final unit = _normalizeUnit(_unitController.text);
    final disc = (mrp > disp) ? (mrp - disp) : 0.0;
    final discPct = mrp > 0 ? (disc / mrp * 100) : 0.0;
    final totalBase = (psDouble > 0 && pq > 0) ? (psDouble * pq).round() : cur.totalBaseQuantity;
    final pricePerBase = totalBase > 0 ? (disp / totalBase) : 0.0;

    _workingVariants[_selectedVariantIndex] = cur.copyWith(
      sku: _variantSkuController.text.trim().isNotEmpty ? _variantSkuController.text.trim() : cur.sku,
      label: _variantController.text.trim(),
      packSize: ps,
      unit: unit,
      packQuantity: pq,
      totalBaseQuantity: totalBase,
      totalBaseUnit: unit,
      pricePerBaseUnit: pricePerBase,
      displayRate: disp,
      printedMrp: mrp,
      courierCharges: courier,
      codCharge: cod,
      paymentMethod: kPaymentMethodOptions.contains(_paymentMethodController.text.trim())
          ? _paymentMethodController.text.trim()
          : '',
      shippingThrough: kShippingThroughOptions.contains(_shippingThroughController.text.trim())
          ? _shippingThroughController.text.trim()
          : '',
      discountRs: disc,
      discountPercentage: discPct,
      stock: st,
      commissionPercentage: commission,
      swg: _amountOf(_swgController, (v) => v.swg),
      productWeight: weight,
      productWeightUnit: 'g',
      dimensions: sameDimensions
          ? _loadedPack!.dimensions
          : _buildNormalizedDimensions(fallback: cur.dimensions),
      shippedBy: _shippedByController.text.trim(),
    );
  }

  ProductDimensions _buildNormalizedDimensions({ProductDimensions? fallback}) {
    final l = double.tryParse(_dimLengthController.text.trim()) ?? 0.0;
    final w = double.tryParse(_dimWidthController.text.trim()) ?? 0.0;
    final h = double.tryParse(_dimHeightController.text.trim()) ?? 0.0;
    if (l <= 0 && w <= 0 && h <= 0) {
      return fallback ?? const ProductDimensions();
    }
    final factor = _selectedDimensionUnit == 'inch'
        ? 2.54
        : (_selectedDimensionUnit == 'mm' ? 0.1 : 1.0);
    return ProductDimensions(
      length: l > 0 ? l * factor : 0.0,
      width: w > 0 ? w * factor : 0.0,
      height: h > 0 ? h * factor : 0.0,
      unit: 'cm',
    );
  }

  void _recalculateCourierFromWeight() {
    if (!_editIsMarketplace) {
      _courierChargesController.text = '';
      return;
    }
    final weight = double.tryParse(_weightController.text.trim()) ?? 0.0;
    if (weight > 0) {
      final courier = LivePriceCalculation.computeCourierChargeFromWeightGrams(weight);
      _courierChargesController.text = courier.round().toString();
    } else {
      _courierChargesController.text = '';
    }
  }

  void _recalculateSellingRate() {
    if (!_editIsMarketplace) return;
    if (_courierChargesController.text.trim().isEmpty) _recalculateCourierFromWeight();
    _useShownAmounts([
      _swgController,
      _commissionController,
      _courierChargesController,
      _codChargeController,
      _displayRateController,
    ]);
    final swg = double.tryParse(_swgController.text.trim()) ?? 0.0;
    final comm = double.tryParse(_commissionController.text.trim()) ?? 0.0;
    final courier = double.tryParse(_courierChargesController.text.trim()) ?? 0.0;
    final cod = double.tryParse(_codChargeController.text.trim()) ?? 0.0;
    if (swg > 0) {
      final calculated = LivePriceCalculation.computeSellingRate(
        swg: swg,
        commissionPercentage: comm,
        courierCharges: courier,
        codCharge: cod,
        isMarketplace: true,
      );
      _displayRateController.text = calculated.round().toString();
    } else {
      _displayRateController.text = '';
    }
  }

  void _recalculateSwgFromSellingRate() {
    _useShownAmounts([_displayRateController, _commissionController, _swgController]);
    final sellingRate = double.tryParse(_displayRateController.text.trim()) ?? 0.0;
    final comm = double.tryParse(_commissionController.text.trim()) ?? 0.0;
    if (sellingRate > 0) {
      final calculatedSwg = LivePriceCalculation.computeSwgFromSellingRate(
        sellingRate: sellingRate,
        commissionPercentage: comm,
      );
      _swgController.text = calculatedSwg.round().toString();
    } else {
      _swgController.text = '';
    }
  }

  void _applyCommissionToCurrentVariant(double comm) {
    final normalized = comm.clamp(0.0, 100.0);
    if (_editIsMarketplace) {
      _recalculateSellingRate();
    } else {
      _recalculateSwgFromSellingRate();
    }
    _syncCurrentVariantFromControllers();
    if (_selectedVariantIndex >= 0 && _selectedVariantIndex < _workingVariants.length) {
      _workingVariants[_selectedVariantIndex] = _workingVariants[_selectedVariantIndex].copyWith(
        commissionPercentage: normalized,
      );
    }
    _onVariantFieldChanged();
  }

  void _applySellerPricingModel(AdminUser? seller) {
    // A seller can carry several brands, so only an only brand is filled in, and never over another.
    final sellerBrands = seller?.brandNames ?? const <String>[];
    if (sellerBrands.length == 1 && _brandNameController.text.trim().isEmpty) {
      _brandNameController.text = sellerBrands.first;
    }
    final isDealer = seller != null && seller.pricingModel == 'DEALER_COMMISSION';
    final isAssigningToDealer =
        !widget.isCreateMode && _currentProduct.sellerId.isEmpty && isDealer;
    _editIsMarketplace = !isDealer;
    _dealerCommission = isDealer ? seller.commissionPercentage : 0.0;
    final comm = isDealer ? seller.commissionPercentage : _defaultTechnicalCommission;
    _commissionController.text = comm > 0
        ? (comm == comm.roundToDouble() ? comm.round().toString() : comm.toStringAsFixed(2))
        : (isDealer ? '0' : '');

    _useShownAmounts(_loadedTexts.keys.toList());
    if (isAssigningToDealer) {
      // Assigning an unassigned product to a Dealer Commission seller cleans variant pricing/stock
      // and marks the product unavailable until dealer pricing & stock are entered.
      _editIsAvailable = false;
      _swgController.clear();
      _displayRateController.clear();
      _printedMrpController.clear();
      _courierChargesController.clear();
      _codChargeController.text = '0';
      _stockController.text = '0';
      for (int i = 0; i < _workingVariants.length; i++) {
        _workingVariants[i] = _workingVariants[i].copyWith(
          swg: 0.0,
          displayRate: 0.0,
          printedMrp: 0.0,
          courierCharges: 0.0,
          codCharge: 0.0,
          discountRs: 0.0,
          discountPercentage: 0.0,
          pricePerBaseUnit: 0.0,
          stock: 0,
          commissionPercentage: comm,
        );
      }
      return;
    }

    if (!_editIsMarketplace) {
      _courierChargesController.text = '';
      _codChargeController.text = '0';
      _recalculateSwgFromSellingRate();
    } else {
      if (_codChargeController.text.trim().isEmpty ||
          _codChargeController.text.trim() == '0') {
        _codChargeController.text =
            LivePriceCalculation.fixedCodAndBankCharge.round().toString();
      }
      _recalculateCourierFromWeight();
      _recalculateSellingRate();
    }
    _syncCurrentVariantFromControllers();

    for (int i = 0; i < _workingVariants.length; i++) {
      if (i == _selectedVariantIndex) continue;
      final v = _workingVariants[i];
      if (_editIsMarketplace) {
        final newCourier = LivePriceCalculation.computeCourierChargeFromWeightGrams(v.productWeight);
        final newCod = v.codCharge > 0
            ? v.codCharge
            : LivePriceCalculation.fixedCodAndBankCharge;
        final newRate = v.swg > 0
            ? LivePriceCalculation.computeSellingRate(
                swg: v.swg,
                commissionPercentage: comm,
                courierCharges: newCourier,
                codCharge: newCod,
                isMarketplace: true,
              ).roundToDouble()
            : v.displayRate;
        _workingVariants[i] = v.copyWith(
          commissionPercentage: comm,
          courierCharges: newCourier,
          codCharge: newCod,
          displayRate: newRate,
        );
      } else {
        final newSwg = v.displayRate > 0
            ? LivePriceCalculation.computeSwgFromSellingRate(
                sellingRate: v.displayRate,
                commissionPercentage: comm,
              ).roundToDouble()
            : v.swg;
        _workingVariants[i] = v.copyWith(
          commissionPercentage: comm,
          courierCharges: 0.0,
          codCharge: 0.0,
          swg: newSwg,
        );
      }
    }
  }

  void _onVariantFieldChanged() {
    _syncCurrentVariantFromControllers();
    setState(() {});
  }

  void _selectVariant(int index, {bool syncCurrent = true}) {
    if (index < 0 || index >= _workingVariants.length) return;
    if (_isEditing && syncCurrent) {
      _syncCurrentVariantFromControllers();
    }
    setState(() {
      _selectedVariantIndex = index;
      final v = _workingVariants[index];
      _variantSkuController.text = v.sku;
      _variantController.text = v.label;
      _packSizeController.text = v.packSize > 0 ? v.packSize.toString() : '';
      _unitController.text = _normalizeUnit(v.unit);
      _packQuantityController.text = v.packQuantity > 0 ? v.packQuantity.toString() : '';
      _displayRateController.text = _amountText(v.displayRate);
      _printedMrpController.text = _amountText(v.printedMrp);
      _courierChargesController.text = _amountText(v.courierCharges);
      _codChargeController.text = _amountText(
          v.codCharge > 0 ? v.codCharge : LivePriceCalculation.fixedCodAndBankCharge);
      _paymentMethodController.text = kPaymentMethodOptions.contains(v.paymentMethod)
          ? v.paymentMethod
          : '';
      _shippingThroughController.text = kShippingThroughOptions.contains(v.shippingThrough)
          ? v.shippingThrough
          : '';
      _commissionController.text = _amountText(v.commissionPercentage);
      _swgController.text = _amountText(v.swg);
      _stockController.text = v.stock > 0 ? v.stock.toString() : '';
      _shippedByController.text = (v.shippedBy.isNotEmpty)
          ? v.shippedBy
          : 'essentialbiocropscience';
      _weightController.text = _amountText(v.productWeight);
      if (v.dimensions.length > 0 || v.dimensions.width > 0 || v.dimensions.height > 0) {
        _dimLengthController.text = _amountText(v.dimensions.length);
        _dimWidthController.text = _amountText(v.dimensions.width);
        _dimHeightController.text = _amountText(v.dimensions.height);
        final u = v.dimensions.unit.trim().toLowerCase();
        _selectedDimensionUnit =
            const ['cm', 'inch', 'mm'].contains(u) ? u : 'cm';
      } else {
        _dimLengthController.text = '';
        _dimWidthController.text = '';
        _dimHeightController.text = '';
        _selectedDimensionUnit = 'cm';
      }
      _rememberLoadedPack(v);
    });

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_variantScrollController.hasClients) {
        final target = (index * 140.0 - 60.0).clamp(0.0, _variantScrollController.position.maxScrollExtent);
        _variantScrollController.animateTo(
          target,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeInOut,
        );
      }
    });
  }

  void _addVariant() {
    if (_isEditing) {
      _syncCurrentVariantFromControllers();
    }
    setState(() {
      final newIndex = _workingVariants.length + 1;
      final baseSku = (_currentProduct.sku.isNotEmpty ? _currentProduct.sku : 'PROD')
          .replaceAll(RegExp(r'\s*-\s*'), '-')
          .trim();
      final autoSku = '$baseSku-${newIndex.toString().padLeft(2, '0')}';
      final newVariant = ProductVariant(
        id: 'var_${DateTime.now().millisecondsSinceEpoch}',
        sku: autoSku,
        displayOrder: newIndex,
        isDefault: _workingVariants.isEmpty,
        label: '',
        unit: '',
        packSize: 0,
        packQuantity: 0,
        packUnit: 'pack',
        shippedBy: _shippedByController.text.trim().isNotEmpty
            ? _shippedByController.text.trim()
            : 'essentialbiocropscience',
        totalBaseQuantity: 0,
        totalBaseUnit: '',
        displayRate: 0.0,
        printedMrp: 0.0,
        commissionPercentage: _activeDefaultCommission,
        stock: 0,
        gstPercentage: double.tryParse(_gstController.text.trim()) ?? 0.0,
        productWeight: 0.0,
        dimensions: const ProductDimensions(),
      );
      _workingVariants.add(newVariant);
    });
    _selectVariant(_workingVariants.length - 1, syncCurrent: false);
  }

  void _duplicateVariant(int index) {
    if (index < 0 || index >= _workingVariants.length) return;
    if (_isEditing) {
      _syncCurrentVariantFromControllers();
    }
    setState(() {
      final source = _workingVariants[index];
      final newIndex = _workingVariants.length + 1;
      final baseSku = (_currentProduct.sku.isNotEmpty ? _currentProduct.sku : 'PROD')
          .replaceAll(RegExp(r'\s*-\s*'), '-')
          .trim();
      final autoSku = '$baseSku-${newIndex.toString().padLeft(2, '0')}';
      final duplicate = source.copyWith(
        id: 'var_${DateTime.now().millisecondsSinceEpoch}',
        sku: autoSku,
        displayOrder: newIndex,
        isDefault: false,
        label: '${source.label} (Copy)',
      );
      _workingVariants.add(duplicate);
    });
    _selectVariant(_workingVariants.length - 1, syncCurrent: false);
  }

  void _deleteVariant(int index) {
    if (_workingVariants.length <= 1) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Cannot delete the only remaining variant',
            style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.w600),
          ),
          backgroundColor: const Color(0xFFEF4444),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }
    setState(() {
      final wasDefault = _workingVariants[index].isDefault;
      _workingVariants.removeAt(index);
      if (wasDefault && _workingVariants.isNotEmpty) {
        _workingVariants[0] = _workingVariants[0].copyWith(isDefault: true);
      }
      final newIdx = (index >= _workingVariants.length) ? _workingVariants.length - 1 : index;
      _selectedVariantIndex = newIdx;
      _selectVariant(newIdx, syncCurrent: false);
    });
  }

  void _setVariantAsDefault(int index) {
    if (index < 0 || index >= _workingVariants.length) return;
    setState(() {
      for (int i = 0; i < _workingVariants.length; i++) {
        _workingVariants[i] = _workingVariants[i].copyWith(isDefault: i == index);
      }
    });
  }

  @override
  void dispose() {
    _seoEditor?.dispose();
    _titleController.dispose();
    _brandNameController.dispose();
    _techNameController.dispose();
    _productCodeController.dispose();
    _hsnCodeController.dispose();
    _vendorController.dispose();
    _categoryController.dispose();
    _collectionsController.dispose();
    _subCollectionsController.dispose();
    _descriptionController.dispose();
    _techContentController.dispose();
    _featuresController.dispose();
    _benefitsController.dispose();
    _modeOfActionController.dispose();
    _suitableCropController.dispose();
    _targetPestsController.dispose();
    _targetDiseasesController.dispose();
    _dosageController.dispose();
    _appMethodController.dispose();
    _variantSkuController.dispose();
    _variantController.dispose();
    _packSizeController.dispose();
    _unitController.dispose();
    _packQuantityController.dispose();
    _displayRateController.dispose();
    _printedMrpController.dispose();
    _courierChargesController.dispose();
    _codChargeController.dispose();
    _paymentMethodController.dispose();
    _commissionController.dispose();
    _gstController.dispose();
    _shippedByController.dispose();
    _shippingThroughController.dispose();
    _swgController.dispose();
    _stockController.dispose();
    _ratingsController.dispose();
    _refundPolicyController.dispose();
    _weightController.dispose();
    _weightUnitController.dispose();
    _dimLengthController.dispose();
    _dimWidthController.dispose();
    _dimHeightController.dispose();
    _variantScrollController.dispose();
    super.dispose();
  }

  bool _isSettingDefaultVariant = false;

  void _setVariantAsDefaultOnServer(String variantId, String variantLabel) {
    if (_isSettingDefaultVariant || _currentProduct.id.isEmpty) return;

    setState(() => _isSettingDefaultVariant = true);

    context.read<ProductBloc>().add(
      SetDefaultProductVariant(
        productId: _currentProduct.id,
        variantId: variantId,
        isDefault: true,
        onSuccess: (updatedProduct) {
          if (!mounted) return;
          setState(() {
            _isSettingDefaultVariant = false;
            _currentProduct = updatedProduct;
            _workingVariants = List<ProductVariant>.from(updatedProduct.variants);
            final defIdx = _workingVariants.indexWhere((v) => v.isDefault);
            if (defIdx != -1) {
              _selectedVariantIndex = defIdx;
            }
          });
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Row(
                children: [
                  const Icon(Icons.check_circle_rounded, color: Colors.white, size: 18),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Default SKU changed to "$variantLabel"',
                      style: GoogleFonts.plusJakartaSans(fontSize: 12, fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
              backgroundColor: const Color(0xFF059669),
              behavior: SnackBarBehavior.floating,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
              duration: const Duration(seconds: 3),
            ),
          );
        },
        onError: (err) {
          if (!mounted) return;
          setState(() => _isSettingDefaultVariant = false);
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Failed to set default variant: $err'),
              backgroundColor: const Color(0xFFEF4444),
              behavior: SnackBarBehavior.floating,
            ),
          );
        },
      ),
    );
  }

  /*
  void _toggleFeatured() {
    setState(() {
      _currentProduct = _currentProduct.copyWith(isFeatured: !_currentProduct.isFeatured);
      _editIsFeatured = _currentProduct.isFeatured;
    });
    widget.onProductUpdated?.call(_currentProduct);
  }
  */

  void _showValidationError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          message,
          style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.w700),
        ),
        backgroundColor: const Color(0xFFEF4444),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  String? _validateBeforeSave() {
    if (_titleController.text.trim().isEmpty) {
      return 'Product Title cannot be empty';
    }
    if (widget.isCreateMode &&
        _selectedCategoryId.isEmpty &&
        _categoryController.text.trim().isEmpty) {
      return 'Please select a Category for this product';
    }
    if (_hsnCodeController.text.trim().isEmpty) {
      return 'HSN Code cannot be empty';
    }
    final gstRaw = _gstController.text.trim();
    if (gstRaw.isNotEmpty) {
      final parsedGst = double.tryParse(gstRaw);
      if (parsedGst == null || parsedGst < 0 || parsedGst > 100) {
        return 'GST (%) must be between 0 and 100';
      }
    }
    final ratingRaw = _ratingsController.text.trim();
    if (ratingRaw.isNotEmpty) {
      final parsedRating = double.tryParse(ratingRaw);
      if (parsedRating == null || parsedRating < 0 || parsedRating > 5.0) {
        return 'Rating must be between 0.0 and 5.0';
      }
    }
    if (_workingVariants.isEmpty) {
      return 'At least one packaging variant is required';
    }
    for (int i = 0; i < _workingVariants.length; i++) {
      final v = _workingVariants[i];
      final skuNum = i + 1;
      if (v.label.trim().isEmpty || v.packSize <= 0) {
        return 'Please select a Variant Label for SKU #$skuNum';
      }
      if (v.productWeight <= 0) {
        return 'Please enter Product Weight in Gram for SKU #$skuNum';
      }
      if (v.shippingThrough.trim().isEmpty) {
        return 'Please select Shipping Through for SKU #$skuNum';
      }
      if (v.displayRate <= 0) {
        return 'Please enter Seller Will Get (SWG) for SKU #$skuNum to calculate Selling Rate';
      }
      if (v.printedMrp <= 0) {
        return 'Please enter Printed MRP for SKU #$skuNum';
      }
      if (v.printedMrp < v.displayRate) {
        return 'Printed MRP cannot be less than Selling Rate for SKU #$skuNum';
      }
      if (v.paymentMethod.trim().isEmpty) {
        return 'Please select Payment Method for SKU #$skuNum';
      }
      if (v.stock < 0) {
        return 'Stock Quantity cannot be negative for SKU #$skuNum';
      }
    }
    return null;
  }

  Future<void> _saveChanges() async {
    if (_isSaving) return;
    final now = DateTime.now();
    if (_lastSaveClickTime != null && now.difference(_lastSaveClickTime!) < const Duration(milliseconds: 500)) {
      return;
    }
    _lastSaveClickTime = now;

    if (_isEditing) {
      _syncCurrentVariantFromControllers();
    }

    final validationError = _validateBeforeSave() ?? _seoEditor?.validate();
    if (validationError != null) {
      _showValidationError(validationError);
      return;
    }

    final title = _titleController.text.trim();
    setState(() => _isSaving = true);

    final defaultVariant = _workingVariants.where((v) => v.isDefault).firstOrNull ??
        (_workingVariants.isNotEmpty ? _workingVariants.first : null);
    final displayRate = defaultVariant?.displayRate ??
        (double.tryParse(_displayRateController.text) ?? _currentProduct.displayRate);
    final printedMrp = defaultVariant?.printedMrp ??
        (double.tryParse(_printedMrpController.text) ?? _currentProduct.printedMrp);
    final discountRs = (printedMrp > displayRate) ? (printedMrp - displayRate) : 0.0;
    final discountPct = printedMrp > 0 ? (discountRs / printedMrp * 100) : 0.0;
    final stock = defaultVariant?.stock ??
        (int.tryParse(_stockController.text) ?? _currentProduct.stock);
    final gst = _gstController.text == _loadedGstText
        ? _currentProduct.gst
        : (double.tryParse(_gstController.text) ?? _currentProduct.gst);
    final rawRating = double.tryParse(_ratingsController.text.trim()) ?? 0.0;
    final ratings = _ratingsController.text == _loadedRatingsText
        ? _currentProduct.ratings
        : rawRating.clamp(0.0, 5.0);
    final defaultVarForWeight = _workingVariants.where((v) => v.isDefault && v.productWeight > 0).firstOrNull ??
        _workingVariants.where((v) => v.productWeight > 0).firstOrNull;
    final weight = (defaultVarForWeight?.productWeight ?? 0.0) > 0
        ? defaultVarForWeight!.productWeight
        : (double.tryParse(_weightController.text) ?? _currentProduct.productWeight);
    final topLevelDims = defaultVariant != null &&
            (defaultVariant.dimensions.length > 0 ||
                defaultVariant.dimensions.width > 0 ||
                defaultVariant.dimensions.height > 0)
        ? defaultVariant.dimensions
        : _buildNormalizedDimensions();

    final assignedCols = <String>[
      ..._selectedCollectionIds,
      for (final subId in _selectedSubCollectionIds)
        if (subId.isNotEmpty && !_selectedCollectionIds.contains(subId)) subId,
    ];

    final resolvedCategoryId = _selectedSubCategoryIds.isNotEmpty
        ? _selectedSubCategoryIds.first
        : (_selectedMainCategoryId.isNotEmpty
            ? _selectedMainCategoryId
            : (_selectedCategoryId.isNotEmpty ? _selectedCategoryId : _currentProduct.categoryId));

    final hasSellableVariant = _workingVariants.any(
      (v) => v.stock > 0 && v.displayRate > 0,
    );
    final updatedProduct = _currentProduct.copyWith(
      title: title,
      brandName: _isNonBrandedSeller(context.read<SellerBloc>().state.users)
          ? ''
          : _brandNameController.text.trim(),
      technicalName: _techNameController.text.trim(),
      productCode: _productCodeController.text.trim(),
      hsnCode: _hsnCodeController.text.trim(),
      sellerId: _selectedSellerId.isNotEmpty ? _selectedSellerId : _currentProduct.sellerId,
      vendor: _selectedSellerName.isNotEmpty ? _selectedSellerName : _vendorController.text.trim(),
      sellerName: _selectedSellerName.isNotEmpty ? _selectedSellerName : _vendorController.text.trim(),
      categoryId: resolvedCategoryId,
      subCategoryIds: _selectedSubCategoryIds,
      category: _selectedCategoryName.isNotEmpty ? _selectedCategoryName : _categoryController.text.trim(),
      collections: _selectedCollectionNames.isNotEmpty ? _selectedCollectionNames.join(', ') : _collectionsController.text.trim(),
      collectionIds: _selectedCollectionIds,
      subCollections: _selectedSubCollectionNames.isNotEmpty ? _selectedSubCollectionNames.join(', ') : _subCollectionsController.text.trim(),
      subCollectionIds: _selectedSubCollectionIds,
      assignedCollections: assignedCols,
      description: _descriptionController.text.trim(),
      technicalContent: _techContentController.text.trim(),
      features: _featuresController.text.trim(),
      benefits: _benefitsController.text.trim(),
      modeOfAction: _modeOfActionController.text.trim(),
      suitableCrop: _suitableCropController.text.trim(),
      targetPests: _targetPestsController.text.trim(),
      targetDiseases: _targetDiseasesController.text.trim(),
      dosage: _dosageController.text.trim(),
      applicationMethod: _appMethodController.text.trim(),
      variant: defaultVariant?.label ?? _variantController.text.trim(),
      packSize: defaultVariant != null ? defaultVariant.packSize.toString() : _packSizeController.text.trim(),
      unit: defaultVariant?.unit ?? _unitController.text.trim(),
      displayRate: displayRate,
      printedMrp: printedMrp,
      discountRs: discountRs,
      gst: gst,
      discountPercentage: discountPct,
      shippedBy: defaultVariant?.shippedBy ?? _shippedByController.text.trim(),
      swg: defaultVariant != null ? defaultVariant.swg.toString() : _swgController.text.trim(),
      stock: stock,
      ratings: ratings,
      refundPolicy: _refundPolicyController.text.trim(),
      productWeight: weight,
      productWeightUnit: 'g',
      dimensions: topLevelDims.formatted,
      productDimensions: topLevelDims,
      images: _currentProduct.images,
      isAvailable: hasSellableVariant ? _editIsAvailable : false,
      isFeatured: _currentProduct.isFeatured,
      isMarketplace: _editIsMarketplace,
      variants: _workingVariants,
      seo: _seoEditor?.toSeo(),
    );

    final saveAnyway = await confirmProductSaveWarnings(
      context,
      checkProductBeforeSave(
        original: widget.isCreateMode ? null : _currentProduct,
        updated: updatedProduct,
        sellerIsDealer: !_editIsMarketplace,
      ),
    );
    if (!mounted) return;
    if (!saveAnyway) {
      setState(() => _isSaving = false);
      return;
    }

    if (widget.isCreateMode) {
      try {
        await widget.onProductCreated?.call(updatedProduct, _pendingImages);
      } finally {
        if (mounted) {
          setState(() => _isSaving = false);
        }
      }
      return;
    }

    var productToSave = updatedProduct;

    Future<Product?> runDeletePending() async {
      if (_pendingDeleteImageIds.isEmpty || _currentProduct.id.isEmpty) {
        return productToSave;
      }
      final deleteCompleter = Completer<(Product?, String?)>();
      context.read<ProductBloc>().add(
            DeleteProductImages(
              productId: _currentProduct.id,
              imageIds: _pendingDeleteImageIds.toList(),
              onSuccess: (afterDelete) {
                if (!deleteCompleter.isCompleted) deleteCompleter.complete((afterDelete, null));
              },
              onError: (err) {
                if (!deleteCompleter.isCompleted) deleteCompleter.complete((null, err));
              },
            ),
          );
      final (afterDelete, deleteErr) = await deleteCompleter.future;
      if (afterDelete == null) {
        if (mounted) {
          setState(() => _isSaving = false);
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                deleteErr != null && deleteErr.isNotEmpty
                    ? 'Failed to remove image(s): $deleteErr'
                    : 'Failed to remove selected product image(s). Please try again.',
                style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.w700),
              ),
              backgroundColor: const Color(0xFFEF4444),
              behavior: SnackBarBehavior.floating,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
              margin: const EdgeInsets.all(20),
            ),
          );
        }
        return null;
      }
      _pendingDeleteImageIds.clear();
      return afterDelete;
    }

    Future<Product?> runUploadPending() async {
      if (_pendingImages.isEmpty || _currentProduct.id.isEmpty) {
        return productToSave;
      }
      final uploadCompleter = Completer<Product?>();
      context.read<ProductBloc>().add(
            UploadProductImages(
              productId: _currentProduct.id,
              filesBytes: _pendingImages.map((e) => e.bytes).toList(),
              fileNames: _pendingImages.map((e) => e.name).toList(),
              onSuccess: (withImages) {
                if (!uploadCompleter.isCompleted) uploadCompleter.complete(withImages);
              },
              onError: (_) {
                if (!uploadCompleter.isCompleted) uploadCompleter.complete(null);
              },
            ),
          );
      final withImages = await uploadCompleter.future;
      if (withImages == null) {
        if (mounted) {
          setState(() => _isSaving = false);
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'Failed to upload product images. Please try again.',
                style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.w700),
              ),
              backgroundColor: const Color(0xFFEF4444),
              behavior: SnackBarBehavior.floating,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
              margin: const EdgeInsets.all(20),
            ),
          );
        }
        return null;
      }
      _pendingImages.clear();
      return withImages;
    }

    // Upload before deleting when slots allow so replacing the last image never
    // drops backend productImages to 0 (which forces status=INACTIVE / available=false).
    final uploadFirst =
        (_currentProduct.productImages.length + _pendingImages.length) <= 6;
    try {
      if (uploadFirst) {
        if (_pendingImages.isNotEmpty) {
          final afterUpload = await runUploadPending();
          if (afterUpload == null) return;
          productToSave = productToSave.copyWith(
            images: afterUpload.images,
            productImages: afterUpload.productImages,
          );
          _currentProduct = _currentProduct.copyWith(
            images: afterUpload.images,
            productImages: afterUpload.productImages,
          );
        }
        if (_pendingDeleteImageIds.isNotEmpty) {
          final afterDelete = await runDeletePending();
          if (afterDelete == null) return;
          productToSave = productToSave.copyWith(
            images: afterDelete.images,
            productImages: afterDelete.productImages,
            isAvailable: afterDelete.productImages.isEmpty
                ? false
                : productToSave.isAvailable,
          );
          _currentProduct = _currentProduct.copyWith(
            images: afterDelete.images,
            productImages: afterDelete.productImages,
            isAvailable: afterDelete.productImages.isEmpty
                ? false
                : _currentProduct.isAvailable,
          );
        }
      } else {
        if (_pendingDeleteImageIds.isNotEmpty) {
          final afterDelete = await runDeletePending();
          if (afterDelete == null) return;
          productToSave = productToSave.copyWith(
            images: afterDelete.images,
            productImages: afterDelete.productImages,
            isAvailable: afterDelete.productImages.isEmpty
                ? false
                : productToSave.isAvailable,
          );
          _currentProduct = _currentProduct.copyWith(
            images: afterDelete.images,
            productImages: afterDelete.productImages,
          );
        }
        if (_pendingImages.isNotEmpty) {
          final afterUpload = await runUploadPending();
          if (afterUpload == null) return;
          productToSave = productToSave.copyWith(
            images: afterUpload.images,
            productImages: afterUpload.productImages,
          );
          _currentProduct = _currentProduct.copyWith(
            images: afterUpload.images,
            productImages: afterUpload.productImages,
          );
        }
      }
    } catch (_) {
      if (mounted) {
        setState(() => _isSaving = false);
      }
      return;
    }

    final saved = await widget.onProductUpdated?.call(productToSave) ?? true;
    if (!mounted) return;

    if (!saved) {
      setState(() => _isSaving = false);
      return;
    }

    setState(() {
      _currentProduct = productToSave;
      _isEditing = false;
      _isSaving = false;
    });

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Successfully updated "${productToSave.title}"',
          style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.w700),
        ),
        backgroundColor: const Color(0xFF059669),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        margin: const EdgeInsets.all(20),
      ),
    );

    widget.onBack();
  }

  void _cancelEdit() {
    if (widget.isCreateMode) {
      widget.onBack();
      return;
    }
    setState(() {
      _pendingImages.clear();
      _pendingDeleteImageIds.clear();
      _activePreviewImageIndex = 0;
      _resetControllers();
      _isEditing = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final surfaceColor = isDark ? const Color(0xFF161E2E) : Colors.white;
    final borderColor = isDark ? const Color(0xFF1F2937) : const Color(0xFFE2E8F0);
    final cardBgColor = isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC);
    final p = _currentProduct;

    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Top Action & Navigation Bar
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: _cardDecoration(surfaceColor, borderColor, isDark, radius: 14),
            child: Row(
              children: [
                // Back to catalog button
                InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: _isSaving ? null : (_isEditing ? _cancelEdit : widget.onBack),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.arrow_back_rounded, size: 18, color: Color(0xFF059669)),
                        const SizedBox(width: 6),
                        Text(
                          'Products Catalog',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: const Color(0xFF059669),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: Icon(
                    Icons.chevron_right_rounded,
                    size: 16,
                    color: isDark ? const Color(0xFF64748B) : const Color(0xFF94A3B8),
                  ),
                ),
                Expanded(
                  child: Row(
                    children: [
                      Flexible(
                        child: Text(
                          widget.isCreateMode
                              ? (_titleController.text.trim().isNotEmpty
                                  ? _titleController.text.trim()
                                  : 'Add Agricultural Product')
                              : p.title,
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: isDark ? Colors.white : const Color(0xFF0F172A),
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (widget.isCreateMode) ...[
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                          decoration: BoxDecoration(
                            color: const Color(0xFF059669).withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(4),
                            border: Border.all(color: const Color(0xFF059669).withValues(alpha: 0.35)),
                          ),
                          child: Text(
                            'NEW PRODUCT',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                              color: const Color(0xFF059669),
                            ),
                          ),
                        ),
                      ] else if (_isEditing) ...[
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF59E0B).withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(4),
                            border: Border.all(color: const Color(0xFFF59E0B).withValues(alpha: 0.35)),
                          ),
                          child: Text(
                            'EDIT MODE ACTIVE',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                              color: const Color(0xFFF59E0B),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 12),

                // Edit Mode Actions or Standard Quick Actions
                if (_isEditing) ...[
                  OutlinedButton.icon(
                    onPressed: _isSaving ? null : _cancelEdit,
                    icon: const Icon(Icons.close_rounded, size: 16),
                    label: Text(
                      'Cancel',
                      style: GoogleFonts.plusJakartaSans(fontSize: 12.5, fontWeight: FontWeight.w700),
                    ),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: isDark ? const Color(0xFFCBD5E1) : const Color(0xFF475569),
                      side: BorderSide(color: borderColor),
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Listener(
                    behavior: HitTestBehavior.translucent,
                    onPointerDown: (_) {
                      _pointerDownOnSave = true;
                      FocusManager.instance.primaryFocus?.unfocus();
                    },
                    onPointerCancel: (_) => _pointerDownOnSave = false,
                    onPointerUp: (_) {
                      if (_pointerDownOnSave && !_isSaving) {
                        _pointerDownOnSave = false;
                        _saveChanges();
                      }
                    },
                    child: ElevatedButton.icon(
                      onPressed: _isSaving ? null : _saveChanges,
                      icon: _isSaving
                          ? const SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                            )
                          : const Icon(Icons.check_circle_rounded, size: 16),
                      label: Text(
                        _isSaving
                            ? 'Saving...'
                            : (widget.isCreateMode ? 'Save & Publish Product' : 'Save Changes'),
                        style: GoogleFonts.plusJakartaSans(fontSize: 12.5, fontWeight: FontWeight.w800),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF059669),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                    ),
                  ),
                ] else ...[
                  /*
                  // Star / Featured Quick Toggle temporarily commented out
                  IconButton(
                    tooltip: p.isFeatured ? 'Featured Product' : 'Mark as Featured',
                    icon: Icon(
                      p.isFeatured ? Icons.star_rounded : Icons.star_border_rounded,
                      color: const Color(0xFFF59E0B),
                      size: 22,
                    ),
                    onPressed: _toggleFeatured,
                  ),
                  */

                  // Prominent "Edit Product" Button
                  ElevatedButton.icon(
                    onPressed: () {
                      setState(() {
                        _initControllers(_currentProduct);
                        _isEditing = true;
                      });
                    },
                    icon: const Icon(Icons.edit_note_rounded, size: 18),
                    label: Text(
                      'Edit Product',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF059669),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                  ),
                ],
              ],
            ),
          ),

          const SizedBox(height: 12),

          // Main Full-Width Layout (Unified for both Read-Only & Edit Modes)
          Column(
            children: [
              _buildIdentityHeaderCard(p, isDark, surfaceColor, borderColor, cardBgColor),
              const SizedBox(height: 12),
              _buildDescriptionAndBenefitsCard(p, isDark, surfaceColor, borderColor, cardBgColor),
              const SizedBox(height: 12),
              if (_seoEditor != null) ...[
                ProductSeoCard(
                  key: ValueKey(_seoEditor),
                  editor: _seoEditor!,
                  isEditing: _isEditing,
                  isDark: isDark,
                  decoration: _cardDecoration(surfaceColor, borderColor, isDark),
                  currentTitle: () => _titleController.text,
                  currentDescription: () => _descriptionController.text,
                  productId: p.id,
                  previewImageUrl: p.productImages.isNotEmpty
                      ? (p.productImages.first.midUrl.isNotEmpty
                          ? p.productImages.first.midUrl
                          : p.productImages.first.lowUrl)
                      : (p.images.isNotEmpty ? p.images.first : null),
                ),
                const SizedBox(height: 12),
                ProductMetafieldsCard(
                  key: ValueKey(('metafields', _seoEditor)),
                  editor: _seoEditor!,
                  isEditing: _isEditing,
                  isDark: isDark,
                  decoration: _cardDecoration(surfaceColor, borderColor, isDark),
                ),
                const SizedBox(height: 12),
              ],
              _buildVariantsCard(p, isDark, surfaceColor, borderColor, cardBgColor),
            ],
          ),
        ],
      ),
    );
  }

  BoxDecoration _cardDecoration(
    Color surfaceColor,
    Color borderColor,
    bool isDark, {
    double radius = 16,
  }) {
    return BoxDecoration(
      color: surfaceColor,
      borderRadius: BorderRadius.circular(radius),
      border: Border.all(color: borderColor),
      boxShadow: [
        BoxShadow(
          color: Colors.black.withValues(alpha: isDark ? 0.18 : 0.035),
          blurRadius: 12,
          offset: const Offset(0, 3),
        ),
      ],
    );
  }

  // ==========================================
  // CARD 1: PRODUCT IDENTITY HEADER
  // ==========================================
  Widget _buildIdentityHeaderCard(
    Product p,
    bool isDark,
    Color surfaceColor,
    Color borderColor,
    Color cardBgColor,
  ) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: _cardDecoration(surfaceColor, borderColor, isDark),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(7),
                decoration: BoxDecoration(
                  color: const Color(0xFF059669).withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(Icons.badge_outlined, color: Color(0xFF059669), size: 18),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Product Identity & Catalog Codes',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w800,
                    color: isDark ? Colors.white : const Color(0xFF0F172A),
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          LayoutBuilder(
            builder: (context, constraints) {
              final identityFields = Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildField(
                    controller: _titleController,
                    label: 'Product Title *',
                    hint: 'e.g. Chlorpyrifos 50% + Cypermethrin 5% EC',
                    isDark: isDark,
                    borderColor: borderColor,
                    readOnly: !_isEditing,
                  ),
                  const SizedBox(height: 12),
                  if (!_isNonBrandedSeller(context.watch<SellerBloc>().state.users)) ...[
                    _buildBrandDropdownField(
                      isDark: isDark,
                      borderColor: borderColor,
                    ),
                    const SizedBox(height: 12),
                  ],
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        flex: 2,
                        child: TechnicalNameSelector(
                          controller: _techNameController,
                          isDark: isDark,
                          isRequired: false,
                          readOnly: !_isEditing,
                          isAdmin: context.read<AuthBloc>().state.session?.isAdmin ?? false,
                          onSelected: (tech) {
                            final comm = tech.commissionPercentage;
                            final formatted = comm > 0 ? comm.round().toString() : '';

                            setState(() {
                              _defaultTechnicalCommission = comm;
                              if (_editIsMarketplace) {
                                _commissionController.text = formatted;
                                for (int i = 0; i < _workingVariants.length; i++) {
                                  final v = _workingVariants[i];
                                  final updatedRate = v.swg > 0
                                      ? LivePriceCalculation.computeSellingRate(
                                          swg: v.swg,
                                          commissionPercentage: comm,
                                          courierCharges: v.courierCharges,
                                          codCharge: LivePriceCalculation.fixedCodAndBankCharge,
                                          isMarketplace: true,
                                        )
                                      : v.displayRate;
                                  _workingVariants[i] = v.copyWith(
                                    commissionPercentage: comm,
                                    displayRate: updatedRate,
                                  );
                                }
                                _recalculateSellingRate();
                              }
                            });
                          },
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _buildField(
                          controller: _hsnCodeController,
                          label: 'HSN Code *',
                          hint: 'e.g. 38089190',
                          isDark: isDark,
                          borderColor: borderColor,
                          readOnly: !_isEditing,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Builder(builder: (context) {
                            final rawGst = _gstController.text.trim().replaceAll('%', '');
                            final parsedGst = double.tryParse(rawGst)?.round().toString() ?? '';
                            final dropdownValue = const ['5', '12', '18'].contains(parsedGst)
                                ? '$parsedGst%'
                                : (parsedGst.isNotEmpty ? '$parsedGst%' : '');
                            final gstItems = <String>[
                              '5%',
                              '12%',
                              '18%',
                              if (dropdownValue.isNotEmpty &&
                                  !const ['5%', '12%', '18%'].contains(dropdownValue))
                                dropdownValue,
                            ];
                            return _buildDropdownField(
                              label: 'GST (%)',
                              value: dropdownValue,
                              items: gstItems,
                              hint: '-- Select GST --',
                              allowNull: true,
                              readOnly: !_isEditing,
                              prefixIcon: Icons.percent_rounded,
                              isDark: isDark,
                              borderColor: borderColor,
                              onChanged: (val) {
                                if (val != null) {
                                  final numeric = val.replaceAll('%', '').trim();
                                  final gstVal = double.tryParse(numeric) ?? 0.0;
                                  setState(() {
                                    _gstController.text = numeric;
                                    for (int i = 0; i < _workingVariants.length; i++) {
                                      _workingVariants[i] = _workingVariants[i].copyWith(
                                        gstPercentage: gstVal,
                                      );
                                    }
                                  });
                                }
                              },
                            );
                          }),
                        ),
                      ],
                    ),
                  ],
                );
                final mediaUploader = _buildImageAndMediaCard(
                  p,
                  isDark,
                  surfaceColor,
                  borderColor,
                  cardBgColor,
                  embedded: true,
                );
                if (constraints.maxWidth >= 720) {
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: identityFields),
                      const SizedBox(width: 20),
                      SizedBox(width: 320, child: mediaUploader),
                    ],
                  );
                }
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    identityFields,
                    const SizedBox(height: 14),
                    mediaUploader,
                  ],
                );
              },
            ),
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Builder(builder: (ctx) {
                    SellerBloc? sellerBloc;
                    try {
                      sellerBloc = ctx.watch<SellerBloc>();
                    } catch (_) {}
                    final sellers = (sellerBloc?.state.users ?? <AdminUser>[])
                        .where((s) => !s.isDeleted && !s.isBlocked)
                        .toList();
                    final currentSelected = (sellerBloc?.state.users ?? <AdminUser>[])
                        .where((s) => s.id == _selectedSellerId)
                        .firstOrNull;
                    if (_isEditing &&
                        currentSelected != null &&
                        currentSelected.pricingModel == 'DEALER_COMMISSION' &&
                        _editIsMarketplace) {
                      WidgetsBinding.instance.addPostFrameCallback((_) {
                        if (!mounted) return;
                        final sellerUnchanged =
                            !widget.isCreateMode && _selectedSellerId == _currentProduct.sellerId;
                        setState(() => sellerUnchanged
                            ? _showDealerCommission(currentSelected)
                            : _applySellerPricingModel(currentSelected));
                      });
                    }
                    final displayText = currentSelected != null
                        ? '${currentSelected.displayName}${currentSelected.phoneNumber.isNotEmpty ? ' • ${currentSelected.phoneNumber}' : ''}'
                        : (_selectedSellerName.isNotEmpty ? _selectedSellerName : _vendorController.text);

                    return _buildSearchableSelectField<AdminUser>(
                      label: 'Seller (Store Owner)',
                      displayText: displayText,
                      placeholder: '-- Select Seller (Optional) --',
                      prefixIcon: Icons.storefront_rounded,
                      hasValue: _selectedSellerId.isNotEmpty || _vendorController.text.isNotEmpty || _selectedSellerName.isNotEmpty,
                      isDark: isDark,
                      borderColor: borderColor,
                      onTap: () async {
                        final picked = await _showSearchablePicker<AdminUser>(
                          context: context,
                          title: 'Select Seller (Store Owner)',
                          titleIcon: Icons.storefront_rounded,
                          searchHint: 'Search seller by name or phone...',
                          items: sellers,
                          selectedItem: currentSelected,
                          labelBuilder: (s) => s.displayName,
                          subtitleBuilder: (s) => '${s.nonBranded ? 'Non-branded • ' : ''}${s.phoneNumber.isNotEmpty ? '${s.phoneNumber} • ' : ''}ID: ${s.id}',
                          isDark: isDark,
                        );
                        if (picked != null) {
                          setState(() {
                            _selectedSellerId = picked.id;
                            _selectedSellerName = picked.displayName;
                            _vendorController.text = picked.displayName;
                            _applySellerPricingModel(picked);
                          });
                        }
                      },
                    );
                  }),
                ),
                const SizedBox(width: 12),
                Expanded(
                  flex: 2,
                  child: Builder(builder: (ctx) {
                    CategoryBloc? catBloc;
                    try {
                      catBloc = ctx.watch<CategoryBloc>();
                    } catch (_) {}
                    final flatCategories = catBloc?.state.allCategories ?? <CategoryItem>[];
                    if ((_selectedCategoryId.isNotEmpty || _selectedSubCategoryIds.isNotEmpty) &&
                        _selectedMainCategoryId.isEmpty &&
                        flatCategories.isNotEmpty) {
                      WidgetsBinding.instance.addPostFrameCallback((_) {
                        _hydrateCategory(flatCategories);
                      });
                    }

                    final mainCategories = flatCategories
                        .where((c) => c.isActive && (c.level == 0 || c.parentId == null || c.parentId!.isEmpty))
                        .toList()
                      ..sort((a, b) => a.name.compareTo(b.name));
                    final currentMain = mainCategories
                        .where((c) => c.id == _selectedMainCategoryId)
                        .firstOrNull;
                    final availableSubCategories = _selectedMainCategoryId.isEmpty
                        ? <CategoryItem>[]
                        : (flatCategories
                            .where((c) => c.isActive && c.parentId == _selectedMainCategoryId)
                            .toList()
                          ..sort((a, b) => a.name.compareTo(b.name)));
                    final selectedSubCats = availableSubCategories
                        .where((s) =>
                            _selectedSubCategoryIds.contains(s.id) ||
                            _selectedSubCategoryNames.contains(s.name))
                        .toList();
                    final subDisplayText = selectedSubCats.isNotEmpty
                        ? selectedSubCats.map((s) => s.name).join(', ')
                        : _selectedSubCategoryNames.join(', ');
                    final subChipNames = selectedSubCats.isNotEmpty
                        ? selectedSubCats.map((s) => s.name).toList()
                        : _selectedSubCategoryNames;

                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: _buildSearchableSelectField<CategoryItem>(
                            label: 'Category *',
                            displayText: _selectedMainCategoryName,
                            placeholder: '-- Select Category --',
                            prefixIcon: Icons.category_rounded,
                            hasValue: _selectedMainCategoryName.isNotEmpty,
                            isDark: isDark,
                            borderColor: borderColor,
                            onTap: () async {
                              final picked = await _showSearchablePicker<CategoryItem>(
                                context: context,
                                title: 'Select Category',
                                titleIcon: Icons.category_rounded,
                                searchHint: 'Search categories...',
                                items: mainCategories,
                                selectedItem: currentMain,
                                labelBuilder: (c) => c.name,
                                isDark: isDark,
                              );
                              if (picked != null) {
                                setState(() {
                                  if (_selectedMainCategoryId != picked.id) {
                                    _selectedSubCategoryIds = [];
                                    _selectedSubCategoryNames = [];
                                  }
                                  _selectedMainCategoryId = picked.id;
                                  _selectedMainCategoryName = picked.name;
                                  _selectedCategoryId = picked.id;
                                  _selectedCategoryName = picked.name;
                                  _categoryController.text = picked.name;
                                });
                              }
                            },
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _buildSearchableSelectField<CategoryItem>(
                                label: 'Sub-Categories (Multiple)',
                                displayText: subDisplayText,
                                placeholder: _selectedMainCategoryId.isEmpty
                                    ? '-- Select Category First --'
                                    : '-- Select Sub-Categories --',
                                prefixIcon: Icons.account_tree_outlined,
                                hasValue: selectedSubCats.isNotEmpty || _selectedSubCategoryNames.isNotEmpty,
                                isDark: isDark,
                                borderColor: borderColor,
                                onTap: () async {
                                  if (_selectedMainCategoryId.isEmpty) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(content: Text('Please select a Category first')),
                                    );
                                    return;
                                  }
                                  if (availableSubCategories.isEmpty) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(content: Text('No sub-categories found under this category')),
                                    );
                                    return;
                                  }
                                  final pickedList = await _showMultiSearchablePicker<CategoryItem>(
                                    context: context,
                                    title: 'Select Sub-Categories',
                                    titleIcon: Icons.account_tree_outlined,
                                    searchHint: 'Search sub-categories...',
                                    items: availableSubCategories,
                                    selectedItems: selectedSubCats,
                                    labelBuilder: (c) => c.name,
                                    isDark: isDark,
                                  );
                                  if (pickedList != null) {
                                    setState(() {
                                      _selectedSubCategoryIds = pickedList.map((c) => c.id).toList();
                                      _selectedSubCategoryNames = pickedList.map((c) => c.name).toList();
                                      if (_selectedSubCategoryIds.isNotEmpty) {
                                        _selectedCategoryId = _selectedSubCategoryIds.first;
                                        _selectedCategoryName =
                                            '$_selectedMainCategoryName > ${_selectedSubCategoryNames.join(", ")}';
                                      } else {
                                        _selectedCategoryId = _selectedMainCategoryId;
                                        _selectedCategoryName = _selectedMainCategoryName;
                                      }
                                      _categoryController.text = _selectedCategoryName;
                                    });
                                  }
                                },
                              ),
                              if (subChipNames.isNotEmpty) ...[
                                const SizedBox(height: 6),
                                Wrap(
                                  spacing: 6,
                                  runSpacing: 6,
                                  children: subChipNames.map((subName) {
                                    final subItem = availableSubCategories
                                        .where((s) => s.name == subName)
                                        .firstOrNull;
                                    return Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFF059669).withValues(alpha: 0.12),
                                        borderRadius: BorderRadius.circular(6),
                                        border: Border.all(
                                          color: const Color(0xFF059669).withValues(alpha: 0.3),
                                        ),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Text(
                                            subName,
                                            style: GoogleFonts.plusJakartaSans(
                                              fontSize: 11,
                                              fontWeight: FontWeight.w600,
                                              color: const Color(0xFF059669),
                                            ),
                                          ),
                                          if (_isEditing) ...[
                                            const SizedBox(width: 4),
                                            InkWell(
                                              onTap: () {
                                                setState(() {
                                                  _selectedSubCategoryNames.remove(subName);
                                                  if (subItem != null) {
                                                    _selectedSubCategoryIds.remove(subItem.id);
                                                  }
                                                  if (_selectedSubCategoryIds.isNotEmpty) {
                                                    _selectedCategoryId = _selectedSubCategoryIds.first;
                                                    _selectedCategoryName =
                                                        '$_selectedMainCategoryName > ${_selectedSubCategoryNames.join(", ")}';
                                                  } else {
                                                    _selectedCategoryId = _selectedMainCategoryId;
                                                    _selectedCategoryName = _selectedMainCategoryName;
                                                  }
                                                  _categoryController.text = _selectedCategoryName;
                                                });
                                              },
                                              child: const Icon(
                                                Icons.close_rounded,
                                                size: 12,
                                                color: Color(0xFF059669),
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                    );
                                  }).toList(),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                    );
                  }),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Builder(builder: (ctx) {
                    CollectionBloc? colBloc;
                    try {
                      colBloc = ctx.watch<CollectionBloc>();
                    } catch (_) {}
                    final collections = colBloc?.state.collections ?? <CollectionItem>[];
                    if (!_collectionsHydrated && collections.isNotEmpty) {
                      WidgetsBinding.instance.addPostFrameCallback((_) {
                        _hydrateCollections(collections);
                      });
                    }
                    final currentSelectedList = collections.where((c) =>
                        _selectedCollectionIds.contains(c.id) ||
                        _selectedCollectionNames.contains(c.name)).toList();
                    final displayText = currentSelectedList.isNotEmpty
                        ? currentSelectedList.map((c) => c.name).join(', ')
                        : (_selectedCollectionNames.isNotEmpty
                            ? _selectedCollectionNames.join(', ')
                            : _collectionsController.text);
                    final chipNames = currentSelectedList.isNotEmpty
                        ? currentSelectedList.map((c) => c.name).toList()
                        : _selectedCollectionNames;

                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _buildSearchableSelectField<CollectionItem>(
                          label: 'Collections (Multiple)',
                          displayText: displayText,
                          placeholder: '-- Select Collections (Optional) --',
                          prefixIcon: Icons.collections_bookmark_rounded,
                          hasValue: currentSelectedList.isNotEmpty || _selectedCollectionNames.isNotEmpty || _collectionsController.text.isNotEmpty,
                          isDark: isDark,
                          borderColor: borderColor,
                          onTap: () async {
                            final pickedList = await _showMultiSearchablePicker<CollectionItem>(
                              context: context,
                              title: 'Select Collections',
                              titleIcon: Icons.collections_bookmark_rounded,
                              searchHint: 'Search collections by name...',
                              items: collections,
                              selectedItems: currentSelectedList,
                              labelBuilder: (c) => c.name,
                              subtitleBuilder: (c) => '${c.subCollections.length} sub-collections',
                              isDark: isDark,
                            );
                            if (pickedList != null) {
                              setState(() {
                                _selectedCollectionIds = pickedList.map((c) => c.id).toList();
                                _selectedCollectionNames = pickedList.map((c) => c.name).toList();
                                _collectionsController.text = _selectedCollectionNames.join(', ');
                                // Prune any sub-collections whose parent collection was deselected
                                final allSubIds = pickedList.expand((c) => c.subCollections.map((s) => s.id)).toSet();
                                final allSubNames = pickedList.expand((c) => c.subCollections.map((s) => s.name)).toSet();
                                _selectedSubCollectionIds.removeWhere((id) => !allSubIds.contains(id));
                                _selectedSubCollectionNames.removeWhere((name) => !allSubNames.contains(name));
                                _subCollectionsController.text = _selectedSubCollectionNames.join(', ');
                              });
                            }
                          },
                        ),
                        if (chipNames.isNotEmpty) ...[
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: chipNames.map((colName) {
                              final colItem = collections.where((c) => c.name == colName).firstOrNull;
                              return Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF059669).withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(color: const Color(0xFF059669).withValues(alpha: 0.3)),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      colName,
                                      style: GoogleFonts.plusJakartaSans(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w600,
                                        color: const Color(0xFF059669),
                                      ),
                                    ),
                                    if (_isEditing) ...[
                                      const SizedBox(width: 4),
                                      InkWell(
                                        onTap: () {
                                          setState(() {
                                            _selectedCollectionNames.remove(colName);
                                            if (colItem != null) {
                                              _selectedCollectionIds.remove(colItem.id);
                                              final removedSubIds = colItem.subCollections.map((s) => s.id).toSet();
                                              final removedSubNames = colItem.subCollections.map((s) => s.name).toSet();
                                              _selectedSubCollectionIds.removeWhere((id) => removedSubIds.contains(id));
                                              _selectedSubCollectionNames.removeWhere((name) => removedSubNames.contains(name));
                                              _subCollectionsController.text = _selectedSubCollectionNames.join(', ');
                                            }
                                            _collectionsController.text = _selectedCollectionNames.join(', ');
                                          });
                                        },
                                        child: const Icon(Icons.close_rounded, size: 12, color: Color(0xFF059669)),
                                      ),
                                    ],
                                  ],
                                ),
                              );
                            }).toList(),
                          ),
                        ],
                      ],
                    );
                  }),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Builder(builder: (ctx) {
                    CollectionBloc? colBloc;
                    try {
                      colBloc = ctx.watch<CollectionBloc>();
                    } catch (_) {}
                    final collections = colBloc?.state.collections ?? <CollectionItem>[];
                    final selectedCols = collections.where((c) =>
                        _selectedCollectionIds.contains(c.id) ||
                        _selectedCollectionNames.contains(c.name)).toList();
                    final subItems = <SubCollectionItem>[];
                    for (final col in selectedCols) {
                      subItems.addAll(col.subCollections);
                    }
                    final currentSelectedList = subItems.where((s) =>
                        _selectedSubCollectionIds.contains(s.id) ||
                        _selectedSubCollectionNames.contains(s.name)).toList();
                    final displayText = currentSelectedList.isNotEmpty
                        ? currentSelectedList.map((s) => s.name).join(', ')
                        : (_selectedSubCollectionNames.isNotEmpty
                            ? _selectedSubCollectionNames.join(', ')
                            : _subCollectionsController.text);
                    final subChipNames = currentSelectedList.isNotEmpty
                        ? currentSelectedList.map((s) => s.name).toList()
                        : _selectedSubCollectionNames;

                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _buildSearchableSelectField<SubCollectionItem>(
                          label: 'Sub Collections (Multiple)',
                          displayText: displayText,
                          placeholder: selectedCols.isEmpty
                              ? '-- Select Collection First --'
                              : '-- Select Sub Collections (Optional) --',
                          prefixIcon: Icons.subdirectory_arrow_right_rounded,
                          hasValue: currentSelectedList.isNotEmpty ||
                              _subCollectionsController.text.isNotEmpty ||
                              _selectedSubCollectionNames.isNotEmpty,
                          isDark: isDark,
                          borderColor: borderColor,
                          onTap: () async {
                            if (subItems.isEmpty) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(content: Text('Please select at least one collection with sub-collections first')),
                              );
                              return;
                            }
                            final pickedList = await _showMultiSearchablePicker<SubCollectionItem>(
                              context: context,
                              title: 'Select Sub Collections',
                              titleIcon: Icons.subdirectory_arrow_right_rounded,
                              searchHint: 'Search sub-collections...',
                              items: subItems,
                              selectedItems: currentSelectedList,
                              labelBuilder: (s) => s.name,
                              subtitleBuilder: (s) {
                                final parent = selectedCols.where((c) => c.subCollections.any((sub) => sub.id == s.id)).firstOrNull;
                                return parent != null ? 'Collection: ${parent.name}' : '';
                              },
                              isDark: isDark,
                            );
                            if (pickedList != null) {
                              setState(() {
                                _selectedSubCollectionIds = pickedList.map((s) => s.id).toList();
                                _selectedSubCollectionNames = pickedList.map((s) => s.name).toList();
                                _subCollectionsController.text = _selectedSubCollectionNames.join(', ');
                              });
                            }
                          },
                        ),
                        if (subChipNames.isNotEmpty) ...[
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: subChipNames.map((subName) {
                              final subItem = subItems.where((s) => s.name == subName).firstOrNull;
                              return Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF059669).withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(color: const Color(0xFF059669).withValues(alpha: 0.3)),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      subName,
                                      style: GoogleFonts.plusJakartaSans(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w600,
                                        color: const Color(0xFF059669),
                                      ),
                                    ),
                                    if (_isEditing) ...[
                                      const SizedBox(width: 4),
                                      InkWell(
                                        onTap: () {
                                          setState(() {
                                            _selectedSubCollectionNames.remove(subName);
                                            if (subItem != null) {
                                              _selectedSubCollectionIds.remove(subItem.id);
                                            }
                                            _subCollectionsController.text = _selectedSubCollectionNames.join(', ');
                                          });
                                        },
                                        child: const Icon(Icons.close_rounded, size: 12, color: Color(0xFF059669)),
                                      ),
                                    ],
                                  ],
                                ),
                              );
                            }).toList(),
                          ),
                        ],
                      ],
                    );
                  }),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _buildField(
                    controller: _ratingsController,
                    label: 'Rating (0.0 - 5.0)',
                    hint: '4.8',
                    height: 40,
                    readOnly: !_isEditing,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    inputFormatters: [
                      TextInputFormatter.withFunction((oldValue, newValue) {
                        final text = newValue.text;
                        if (text.isEmpty) return newValue;
                        if (!RegExp(r'^\d(\.\d?)?$').hasMatch(text) && text != '.') {
                          return oldValue;
                        }
                        final parsed = double.tryParse(text);
                        if (parsed != null && parsed > 5.0) {
                          return oldValue;
                        }
                        return newValue;
                      }),
                    ],
                    prefixIcon: const Icon(
                      Icons.star_rounded,
                      size: 16,
                      color: Color(0xFFF59E0B),
                    ),
                    isDark: isDark,
                    borderColor: borderColor,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: ProductListingStatusToggle(
                    value: _editIsAvailable,
                    onChanged: _isEditing
                        ? (val) => setState(() => _editIsAvailable = val)
                        : null,
                    isDark: isDark,
                  ),
                ),
                /*
                // Featured Product Banner temporarily commented out
                Expanded(
                  child: Material(
                    color: Colors.transparent,
                    child: SwitchListTile(
                      title: Text(
                        'Featured Product Banner',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: isDark ? Colors.white : const Color(0xFF0F172A),
                        ),
                      ),
                      value: _editIsFeatured,
                      activeThumbColor: const Color(0xFFF59E0B),
                      contentPadding: EdgeInsets.zero,
                      onChanged: (val) => setState(() => _editIsFeatured = val),
                    ),
                  ),
                ),
                */
              ],
            ),
          ],
        ),
      );
  }

  // ==========================================
  // CARD: PACKAGING & COMMERCIAL VARIANTS (MongoDB BSON)
  // ==========================================
  Widget _buildVariantsCard(
    Product p,
    bool isDark,
    Color surfaceColor,
    Color borderColor,
    Color cardBgColor,
  ) {
    final variantsList = _isEditing ? _workingVariants : p.variants;
    if (variantsList.isEmpty) {
      return const SizedBox.shrink();
    }

    final safeIdx = (_selectedVariantIndex < variantsList.length) ? _selectedVariantIndex : 0;
    final activeVariant = variantsList[safeIdx];

    return Container(
      clipBehavior: Clip.antiAlias,
      padding: const EdgeInsets.all(16),
      decoration: _cardDecoration(surfaceColor, borderColor, isDark),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: const Color(0xFF6366F1).withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(Icons.layers_rounded, color: Color(0xFF6366F1), size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Packaging & Commercial Variants (${variantsList.length} SKUs)',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: isDark ? Colors.white : const Color(0xFF0F172A),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _isEditing
                          ? 'Edit variant pricing, pack size, units, and inventory live'
                          : 'MongoDB multi-variant architecture with pack quantity, unit pricing & stock',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 11,
                        color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              if (_isEditing) ...[
                FilledButton.icon(
                  onPressed: _addVariant,
                  icon: const Icon(Icons.add_rounded, size: 16),
                  label: const Text('Add SKU'),
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF059669),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    textStyle: GoogleFonts.plusJakartaSans(fontSize: 12, fontWeight: FontWeight.w700),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                ),
              ] else ...[
                OutlinedButton.icon(
                  onPressed: () {
                    setState(() {
                      _isEditing = true;
                    });
                  },
                  icon: const Icon(Icons.edit_note_rounded, size: 16),
                  label: const Text('Edit Variants'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFF059669),
                    side: const BorderSide(color: Color(0xFF059669)),
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                    textStyle: GoogleFonts.plusJakartaSans(fontSize: 12, fontWeight: FontWeight.w700),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 16),

          // Horizontal Variant Pill Selector strictly clipped inside this card
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            clipBehavior: Clip.antiAlias,
            child: Listener(
              onPointerSignal: (pointerSignal) {
                if (pointerSignal is PointerScrollEvent && _variantScrollController.hasClients) {
                  final delta = pointerSignal.scrollDelta.dy != 0
                      ? pointerSignal.scrollDelta.dy
                      : pointerSignal.scrollDelta.dx;
                  final target = (_variantScrollController.offset + delta)
                      .clamp(0.0, _variantScrollController.position.maxScrollExtent);
                  _variantScrollController.jumpTo(target);
                }
              },
              child: ScrollConfiguration(
                behavior: ScrollConfiguration.of(context).copyWith(
                  dragDevices: {
                    PointerDeviceKind.touch,
                    PointerDeviceKind.mouse,
                    PointerDeviceKind.trackpad,
                    PointerDeviceKind.stylus,
                  },
                ),
                child: SingleChildScrollView(
                  controller: _variantScrollController,
                  scrollDirection: Axis.horizontal,
                  clipBehavior: Clip.hardEdge,
                  physics: const BouncingScrollPhysics(),
                  padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 2),
                  child: Row(
                    children: [
                      ...List.generate(variantsList.length, (idx) {
                        final v = variantsList[idx];
                        final isSelected = idx == safeIdx;

                        return Padding(
                          padding: const EdgeInsets.only(right: 10),
                          child: _VariantPillChip(
                            variant: v,
                            index: idx,
                            isSelected: isSelected,
                            isDark: isDark,
                            isEditing: _isEditing,
                            canDelete: _isEditing && variantsList.length > 1,
                            onTap: () => _selectVariant(idx),
                            onDelete: () => _deleteVariant(idx),
                          ),
                        );
                      }),
                      if (_isEditing) ...[
                        _AddSkuPillButton(
                          isDark: isDark,
                          onTap: _addVariant,
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),

          // Active Variant Section: Unified Form (read-only in Detail mode, editable in Edit/Create mode)
          _buildActiveVariantEditor(activeVariant, safeIdx, isDark, borderColor, cardBgColor),
          const SizedBox(height: 12),

          // Variants Table Header
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  'All Packaging SKUs Matrix',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: isDark ? const Color(0xFFCBD5E1) : const Color(0xFF334155),
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (_isEditing)
                Padding(
                  padding: const EdgeInsets.only(left: 8),
                  child: Text(
                    'Click row to edit SKU',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 11,
                      color: const Color(0xFF059669),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),

          // Full-Width Packaging SKUs Matrix Table
          Container(
            width: double.infinity,
            decoration: BoxDecoration(
              border: Border.all(color: borderColor),
              borderRadius: BorderRadius.circular(8),
            ),
            clipBehavior: Clip.antiAlias,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final tableWidth = constraints.maxWidth > 700 ? constraints.maxWidth : 700.0;
                return SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: SizedBox(
                    width: tableWidth,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // Table Header Row (Full Width)
                        Container(
                          color: isDark ? const Color(0xFF1E293B) : const Color(0xFFF8FAFC),
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                          child: Row(
                            children: [
                              Expanded(
                                flex: 3,
                                child: Text(
                                  'VARIANT / PACK',
                                  style: GoogleFonts.plusJakartaSans(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                                  ),
                                ),
                              ),
                              Expanded(
                                flex: 2,
                                child: Text(
                                  'PACK SIZE',
                                  style: GoogleFonts.plusJakartaSans(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                                  ),
                                ),
                              ),
                              Expanded(
                                flex: 1,
                                child: Text(
                                  'QTY',
                                  style: GoogleFonts.plusJakartaSans(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                                  ),
                                ),
                              ),
                              Expanded(
                                flex: 2,
                                child: Text(
                                  'SELLING RATE',
                                  style: GoogleFonts.plusJakartaSans(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                                  ),
                                ),
                              ),
                              Expanded(
                                flex: 2,
                                child: Text(
                                  'PRINTED MRP',
                                  style: GoogleFonts.plusJakartaSans(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                                  ),
                                ),
                              ),
                              Expanded(
                                flex: 2,
                                child: Text(
                                  'STOCK',
                                  style: GoogleFonts.plusJakartaSans(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                                  ),
                                ),
                              ),
                              Expanded(
                                flex: 2,
                                child: Text(
                                  'BASE RATE',
                                  style: GoogleFonts.plusJakartaSans(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                                  ),
                                ),
                              ),
                              SizedBox(
                                width: 110,
                                child: Text(
                                  'DEFAULT SKU',
                                  textAlign: TextAlign.center,
                                  style: GoogleFonts.plusJakartaSans(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        Divider(height: 1, color: borderColor),

                        // Table Rows (Full Width)
                        ...variantsList.asMap().entries.map((entry) {
                          final idx = entry.key;
                          final v = entry.value;
                          final isCur = idx == safeIdx;

                          return Material(
                            color: isCur
                                ? (isDark
                                    ? const Color(0xFF059669).withValues(alpha: 0.12)
                                    : const Color(0xFF059669).withValues(alpha: 0.06))
                                : Colors.transparent,
                            child: InkWell(
                              onTap: () => _selectVariant(idx),
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                                decoration: BoxDecoration(
                                  border: Border(
                                    bottom: idx < variantsList.length - 1
                                        ? BorderSide(color: borderColor.withValues(alpha: 0.6))
                                        : BorderSide.none,
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    Expanded(
                                      flex: 3,
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Row(
                                            children: [
                                              if (_isEditing && isCur) ...[
                                                const Icon(Icons.edit_rounded, size: 12, color: Color(0xFF059669)),
                                                const SizedBox(width: 4),
                                              ],
                                              Flexible(
                                                child: Text(
                                                  v.label,
                                                  style: GoogleFonts.plusJakartaSans(
                                                    fontSize: 12,
                                                    fontWeight: isCur ? FontWeight.w800 : FontWeight.w600,
                                                    color: isCur
                                                        ? const Color(0xFF059669)
                                                        : (isDark ? Colors.white : const Color(0xFF0F172A)),
                                                  ),
                                                  overflow: TextOverflow.ellipsis,
                                                  maxLines: 1,
                                                ),
                                              ),
                                            ],
                                          ),
                                          if (v.sku.isNotEmpty) ...[
                                            const SizedBox(height: 2),
                                            Container(
                                              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                                              decoration: BoxDecoration(
                                                color: isDark
                                                    ? const Color(0xFF334155).withValues(alpha: 0.5)
                                                    : const Color(0xFFE2E8F0),
                                                borderRadius: BorderRadius.circular(3),
                                              ),
                                              child: Text(
                                                v.sku,
                                                style: GoogleFonts.plusJakartaSans(
                                                  fontSize: 10,
                                                  fontWeight: FontWeight.w700,
                                                  color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF475569),
                                                ),
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                    ),
                                    Expanded(
                                      flex: 2,
                                      child: Text(
                                        '${v.packSize} ${v.unit}',
                                        style: GoogleFonts.plusJakartaSans(
                                          fontSize: 11.5,
                                          color: isDark ? const Color(0xFFCBD5E1) : const Color(0xFF334155),
                                        ),
                                        overflow: TextOverflow.ellipsis,
                                        maxLines: 1,
                                      ),
                                    ),
                                    Expanded(
                                      flex: 1,
                                      child: Text(
                                        '${v.packQuantity}',
                                        style: GoogleFonts.plusJakartaSans(
                                          fontSize: 11.5,
                                          color: isDark ? const Color(0xFFCBD5E1) : const Color(0xFF334155),
                                        ),
                                        overflow: TextOverflow.ellipsis,
                                        maxLines: 1,
                                      ),
                                    ),
                                    Expanded(
                                      flex: 2,
                                      child: Text(
                                        '₹${v.displayRate.toStringAsFixed(0)}',
                                        style: GoogleFonts.plusJakartaSans(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w800,
                                          color: const Color(0xFF059669),
                                        ),
                                        overflow: TextOverflow.ellipsis,
                                        maxLines: 1,
                                      ),
                                    ),
                                    Expanded(
                                      flex: 2,
                                      child: Text(
                                        '₹${v.printedMrp.toStringAsFixed(0)}',
                                        style: GoogleFonts.plusJakartaSans(
                                          fontSize: 11,
                                          color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                                          decoration: v.printedMrp > v.displayRate ? TextDecoration.lineThrough : null,
                                        ),
                                        overflow: TextOverflow.ellipsis,
                                        maxLines: 1,
                                      ),
                                    ),
                                    Expanded(
                                      flex: 2,
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Container(
                                            width: 6,
                                            height: 6,
                                            decoration: BoxDecoration(
                                              shape: BoxShape.circle,
                                              color: v.stock > 50 ? const Color(0xFF10B981) : const Color(0xFFF59E0B),
                                            ),
                                          ),
                                          const SizedBox(width: 5),
                                          Flexible(
                                            child: Text(
                                              '${v.stock} Units',
                                              style: GoogleFonts.plusJakartaSans(
                                                fontSize: 11.5,
                                                fontWeight: FontWeight.w700,
                                                color: v.stock > 50 ? const Color(0xFF10B981) : const Color(0xFFF59E0B),
                                              ),
                                              overflow: TextOverflow.ellipsis,
                                              maxLines: 1,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    Expanded(
                                      flex: 2,
                                      child: Text(
                                        v.pricePerBaseUnit > 0 ? '₹${v.pricePerBaseUnit.toStringAsFixed(3)}' : '-',
                                        style: GoogleFonts.plusJakartaSans(
                                          fontSize: 11,
                                          color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                                        ),
                                        overflow: TextOverflow.ellipsis,
                                        maxLines: 1,
                                      ),
                                    ),
                                    SizedBox(
                                      width: 110,
                                      child: Center(
                                        child: FittedBox(
                                          fit: BoxFit.scaleDown,
                                          child: v.isDefault
                                              ? Container(
                                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
                                                  decoration: BoxDecoration(
                                                    color: const Color(0xFF10B981).withValues(alpha: 0.14),
                                                    borderRadius: BorderRadius.circular(6),
                                                    border: Border.all(color: const Color(0xFF10B981).withValues(alpha: 0.4)),
                                                  ),
                                                  child: Row(
                                                    mainAxisSize: MainAxisSize.min,
                                                    children: [
                                                      const Icon(Icons.star_rounded, size: 12, color: Color(0xFF10B981)),
                                                      const SizedBox(width: 3),
                                                      Text(
                                                        'Default',
                                                        style: GoogleFonts.plusJakartaSans(
                                                          fontSize: 10,
                                                          fontWeight: FontWeight.w800,
                                                          color: const Color(0xFF10B981),
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                                )
                                              : (_isEditing
                                                  ? InkWell(
                                                      onTap: () => _setVariantAsDefault(idx),
                                                      borderRadius: BorderRadius.circular(6),
                                                      child: Container(
                                                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                                                        decoration: BoxDecoration(
                                                          color: isDark ? const Color(0xFF1E293B) : const Color(0xFFF1F5F9),
                                                          borderRadius: BorderRadius.circular(6),
                                                          border: Border.all(
                                                            color: isDark ? const Color(0xFF475569) : const Color(0xFFCBD5E1),
                                                          ),
                                                        ),
                                                        child: Row(
                                                          mainAxisSize: MainAxisSize.min,
                                                          children: [
                                                            const Icon(Icons.star_outline_rounded, size: 12, color: Color(0xFFD97706)),
                                                            const SizedBox(width: 3),
                                                            Text(
                                                              'Set Default',
                                                              style: GoogleFonts.plusJakartaSans(
                                                                fontSize: 9.5,
                                                                fontWeight: FontWeight.w700,
                                                                color: isDark ? const Color(0xFFCBD5E1) : const Color(0xFF334155),
                                                              ),
                                                            ),
                                                          ],
                                                        ),
                                                      ),
                                                    )
                                                  : InkWell(
                                                      onTap: _isSettingDefaultVariant ? null : () => _setVariantAsDefaultOnServer(v.id, v.label),
                                                      borderRadius: BorderRadius.circular(6),
                                                      child: Container(
                                                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                                                        decoration: BoxDecoration(
                                                          color: const Color(0xFFD97706).withValues(alpha: 0.1),
                                                          borderRadius: BorderRadius.circular(6),
                                                          border: Border.all(color: const Color(0xFFD97706).withValues(alpha: 0.4)),
                                                        ),
                                                        child: Row(
                                                          mainAxisSize: MainAxisSize.min,
                                                          children: [
                                                            const Icon(Icons.star_outline_rounded, size: 12, color: Color(0xFFD97706)),
                                                            const SizedBox(width: 3),
                                                            Text(
                                                              'Set Default',
                                                              style: GoogleFonts.plusJakartaSans(
                                                                fontSize: 9.5,
                                                                fontWeight: FontWeight.w700,
                                                                color: const Color(0xFFD97706),
                                                              ),
                                                            ),
                                                          ],
                                                        ),
                                                      ),
                                                    )),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        }),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildActiveVariantEditor(
    ProductVariant v,
    int index,
    bool isDark,
    Color borderColor,
    Color cardBgColor,
  ) {
    final surfaceColor = isDark ? const Color(0xFF1E293B) : Colors.white;

    return Container(
      decoration: BoxDecoration(
        color: surfaceColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFF059669).withValues(alpha: 0.45), width: 1.5),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF059669).withValues(alpha: 0.05),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 1. Header Bar: Identity, Default Badge & Actions
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
              borderRadius: const BorderRadius.vertical(top: Radius.circular(11)),
              border: Border(bottom: BorderSide(color: borderColor)),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: const Color(0xFF059669).withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: const Color(0xFF059669).withValues(alpha: 0.3)),
                  ),
                  child: Text(
                    _isEditing ? 'Editing SKU #${index + 1}' : 'SKU #${index + 1}',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      color: const Color(0xFF059669),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Row(
                    children: [
                      Flexible(
                        child: Text(
                          v.label.isNotEmpty ? v.label : 'Packaging Variant',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w800,
                            color: isDark ? Colors.white : const Color(0xFF0F172A),
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 8),
                      if (v.isDefault)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                          decoration: BoxDecoration(
                            color: const Color(0xFFD97706).withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(5),
                            border: Border.all(color: const Color(0xFFD97706).withValues(alpha: 0.35)),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.star_rounded, size: 12, color: Color(0xFFD97706)),
                              const SizedBox(width: 3),
                              Text(
                                'Primary Default SKU',
                                style: GoogleFonts.plusJakartaSans(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w800,
                                  color: const Color(0xFFD97706),
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
                if (_isEditing) ...[
                  const SizedBox(width: 8),
                  if (!v.isDefault)
                    IconButton(
                      tooltip: 'Set as Default SKU',
                      icon: const Icon(Icons.star_outline_rounded, size: 18, color: Color(0xFFD97706)),
                      onPressed: () => _setVariantAsDefault(index),
                      visualDensity: VisualDensity.compact,
                    ),
                  const SizedBox(width: 6),
                  IconButton(
                    tooltip: 'Duplicate Variant',
                    icon: const Icon(Icons.copy_rounded, size: 16),
                    onPressed: () => _duplicateVariant(index),
                    visualDensity: VisualDensity.compact,
                  ),
                  if (_workingVariants.length > 1) ...[
                    const SizedBox(width: 4),
                    IconButton(
                      tooltip: 'Delete Variant',
                      icon: const Icon(Icons.delete_outline_rounded, size: 17, color: Color(0xFFEF4444)),
                      onPressed: () => _deleteVariant(index),
                      visualDensity: VisualDensity.compact,
                    ),
                  ],
                ],
              ],
            ),
          ),

          // 2. Form Body with Clear Industry Sections
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // SECTION 1: PACKAGING & IDENTIFICATION
                _buildVariantSubSectionHeader(
                  Icons.inventory_2_outlined,
                  'PACKAGING & IDENTIFICATION',
                  isDark,
                ),
                const SizedBox(height: 10),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      flex: 3,
                      child: VariantLabelSelector(
                        key: ValueKey('variant_label_$_selectedVariantIndex'),
                        controller: _variantController,
                        isDark: isDark,
                        isRequired: true,
                        readOnly: !_isEditing,
                        onChanged: _onVariantFieldChanged,
                        onSelected: (item) {
                          if (item.packSize > 0) {
                            setState(() {
                              _packSizeController.text =
                                  item.packSize == item.packSize.roundToDouble()
                                      ? item.packSize.toInt().toString()
                                      : item.packSize.toString();
                              _unitController.text = _normalizeUnit(item.unit);
                              _packQuantityController.text = item.packQuantity.toString();
                            });
                            _onVariantFieldChanged();
                          }
                        },
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      flex: 2,
                      child: _buildDropdownField(
                        label: 'Fulfilled / Shipped By',
                        value: _shippedByController.text.trim().isNotEmpty
                            ? _shippedByController.text.trim()
                            : 'essentialbiocropscience',
                        items: _shippedByOptions,
                        prefixIcon: Icons.local_shipping_outlined,
                        isDark: isDark,
                        borderColor: borderColor,
                        readOnly: !_isEditing,
                        onChanged: (val) {
                          if (val != null) {
                            setState(() => _shippedByController.text = val);
                            _onVariantFieldChanged();
                          }
                        },
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      flex: 2,
                      child: _buildDropdownField(
                        label: 'Shipping Through *',
                        value: _shippingThroughController.text.trim(),
                        items: kShippingThroughOptions,
                        hint: '-- Select Shipping Through --',
                        allowNull: true,
                        prefixIcon: Icons.directions_car_outlined,
                        isDark: isDark,
                        borderColor: borderColor,
                        readOnly: !_isEditing,
                        onChanged: (val) {
                          if (val != null) {
                            setState(() => _shippingThroughController.text = val);
                            _onVariantFieldChanged();
                          }
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: _buildField(
                        controller: _packSizeController,
                        label: 'Pack Size *',
                        hint: 'Auto from Variant Label',
                        keyboardType: TextInputType.number,
                        isDark: isDark,
                        borderColor: borderColor,
                        readOnly: true,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _buildDropdownField(
                        label: 'Unit *',
                        value: _normalizeUnit(_unitController.text),
                        items: const ['ml', 'Ltr', 'g', 'kg', 'pcs'],
                        hint: 'Auto from Variant Label',
                        allowNull: true,
                        prefixIcon: Icons.straighten_rounded,
                        isDark: isDark,
                        borderColor: borderColor,
                        readOnly: true,
                        onChanged: (val) {
                          if (val != null) {
                            setState(() => _unitController.text = val);
                            _onVariantFieldChanged();
                          }
                        },
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _buildField(
                        controller: _packQuantityController,
                        label: 'Pack Quantity *',
                        hint: 'Auto from Variant Label',
                        keyboardType: TextInputType.number,
                        isDark: isDark,
                        borderColor: borderColor,
                        readOnly: true,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Divider(height: 1, color: borderColor),
                const SizedBox(height: 14),

                // SECTION 2: PRICING & INVENTORY
                _buildVariantSubSectionHeader(
                  Icons.currency_rupee_rounded,
                  'PRICING & INVENTORY',
                  isDark,
                ),
                const SizedBox(height: 10),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: _buildField(
                        controller: _displayRateController,
                        label: 'Selling Rate (₹) *',
                        hint: _editIsMarketplace
                            ? 'Auto: SWG + Comm + Courier + ₹60'
                            : 'e.g. 500',
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        isDark: isDark,
                        borderColor: borderColor,
                        readOnly: !_isEditing || _editIsMarketplace,
                        onChanged: _editIsMarketplace
                            ? null
                            : (_) {
                                _recalculateSwgFromSellingRate();
                                _onVariantFieldChanged();
                              },
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _buildField(
                        controller: _printedMrpController,
                        label: 'Printed MRP (₹) *',
                        hint: '1200.00',
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        isDark: isDark,
                        borderColor: borderColor,
                        readOnly: !_isEditing,
                        onChanged: (_) => _onVariantFieldChanged(),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: _buildField(
                        controller: _commissionController,
                        label: 'Commission (%)',
                        hint: _editIsMarketplace
                            ? 'Per-variant % (default from Technical Name)'
                            : 'Auto from Seller (Dealer Commission)',
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        isDark: isDark,
                        borderColor: borderColor,
                        readOnly: !_isEditing || !_editIsMarketplace,
                        onChanged: _editIsMarketplace
                            ? (val) {
                                final comm = double.tryParse(val.trim()) ?? 0.0;
                                _applyCommissionToCurrentVariant(comm);
                              }
                            : null,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _buildField(
                        controller: _swgController,
                        label: 'Seller Will Get (SWG ₹)',
                        hint: _editIsMarketplace
                            ? 'e.g. 400'
                            : 'Auto: Selling Rate − Comm%',
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        isDark: isDark,
                        borderColor: borderColor,
                        readOnly: !_isEditing || !_editIsMarketplace,
                        onChanged: _editIsMarketplace
                            ? (_) {
                                _recalculateSellingRate();
                                _onVariantFieldChanged();
                              }
                            : null,
                      ),
                    ),
                    if (_editIsMarketplace) ...[
                      const SizedBox(width: 12),
                      Expanded(
                        child: _buildField(
                          controller: _courierChargesController,
                          label: 'Courier Charge (₹)',
                          hint: 'Auto from Weight (g)',
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          isDark: isDark,
                          borderColor: borderColor,
                          readOnly: true,
                        ),
                      ),
                    ],
                    const SizedBox(width: 12),
                    Expanded(
                      child: _buildField(
                        controller: _stockController,
                        label: 'Stock Quantity (Units) *',
                        hint: '100',
                        keyboardType: TextInputType.number,
                        isDark: isDark,
                        borderColor: borderColor,
                        readOnly: !_isEditing,
                        onChanged: (_) => _onVariantFieldChanged(),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (_editIsMarketplace) ...[
                      Expanded(
                        child: _buildField(
                          controller: _codChargeController,
                          label: 'COD & Bank Charge (₹)',
                          hint: '60',
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          isDark: isDark,
                          borderColor: borderColor,
                          readOnly: !_isEditing,
                          onChanged: (_) {
                            _recalculateSellingRate();
                            _onVariantFieldChanged();
                          },
                        ),
                      ),
                      const SizedBox(width: 12),
                    ],
                    Expanded(
                      child: _buildDropdownField(
                        label: 'Payment Method *',
                        value: _paymentMethodController.text.trim(),
                        items: kPaymentMethodOptions,
                        hint: '-- Select Payment Method --',
                        allowNull: true,
                        prefixIcon: Icons.payments_outlined,
                        isDark: isDark,
                        borderColor: borderColor,
                        readOnly: !_isEditing,
                        onChanged: (val) {
                          if (val != null) {
                            setState(() => _paymentMethodController.text = val);
                            _onVariantFieldChanged();
                          }
                        },
                      ),
                    ),
                  ],
                ),
                Builder(
                  builder: (_) {
                    final rateVal = double.tryParse(_displayRateController.text.trim());
                    final mrpVal = double.tryParse(_printedMrpController.text.trim());
                    final courierVal = double.tryParse(_courierChargesController.text.trim());
                    final swgVal = double.tryParse(_swgController.text.trim());
                    final commVal = double.tryParse(_commissionController.text.trim()) ?? 0.0;
                    final packQtyVal = int.tryParse(_packQuantityController.text.trim()) ?? 1;
                    final hasPrice = (rateVal != null && rateVal > 0) || (mrpVal != null && mrpVal > 0);
                    if (!hasPrice) return const SizedBox.shrink();
                    final hasBoth = (rateVal != null && rateVal > 0) && (mrpVal != null && mrpVal > 0);
                    final discRs = hasBoth && mrpVal > rateVal ? (mrpVal - rateVal) : 0.0;
                    final discPct = hasBoth && discRs > 0 ? ((discRs / mrpVal) * 100) : 0.0;
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const SizedBox(height: 12),
                        LiveDiscountPill(
                          hasBothPrices: hasBoth,
                          rate: rateVal,
                          mrp: mrpVal,
                          discountRs: discRs,
                          discountPct: discPct,
                          isDark: isDark,
                          borderColor: borderColor,
                        ),
                        if (rateVal != null && rateVal > 0) ...[
                          const SizedBox(height: 12),
                          LivePriceCalculation(
                            rate: rateVal,
                            mrp: mrpVal,
                            swg: swgVal,
                            packSize: double.tryParse(_packSizeController.text.trim()) ?? 0.0,
                            unit: _unitController.text.trim(),
                            packQuantity: packQtyVal,
                            courierCharges: _editIsMarketplace ? courierVal : 0.0,
                            codCharge: _editIsMarketplace
                                ? (double.tryParse(_codChargeController.text.trim()) ?? 0.0)
                                : 0.0,
                            commissionPercentage: commVal,
                            discountRs: discRs,
                            discountPct: discPct,
                            isDark: isDark,
                            isMarketplace: _editIsMarketplace,
                          ),
                        ],
                      ],
                    );
                  },
                ),
                const SizedBox(height: 16),
                Divider(height: 1, color: borderColor),
                const SizedBox(height: 14),

                // SECTION 3: SHIPPING & RETURN POLICY
                _buildVariantSubSectionHeader(
                  Icons.local_shipping_outlined,
                  'SHIPPING & RETURN POLICY',
                  isDark,
                ),
                const SizedBox(height: 10),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: _buildField(
                        controller: _weightController,
                        label: 'Weight (g)',
                        hint: '500',
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        isDark: isDark,
                        borderColor: borderColor,
                        readOnly: !_isEditing,
                        onChanged: (_) {
                          _recalculateCourierFromWeight();
                          _recalculateSellingRate();
                          _onVariantFieldChanged();
                        },
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _buildField(
                        controller: _dimLengthController,
                        label: 'Length',
                        hint: 'e.g. 20',
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        isDark: isDark,
                        borderColor: borderColor,
                        readOnly: !_isEditing,
                        onChanged: (_) => _onVariantFieldChanged(),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _buildField(
                        controller: _dimWidthController,
                        label: 'Width',
                        hint: 'e.g. 10',
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        isDark: isDark,
                        borderColor: borderColor,
                        readOnly: !_isEditing,
                        onChanged: (_) => _onVariantFieldChanged(),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _buildField(
                        controller: _dimHeightController,
                        label: 'Height',
                        hint: 'e.g. 10',
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        isDark: isDark,
                        borderColor: borderColor,
                        readOnly: !_isEditing,
                        onChanged: (_) => _onVariantFieldChanged(),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _buildDropdownField(
                        label: 'Dim. Unit',
                        value: _selectedDimensionUnit,
                        items: const ['cm', 'inch', 'mm'],
                        isDark: isDark,
                        borderColor: borderColor,
                        readOnly: !_isEditing,
                        onChanged: (val) {
                          if (val != null) {
                            setState(() => _selectedDimensionUnit = val);
                            _onVariantFieldChanged();
                          }
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                _buildField(
                  controller: _refundPolicyController,
                  label: 'Refund & Return Policy',
                  hint: '7-day replacement for sealed bottle',
                  isDark: isDark,
                  borderColor: borderColor,
                  readOnly: !_isEditing,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildVariantSubSectionHeader(IconData icon, String title, bool isDark) {
    return Row(
      children: [
        Icon(icon, size: 14, color: const Color(0xFF059669)),
        const SizedBox(width: 6),
        Text(
          title,
          style: GoogleFonts.plusJakartaSans(
            fontSize: 10.5,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.7,
            color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
          ),
        ),
      ],
    );
  }

  // ==========================================
  // CARD 2: IMAGE & VISUAL ASSETS
  // ==========================================
  int _remainingExistingImageCount(Product p) {
    if (p.productImages.isNotEmpty) {
      return p.productImages
          .where((img) => img.id.isEmpty || !_pendingDeleteImageIds.contains(img.id))
          .length;
    }
    return p.images.where((u) => u.trim().isNotEmpty).length;
  }

  Future<void> _pickProductImages() async {
    const maxImages = 6;
    final currentTotal = _remainingExistingImageCount(_currentProduct) + _pendingImages.length;
    if (currentTotal >= maxImages) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Maximum of 6 product images allowed. Please remove an image before adding more.'),
            backgroundColor: Color(0xFFDC2626),
          ),
        );
      }
      return;
    }

    try {
      final files = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['png', 'jpg', 'jpeg', 'webp'],
      );
      if (files.isNotEmpty) {
        final remainingSlots = maxImages - currentTotal;
        final filesToAdd = files.take(remainingSlots).toList();

        for (final f in filesToAdd) {
          final bytes = await f.readAsBytes();
          if (bytes.isNotEmpty) {
            _pendingImages.add(ProductImageUploadItem(name: f.name, bytes: bytes));
          }
        }

        if (files.length > remainingSlots && mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Added $remainingSlots image(s). Maximum limit of 6 product images reached.'),
              backgroundColor: const Color(0xFFF59E0B),
            ),
          );
        }

        if (_pendingImages.isNotEmpty) {
          setState(() {
            _activePreviewImageIndex =
                _remainingExistingImageCount(_currentProduct) + _pendingImages.length - 1;
          });
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to pick images: $e'),
            backgroundColor: const Color(0xFFDC2626),
          ),
        );
      }
    }
  }

  Future<void> _downloadActiveProductImage({
    required Product product,
    required int imageIndex,
    required bool isShowingPending,
    required int? pendingIndex,
    required ({String id, String primary, List<String> fallbacks})?
        uploadedEntry,
  }) async {
    if (_isDownloadingImage) return;

    if (isShowingPending &&
        pendingIndex != null &&
        pendingIndex >= 0 &&
        pendingIndex < _pendingImages.length) {
      final pending = _pendingImages[pendingIndex];
      downloadBytes(Uint8List.fromList(pending.bytes), pending.name);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            duration: const Duration(seconds: 2),
            content: Text('Downloaded ${pending.name}'),
            backgroundColor: const Color(0xFF059669),
          ),
        );
      }
      return;
    }

    final candidates = <String>[
      if (uploadedEntry != null) ...[
        if (uploadedEntry.primary.isNotEmpty) uploadedEntry.primary,
        ...uploadedEntry.fallbacks,
      ],
      if (product.originalImageUrl.isNotEmpty) product.originalImageUrl,
      ...product.candidateImageUrls,
    ].where((u) => u.trim().isNotEmpty).toSet().toList();

    if (candidates.isEmpty) return;

    setState(() => _isDownloadingImage = true);
    try {
      http.Response? successRes;
      String? matchedUrl;
      for (final url in candidates) {
        try {
          final res = await http.get(Uri.parse(url));
          if (res.statusCode >= 200 &&
              res.statusCode < 300 &&
              res.bodyBytes.isNotEmpty) {
            successRes = res;
            matchedUrl = url;
            break;
          }
        } catch (_) {}
      }

      if (successRes == null || matchedUrl == null) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Could not download image. Please try again.'),
              backgroundColor: Color(0xFFDC2626),
            ),
          );
        }
        return;
      }

      final pathLower = Uri.tryParse(matchedUrl)?.path.toLowerCase() ?? '';
      final contentType =
          (successRes.headers['content-type'] ?? '').toLowerCase();
      String ext = 'jpg';
      if (pathLower.endsWith('.png') || contentType.contains('png')) {
        ext = 'png';
      } else if (pathLower.endsWith('.webp') || contentType.contains('webp')) {
        ext = 'webp';
      } else if (pathLower.endsWith('.jpeg')) {
        ext = 'jpeg';
      }

      final baseRaw = product.sku.trim().isNotEmpty
          ? product.sku.trim()
          : product.title.trim();
      final safeBase = baseRaw
          .replaceAll(RegExp(r'[^a-zA-Z0-9_-]+'), '_')
          .replaceAll(RegExp(r'^_+|_+$'), '');
      final filename =
          '${safeBase.isEmpty ? 'product' : safeBase}_img${imageIndex + 1}.$ext';

      downloadBytes(successRes.bodyBytes, filename);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            duration: const Duration(seconds: 2),
            content: Text('Downloaded $filename'),
            backgroundColor: const Color(0xFF059669),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isDownloadingImage = false);
      }
    }
  }

  Future<void> _replaceProductImage({
    String? existingImageId,
    int? pendingIndex,
  }) async {
    try {
      final files = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['png', 'jpg', 'jpeg', 'webp'],
      );
      if (files.isEmpty) return;
      final f = files.first;
      final bytes = await f.readAsBytes();
      if (bytes.isEmpty || !mounted) return;

      setState(() {
        if (pendingIndex != null &&
            pendingIndex >= 0 &&
            pendingIndex < _pendingImages.length) {
          _pendingImages[pendingIndex] =
              ProductImageUploadItem(name: f.name, bytes: bytes);
        } else {
          if (existingImageId != null && existingImageId.isNotEmpty) {
            _pendingDeleteImageIds.add(existingImageId);
          }
          _pendingImages.add(ProductImageUploadItem(name: f.name, bytes: bytes));
          _activePreviewImageIndex =
              _remainingExistingImageCount(_currentProduct) + _pendingImages.length - 1;
        }
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to replace image: $e'),
            backgroundColor: const Color(0xFFDC2626),
          ),
        );
      }
    }
  }

  Widget _buildImageAndMediaCard(
    Product p,
    bool isDark,
    Color surfaceColor,
    Color borderColor,
    Color cardBgColor, {
    bool embedded = false,
  }) {
    const double heroHeight = 156.0;
    Widget heroWidget;

    final uploadedImageEntries =
        <({String id, String primary, List<String> fallbacks})>[];
    if (p.productImages.isNotEmpty) {
      for (final img in p.productImages) {
        if (img.id.isNotEmpty && _pendingDeleteImageIds.contains(img.id)) {
          continue;
        }
        final candidates = [
          img.originalUrl,
          img.midUrl,
          img.lowUrl,
        ].where((u) => u.isNotEmpty).toList();
        final primary = candidates.isNotEmpty ? candidates.first : '';
        if (primary.isNotEmpty) {
          uploadedImageEntries.add((id: img.id, primary: primary, fallbacks: candidates));
        }
      }
    } else if (p.images.isNotEmpty) {
      for (final url in p.images) {
        if (url.trim().isNotEmpty) {
          uploadedImageEntries.add((id: '', primary: url.trim(), fallbacks: [url.trim()]));
        }
      }
    }

    final totalImagesCount = uploadedImageEntries.length + _pendingImages.length;
    final clampedIndex = totalImagesCount == 0
        ? 0
        : _activePreviewImageIndex.clamp(0, totalImagesCount - 1);
    final isShowingPending =
        totalImagesCount > 0 && clampedIndex >= uploadedImageEntries.length;
    final activePendingIdx =
        isShowingPending ? clampedIndex - uploadedImageEntries.length : null;
    final activeUploadedEntry =
        (!isShowingPending && uploadedImageEntries.isNotEmpty)
            ? uploadedImageEntries[clampedIndex]
            : null;

    if (isShowingPending && activePendingIdx != null) {
      heroWidget = Image.memory(
        Uint8List.fromList(_pendingImages[activePendingIdx].bytes),
        fit: BoxFit.cover,
        width: double.infinity,
        height: heroHeight,
      );
    } else if (activeUploadedEntry != null) {
      heroWidget = AppProductImage(
        imageUrl: activeUploadedEntry.primary,
        fallbackUrls: activeUploadedEntry.fallbacks,
        width: double.infinity,
        height: heroHeight,
        borderRadius: 10,
        borderColor: borderColor,
        categoryColor: const Color(0xFF64748B),
        fit: BoxFit.cover,
        backgroundColor: isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
        padding: EdgeInsets.zero,
      );
    } else if (_pendingDeleteImageIds.isEmpty && p.originalImageUrl.isNotEmpty) {
      heroWidget = AppProductImage(
        imageUrl: p.originalImageUrl,
        fallbackUrls: p.candidateImageUrls,
        width: double.infinity,
        height: heroHeight,
        borderRadius: 10,
        borderColor: borderColor,
        categoryColor: const Color(0xFF64748B),
        fit: BoxFit.cover,
        backgroundColor: isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
        padding: EdgeInsets.zero,
      );
    } else {
      heroWidget = InkWell(
        onTap: _isEditing && totalImagesCount < 5 ? _pickProductImages : null,
        child: Container(
          color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.cloud_upload_outlined,
                size: 38,
                color: isDark ? const Color(0xFF64748B) : const Color(0xFF94A3B8),
              ),
              const SizedBox(height: 6),
              Text(
                'No product images uploaded',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                ),
              ),
              if (_isEditing) ...[
                const SizedBox(height: 2),
                Text(
                  'Click or tap button below to browse (max 5)',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 10.5,
                    color: const Color(0xFF059669),
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ],
          ),
        ),
      );
    }

    return Container(
      padding: EdgeInsets.all(embedded ? 10 : 12),
      decoration: BoxDecoration(
        color: embedded ? cardBgColor : surfaceColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: SizedBox(
              height: heroHeight,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  heroWidget,

                  // Original Asset Badge (Top Left)
                  Positioned(
                    top: 8,
                    left: 8,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.72),
                        borderRadius: BorderRadius.circular(5),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            _pendingImages.isNotEmpty ? Icons.fiber_new_rounded : Icons.image_outlined,
                            size: 11,
                            color: _pendingImages.isNotEmpty ? const Color(0xFF10B981) : Colors.white70,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            isShowingPending
                                ? 'New Upload (${clampedIndex + 1}/$totalImagesCount)'
                                : totalImagesCount > 1
                                    ? 'Image ${clampedIndex + 1}/$totalImagesCount'
                                    : 'Original Image',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              color: Colors.white,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (!_isEditing &&
                      (isShowingPending ||
                          activeUploadedEntry != null ||
                          (_pendingDeleteImageIds.isEmpty &&
                              p.originalImageUrl.isNotEmpty)))
                    Positioned(
                      top: 8,
                      right: 8,
                      child: Tooltip(
                        message: 'Download this image',
                        child: InkWell(
                          onTap: _isDownloadingImage
                              ? null
                              : () => _downloadActiveProductImage(
                                    product: p,
                                    imageIndex: clampedIndex,
                                    isShowingPending: isShowingPending,
                                    pendingIndex: activePendingIdx,
                                    uploadedEntry: activeUploadedEntry,
                                  ),
                          borderRadius: BorderRadius.circular(999),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.72),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (_isDownloadingImage)
                                  const SizedBox(
                                    width: 11,
                                    height: 11,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 1.8,
                                      color: Colors.white,
                                    ),
                                  )
                                else
                                  const Icon(
                                    Icons.download_rounded,
                                    size: 13,
                                    color: Colors.white,
                                  ),
                                const SizedBox(width: 4),
                                Text(
                                  _isDownloadingImage ? 'Saving...' : 'Download',
                                  style: GoogleFonts.plusJakartaSans(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w700,
                                    color: Colors.white,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  if (_isEditing &&
                      (isShowingPending ||
                          (activeUploadedEntry != null &&
                              activeUploadedEntry.id.isNotEmpty)))
                    Positioned(
                      top: 8,
                      right: 8,
                      child: Tooltip(
                        message: 'Remove this image',
                        child: InkWell(
                          onTap: () {
                            setState(() {
                              if (isShowingPending && activePendingIdx != null) {
                                _pendingImages.removeAt(activePendingIdx);
                              } else if (activeUploadedEntry != null &&
                                  activeUploadedEntry.id.isNotEmpty) {
                                _pendingDeleteImageIds.add(activeUploadedEntry.id);
                              }
                              final nextCount =
                                  _remainingExistingImageCount(p) + _pendingImages.length;
                              if (_activePreviewImageIndex >= nextCount) {
                                _activePreviewImageIndex = (nextCount - 1).clamp(0, 999);
                              }
                            });
                          },
                          borderRadius: BorderRadius.circular(999),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFFDC2626).withValues(alpha: 0.92),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.delete_outline_rounded,
                                  size: 12,
                                  color: Colors.white,
                                ),
                                const SizedBox(width: 3),
                                Text(
                                  'Remove',
                                  style: GoogleFonts.plusJakartaSans(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w700,
                                    color: Colors.white,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  if (_isSaving &&
                      (_pendingImages.isNotEmpty ||
                          _pendingDeleteImageIds.isNotEmpty))
                    Positioned.fill(
                      child: Container(
                        color: Colors.black.withValues(alpha: 0.48),
                        alignment: Alignment.center,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const SizedBox(
                              width: 24,
                              height: 24,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.4,
                                color: Colors.white,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              'Updating images...',
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: Colors.white,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          if (totalImagesCount > 0) ...[
            const SizedBox(height: 8),
            SizedBox(
              height: 52,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: totalImagesCount,
                separatorBuilder: (_, index) => const SizedBox(width: 6),
                itemBuilder: (context, idx) {
                  final isPendingThumb = idx >= uploadedImageEntries.length;
                  final isSel = idx == clampedIndex;
                  return InkWell(
                    onTap: () => setState(() => _activePreviewImageIndex = idx),
                    borderRadius: BorderRadius.circular(6),
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        Container(
                          width: 48,
                          height: 48,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(
                              color: isSel ? const Color(0xFF059669) : borderColor,
                              width: isSel ? 2 : 1,
                            ),
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(5),
                            child: isPendingThumb
                                ? Image.memory(
                                    Uint8List.fromList(
                                      _pendingImages[idx - uploadedImageEntries.length].bytes,
                                    ),
                                    fit: BoxFit.cover,
                                  )
                                : AppProductImage(
                                    imageUrl: uploadedImageEntries[idx].primary,
                                    fallbackUrls: uploadedImageEntries[idx].fallbacks,
                                    width: 48,
                                    height: 48,
                                    borderRadius: 5,
                                    borderColor: Colors.transparent,
                                    categoryColor: const Color(0xFF64748B),
                                    fit: BoxFit.cover,
                                    backgroundColor: isDark
                                        ? const Color(0xFF0F172A)
                                        : const Color(0xFFF8FAFC),
                                    padding: EdgeInsets.zero,
                                  ),
                          ),
                        ),
                        if (_isEditing &&
                            (isPendingThumb ||
                                uploadedImageEntries[idx].id.isNotEmpty))
                          Positioned(
                            top: -3,
                            right: -3,
                            child: InkWell(
                              onTap: () {
                                setState(() {
                                  if (isPendingThumb) {
                                    _pendingImages
                                        .removeAt(idx - uploadedImageEntries.length);
                                  } else {
                                    _pendingDeleteImageIds
                                        .add(uploadedImageEntries[idx].id);
                                  }
                                  final nextCount =
                                      _remainingExistingImageCount(p) +
                                          _pendingImages.length;
                                  if (_activePreviewImageIndex >= nextCount) {
                                    _activePreviewImageIndex =
                                        (nextCount - 1).clamp(0, 999);
                                  }
                                });
                              },
                              child: Container(
                                padding: const EdgeInsets.all(2),
                                decoration: const BoxDecoration(
                                  color: Color(0xFFDC2626),
                                  shape: BoxShape.circle,
                                ),
                                child: const Icon(
                                  Icons.close_rounded,
                                  size: 10,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ],
          if (_isEditing) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  onPressed: totalImagesCount >= 6 ? null : _pickProductImages,
                  icon: Icon(
                    totalImagesCount >= 6
                        ? Icons.check_circle_outline_rounded
                        : Icons.add_photo_alternate_outlined,
                    size: 15,
                  ),
                  label: Text(
                    totalImagesCount >= 6
                        ? 'Max 6/6 Images'
                        : 'Add Image ($totalImagesCount/6)',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: totalImagesCount >= 6
                        ? const Color(0xFF64748B)
                        : const Color(0xFF059669),
                    side: BorderSide(
                      color: totalImagesCount >= 6
                          ? borderColor
                          : const Color(0xFF059669),
                    ),
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                ),
                if (totalImagesCount > 0) ...[
                  OutlinedButton.icon(
                    onPressed: () => _replaceProductImage(
                      existingImageId: activeUploadedEntry?.id,
                      pendingIndex: activePendingIdx,
                    ),
                    icon: const Icon(Icons.swap_horiz_rounded, size: 15),
                    label: Text(
                      'Replace',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: const Color(0xFF2563EB),
                      side: const BorderSide(color: Color(0xFF2563EB)),
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                  ),
                  OutlinedButton.icon(
                    onPressed: _isDownloadingImage
                        ? null
                        : () => _downloadActiveProductImage(
                              product: p,
                              imageIndex: clampedIndex,
                              isShowingPending: isShowingPending,
                              pendingIndex: activePendingIdx,
                              uploadedEntry: activeUploadedEntry,
                            ),
                    icon: _isDownloadingImage
                        ? const SizedBox(
                            width: 13,
                            height: 13,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.download_rounded, size: 15),
                    label: Text(
                      _isDownloadingImage ? 'Downloading...' : 'Download',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    style: OutlinedButton.styleFrom(
                      foregroundColor:
                          isDark ? Colors.white : const Color(0xFF0F172A),
                      side: BorderSide(
                        color: isDark
                            ? const Color(0xFF475569)
                            : const Color(0xFFCBD5E1),
                      ),
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ],
        ],
      ),
    );
  }

  // ==========================================
  // CARD 6: PRODUCT NARRATIVE & DOCUMENTATION
  // ==========================================
  Widget _buildDescriptionAndBenefitsCard(
    Product p,
    bool isDark,
    Color surfaceColor,
    Color borderColor,
    Color cardBgColor,
  ) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: _cardDecoration(surfaceColor, borderColor, isDark),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(7),
                decoration: BoxDecoration(
                  color: const Color(0xFF059669).withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(Icons.description_outlined, color: Color(0xFF059669), size: 17),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Product Description',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w800,
                    color: isDark ? Colors.white : const Color(0xFF0F172A),
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          AppHtmlEditor(
            controller: _descriptionController,
            label: 'Full Commercial Description',
            hintText: 'Comprehensive product description with agronomy tables, per-acre dosage, application guide, and guidelines...',
            isRequired: true,
            minHeight: 190,
            readOnly: !_isEditing,
          ),
        ],
      ),
    );
  }

  // ==========================================
  // HELPER WIDGETS
  // ==========================================
  static const List<String> _shippedByOptions = [
    'essentialbiocropscience',
  ];

  String _normalizeUnit(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return '';
    final lower = trimmed.toLowerCase();
    if (lower == 'l' || lower == 'ltr' || lower == 'litre' || lower == 'liter') {
      return 'Ltr';
    }
    if (lower == 'g' || lower == 'gm' || lower == 'gms' || lower == 'gram' || lower == 'grams') {
      return 'g';
    }
    if (lower == 'kg' || lower == 'kgs') return 'kg';
    if (lower == 'ml') return 'ml';
    if (lower == 'pcs' ||
        lower == 'pc' ||
        lower == 'piece' ||
        lower == 'pieces' ||
        lower == 'pouch' ||
        lower == 'pouches' ||
        lower == 'tablet' ||
        lower == 'tablets') {
      return 'pcs';
    }
    return trimmed;
  }

  Widget _buildDropdownField({
    required String label,
    required String value,
    required List<String> items,
    required ValueChanged<String?> onChanged,
    required bool isDark,
    required Color borderColor,
    IconData? prefixIcon,
    String? hint,
    bool allowNull = false,
    bool readOnly = false,
  }) {
    final effectiveItems = items.isNotEmpty ? items : const ['essentialbiocropscience'];
    final String? effectiveValue = effectiveItems.contains(value)
        ? value
        : (allowNull ? null : effectiveItems.first);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: GoogleFonts.plusJakartaSans(
            fontSize: 11.5,
            fontWeight: FontWeight.w700,
            color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF475569),
          ),
        ),
        const SizedBox(height: 5),
        InputDecorator(
          decoration: InputDecoration(
            prefixIcon: prefixIcon != null
                ? Icon(prefixIcon, size: 18, color: const Color(0xFF059669))
                : null,
            filled: true,
            fillColor: readOnly
                ? (isDark ? const Color(0xFF0B1120) : const Color(0xFFE2E8F0).withValues(alpha: 0.5))
                : (isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC)),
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
              borderSide: const BorderSide(color: Color(0xFF059669), width: 1.5),
            ),
            contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          ),
          child: DropdownButtonHideUnderline(
            child: DropdownButton<String>(
              value: effectiveValue,
              hint: hint != null
                  ? Text(
                      hint,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        color: isDark ? const Color(0xFF64748B) : const Color(0xFF94A3B8),
                      ),
                    )
                  : null,
              isExpanded: true,
              isDense: true,
              dropdownColor: isDark ? const Color(0xFF1E293B) : Colors.white,
              borderRadius: BorderRadius.circular(8),
              icon: Icon(
                readOnly ? Icons.lock_outline_rounded : Icons.arrow_drop_down_rounded,
                size: readOnly ? 14 : 24,
                color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
              ),
              style: GoogleFonts.plusJakartaSans(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: readOnly
                    ? (isDark ? const Color(0xFF94A3B8) : const Color(0xFF475569))
                    : (isDark ? Colors.white : const Color(0xFF0F172A)),
              ),
              items: effectiveItems.map((opt) {
                return DropdownMenuItem<String>(
                  value: opt,
                  child: Text(
                    opt,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: readOnly
                          ? (isDark ? const Color(0xFF94A3B8) : const Color(0xFF475569))
                          : (isDark ? Colors.white : const Color(0xFF0F172A)),
                    ),
                  ),
                );
              }).toList(),
              onChanged: readOnly ? null : onChanged,
            ),
          ),
        ),
      ],
    );
  }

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

  bool _isNonBrandedSeller(List<AdminUser> sellers) =>
      sellers.any((s) => s.id == _selectedSellerId && s.nonBranded);

  Widget _buildBrandDropdownField({
    required bool isDark,
    required Color borderColor,
  }) {
    if (!_isEditing) {
      return _buildField(
        controller: _brandNameController,
        label: 'Brand Name',
        hint: 'Not specified',
        isDark: isDark,
        borderColor: borderColor,
        readOnly: true,
      );
    }

    final current = _brandNameController.text.trim();
    final sellerUsers = context.watch<SellerBloc>().state.users;
    final selectedSeller = _selectedSellerId.isNotEmpty
        ? sellerUsers.where((s) => s.id == _selectedSellerId).firstOrNull
        : null;
    final sellerBrandNames = selectedSeller?.brandNames ?? const <String>[];

    final orderedNames = <String>[];
    final seenLower = <String>{};
    final brandByLower = <String, AdminBrand>{};
    for (final b in _brands) {
      final n = b.name.trim();
      if (n.isNotEmpty) brandByLower[n.toLowerCase()] = b;
    }

    for (final sBrand in sellerBrandNames) {
      final t = sBrand.trim();
      if (t.isNotEmpty && seenLower.add(t.toLowerCase())) {
        orderedNames.add(brandByLower[t.toLowerCase()]?.name.trim() ?? t);
      }
    }
    for (final b in _brands) {
      final n = b.name.trim();
      if (n.isNotEmpty && seenLower.add(n.toLowerCase())) {
        orderedNames.add(n);
      }
    }
    if (current.isNotEmpty && seenLower.add(current.toLowerCase())) {
      orderedNames.insert(0, current);
    }

    final matchedCurrent = current.isEmpty
        ? ''
        : orderedNames.firstWhere(
            (n) => n.toLowerCase() == current.toLowerCase(),
            orElse: () => current,
          );

    final textColor = isDark ? Colors.white : const Color(0xFF0F172A);
    final labelColor = isDark ? const Color(0xFF94A3B8) : const Color(0xFF475569);
    final fillColor = isDark ? const Color(0xFF0F172A) : Colors.white;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Brand Name',
          style: GoogleFonts.plusJakartaSans(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: labelColor,
          ),
        ),
        const SizedBox(height: 6),
        DropdownButtonFormField<String>(
          value: matchedCurrent.isEmpty ? null : matchedCurrent,
          isExpanded: true,
          dropdownColor: isDark ? const Color(0xFF161E2E) : Colors.white,
          style: GoogleFonts.plusJakartaSans(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: textColor,
          ),
          decoration: InputDecoration(
            hintText: 'Select brand...',
            hintStyle: GoogleFonts.plusJakartaSans(
              fontSize: 12.5,
              color: isDark ? const Color(0xFF64748B) : const Color(0xFF94A3B8),
            ),
            filled: true,
            fillColor: fillColor,
            contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: BorderSide(color: borderColor),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: BorderSide(color: borderColor),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: const BorderSide(color: Color(0xFF059669), width: 1.5),
            ),
          ),
          items: orderedNames.map((name) {
            final brand = brandByLower[name.toLowerCase()];
            final logo = (brand?.logoUrl ?? '').trim();
            final isSellerBrand = sellerBrandNames
                .any((sb) => sb.trim().toLowerCase() == name.toLowerCase());
            return DropdownMenuItem<String>(
              value: name,
              child: Row(
                children: [
                  if (logo.isNotEmpty)
                    Container(
                      width: 20,
                      height: 20,
                      margin: const EdgeInsets.only(right: 8),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(4),
                        border: Border.all(color: const Color(0xFFE2E8F0)),
                      ),
                      padding: const EdgeInsets.all(1.5),
                      child: Image.network(
                        logo,
                        fit: BoxFit.contain,
                        errorBuilder: (_, _, _) => const Icon(
                          Icons.verified_rounded,
                          size: 13,
                          color: Color(0xFF059669),
                        ),
                      ),
                    )
                  else
                    const Padding(
                      padding: EdgeInsets.only(right: 8),
                      child: Icon(
                        Icons.verified_outlined,
                        size: 15,
                        color: Color(0xFF64748B),
                      ),
                    ),
                  Expanded(
                    child: Text(
                      name,
                      overflow: TextOverflow.ellipsis,
                      maxLines: 1,
                    ),
                  ),
                  if (isSellerBrand)
                    Container(
                      margin: const EdgeInsets.only(left: 6),
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                      decoration: BoxDecoration(
                        color: const Color(0xFF059669).withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        'Seller Brand',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: const Color(0xFF059669),
                        ),
                      ),
                    ),
                ],
              ),
            );
          }).toList(),
          onChanged: (val) {
            if (val != null) {
              setState(() => _brandNameController.text = val);
            }
          },
        ),
      ],
    );
  }

  Widget _buildField({
    required TextEditingController controller,
    required String label,
    required String hint,
    required bool isDark,
    required Color borderColor,
    int maxLines = 1,
    double? height,
    TextInputType? keyboardType,
    List<TextInputFormatter>? inputFormatters,
    Widget? prefixIcon,
    Widget? suffix,
    bool readOnly = false,
    void Function(String)? onChanged,
  }) {
    final inputWidget = TextField(
      controller: controller,
      maxLines: maxLines,
      enabled: !readOnly,
      readOnly: readOnly,
      canRequestFocus: !readOnly,
      keyboardType: keyboardType,
      inputFormatters: inputFormatters,
      onChanged: onChanged,
      style: GoogleFonts.plusJakartaSans(
        fontSize: 13,
        fontWeight: FontWeight.w600,
        color: readOnly
            ? (isDark ? const Color(0xFF94A3B8) : const Color(0xFF475569))
            : (isDark ? Colors.white : const Color(0xFF0F172A)),
      ),
      decoration: InputDecoration(
        hintText: hint,
        prefixIcon: prefixIcon,
        prefixIconConstraints: height != null
            ? const BoxConstraints(minWidth: 36, minHeight: 36)
            : null,
        suffix: suffix,
        suffixIcon: readOnly
            ? Icon(
                Icons.lock_outline_rounded,
                size: 14,
                color: isDark ? const Color(0xFF64748B) : const Color(0xFF94A3B8),
              )
            : null,
        suffixIconConstraints: readOnly ? const BoxConstraints(minWidth: 32, minHeight: 32) : null,
        isDense: height != null,
        hintStyle: GoogleFonts.plusJakartaSans(
          fontSize: 12.5,
          fontWeight: FontWeight.w400,
          color: isDark ? const Color(0xFF64748B) : const Color(0xFF94A3B8),
        ),
        filled: true,
        fillColor: readOnly
            ? (isDark ? const Color(0xFF0B1120) : const Color(0xFFE2E8F0).withValues(alpha: 0.5))
            : (isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC)),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: BorderSide(color: borderColor),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: BorderSide(color: borderColor),
        ),
        disabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: BorderSide(color: borderColor),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: Color(0xFF059669), width: 1.5),
        ),
        contentPadding: height != null
            ? const EdgeInsets.symmetric(horizontal: 10, vertical: 8)
            : const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: GoogleFonts.plusJakartaSans(
            fontSize: height != null ? 12 : 11.5,
            fontWeight: height != null ? FontWeight.w600 : FontWeight.w700,
            color: isDark ? const Color(0xFFCBD5E1) : const Color(0xFF475569),
          ),
        ),
        SizedBox(height: height != null ? 6 : 5),
        height != null ? SizedBox(height: height, child: inputWidget) : inputWidget,
      ],
    );
  }

  Widget _buildSearchableSelectField<T>({
    required String label,
    required String displayText,
    required String placeholder,
    required IconData prefixIcon,
    required VoidCallback onTap,
    required bool hasValue,
    required bool isDark,
    required Color borderColor,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: GoogleFonts.plusJakartaSans(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: isDark ? const Color(0xFFCBD5E1) : const Color(0xFF475569),
          ),
        ),
        const SizedBox(height: 6),
        InkWell(
          onTap: _isEditing ? onTap : null,
          borderRadius: BorderRadius.circular(8),
          child: Container(
            height: 40,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: hasValue ? const Color(0xFF059669).withValues(alpha: 0.5) : borderColor,
              ),
            ),
            child: Row(
              children: [
                Icon(
                  prefixIcon,
                  size: 16,
                  color: hasValue ? const Color(0xFF059669) : (isDark ? const Color(0xFF64748B) : const Color(0xFF94A3B8)),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    hasValue ? displayText : placeholder,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 13,
                      fontWeight: hasValue ? FontWeight.w600 : FontWeight.w400,
                      color: hasValue
                          ? (isDark ? Colors.white : const Color(0xFF0F172A))
                          : (isDark ? const Color(0xFF64748B) : const Color(0xFF94A3B8)),
                    ),
                    overflow: TextOverflow.ellipsis,
                    maxLines: 1,
                  ),
                ),
                if (_isEditing)
                  Icon(
                    Icons.arrow_drop_down_rounded,
                    color: isDark ? const Color(0xFF64748B) : const Color(0xFF94A3B8),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Future<T?> _showSearchablePicker<T>({
    required BuildContext context,
    required String title,
    required IconData titleIcon,
    required String searchHint,
    required List<T> items,
    required T? selectedItem,
    required String Function(T) labelBuilder,
    String Function(T)? subtitleBuilder,
    List<({String label, bool Function(T) predicate})>? filters,
    bool isDark = false,
  }) async {
    return showDialog<T>(
      context: context,
      barrierDismissible: true,
      builder: (ctx) {
        return _SearchablePickerDialog<T>(
          title: title,
          titleIcon: titleIcon,
          searchHint: searchHint,
          items: items,
          selectedItem: selectedItem,
          labelBuilder: labelBuilder,
          subtitleBuilder: subtitleBuilder,
          filters: filters,
          isDark: isDark,
        );
      },
    );
  }

  Future<List<T>?> _showMultiSearchablePicker<T>({
    required BuildContext context,
    required String title,
    required IconData titleIcon,
    required String searchHint,
    required List<T> items,
    required List<T> selectedItems,
    required String Function(T) labelBuilder,
    String Function(T)? subtitleBuilder,
    bool isDark = false,
  }) async {
    return showDialog<List<T>>(
      context: context,
      barrierDismissible: true,
      builder: (ctx) {
        return _MultiSearchablePickerDialog<T>(
          title: title,
          titleIcon: titleIcon,
          searchHint: searchHint,
          items: items,
          initialSelectedItems: selectedItems,
          labelBuilder: labelBuilder,
          subtitleBuilder: subtitleBuilder,
          isDark: isDark,
        );
      },
    );
  }
}

class _SearchablePickerDialog<T> extends StatefulWidget {
  final String title;
  final IconData titleIcon;
  final String searchHint;
  final List<T> items;
  final T? selectedItem;
  final String Function(T) labelBuilder;
  final String Function(T)? subtitleBuilder;
  final List<({String label, bool Function(T) predicate})>? filters;
  final bool isDark;

  const _SearchablePickerDialog({
    required this.title,
    required this.titleIcon,
    required this.searchHint,
    required this.items,
    required this.selectedItem,
    required this.labelBuilder,
    this.subtitleBuilder,
    this.filters,
    this.isDark = false,
  });

  @override
  State<_SearchablePickerDialog<T>> createState() => _SearchablePickerDialogState<T>();
}

class _SearchablePickerDialogState<T> extends State<_SearchablePickerDialog<T>> {
  final _searchController = TextEditingController();
  String _searchQuery = '';
  int _selectedFilterIndex = 0;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = widget.isDark;
    final cardBgColor = isDark ? const Color(0xFF111827) : Colors.white;
    final borderColor = isDark ? const Color(0xFF1F2937) : const Color(0xFFE2E8F0);
    final query = _searchQuery.toLowerCase();
    final filters = widget.filters;
    final activeFilter = (filters != null && _selectedFilterIndex < filters.length)
        ? filters[_selectedFilterIndex]
        : null;

    final filtered = widget.items.where((item) {
      if (activeFilter != null && !activeFilter.predicate(item)) {
        return false;
      }
      if (query.isEmpty) return true;
      final label = widget.labelBuilder(item).toLowerCase();
      final sub = widget.subtitleBuilder != null ? widget.subtitleBuilder!(item).toLowerCase() : '';
      return label.contains(query) || sub.contains(query);
    }).toList();

    final isFiltered = query.isNotEmpty || _selectedFilterIndex != 0;
    final countText = isFiltered
        ? '${filtered.length} of ${widget.items.length}'
        : '${widget.items.length}';

    return Dialog(
      backgroundColor: cardBgColor,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: borderColor),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520, maxHeight: 600),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 12, 14),
              child: Row(
                children: [
                  Icon(widget.titleIcon, size: 20, color: const Color(0xFF059669)),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Row(
                      children: [
                        Flexible(
                          child: Text(
                            widget.title,
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: isDark ? Colors.white : const Color(0xFF0F172A),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                          decoration: BoxDecoration(
                            color: const Color(0xFF059669).withValues(alpha: isDark ? 0.2 : 0.1),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            countText,
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: const Color(0xFF059669),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded, size: 18),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: TextField(
                controller: _searchController,
                autofocus: true,
                onChanged: (val) => setState(() => _searchQuery = val),
                decoration: InputDecoration(
                  hintText: widget.searchHint,
                  hintStyle: GoogleFonts.plusJakartaSans(
                    fontSize: 12.5,
                    color: isDark ? const Color(0xFF64748B) : const Color(0xFF94A3B8),
                  ),
                  prefixIcon: const Icon(Icons.search_rounded, size: 18),
                  isDense: true,
                  filled: true,
                  fillColor: isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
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
                    borderSide: const BorderSide(color: Color(0xFF059669)),
                  ),
                ),
              ),
            ),
            if (filters != null && filters.isNotEmpty) ...[
              const SizedBox(height: 10),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  children: List.generate(filters.length, (i) {
                    final f = filters[i];
                    final count = widget.items.where(f.predicate).length;
                    final selected = _selectedFilterIndex == i;
                    return Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(999),
                        onTap: () => setState(() => _selectedFilterIndex = i),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                          decoration: BoxDecoration(
                            color: selected
                                ? const Color(0xFF059669)
                                : (isDark ? const Color(0xFF1E293B) : const Color(0xFFF1F5F9)),
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(
                              color: selected ? const Color(0xFF059669) : borderColor,
                            ),
                          ),
                          child: Text(
                            '${f.label} ($count)',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 11.5,
                              fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                              color: selected
                                  ? Colors.white
                                  : (isDark ? const Color(0xFFCBD5E1) : const Color(0xFF475569)),
                            ),
                          ),
                        ),
                      ),
                    );
                  }),
                ),
              ),
            ],
            const SizedBox(height: 8),
            Divider(height: 1, color: borderColor),
            Expanded(
              child: filtered.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(
                          'No matching items found',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 13,
                            color: isDark ? const Color(0xFF64748B) : const Color(0xFF94A3B8),
                          ),
                        ),
                      ),
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      itemCount: filtered.length,
                      separatorBuilder: (_, index) => Divider(height: 1, color: borderColor.withValues(alpha: 0.5)),
                      itemBuilder: (context, idx) {
                        final item = filtered[idx];
                        final isSelected = widget.selectedItem == item;
                        final label = widget.labelBuilder(item);
                        final subtitle = widget.subtitleBuilder != null ? widget.subtitleBuilder!(item) : null;

                        return InkWell(
                          onTap: () => Navigator.of(context).pop(item),
                          child: Container(
                            color: isSelected
                                ? (isDark ? const Color(0xFF059669).withValues(alpha: 0.15) : const Color(0xFF059669).withValues(alpha: 0.08))
                                : null,
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        label,
                                        style: GoogleFonts.plusJakartaSans(
                                          fontSize: 13,
                                          fontWeight: isSelected ? FontWeight.w700 : FontWeight.w600,
                                          color: isSelected
                                              ? const Color(0xFF059669)
                                              : (isDark ? Colors.white : const Color(0xFF0F172A)),
                                        ),
                                      ),
                                      if (subtitle != null && subtitle.isNotEmpty) ...[
                                        const SizedBox(height: 2),
                                        Text(
                                          subtitle,
                                          style: GoogleFonts.plusJakartaSans(
                                            fontSize: 11,
                                            color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                                if (isSelected)
                                  const Icon(Icons.check_circle_rounded, size: 18, color: Color(0xFF059669)),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MultiSearchablePickerDialog<T> extends StatefulWidget {
  final String title;
  final IconData titleIcon;
  final String searchHint;
  final List<T> items;
  final List<T> initialSelectedItems;
  final String Function(T) labelBuilder;
  final String Function(T)? subtitleBuilder;
  final bool isDark;

  const _MultiSearchablePickerDialog({
    required this.title,
    required this.titleIcon,
    required this.searchHint,
    required this.items,
    required this.initialSelectedItems,
    required this.labelBuilder,
    this.subtitleBuilder,
    this.isDark = false,
  });

  @override
  State<_MultiSearchablePickerDialog<T>> createState() => _MultiSearchablePickerDialogState<T>();
}

class _MultiSearchablePickerDialogState<T> extends State<_MultiSearchablePickerDialog<T>> {
  final _searchController = TextEditingController();
  String _searchQuery = '';
  late Set<T> _selected;

  @override
  void initState() {
    super.initState();
    _selected = Set<T>.from(widget.initialSelectedItems);
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = widget.isDark;
    final cardBgColor = isDark ? const Color(0xFF111827) : Colors.white;
    final borderColor = isDark ? const Color(0xFF1F2937) : const Color(0xFFE2E8F0);
    final query = _searchQuery.toLowerCase();

    final filtered = widget.items.where((item) {
      if (query.isEmpty) return true;
      final label = widget.labelBuilder(item).toLowerCase();
      final sub = widget.subtitleBuilder != null ? widget.subtitleBuilder!(item).toLowerCase() : '';
      return label.contains(query) || sub.contains(query);
    }).toList();

    return Dialog(
      backgroundColor: cardBgColor,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: borderColor),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 540, maxHeight: 620),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 12, 10),
              child: Row(
                children: [
                  Icon(widget.titleIcon, size: 20, color: const Color(0xFF059669)),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      widget.title,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: isDark ? Colors.white : const Color(0xFF0F172A),
                      ),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded, size: 18),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: TextField(
                controller: _searchController,
                autofocus: true,
                onChanged: (val) => setState(() => _searchQuery = val),
                decoration: InputDecoration(
                  hintText: widget.searchHint,
                  hintStyle: GoogleFonts.plusJakartaSans(
                    fontSize: 12.5,
                    color: isDark ? const Color(0xFF64748B) : const Color(0xFF94A3B8),
                  ),
                  prefixIcon: const Icon(Icons.search_rounded, size: 18),
                  isDense: true,
                  filled: true,
                  fillColor: isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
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
                    borderSide: const BorderSide(color: Color(0xFF059669)),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 10),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    '${_selected.length} of ${widget.items.length} selected',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                    ),
                  ),
                  Row(
                    children: [
                      TextButton(
                        onPressed: () {
                          setState(() {
                            _selected.addAll(filtered);
                          });
                        },
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        child: Text(
                          'Select All',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: const Color(0xFF059669),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      TextButton(
                        onPressed: _selected.isEmpty
                            ? null
                            : () {
                                setState(() {
                                  _selected.clear();
                                });
                              },
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        child: Text(
                          'Clear',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: const Color(0xFFDC2626),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Divider(height: 1, color: borderColor),
            Expanded(
              child: filtered.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(
                          'No matching items found',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 13,
                            color: isDark ? const Color(0xFF64748B) : const Color(0xFF94A3B8),
                          ),
                        ),
                      ),
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      itemCount: filtered.length,
                      separatorBuilder: (_, index) => Divider(height: 1, color: borderColor.withValues(alpha: 0.5)),
                      itemBuilder: (context, idx) {
                        final item = filtered[idx];
                        final isSelected = _selected.contains(item);
                        final label = widget.labelBuilder(item);
                        final subtitle = widget.subtitleBuilder != null ? widget.subtitleBuilder!(item) : null;

                        return InkWell(
                          onTap: () {
                            setState(() {
                              if (isSelected) {
                                _selected.remove(item);
                              } else {
                                _selected.add(item);
                              }
                            });
                          },
                          child: Container(
                            color: isSelected
                                ? (isDark ? const Color(0xFF059669).withValues(alpha: 0.15) : const Color(0xFF059669).withValues(alpha: 0.08))
                                : null,
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                            child: Row(
                              children: [
                                Checkbox(
                                  value: isSelected,
                                  activeColor: const Color(0xFF059669),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
                                  onChanged: (_) {
                                    setState(() {
                                      if (isSelected) {
                                        _selected.remove(item);
                                      } else {
                                        _selected.add(item);
                                      }
                                    });
                                  },
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        label,
                                        style: GoogleFonts.plusJakartaSans(
                                          fontSize: 13,
                                          fontWeight: isSelected ? FontWeight.w700 : FontWeight.w600,
                                          color: isSelected
                                              ? const Color(0xFF059669)
                                              : (isDark ? Colors.white : const Color(0xFF0F172A)),
                                        ),
                                      ),
                                      if (subtitle != null && subtitle.isNotEmpty) ...[
                                        const SizedBox(height: 2),
                                        Text(
                                          subtitle,
                                          style: GoogleFonts.plusJakartaSans(
                                            fontSize: 11,
                                            color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
            ),
            Divider(height: 1, color: borderColor),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  OutlinedButton(
                    onPressed: () => Navigator.of(context).pop(),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                      side: BorderSide(color: borderColor),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                    child: Text(
                      'Cancel',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: isDark ? Colors.white70 : const Color(0xFF64748B),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  ElevatedButton(
                    onPressed: () => Navigator.of(context).pop(_selected.toList()),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF059669),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                    child: Text(
                      'Done (${_selected.length})',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _VariantPillChip extends StatefulWidget {
  final ProductVariant variant;
  final int index;
  final bool isSelected;
  final bool isDark;
  final bool isEditing;
  final bool canDelete;
  final VoidCallback onTap;
  final VoidCallback onDelete;

  const _VariantPillChip({
    required this.variant,
    required this.index,
    required this.isSelected,
    required this.isDark,
    required this.isEditing,
    required this.canDelete,
    required this.onTap,
    required this.onDelete,
  });

  @override
  State<_VariantPillChip> createState() => _VariantPillChipState();
}

class _VariantPillChipState extends State<_VariantPillChip> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    final v = widget.variant;
    final isSelected = widget.isSelected;
    final isDark = widget.isDark;

    return MouseRegion(
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeInOut,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            color: isSelected
                ? const Color(0xFF059669)
                : (_isHovered
                    ? (isDark ? const Color(0xFF243044) : const Color(0xFFE2E8F0))
                    : (isDark ? const Color(0xFF1E293B) : const Color(0xFFF1F5F9))),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: isSelected
                  ? const Color(0xFF059669)
                  : (_isHovered
                      ? const Color(0xFF059669).withValues(alpha: 0.65)
                      : (isDark ? const Color(0xFF334155) : const Color(0xFFCBD5E1))),
              width: isSelected ? 1.5 : 1,
            ),
            boxShadow: _isHovered
                ? [
                    BoxShadow(
                      color: isSelected
                          ? const Color(0xFF059669).withValues(alpha: 0.38)
                          : (isDark
                              ? Colors.black.withValues(alpha: 0.5)
                              : const Color(0xFF0F172A).withValues(alpha: 0.14)),
                      blurRadius: 10,
                      spreadRadius: 0,
                      offset: const Offset(0, 4),
                    ),
                  ]
                : (isSelected
                    ? [
                        BoxShadow(
                          color: const Color(0xFF059669).withValues(alpha: 0.22),
                          blurRadius: 5,
                          spreadRadius: 0,
                          offset: const Offset(0, 2),
                        ),
                      ]
                    : null),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (v.isDefault) ...[
                Icon(
                  Icons.star_rounded,
                  size: 14,
                  color: isSelected ? Colors.amberAccent : const Color(0xFFD97706),
                ),
                const SizedBox(width: 4),
              ],
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 220),
                child: Text(
                  v.label.isNotEmpty ? v.label : 'Variant ${widget.index + 1}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 12,
                    fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
                    color: isSelected
                        ? Colors.white
                        : (isDark ? const Color(0xFFE2E8F0) : const Color(0xFF1E293B)),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: isSelected
                      ? Colors.white.withValues(alpha: 0.22)
                      : (isDark ? Colors.black26 : Colors.white),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  '₹${v.displayRate.toStringAsFixed(0)}',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: isSelected ? Colors.white : const Color(0xFF059669),
                  ),
                ),
              ),
              if (widget.canDelete) ...[
                const SizedBox(width: 6),
                InkWell(
                  onTap: widget.onDelete,
                  borderRadius: BorderRadius.circular(12),
                  child: Padding(
                    padding: const EdgeInsets.all(2),
                    child: Icon(
                      Icons.close_rounded,
                      size: 13,
                      color: isSelected ? Colors.white70 : const Color(0xFFEF4444),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _AddSkuPillButton extends StatefulWidget {
  final bool isDark;
  final VoidCallback onTap;

  const _AddSkuPillButton({
    required this.isDark,
    required this.onTap,
  });

  @override
  State<_AddSkuPillButton> createState() => _AddSkuPillButtonState();
}

class _AddSkuPillButtonState extends State<_AddSkuPillButton> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeInOut,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: _isHovered
                ? const Color(0xFF059669).withValues(alpha: 0.18)
                : const Color(0xFF059669).withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: _isHovered
                  ? const Color(0xFF059669)
                  : const Color(0xFF059669).withValues(alpha: 0.4),
              width: 1,
            ),
            boxShadow: _isHovered
                ? [
                    BoxShadow(
                      color: const Color(0xFF059669).withValues(alpha: 0.25),
                      blurRadius: 8,
                      spreadRadius: 0,
                      offset: const Offset(0, 3),
                    ),
                  ]
                : null,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.add_rounded, size: 15, color: Color(0xFF059669)),
              const SizedBox(width: 4),
              Text(
                'Add SKU',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: const Color(0xFF059669),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

