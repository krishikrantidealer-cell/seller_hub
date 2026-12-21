import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../core/models/category.dart';
import '../../../core/models/admin_user.dart';
import '../../../core/models/product.dart';
import '../../../core/models/technical_name.dart';
import '../../../logic/admin_user/admin_user_event.dart';
import '../../../logic/admin_user/admin_user_state.dart';
import '../../../logic/admin_user/seller_bloc.dart';
import '../../../logic/auth/auth_bloc.dart';
import '../../../logic/category/category_bloc.dart';
import '../../../logic/category/category_event.dart';
import '../../../logic/category/category_state.dart';
import '../../../logic/collection/collection_bloc.dart';
import '../../../logic/collection/collection_event.dart';
import '../../../logic/collection/collection_state.dart';
import 'technical_name_selector.dart';
import 'variant_label_selector.dart';
import 'variant_live_pricing.dart';

class AddProductDialog extends StatefulWidget {
  final Function(Product) onProductAdded;
  final String? sellerId;

  const AddProductDialog({
    super.key,
    required this.onProductAdded,
    this.sellerId,
  });

  @override
  State<AddProductDialog> createState() => _AddProductDialogState();
}

class _AddProductDialogState extends State<AddProductDialog> with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final _formKey = GlobalKey<FormState>();

  // 1. General Info Controllers
  final _skuController = TextEditingController();
  final _productCodeController = TextEditingController();
  final _hsnCodeController = TextEditingController(text: '3808');
  final _titleController = TextEditingController();
  final _brandNameController = TextEditingController();
  final _technicalNameController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _featuresController = TextEditingController();
  final _benefitsController = TextEditingController();

  // 2. Agronomy Controllers
  final _technicalContentController = TextEditingController();
  final _modeOfActionController = TextEditingController();
  final _suitableCropController = TextEditingController();
  final _targetPestsController = TextEditingController();
  final _targetDiseasesController = TextEditingController();
  final _dosageController = TextEditingController();
  final _applicationMethodController = TextEditingController();

  // 3. Classification & Collections (Dropdowns)
  String _selectedCategory = 'Crop Protection';
  String? _selectedMainCategoryId;
  String? _selectedSubCategoryName;
  String? _selectedCategoryId = '6ab4f6f619ec643fd9bf3620';
  String? _selectedCollectionName;
  String? _selectedSubCollectionName;

  // 4. Multi-Variants Manager
  final List<ProductVariant> _variants = [];
  int _activeVariantIndex = 0;

  final _variantLabelController = TextEditingController();
  final _variantPackSizeController = TextEditingController();
  final _variantPackQuantityController = TextEditingController();
  final _variantDisplayRateController = TextEditingController();
  final _variantPrintedMrpController = TextEditingController();
  final _variantCourierChargesController = TextEditingController();
  final _variantCodChargeController = TextEditingController(text: '60');
  final _variantGstController = TextEditingController();
  final _variantCommissionController = TextEditingController();
  final _variantSwgController = TextEditingController();
  final _variantStockController = TextEditingController();
  final _variantShippedByController = TextEditingController(text: 'essentialbiocropscience');
  String _selectedShippingThrough = '';
  String _selectedPaymentMethod = '';
  String _selectedVariantUnit = 'ml';
  String _selectedPackUnit = 'bottle';
  double _selectedVariantGst = 5.0;
  double _defaultTechnicalCommission = 0.0;

  void _applyTechnicalNameSelection(TechnicalNameModel tech) {
    final comm = tech.commissionPercentage;
    final formatted = comm > 0 ? comm.round().toString() : '';

    setState(() {
      _defaultTechnicalCommission = comm;
      if (_isMarketplace) {
        _variantCommissionController.text = formatted;
        for (int i = 0; i < _variants.length; i++) {
          final v = _variants[i];
          final updatedRate = v.swg > 0
              ? LivePriceCalculation.computeSellingRate(
                  swg: v.swg,
                  commissionPercentage: comm,
                  courierCharges: v.courierCharges,
                  codCharge: LivePriceCalculation.fixedCodAndBankCharge,
                  isMarketplace: true,
                )
              : v.displayRate;
          _variants[i] = v.copyWith(
            commissionPercentage: comm,
            displayRate: updatedRate,
          );
        }
        _recalculateSellingRate();
      }
    });
  }

  // 5. Inventory & Shipping Controllers
  final _swgController = TextEditingController(text: 'Standard');
  final _weightController = TextEditingController(text: '500');
  final _dimensionsLengthController = TextEditingController(text: '20');
  final _dimensionsWidthController = TextEditingController(text: '10');
  final _dimensionsHeightController = TextEditingController(text: '10');
  final String _selectedDimensionUnit = 'cm';
  final _refundPolicyController = TextEditingController(text: '7 Days Returnable if unopened');
  bool _isAvailable = false;
  bool _isMarketplace = true;
  String? _selectedSellerId;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 4, vsync: this);
    // User requirement: no seller should be selected at first
    _selectedSellerId = widget.sellerId;

    // Start with 1 default variant
    _variants.add(
      const ProductVariant(
        id: 'var_default_1',
        displayOrder: 1,
        isDefault: true,
        label: '500 ml Bottle',
        unit: 'ml',
        packSize: 500,
        packQuantity: 1,
        packUnit: 'bottle',
        shippedBy: 'essentialbiocropscience',
        displayRate: 450.0,
        printedMrp: 500.0,
        discountRs: 50.0,
        gstPercentage: 5.0,
        discountPercentage: 10.0,
        stock: 100,
        pricePerBaseUnit: 0.9,
      ),
    );
    _populateVariantControllers(_variants[0]);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        final sellerBloc = context.read<SellerBloc>();
        if (sellerBloc.state.users.isEmpty) {
          sellerBloc.add(const InitializeAdminUsers());
        }
        final categoryBloc = context.read<CategoryBloc>();
        if (categoryBloc.state.allCategories.isEmpty) {
          categoryBloc.add(const InitializeCategories());
        }
        final collectionBloc = context.read<CollectionBloc>();
        if (collectionBloc.state.collections.isEmpty) {
          collectionBloc.add(const FetchCollections());
        }
      }
    });
  }

  @override
  void dispose() {
    _tabController.dispose();
    _skuController.dispose();
    _productCodeController.dispose();
    _hsnCodeController.dispose();
    _titleController.dispose();
    _brandNameController.dispose();
    _technicalNameController.dispose();
    _descriptionController.dispose();
    _featuresController.dispose();
    _benefitsController.dispose();
    _technicalContentController.dispose();
    _modeOfActionController.dispose();
    _suitableCropController.dispose();
    _targetPestsController.dispose();
    _targetDiseasesController.dispose();
    _dosageController.dispose();
    _applicationMethodController.dispose();
    _swgController.dispose();
    _weightController.dispose();
    _dimensionsLengthController.dispose();
    _dimensionsWidthController.dispose();
    _dimensionsHeightController.dispose();
    _refundPolicyController.dispose();
    _variantLabelController.dispose();
    _variantPackSizeController.dispose();
    _variantPackQuantityController.dispose();
    _variantDisplayRateController.dispose();
    _variantPrintedMrpController.dispose();
    _variantCourierChargesController.dispose();
    _variantCodChargeController.dispose();
    _variantGstController.dispose();
    _variantCommissionController.dispose();
    _variantSwgController.dispose();
    _variantStockController.dispose();
    _variantShippedByController.dispose();
    super.dispose();
  }

  void _populateVariantControllers(ProductVariant v) {
    _variantLabelController.text = v.label;
    _variantPackSizeController.text = v.packSize.toString();
    _variantPackQuantityController.text = v.packQuantity.toString();
    _variantDisplayRateController.text = v.displayRate > 0 ? v.displayRate.round().toString() : '';
    _variantPrintedMrpController.text = v.printedMrp > 0 ? v.printedMrp.round().toString() : '';
    _variantCourierChargesController.text = v.courierCharges > 0
        ? v.courierCharges.round().toString()
        : '';
    _variantCodChargeController.text = (v.codCharge > 0
            ? v.codCharge
            : LivePriceCalculation.fixedCodAndBankCharge)
        .round()
        .toString();
    _selectedPaymentMethod = kPaymentMethodOptions.contains(v.paymentMethod)
        ? v.paymentMethod
        : '';
    _variantCommissionController.text = v.commissionPercentage > 0
        ? (v.commissionPercentage == v.commissionPercentage.roundToDouble()
            ? v.commissionPercentage.round().toString()
            : v.commissionPercentage.toStringAsFixed(2))
        : '';
    _variantSwgController.text = v.swg > 0
        ? v.swg.round().toString()
        : '';
    _variantStockController.text = v.stock.toString();
    _variantShippedByController.text = (v.shippedBy == 'essentialbiocropscience') ? v.shippedBy : 'essentialbiocropscience';
    _selectedShippingThrough = kShippingThroughOptions.contains(v.shippingThrough)
        ? v.shippingThrough
        : '';
    _selectedVariantUnit = v.unit.isNotEmpty ? v.unit : 'ml';
    _selectedPackUnit = v.packUnit.isNotEmpty ? v.packUnit : 'bottle';
    _selectedVariantGst = v.gstPercentage > 0 ? v.gstPercentage : 5.0;
    _variantGstController.text = v.gstPercentage > 0
        ? (v.gstPercentage % 1 == 0
            ? v.gstPercentage.toStringAsFixed(0)
            : v.gstPercentage.toString())
        : '';
    _recalculateCourierFromWeight();
    _recalculateSellingRate();
  }

  void _syncCurrentVariantFromControllers() {
    if (_variants.isEmpty || _activeVariantIndex >= _variants.length) return;
    final cur = _variants[_activeVariantIndex];

    final disp = double.tryParse(_variantDisplayRateController.text.trim()) ?? cur.displayRate;
    final mrp = double.tryParse(_variantPrintedMrpController.text.trim()) ?? cur.printedMrp;
    final courier = _isMarketplace
        ? (double.tryParse(_variantCourierChargesController.text.trim()) ?? cur.courierCharges)
        : 0.0;
    final cod = _isMarketplace
        ? (double.tryParse(_variantCodChargeController.text.trim()) ?? cur.codCharge)
        : 0.0;
    final swgVal = double.tryParse(_variantSwgController.text.trim()) ?? cur.swg;
    final st = int.tryParse(_variantStockController.text.trim()) ?? cur.stock;
    final psDouble = double.tryParse(_variantPackSizeController.text.trim());
    final ps = psDouble != null && psDouble > 0 ? (psDouble < 1 ? 1 : psDouble.round()) : cur.packSize;
    final pq = int.tryParse(_variantPackQuantityController.text.trim()) ?? cur.packQuantity;
    final disc = (mrp > disp) ? (mrp - disp) : 0.0;
    final discPct = (mrp > 0 && disc > 0) ? ((disc / mrp) * 100) : 0.0;

    final gstVal = double.tryParse(_variantGstController.text.trim()) ?? _selectedVariantGst;
    _selectedVariantGst = gstVal.clamp(0.0, 100.0);

    _variants[_activeVariantIndex] = cur.copyWith(
      label: _variantLabelController.text.trim().isNotEmpty
          ? _variantLabelController.text.trim()
          : cur.label,
      packSize: ps,
      unit: _selectedVariantUnit,
      packQuantity: pq,
      packUnit: _selectedPackUnit,
      shippedBy: _variantShippedByController.text.trim().isNotEmpty
          ? _variantShippedByController.text.trim()
          : 'essentialbiocropscience',
      shippingThrough: _selectedShippingThrough,
      displayRate: disp,
      printedMrp: mrp,
      courierCharges: courier,
      codCharge: cod,
      paymentMethod: _selectedPaymentMethod,
      commissionPercentage: (double.tryParse(_variantCommissionController.text.trim()) ?? 0.0).clamp(0.0, 100.0),
      swg: swgVal,
      discountRs: disc,
      discountPercentage: discPct,
      gstPercentage: _selectedVariantGst,
      stock: st,
    );
  }

  void _selectVariant(int index) {
    if (index < 0 || index >= _variants.length) return;
    _syncCurrentVariantFromControllers();
    setState(() {
      _activeVariantIndex = index;
      _populateVariantControllers(_variants[index]);
    });
  }

  void _addNewVariant() {
    _syncCurrentVariantFromControllers();
    setState(() {
      final newIndex = _variants.length + 1;
      final newVariant = ProductVariant(
        id: 'var_${DateTime.now().millisecondsSinceEpoch}_$newIndex',
        displayOrder: newIndex,
        isDefault: _variants.isEmpty,
        label: 'Pack $newIndex (1 L Can)',
        unit: 'ml',
        packSize: 1000,
        packQuantity: 1,
        packUnit: 'can',
        shippedBy: 'EBS Direct',
        displayRate: 850.0,
        printedMrp: 1000.0,
        discountRs: 150.0,
        gstPercentage: 5.0,
        commissionPercentage: _defaultTechnicalCommission,
        discountPercentage: 15.0,
        stock: 50,
      );
      _variants.add(newVariant);
      _activeVariantIndex = _variants.length - 1;
      _populateVariantControllers(newVariant);
    });
  }

  void _duplicateVariant(int index) {
    if (index < 0 || index >= _variants.length) return;
    _syncCurrentVariantFromControllers();
    setState(() {
      final source = _variants[index];
      final newIndex = _variants.length + 1;
      final duplicate = source.copyWith(
        id: 'var_${DateTime.now().millisecondsSinceEpoch}_$newIndex',
        displayOrder: newIndex,
        isDefault: false,
        label: '${source.label} (Copy)',
      );
      _variants.add(duplicate);
      _activeVariantIndex = _variants.length - 1;
      _populateVariantControllers(duplicate);
    });
  }

  void _deleteVariant(int index) {
    if (_variants.length <= 1) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('At least one variant is required.'),
          backgroundColor: Color(0xFFEF4444),
        ),
      );
      return;
    }
    setState(() {
      final wasDefault = _variants[index].isDefault;
      _variants.removeAt(index);
      if (wasDefault && _variants.isNotEmpty) {
        _variants[0] = _variants[0].copyWith(isDefault: true);
      }
      final nextIdx = index >= _variants.length ? _variants.length - 1 : index;
      _activeVariantIndex = nextIdx;
      _populateVariantControllers(_variants[nextIdx]);
    });
  }

  void _setDefaultVariant(int index) {
    if (index < 0 || index >= _variants.length) return;
    _syncCurrentVariantFromControllers();
    setState(() {
      for (int i = 0; i < _variants.length; i++) {
        _variants[i] = _variants[i].copyWith(isDefault: i == index);
      }
    });
  }

  void _handleSave() {
    _syncCurrentVariantFromControllers();

    if (!_formKey.currentState!.validate()) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please fill all required fields in the product form.'),
          backgroundColor: Color(0xFFEF4444),
        ),
      );
      return;
    }

    if (_selectedSellerId == null || _selectedSellerId!.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Row(
            children: const [
              Icon(Icons.warning_amber_rounded, color: Colors.white, size: 20),
              SizedBox(width: 10),
              Text('Please select a Seller before saving.'),
            ],
          ),
          backgroundColor: const Color(0xFFDC2626),
          behavior: SnackBarBehavior.floating,
        ),
      );
      _tabController.animateTo(0);
      return;
    }

    final defaultVariant = _variants.firstWhere(
      (v) => v.isDefault,
      orElse: () => _variants.first,
    );

    final weightVal = double.tryParse(_weightController.text.trim()) ?? 500.0;
    final lenVal = double.tryParse(_dimensionsLengthController.text.trim()) ?? 20.0;
    final widthVal = double.tryParse(_dimensionsWidthController.text.trim()) ?? 10.0;
    final heightVal = double.tryParse(_dimensionsHeightController.text.trim()) ?? 10.0;

    final dimensionsObj = ProductDimensions(
      length: lenVal,
      width: widthVal,
      height: heightVal,
      unit: _selectedDimensionUnit,
    );

    final skuVal = _skuController.text.trim().isNotEmpty
        ? _skuController.text.trim()
        : (_productCodeController.text.trim().isNotEmpty
            ? _productCodeController.text.trim()
            : 'EBS-ADM-SKU-${DateTime.now().millisecondsSinceEpoch}');

    final codeVal = _productCodeController.text.trim().isNotEmpty
        ? _productCodeController.text.trim()
        : skuVal;

    final sellerState = context.read<SellerBloc>().state;
    final matchingSeller = sellerState.users.where((s) => s.id == _selectedSellerId).firstOrNull;
    final resolvedSellerName = matchingSeller?.displayName ?? '';

    final newProduct = Product(
      sellerId: (_selectedSellerId != null && _selectedSellerId!.trim().isNotEmpty)
          ? _selectedSellerId!.trim()
          : '',
      sellerName: resolvedSellerName,
      vendor: resolvedSellerName,
      sku: skuVal,
      productCode: codeVal,
      hsnCode: _hsnCodeController.text.trim().isNotEmpty ? _hsnCodeController.text.trim() : '3808',
      title: _titleController.text.trim(),
      brandName: _brandNameController.text.trim(),
      technicalName: _technicalNameController.text.trim(),
      description: _descriptionController.text.trim().isNotEmpty
          ? _descriptionController.text.trim()
          : _titleController.text.trim(),
      images: const [],
      technicalContent: _technicalContentController.text.trim(),
      features: _featuresController.text.trim(),
      benefits: _benefitsController.text.trim(),
      modeOfAction: _modeOfActionController.text.trim(),
      suitableCrop: _suitableCropController.text.trim(),
      targetPests: _targetPestsController.text.trim(),
      targetDiseases: _targetDiseasesController.text.trim(),
      dosage: _dosageController.text.trim(),
      applicationMethod: _applicationMethodController.text.trim(),
      categoryId: (_selectedCategoryId != null && _selectedCategoryId!.isNotEmpty)
          ? _selectedCategoryId!
          : '6ab4f6f619ec643fd9bf3621',
      category: _selectedCategory,
      collections: _selectedCollectionName ?? '',
      subCollections: _selectedSubCollectionName ?? '',
      isAvailable: _isAvailable,
      isFeatured: false,
      isMarketplace: _isMarketplace,
      variant: defaultVariant.label,
      packSize: defaultVariant.packSize.toString(),
      displayRate: defaultVariant.displayRate,
      printedMrp: defaultVariant.printedMrp,
      discountRs: defaultVariant.discountRs,
      unit: defaultVariant.unit,
      gst: (double.tryParse(_variantGstController.text.trim()) ?? _selectedVariantGst).clamp(0.0, 100.0),
      discountPercentage: defaultVariant.discountPercentage,
      shippedBy: defaultVariant.shippedBy,
      swg: defaultVariant.swg > 0 ? defaultVariant.swg.toString() : _swgController.text.trim(),
      stock: defaultVariant.stock,
      ratings: 0.0,
      refundPolicy: _refundPolicyController.text.trim(),
      productWeight: weightVal,
      productWeightUnit: 'g',
      dimensions: '${lenVal.toInt()} x ${widthVal.toInt()} x ${heightVal.toInt()} $_selectedDimensionUnit',
      productDimensions: dimensionsObj,
      variants: List.from(_variants),
    );

    widget.onProductAdded(newProduct);
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final surfaceColor = isDark ? const Color(0xFF161E2E) : Colors.white;
    final borderColor = isDark ? const Color(0xFF1F2937) : const Color(0xFFE2E8F0);

    return Dialog(
      backgroundColor: surfaceColor,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: borderColor),
      ),
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 880, maxHeight: 800),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Header
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 20, 20, 16),
                child: Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: const Color(0xFF059669).withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Center(
                        child: Icon(Icons.add_shopping_cart_rounded, color: Color(0xFF059669), size: 24),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Add Agricultural Product',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                              color: isDark ? Colors.white : const Color(0xFF0F172A),
                            ),
                          ),
                          Text(
                            'Select seller, configure collection dropdowns, and manage multiple variants',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 12,
                              color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: Icon(
                        Icons.close_rounded,
                        color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                      ),
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
              ),

              // Tab Bar
              Container(
                decoration: BoxDecoration(
                  border: Border(
                    top: BorderSide(color: borderColor),
                    bottom: BorderSide(color: borderColor),
                  ),
                ),
                child: TabBar(
                  controller: _tabController,
                  labelColor: const Color(0xFF059669),
                  unselectedLabelColor: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                  indicatorColor: const Color(0xFF059669),
                  indicatorWeight: 3,
                  labelStyle: GoogleFonts.plusJakartaSans(fontSize: 13, fontWeight: FontWeight.w700),
                  unselectedLabelStyle: GoogleFonts.plusJakartaSans(fontSize: 13, fontWeight: FontWeight.w600),
                  tabs: [
                    const Tab(text: '1. Basic Specs'),
                    Tab(text: '2. Variants (${_variants.length})'),
                    const Tab(text: '3. Agronomy & Crop'),
                    const Tab(text: '4. Inventory & Dispatch'),
                  ],
                ),
              ),

              // Tab Views
              Expanded(
                child: TabBarView(
                  controller: _tabController,
                  children: [
                    _buildTab1(isDark, borderColor),
                    _buildTab2Variants(isDark, borderColor),
                    _buildTab3(isDark, borderColor),
                    _buildTab4(isDark, borderColor),
                  ],
                ),
              ),

              // Actions Footer
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
                decoration: BoxDecoration(
                  border: Border(top: BorderSide(color: borderColor)),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Validated against multi-variant Agri-Commerce schema',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: isDark ? const Color(0xFF64748B) : const Color(0xFF94A3B8),
                      ),
                    ),
                    Row(
                      children: [
                        TextButton(
                          onPressed: () => Navigator.of(context).pop(),
                          child: Text(
                            'Cancel',
                            style: GoogleFonts.plusJakartaSans(
                              fontWeight: FontWeight.w700,
                              color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        ElevatedButton.icon(
                          onPressed: _handleSave,
                          icon: const Icon(Icons.check_rounded, size: 18),
                          label: Text(
                            'Save & Publish Product',
                            style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.w800),
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF059669),
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // --- TAB 1: BASIC SPECS ---
  Widget _buildTab1(bool isDark, Color borderColor) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        children: [
          // Seller Dropdown (NO VENDOR FIELD)
          BlocBuilder<SellerBloc, AdminUserState>(
            builder: (context, sellerState) {
              final sellers = sellerState.users
                  .where((s) => !s.isDeleted && !s.isBlocked)
                  .toList();
              final isLoading = sellerState.status == AdminUserStatus.loading;

              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Seller (Store Owner) (Optional)',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: isDark ? const Color(0xFFCBD5E1) : const Color(0xFF334155),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Container(
                    height: 48,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    decoration: BoxDecoration(
                      color: isDark ? const Color(0xFF161E2E) : const Color(0xFFF1F5F9),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: borderColor),
                    ),
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<String>(
                        value: _selectedSellerId,
                        isExpanded: true,
                        dropdownColor: isDark ? const Color(0xFF1E293B) : Colors.white,
                        hint: Text(
                          isLoading ? 'Loading sellers...' : '-- None (Direct / Platform Listing) --',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 13,
                            color: isDark ? const Color(0xFF64748B) : const Color(0xFF94A3B8),
                          ),
                        ),
                        items: sellers.map((seller) {
                          final title = seller.displayName;
                          final phone = seller.phoneNumber.isNotEmpty ? ' (${seller.phoneNumber})' : '';
                          return DropdownMenuItem<String>(
                            value: seller.id,
                            child: Row(
                              children: [
                                const Icon(Icons.storefront_rounded, size: 16, color: Color(0xFF059669)),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    '$title$phone',
                                    style: GoogleFonts.plusJakartaSans(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                      color: isDark ? Colors.white : const Color(0xFF0F172A),
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                          );
                        }).toList(),
                        onChanged: (val) {
                          final picked = sellers.where((s) => s.id == val).firstOrNull;
                          setState(() {
                            _selectedSellerId = val;
                            _applySellerPricingModel(picked);
                          });
                        },
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 16),

          Row(
            children: [
              Expanded(
                flex: 3,
                child: _buildFormField('Product Title *', _titleController, 'e.g. AgriShield Pro 20% EC', isDark, isRequired: true),
              ),
              const SizedBox(width: 16),
              Expanded(
                flex: 2,
                child: _buildFormField('Brand Name', _brandNameController, 'e.g. Bayer, UPL, Biocrop', isDark),
              ),
              const SizedBox(width: 16),
              Expanded(
                flex: 3,
                child: TechnicalNameSelector(
                  controller: _technicalNameController,
                  isDark: isDark,
                  isRequired: true,
                  isAdmin: context.read<AuthBloc>().state.session?.isAdmin ?? false,
                  onSelected: _applyTechnicalNameSelection,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          Row(
            children: [
              Expanded(
                flex: 2,
                child: _buildFormField('HSN Code *', _hsnCodeController, 'e.g. 3808', isDark, isRequired: true),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: _buildFormField(
                  'GST (%)',
                  _variantGstController,
                  'e.g. 18',
                  isDark,
                  isNumber: true,
                  onChanged: (_) => setState(() {}),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // Taxonomy Dropdowns (Category, Collection, Sub Collection)
          Row(
            children: [
              // Category & Sub-Category Dropdowns
              Expanded(
                flex: 2,
                child: BlocBuilder<CategoryBloc, CategoryState>(
                  builder: (context, catState) {
                    final categories = catState.allCategories;
                    final mainCats = categories.where((c) => c.level == 0).toList();
                    final mainNames = mainCats.isNotEmpty
                        ? mainCats.map((c) => c.name).toSet().toList()
                        : const ['Crop Protection', 'Crop Nutrition', 'Fertilizers', 'Seeds', 'Organic Farming'];

                    final effectiveMain = mainNames.contains(_selectedCategory)
                        ? _selectedCategory
                        : mainNames.first;
                    final selectedMainObj = mainCats
                        .where((c) => c.name == effectiveMain)
                        .firstOrNull;
                    final effectiveMainId = _selectedMainCategoryId ?? selectedMainObj?.id;
                    final subCats = effectiveMainId != null
                        ? categories.where((c) => c.level == 1 && c.parentId == effectiveMainId).toList()
                        : <CategoryItem>[];
                    final subNames = subCats.map((c) => c.name).toSet().toList();
                    final effectiveSub = (_selectedSubCategoryName != null && subNames.contains(_selectedSubCategoryName))
                        ? _selectedSubCategoryName!
                        : (subNames.isNotEmpty ? subNames.first : '');

                    return Row(
                      children: [
                        Expanded(
                          child: _buildDropdown(
                            label: 'Category *',
                            value: effectiveMain,
                            items: mainNames,
                            onChanged: (val) {
                              if (val == null) return;
                              setState(() {
                                _selectedCategory = val;
                                final match = mainCats.where((c) => c.name == val).firstOrNull;
                                if (match != null) {
                                  _selectedMainCategoryId = match.id;
                                  final firstSub = categories
                                      .where((c) => c.level == 1 && c.parentId == match.id)
                                      .firstOrNull;
                                  _selectedSubCategoryName = firstSub?.name;
                                  _selectedCategoryId = firstSub?.id ?? match.id;
                                }
                              });
                            },
                            isDark: isDark,
                            borderColor: borderColor,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: _buildDropdown(
                            label: 'Sub-Category',
                            value: effectiveSub,
                            items: subNames.isNotEmpty ? subNames : const [''],
                            onChanged: (val) {
                              if (val == null || val.isEmpty) return;
                              setState(() {
                                _selectedSubCategoryName = val;
                                final subMatch = subCats.where((c) => c.name == val).firstOrNull;
                                if (subMatch != null) {
                                  _selectedCategoryId = subMatch.id;
                                }
                              });
                            },
                            isDark: isDark,
                            borderColor: borderColor,
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
              const SizedBox(width: 16),

              // Collection Dropdown
              Expanded(
                child: BlocBuilder<CollectionBloc, CollectionState>(
                  builder: (context, colState) {
                    final collections = colState.collections;
                    final colNames = collections.isNotEmpty
                        ? collections.map((c) => c.name).toSet().toList()
                        : const ['Crop Protection', 'Plant Nutrition', 'Organic Bio Products', 'Seeds & Seed Care'];

                    if (_selectedCollectionName == null && colNames.isNotEmpty) {
                      _selectedCollectionName = colNames.first;
                    }

                    final effectiveCol = colNames.contains(_selectedCollectionName)
                        ? _selectedCollectionName!
                        : colNames.first;

                    return _buildDropdown(
                      label: 'Collection',
                      value: effectiveCol,
                      items: colNames,
                      onChanged: (val) {
                        if (val == null) return;
                        setState(() {
                          _selectedCollectionName = val;
                          _selectedSubCollectionName = null;
                        });
                      },
                      isDark: isDark,
                      borderColor: borderColor,
                    );
                  },
                ),
              ),
              const SizedBox(width: 16),

              // Sub Collection Dropdown
              Expanded(
                child: BlocBuilder<CollectionBloc, CollectionState>(
                  builder: (context, colState) {
                    final collections = colState.collections;
                    final selectedCol = collections.where((c) => c.name == _selectedCollectionName).firstOrNull;
                    List<String> subNames = [];
                    if (selectedCol != null && selectedCol.subCollections.isNotEmpty) {
                      subNames = selectedCol.subCollections.map((s) => s.name).toSet().toList();
                    } else {
                      subNames = const ['Pest Management', 'Fungus Control', 'Foliar Nutrition', 'General / Standard'];
                    }

                    if (_selectedSubCollectionName == null && subNames.isNotEmpty) {
                      _selectedSubCollectionName = subNames.first;
                    }

                    final effectiveSub = subNames.contains(_selectedSubCollectionName)
                        ? _selectedSubCollectionName!
                        : subNames.first;

                    return _buildDropdown(
                      label: 'Sub Collection',
                      value: effectiveSub,
                      items: subNames,
                      onChanged: (val) {
                        setState(() {
                          _selectedSubCollectionName = val;
                        });
                      },
                      isDark: isDark,
                      borderColor: borderColor,
                    );
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          _buildFormField('Product Description', _descriptionController, 'Comprehensive product overview...', isDark, maxLines: 3),
        ],
      ),
    );
  }

  void _recalculateCourierFromWeight() {
    if (!_isMarketplace) {
      _variantCourierChargesController.text = '';
      return;
    }
    final weight = double.tryParse(_weightController.text.trim()) ?? 0.0;
    if (weight > 0) {
      final courier = LivePriceCalculation.computeCourierChargeFromWeightGrams(weight);
      _variantCourierChargesController.text = courier.round().toString();
    } else {
      _variantCourierChargesController.text = '';
    }
  }

  void _recalculateSellingRate() {
    if (!_isMarketplace) {
      _recalculateSwgFromSellingRate();
      return;
    }
    final swg = double.tryParse(_variantSwgController.text.trim()) ?? 0.0;
    final comm = double.tryParse(_variantCommissionController.text.trim()) ?? 0.0;
    final courier = double.tryParse(_variantCourierChargesController.text.trim()) ?? 0.0;
    final cod = double.tryParse(_variantCodChargeController.text.trim()) ?? 0.0;
    if (swg > 0) {
      final calculated = LivePriceCalculation.computeSellingRate(
        swg: swg,
        commissionPercentage: comm,
        courierCharges: courier,
        codCharge: cod,
        isMarketplace: true,
      );
      _variantDisplayRateController.text = calculated.round().toString();
    } else {
      _variantDisplayRateController.text = '';
    }
  }

  void _recalculateSwgFromSellingRate() {
    final sellingRate = double.tryParse(_variantDisplayRateController.text.trim()) ?? 0.0;
    final comm = double.tryParse(_variantCommissionController.text.trim()) ?? 0.0;
    if (sellingRate > 0) {
      final calculatedSwg = LivePriceCalculation.computeSwgFromSellingRate(
        sellingRate: sellingRate,
        commissionPercentage: comm,
      );
      _variantSwgController.text = calculatedSwg.round().toString();
    } else {
      _variantSwgController.text = '';
    }
  }

  void _applyCommissionToCurrentVariant(double comm) {
    final normalized = comm.clamp(0.0, 100.0);
    if (_isMarketplace) {
      _recalculateSellingRate();
    } else {
      _recalculateSwgFromSellingRate();
    }
    _syncCurrentVariantFromControllers();
    if (_activeVariantIndex >= 0 && _activeVariantIndex < _variants.length) {
      _variants[_activeVariantIndex] = _variants[_activeVariantIndex].copyWith(
        commissionPercentage: normalized,
      );
    }
    setState(() {});
  }

  void _applySellerPricingModel(AdminUser? seller) {
    final sellerBrands = seller?.brandNames ?? const [];
    final sellerBrand = sellerBrands.isNotEmpty
        ? sellerBrands.first
        : (seller?.brandName ?? '').trim();
    if (sellerBrand.isNotEmpty) {
      _brandNameController.text = sellerBrand;
    }
    final isDealer = seller != null && seller.pricingModel == 'DEALER_COMMISSION';
    _isMarketplace = !isDealer;
    final comm = isDealer ? seller.commissionPercentage : _defaultTechnicalCommission;
    _variantCommissionController.text = comm > 0
        ? (comm == comm.roundToDouble() ? comm.round().toString() : comm.toStringAsFixed(2))
        : (isDealer ? '0' : '');

    if (!_isMarketplace) {
      _variantCourierChargesController.text = '';
      _variantCodChargeController.text = '0';
      _recalculateSwgFromSellingRate();
    } else {
      if (_variantCodChargeController.text.trim().isEmpty ||
          _variantCodChargeController.text.trim() == '0') {
        _variantCodChargeController.text =
            LivePriceCalculation.fixedCodAndBankCharge.round().toString();
      }
      _recalculateCourierFromWeight();
      _recalculateSellingRate();
    }
    _syncCurrentVariantFromControllers();

    for (int i = 0; i < _variants.length; i++) {
      if (i == _activeVariantIndex) continue;
      final v = _variants[i];
      if (_isMarketplace) {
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
        _variants[i] = v.copyWith(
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
        _variants[i] = v.copyWith(
          commissionPercentage: comm,
          courierCharges: 0.0,
          codCharge: 0.0,
          swg: newSwg,
        );
      }
    }
  }

  void _recalculateSellingPriceFromPerUnit() {
    _recalculateSellingRate();
    setState(() {});
  }

  // --- TAB 2: MULTI-VARIANTS & PRICING ---
  Widget _buildTab2Variants(bool isDark, Color borderColor) {
    _syncCurrentVariantFromControllers();
    final activeVar = (_activeVariantIndex < _variants.length) ? _variants[_activeVariantIndex] : null;

    final mrp = double.tryParse(_variantPrintedMrpController.text.trim());
    final rate = double.tryParse(_variantDisplayRateController.text.trim());
    final courier = double.tryParse(_variantCourierChargesController.text.trim());
    final packQty = int.tryParse(_variantPackQuantityController.text.trim()) ?? 1;
    final swg = double.tryParse(_variantSwgController.text.trim());
    final hasPrice = (rate != null && rate > 0) || (mrp != null && mrp > 0);
    final hasBothPrices = (mrp != null && mrp > 0) && (rate != null && rate > 0);
    final discountRs = hasBothPrices && mrp > rate ? (mrp - rate) : 0.0;
    final discountPct = hasBothPrices && discountRs > 0 ? ((discountRs / mrp) * 100) : 0.0;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Product Variants (${_variants.length})',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: isDark ? Colors.white : const Color(0xFF0F172A),
                ),
              ),
              ElevatedButton.icon(
                onPressed: _addNewVariant,
                icon: const Icon(Icons.add_rounded, size: 16),
                label: Text(
                  '+ Add Variant',
                  style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.w700, fontSize: 12),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF059669),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Variant Chips
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: _variants.asMap().entries.map((entry) {
              final idx = entry.key;
              final v = entry.value;
              final isSelected = idx == _activeVariantIndex;
              return ChoiceChip(
                label: Text('${v.label} ${v.isDefault ? "(Default)" : ""}'),
                selected: isSelected,
                selectedColor: const Color(0xFF059669),
                labelStyle: TextStyle(
                  color: isSelected ? Colors.white : (isDark ? Colors.white : const Color(0xFF0F172A)),
                  fontWeight: FontWeight.w600,
                  fontSize: 12,
                ),
                onSelected: (_) => _selectVariant(idx),
              );
            }).toList(),
          ),
          const SizedBox(height: 16),

          if (activeVar != null) ...[
            Row(
              children: [
                Expanded(
                  flex: 2,
                  child: VariantLabelSelector(
                    controller: _variantLabelController,
                    isDark: isDark,
                    isRequired: true,
                    onChanged: () => setState(() {}),
                    onSelected: (item) {
                      if (item.packSize > 0) {
                        setState(() {
                          _variantPackSizeController.text =
                              item.packSize == item.packSize.roundToDouble()
                                  ? item.packSize.toInt().toString()
                                  : item.packSize.toString();
                          if (kVariantUnits.contains(item.unit)) {
                            _selectedVariantUnit = item.unit;
                          }
                          _variantPackQuantityController.text =
                              item.packQuantity.toString();
                        });
                        _recalculateSellingPriceFromPerUnit();
                      }
                    },
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: _buildFormField('Pack Size *', _variantPackSizeController, 'Auto from Variant Label', isDark, isNumber: true, isRequired: true, readOnly: true),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: _buildDropdown(
                    label: 'Unit',
                    value: _selectedVariantUnit,
                    items: const ['ml', 'Ltr', 'g', 'kg', 'pcs'],
                    onChanged: (val) => setState(() => _selectedVariantUnit = val!),
                    isDark: isDark,
                    borderColor: borderColor,
                    readOnly: true,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),

            Row(
              children: [
                Expanded(
                  child: _buildFormField(
                    'Pack Quantity',
                    _variantPackQuantityController,
                    'Auto from Variant Label',
                    isDark,
                    isNumber: true,
                    readOnly: true,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: _buildDropdown(
                    label: 'Pack Unit',
                    value: _selectedPackUnit,
                    items: const ['bottle', 'can', 'pouch', 'bag', 'drum', 'box', 'pack', 'piece'],
                    onChanged: (val) => setState(() => _selectedPackUnit = val!),
                    isDark: isDark,
                    borderColor: borderColor,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: _buildDropdown(
                    label: 'Shipped By',
                    value: _variantShippedByController.text.trim().isNotEmpty
                        ? _variantShippedByController.text.trim()
                        : 'essentialbiocropscience',
                    items: const ['essentialbiocropscience'],
                    onChanged: (val) => setState(() => _variantShippedByController.text = val!),
                    isDark: isDark,
                    borderColor: borderColor,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: _buildDropdown(
                    label: 'Shipping Through *',
                    value: _selectedShippingThrough,
                    items: kShippingThroughOptions,
                    hint: '-- Select Shipping Through --',
                    allowNull: true,
                    onChanged: (val) {
                      if (val != null) setState(() => _selectedShippingThrough = val);
                    },
                    isDark: isDark,
                    borderColor: borderColor,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),

            Row(
              children: [
                Expanded(
                  child: _buildFormField(
                    'Display Rate (₹) *',
                    _variantDisplayRateController,
                    _isMarketplace
                        ? 'Auto: SWG + Comm + Courier + ₹60'
                        : 'e.g. 500',
                    isDark,
                    isNumber: true,
                    isRequired: true,
                    readOnly: _isMarketplace,
                    onChanged: _isMarketplace
                        ? null
                        : (_) {
                            _recalculateSwgFromSellingRate();
                            setState(() {});
                          },
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: _buildFormField('Printed MRP (₹) *', _variantPrintedMrpController, 'e.g. 500', isDark, isNumber: true, isRequired: true, onChanged: (_) => setState(() {})),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: _buildFormField(
                    'Commission (%)',
                    _variantCommissionController,
                    _isMarketplace
                        ? 'Per-variant % (default from Technical Name)'
                        : 'Auto from Seller (Dealer Commission)',
                    isDark,
                    isNumber: true,
                    readOnly: !_isMarketplace,
                    onChanged: _isMarketplace
                        ? (val) {
                            final comm = double.tryParse(val.trim()) ?? 0.0;
                            _applyCommissionToCurrentVariant(comm);
                          }
                        : null,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),

            Row(
              children: [
                Expanded(
                  child: _buildFormField('Stock (Units) *', _variantStockController, 'e.g. 100', isDark, isNumber: true, isRequired: true),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: _buildFormField(
                    'Seller Will Get (SWG ₹)',
                    _variantSwgController,
                    _isMarketplace
                        ? 'e.g. 400'
                        : 'Auto: Selling Rate − Comm%',
                    isDark,
                    isNumber: true,
                    readOnly: !_isMarketplace,
                    onChanged: _isMarketplace
                        ? (_) {
                            _recalculateSellingRate();
                            setState(() {});
                          }
                        : null,
                  ),
                ),
                if (_isMarketplace) ...[
                  const SizedBox(width: 14),
                  Expanded(
                    child: _buildFormField(
                      'Courier Charge (₹)',
                      _variantCourierChargesController,
                      'Auto from Weight (g)',
                      isDark,
                      isNumber: true,
                      readOnly: true,
                    ),
                  ),
                ],
                const SizedBox(width: 14),
                Expanded(
                  child: hasPrice
                      ? LiveDiscountPill(
                          hasBothPrices: hasBothPrices,
                          rate: rate,
                          mrp: mrp,
                          discountRs: discountRs,
                          discountPct: discountPct,
                          isDark: isDark,
                          borderColor: borderColor,
                        )
                      : const SizedBox.shrink(),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                if (_isMarketplace) ...[
                  Expanded(
                    child: _buildFormField(
                      'COD & Bank Charge (₹)',
                      _variantCodChargeController,
                      '60',
                      isDark,
                      isNumber: true,
                      onChanged: (_) {
                        _recalculateSellingRate();
                        _syncCurrentVariantFromControllers();
                        setState(() {});
                      },
                    ),
                  ),
                  const SizedBox(width: 14),
                ],
                Expanded(
                  child: _buildDropdown(
                    label: 'Payment Method *',
                    value: _selectedPaymentMethod,
                    items: kPaymentMethodOptions,
                    hint: '-- Select Payment Method --',
                    allowNull: true,
                    onChanged: (val) {
                      if (val != null) setState(() => _selectedPaymentMethod = val);
                    },
                    isDark: isDark,
                    borderColor: borderColor,
                  ),
                ),
              ],
            ),
            if (rate != null && rate > 0) ...[
              const SizedBox(height: 14),
              LivePriceCalculation(
                rate: rate,
                mrp: mrp,
                swg: swg,
                packSize: double.tryParse(_variantPackSizeController.text.trim()) ?? 0.0,
                unit: _selectedVariantUnit,
                packQuantity: packQty,
                courierCharges: _isMarketplace ? courier : 0.0,
                codCharge: _isMarketplace
                    ? (double.tryParse(_variantCodChargeController.text.trim()) ?? 0.0)
                    : 0.0,
                commissionPercentage: double.tryParse(_variantCommissionController.text.trim()) ?? 0.0,
                gstPercentage: (double.tryParse(_variantGstController.text.trim()) ?? _selectedVariantGst).clamp(0.0, 100.0),
                discountRs: discountRs,
                discountPct: discountPct,
                isDark: isDark,
                isMarketplace: _isMarketplace,
              ),
            ],
            const SizedBox(height: 16),

            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                if (!activeVar.isDefault)
                  OutlinedButton.icon(
                    onPressed: () => _setDefaultVariant(_activeVariantIndex),
                    icon: const Icon(Icons.star_border_rounded, size: 16),
                    label: const Text('Set as Default'),
                  )
                else
                  const Text('⭐ Primary Default Variant', style: TextStyle(color: Color(0xFF059669), fontWeight: FontWeight.bold, fontSize: 12)),
                Row(
                  children: [
                    OutlinedButton.icon(
                      onPressed: () => _duplicateVariant(_activeVariantIndex),
                      icon: const Icon(Icons.copy_rounded, size: 14),
                      label: const Text('Duplicate'),
                    ),
                    const SizedBox(width: 8),
                    if (_variants.length > 1)
                      OutlinedButton.icon(
                        onPressed: () => _deleteVariant(_activeVariantIndex),
                        icon: const Icon(Icons.delete_outline_rounded, size: 14, color: Color(0xFFEF4444)),
                        label: const Text('Remove', style: TextStyle(color: Color(0xFFEF4444))),
                      ),
                  ],
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  // --- TAB 3: AGRONOMY & CROP ---
  Widget _buildTab3(bool isDark, Color borderColor) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: _buildFormField('Mode of Action', _modeOfActionController, 'e.g. Systemic & Contact AChE Inhibitor', isDark),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: _buildFormField('Suitable Crops', _suitableCropController, 'e.g. Paddy, Cotton, Chilli, Tomato', isDark),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: _buildFormField('Recommended Dosage', _dosageController, 'e.g. 2.5 ml / Litre water', isDark),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: _buildFormField('Target Pests', _targetPestsController, 'e.g. Stem Borer, Whitefly, Aphids', isDark),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: _buildFormField('Target Diseases', _targetDiseasesController, 'e.g. Sheath Blight, Blast', isDark),
              ),
            ],
          ),
          const SizedBox(height: 16),
          _buildFormField('Application Method', _applicationMethodController, 'e.g. Foliar Spray, Drenching, Seed Treatment', isDark),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: _buildFormField('Key Features', _featuresController, 'e.g. Fast rainfastness, broad coverage...', isDark, maxLines: 2),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: _buildFormField('Farmer Benefits', _benefitsController, 'e.g. Enhances crop stand and yield by 15%...', isDark, maxLines: 2),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // --- TAB 4: INVENTORY & DISPATCH ---
  Widget _buildTab4(bool isDark, Color borderColor) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: _buildFormField(
                  'Product Weight in Gram',
                  _weightController,
                  'e.g. 500',
                  isDark,
                  isNumber: true,
                  onChanged: (_) {
                    _recalculateCourierFromWeight();
                    _recalculateSellingRate();
                    setState(() {});
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: _buildFormField('Length (cm)', _dimensionsLengthController, 'e.g. 20', isDark, isNumber: true),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _buildFormField('Width (cm)', _dimensionsWidthController, 'e.g. 10', isDark, isNumber: true),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _buildFormField('Height (cm)', _dimensionsHeightController, 'e.g. 10', isDark, isNumber: true),
              ),
            ],
          ),
          const SizedBox(height: 16),
          _buildFormField('Refund Policy', _refundPolicyController, 'e.g. 7-day replacement if sealed', isDark),
          const SizedBox(height: 20),
          ProductListingStatusToggle(
            value: _isAvailable,
            onChanged: (val) => setState(() => _isAvailable = val),
            isDark: isDark,
          ),
        ],
      ),
    );
  }

  // --- REUSABLE DROPDOWN ---
  Widget _buildDropdown({
    required String label,
    required String value,
    required List<String> items,
    required Function(String?) onChanged,
    required bool isDark,
    required Color borderColor,
    bool readOnly = false,
    String? hint,
    bool allowNull = false,
  }) {
    final effectiveItems = items.toSet().toList();
    final String? effectiveValue = effectiveItems.contains(value)
        ? value
        : (allowNull ? null : (effectiveItems.isNotEmpty ? effectiveItems.first : value));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: GoogleFonts.plusJakartaSans(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: isDark ? const Color(0xFFCBD5E1) : const Color(0xFF334155),
          ),
        ),
        const SizedBox(height: 6),
        Container(
          height: 48,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: readOnly
                ? (isDark ? const Color(0xFF0B1120) : const Color(0xFFE2E8F0).withValues(alpha: 0.5))
                : (isDark ? const Color(0xFF161E2E) : const Color(0xFFF1F5F9)),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: borderColor),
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
              dropdownColor: isDark ? const Color(0xFF1E293B) : Colors.white,
              icon: readOnly
                  ? Icon(
                      Icons.lock_outline_rounded,
                      size: 15,
                      color: isDark ? const Color(0xFF64748B) : const Color(0xFF94A3B8),
                    )
                  : null,
              items: effectiveItems.map((item) {
                return DropdownMenuItem<String>(
                  value: item,
                  child: Text(
                    item,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: readOnly
                          ? (isDark ? const Color(0xFF94A3B8) : const Color(0xFF475569))
                          : (isDark ? Colors.white : const Color(0xFF0F172A)),
                    ),
                    overflow: TextOverflow.ellipsis,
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

  // --- REUSABLE FORM FIELD ---
  Widget _buildFormField(
    String label,
    TextEditingController controller,
    String hint,
    bool isDark, {
    bool isRequired = false,
    bool isNumber = false,
    bool readOnly = false,
    int maxLines = 1,
    Function(String)? onChanged,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: GoogleFonts.plusJakartaSans(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: isDark ? const Color(0xFFCBD5E1) : const Color(0xFF334155),
          ),
        ),
        const SizedBox(height: 6),
        TextFormField(
          controller: controller,
          maxLines: maxLines,
          enabled: !readOnly,
          readOnly: readOnly,
          canRequestFocus: !readOnly,
          keyboardType: isNumber ? const TextInputType.numberWithOptions(decimal: true) : TextInputType.text,
          onChanged: onChanged,
          validator: isRequired
              ? (val) {
                  if (val == null || val.trim().isEmpty) {
                    return '$label is required';
                  }
                  return null;
                }
              : null,
          style: GoogleFonts.plusJakartaSans(
            fontSize: 13,
            color: readOnly
                ? (isDark ? const Color(0xFF94A3B8) : const Color(0xFF475569))
                : (isDark ? Colors.white : const Color(0xFF0F172A)),
          ),
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: GoogleFonts.plusJakartaSans(
              fontSize: 13,
              color: isDark ? const Color(0xFF64748B) : const Color(0xFF94A3B8),
            ),
            suffixIcon: readOnly
                ? Icon(
                    Icons.lock_outline_rounded,
                    size: 15,
                    color: isDark ? const Color(0xFF64748B) : const Color(0xFF94A3B8),
                  )
                : null,
            filled: true,
            fillColor: readOnly
                ? (isDark ? const Color(0xFF0B1120) : const Color(0xFFE2E8F0).withValues(alpha: 0.5))
                : (isDark ? const Color(0xFF161E2E) : const Color(0xFFF1F5F9)),
            contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
              borderSide: BorderSide(color: isDark ? const Color(0xFF1F2937) : const Color(0xFFE2E8F0)),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
              borderSide: BorderSide(color: isDark ? const Color(0xFF1F2937) : const Color(0xFFE2E8F0)),
            ),
            disabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
              borderSide: BorderSide(color: isDark ? const Color(0xFF1F2937) : const Color(0xFFE2E8F0)),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
              borderSide: const BorderSide(color: Color(0xFF059669), width: 1.5),
            ),
          ),
        ),
      ],
    );
  }
}
