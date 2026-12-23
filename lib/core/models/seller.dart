import 'package:equatable/equatable.dart';
import 'admin_user.dart';

/// Bank Details for Seller Payouts & Settlement
class SellerBankDetails extends Equatable {
  final String accountHolderName;
  final String bankName;
  final String accountNumber;
  final String ifscCode;
  final String branch;
  final String upiId;
  final String cancelledCheque;

  const SellerBankDetails({
    this.accountHolderName = '',
    this.bankName = '',
    this.accountNumber = '',
    this.ifscCode = '',
    this.branch = '',
    this.upiId = '',
    this.cancelledCheque = '',
  });

  factory SellerBankDetails.fromJson(dynamic json) {
    if (json == null || json is! Map<String, dynamic>) {
      return const SellerBankDetails();
    }
    return SellerBankDetails(
      accountHolderName: json['accountHolderName']?.toString() ?? '',
      bankName: json['bankName']?.toString() ?? '',
      accountNumber: json['accountNumber']?.toString() ?? '',
      ifscCode: json['ifscCode']?.toString() ?? '',
      branch: json['branch']?.toString() ?? '',
      upiId: json['upiId']?.toString() ?? '',
      cancelledCheque: json['cancelledCheque']?.toString() ?? '',
    );
  }

  Map<String, dynamic> toJson() => {
    'accountHolderName': accountHolderName,
    'bankName': bankName,
    'accountNumber': accountNumber,
    'ifscCode': ifscCode,
    'branch': branch,
    'upiId': upiId,
    'cancelledCheque': cancelledCheque,
  };

  SellerBankDetails copyWith({
    String? accountHolderName,
    String? bankName,
    String? accountNumber,
    String? ifscCode,
    String? branch,
    String? upiId,
    String? cancelledCheque,
  }) {
    return SellerBankDetails(
      accountHolderName: accountHolderName ?? this.accountHolderName,
      bankName: bankName ?? this.bankName,
      accountNumber: accountNumber ?? this.accountNumber,
      ifscCode: ifscCode ?? this.ifscCode,
      branch: branch ?? this.branch,
      upiId: upiId ?? this.upiId,
      cancelledCheque: cancelledCheque ?? this.cancelledCheque,
    );
  }

  @override
  List<Object?> get props => [accountHolderName, bankName, accountNumber, ifscCode, branch, upiId, cancelledCheque];
}

/// Comprehensive Multi-Tenant Seller Profile Model
class SellerProfile extends Equatable {
  final String id;
  final String sellerCode;
  final String companyName;
  final String tradeName;
  final String brandName;
  final List<String> brandIds;
  final List<String> brandNames;
  final bool nonBranded;
  final String contactPerson;
  final String email;
  final String phone;
  final String gstin;
  final String panNumber;
  final String licenseNumber;
  final String businessType;
  final String registeredAddress;
  final String city;
  final String state;
  final String pincode;
  final String warehouseAddress;
  final List<UserAddress> warehouseAddresses;
  final SellerBankDetails bankDetails;
  final String pricingModel;
  final double commissionPercentage;
  final String settlementCycle;
  final double rating;
  final int totalProducts;
  final int totalOrders;
  final double grossSalesValue;
  final String status; // ACTIVE, VERIFIED, SUSPENDED, DEACTIVATED
  final bool isVerified;
  final bool isBlocked;
  final bool isDeleted;
  final DateTime? joinedAt;
  final DateTime? updatedAt;
  final String? gstCertificate;
  final String? panCard;
  final String? aadhaarCard;
  final String? agreement;
  final List<String> licenceImages;
  final int productCodeSequence;
  final int orderNumberSequence;
  final bool isProfileComplete;
  final String? notes;
  final int? monthlyTarget;
  final String? preferredLanguage;
  final String? shopImage;

  const SellerProfile({
    required this.id,
    this.sellerCode = '',
    required this.companyName,
    required this.tradeName,
    this.brandName = '',
    this.brandIds = const [],
    this.brandNames = const [],
    this.nonBranded = false,
    required this.contactPerson,
    required this.email,
    required this.phone,
    required this.gstin,
    this.panNumber = '',
    this.licenseNumber = '',
    this.businessType = 'Private Limited',
    this.registeredAddress = '',
    this.city = '',
    this.state = '',
    this.pincode = '',
    this.warehouseAddress = '',
    this.warehouseAddresses = const [],
    this.bankDetails = const SellerBankDetails(),
    this.pricingModel = 'MARKETPLACE',
    this.commissionPercentage = 0.0,
    this.settlementCycle = 'Weekly (T+3)',
    this.rating = 4.8,
    this.totalProducts = 0,
    this.totalOrders = 0,
    this.grossSalesValue = 0.0,
    this.status = 'ACTIVE',
    this.isVerified = true,
    this.isBlocked = false,
    this.isDeleted = false,
    this.joinedAt,
    this.updatedAt,
    this.gstCertificate,
    this.panCard,
    this.aadhaarCard,
    this.agreement,
    this.licenceImages = const [],
    this.productCodeSequence = 0,
    this.orderNumberSequence = 0,
    this.isProfileComplete = false,
    this.notes,
    this.monthlyTarget,
    this.preferredLanguage,
    this.shopImage,
  });

  String get phoneNumber => phone;

  String get sellerNumber {
    if (sellerCode.isNotEmpty && sellerCode != id) return sellerCode;
    if (phone.isNotEmpty) return phone;
    return id.length > 8 ? id.substring(0, 8) : id;
  }

  factory SellerProfile.empty() {
    return const SellerProfile(
      id: '',
      sellerCode: '',
      companyName: '',
      tradeName: '',
      contactPerson: '',
      email: '',
      phone: '',
      gstin: '',
      panNumber: '',
      licenseNumber: '',
      registeredAddress: '',
      city: '',
      state: '',
      pincode: '',
      warehouseAddress: '',
      status: 'ACTIVE',
      isVerified: false,
      isBlocked: false,
      isDeleted: false,
    );
  }

  factory SellerProfile.fromAdminUser(AdminUser u) {
    final warehouseSummary = u.warehouseAddresses
        .map((w) => w.formatted)
        .where((s) => s.isNotEmpty && s != 'Address not provided')
        .join(' | ');

    return SellerProfile(
      id: u.id,
      sellerCode: (u.sellerCode != null && u.sellerCode!.isNotEmpty)
          ? u.sellerCode!
          : (u.phoneNumber.isNotEmpty ? u.phoneNumber : u.id),
      companyName: u.displayName,
      tradeName: u.displayName,
      brandName: u.brandName ?? '',
      brandIds: u.brandIds,
      brandNames: u.brandNames,
      nonBranded: u.nonBranded,
      contactPerson: u.fullName,
      email: u.email ?? '',
      phone: u.phoneNumber,
      gstin: u.gstNumber ?? '',
      panNumber: u.panNumber ?? '',
      licenseNumber: u.licenceNo ?? '',
      registeredAddress: u.address?.villageArea ?? '',
      city: u.address?.cityTehsil ?? '',
      state: u.address?.state ?? '',
      pincode: u.address?.pincode ?? '',
      warehouseAddress: warehouseSummary,
      warehouseAddresses: u.warehouseAddresses,
      bankDetails: SellerBankDetails.fromJson(u.bankDetails),
      status: u.isDeleted
          ? 'DEACTIVATED'
          : (u.isBlocked
              ? 'SUSPENDED'
              : (u.status.isNotEmpty && u.status != 'ACTIVE'
                  ? u.status
                  : (u.isVerified ? 'VERIFIED' : 'ACTIVE'))),
      isVerified: u.isVerified,
      isBlocked: u.isBlocked,
      isDeleted: u.isDeleted,
      joinedAt: u.createdAt,
      updatedAt: u.updatedAt,
      gstCertificate: u.gstCertificate,
      panCard: u.panCard,
      aadhaarCard: u.aadhaarCard,
      agreement: u.agreement,
      licenceImages: u.licenceImages,
      productCodeSequence: u.productCodeSequence ?? 0,
      orderNumberSequence: u.orderNumberSequence ?? 0,
      isProfileComplete: u.isProfileComplete,
      notes: u.notes,
      monthlyTarget: u.monthlyTarget,
      preferredLanguage: u.preferredLanguage,
      shopImage: u.shopImage,
      pricingModel: u.pricingModel,
      commissionPercentage: u.commissionPercentage,
    );
  }

  factory SellerProfile.fromJson(Map<String, dynamic> json) {
    final rawAddress = json['address'];
    String regAddress = json['registeredAddress']?.toString() ?? '';
    String cityStr = json['city']?.toString() ?? '';
    String stateStr = json['state']?.toString() ?? '';
    String pinStr = json['pincode']?.toString() ?? '';

    if (rawAddress is Map) {
      final parts = [
        rawAddress['villageArea'],
        rawAddress['address2'],
        rawAddress['cityTehsil'],
        rawAddress['state'],
        rawAddress['pincode'],
      ].where((e) => e != null && e.toString().trim().isNotEmpty).map((e) => e.toString().trim()).toList();
      regAddress = parts.join(', ');
      cityStr = rawAddress['cityTehsil']?.toString() ?? cityStr;
      stateStr = rawAddress['state']?.toString() ?? stateStr;
      pinStr = rawAddress['pincode']?.toString() ?? pinStr;
    }

    final id = json['_id']?.toString() ?? json['id']?.toString() ?? '';
    final phone = json['phoneNumber']?.toString() ?? json['phone']?.toString() ?? '';
    final firstName = json['firstName']?.toString();
    final lastName = json['lastName']?.toString();
    final fullName = [firstName, lastName].where((e) => e != null && e.isNotEmpty).join(' ');
    final shopName = json['shopName']?.toString();
    final computedName = (shopName != null && shopName.trim().isNotEmpty)
        ? shopName.trim()
        : (fullName.isNotEmpty
            ? fullName
            : (phone.isNotEmpty
                ? 'Seller ($phone)'
                : (json['companyName']?.toString() ?? json['vendor']?.toString() ?? 'Seller #${id.length > 6 ? id.substring(id.length - 6) : id}')));

    final isBlocked = json['isBlocked'] == true;
    final isDeleted = json['isDeleted'] == true;
    final rawStatus = json['status']?.toString();
    final statusStr = isDeleted
        ? 'DEACTIVATED'
        : (isBlocked
            ? 'SUSPENDED'
            : (rawStatus != null && rawStatus.isNotEmpty
                ? rawStatus
                : 'ACTIVE'));

    final productCodeSeq = (json['productCodeSequence'] as num?)?.toInt() ?? 0;
    final orderNumberSeq = (json['orderNumberSequence'] as num?)?.toInt() ?? 0;
    final isProfileComplete = json['isProfileComplete'] == true;
    final notes = json['notes']?.toString();
    final monthlyTarget = (json['monthlyTarget'] as num?)?.toInt();
    final preferredLanguage = json['preferredLanguage']?.toString();
    final rawWarehouses = json['warehouseAddresses'] ?? json['warehouse_addresses'];
    final warehouses = rawWarehouses is List
        ? rawWarehouses.whereType<Map>().map((a) => UserAddress.fromJson(a)).toList()
        : const <UserAddress>[];
    final warehouseSummary = warehouses
        .map((w) => w.formatted)
        .where((s) => s.isNotEmpty && s != 'Address not provided')
        .join(' | ');

    return SellerProfile(
      id: id,
      sellerCode: json['sellerCode']?.toString() ??
          (json['phoneNumber']?.toString() ?? (id.isNotEmpty ? id : '')),
      companyName: computedName,
      tradeName: computedName,
      brandName: json['brandName']?.toString() ?? '',
      brandIds: (json['brandIds'] as List?)
              ?.map((e) => e.toString().trim())
              .where((s) => s.isNotEmpty)
              .toList() ??
          const [],
      brandNames: (json['brandNames'] as List?)
              ?.map((e) => e.toString().trim())
              .where((s) => s.isNotEmpty)
              .toList() ??
          const [],
      nonBranded: json['nonBranded'] == true,
      contactPerson: fullName.isNotEmpty ? fullName : (json['contactPerson']?.toString() ?? ''),
      email: json['email']?.toString() ?? '',
      phone: phone,
      gstin: json['gstNumber']?.toString() ?? json['gstin']?.toString() ?? '',
      panNumber: json['panNumber']?.toString() ?? '',
      licenseNumber: json['licenceNo']?.toString() ?? json['licenseNumber']?.toString() ?? '',
      businessType: json['businessType']?.toString() ?? 'Private Limited',
      registeredAddress: regAddress,
      city: cityStr,
      state: stateStr,
      pincode: pinStr,
      warehouseAddress: warehouseSummary.isNotEmpty
          ? warehouseSummary
          : (json['warehouseAddress']?.toString() ?? ''),
      warehouseAddresses: warehouses,
      bankDetails: SellerBankDetails.fromJson(json['bankDetails']),
      pricingModel: json['pricingModel']?.toString() ?? 'MARKETPLACE',
      commissionPercentage: (json['commissionPercentage'] as num?)?.toDouble() ?? 0.0,
      settlementCycle: json['settlementCycle']?.toString() ?? 'Weekly (T+3)',
      rating: (json['rating'] as num?)?.toDouble() ?? 4.8,
      totalProducts: (json['totalProducts'] as num?)?.toInt() ?? 0,
      totalOrders: (json['totalOrders'] as num?)?.toInt() ?? 0,
      grossSalesValue: (json['grossSalesValue'] as num?)?.toDouble() ?? 0.0,
      status: statusStr,
      isVerified: json['isVerified'] as bool? ?? true,
      isBlocked: isBlocked,
      isDeleted: isDeleted,
      joinedAt: json['createdAt'] != null
          ? DateTime.tryParse(json['createdAt'].toString())
          : (json['joinedAt'] != null ? DateTime.tryParse(json['joinedAt'].toString()) : null),
      updatedAt: json['updatedAt'] != null ? DateTime.tryParse(json['updatedAt'].toString()) : null,
      gstCertificate: json['gstCertificate']?.toString(),
      panCard: json['panCard']?.toString(),
      aadhaarCard: json['aadhaarCard']?.toString(),
      agreement: json['agreement']?.toString(),
      licenceImages: (json['licenceImage'] as List?)?.map((e) => e.toString()).toList() ?? const [],
      productCodeSequence: productCodeSeq,
      orderNumberSequence: orderNumberSeq,
      isProfileComplete: isProfileComplete,
      notes: notes,
      monthlyTarget: monthlyTarget,
      preferredLanguage: preferredLanguage,
    );
  }

  Map<String, dynamic> toJson() => {
    '_id': id,
    'sellerCode': sellerCode,
    'companyName': companyName,
    'tradeName': tradeName,
    'contactPerson': contactPerson,
    'email': email,
    'phone': phone,
    'gstin': gstin,
    'panNumber': panNumber,
    'licenseNumber': licenseNumber,
    'businessType': businessType,
    'registeredAddress': registeredAddress,
    'city': city,
    'state': state,
    'pincode': pincode,
    'warehouseAddress': warehouseAddress,
    'warehouseAddresses': warehouseAddresses.map((w) => w.toJson()).toList(),
    'bankDetails': bankDetails.toJson(),
    'pricingModel': pricingModel,
    'commissionPercentage': commissionPercentage,
    'settlementCycle': settlementCycle,
    'rating': rating,
    'totalProducts': totalProducts,
    'totalOrders': totalOrders,
    'grossSalesValue': grossSalesValue,
    'status': status,
    'isVerified': isVerified,
    'isBlocked': isBlocked,
    'isDeleted': isDeleted,
    if (joinedAt != null) 'joinedAt': joinedAt!.toIso8601String(),
    if (updatedAt != null) 'updatedAt': updatedAt!.toIso8601String(),
    'productCodeSequence': productCodeSequence,
    'orderNumberSequence': orderNumberSequence,
    'isProfileComplete': isProfileComplete,
    if (notes != null) 'notes': notes,
    if (monthlyTarget != null) 'monthlyTarget': monthlyTarget,
    if (preferredLanguage != null) 'preferredLanguage': preferredLanguage,
  };

  SellerProfile copyWith({
    String? id,
    String? sellerCode,
    String? companyName,
    String? tradeName,
    String? contactPerson,
    String? email,
    String? phone,
    String? gstin,
    String? panNumber,
    String? licenseNumber,
    String? businessType,
    String? registeredAddress,
    String? city,
    String? state,
    String? pincode,
    String? warehouseAddress,
    List<UserAddress>? warehouseAddresses,
    SellerBankDetails? bankDetails,
    String? pricingModel,
    double? commissionPercentage,
    String? settlementCycle,
    double? rating,
    int? totalProducts,
    int? totalOrders,
    double? grossSalesValue,
    String? status,
    bool? isVerified,
    bool? isBlocked,
    bool? isDeleted,
    DateTime? joinedAt,
    DateTime? updatedAt,
    String? gstCertificate,
    String? panCard,
    String? aadhaarCard,
    String? agreement,
    List<String>? licenceImages,
    int? productCodeSequence,
    int? orderNumberSequence,
    bool? isProfileComplete,
    String? notes,
    int? monthlyTarget,
    String? preferredLanguage,
  }) {
    return SellerProfile(
      id: id ?? this.id,
      sellerCode: sellerCode ?? this.sellerCode,
      companyName: companyName ?? this.companyName,
      tradeName: tradeName ?? this.tradeName,
      brandName: brandName,
      brandIds: brandIds,
      brandNames: brandNames,
      nonBranded: nonBranded,
      shopImage: shopImage,
      contactPerson: contactPerson ?? this.contactPerson,
      email: email ?? this.email,
      phone: phone ?? this.phone,
      gstin: gstin ?? this.gstin,
      panNumber: panNumber ?? this.panNumber,
      licenseNumber: licenseNumber ?? this.licenseNumber,
      businessType: businessType ?? this.businessType,
      registeredAddress: registeredAddress ?? this.registeredAddress,
      city: city ?? this.city,
      state: state ?? this.state,
      pincode: pincode ?? this.pincode,
      warehouseAddress: warehouseAddress ?? this.warehouseAddress,
      warehouseAddresses: warehouseAddresses ?? this.warehouseAddresses,
      bankDetails: bankDetails ?? this.bankDetails,
      pricingModel: pricingModel ?? this.pricingModel,
      commissionPercentage: commissionPercentage ?? this.commissionPercentage,
      settlementCycle: settlementCycle ?? this.settlementCycle,
      rating: rating ?? this.rating,
      totalProducts: totalProducts ?? this.totalProducts,
      totalOrders: totalOrders ?? this.totalOrders,
      grossSalesValue: grossSalesValue ?? this.grossSalesValue,
      status: status ?? this.status,
      isVerified: isVerified ?? this.isVerified,
      isBlocked: isBlocked ?? this.isBlocked,
      isDeleted: isDeleted ?? this.isDeleted,
      joinedAt: joinedAt ?? this.joinedAt,
      updatedAt: updatedAt ?? this.updatedAt,
      gstCertificate: gstCertificate ?? this.gstCertificate,
      panCard: panCard ?? this.panCard,
      aadhaarCard: aadhaarCard ?? this.aadhaarCard,
      agreement: agreement ?? this.agreement,
      licenceImages: licenceImages ?? this.licenceImages,
      productCodeSequence: productCodeSequence ?? this.productCodeSequence,
      orderNumberSequence: orderNumberSequence ?? this.orderNumberSequence,
      isProfileComplete: isProfileComplete ?? this.isProfileComplete,
      notes: notes ?? this.notes,
      monthlyTarget: monthlyTarget ?? this.monthlyTarget,
      preferredLanguage: preferredLanguage ?? this.preferredLanguage,
    );
  }

  @override
  List<Object?> get props => [
    id,
    sellerCode,
    companyName,
    tradeName,
    contactPerson,
    email,
    phone,
    gstin,
    status,
    isVerified,
    isBlocked,
    isDeleted,
    rating,
    productCodeSequence,
    orderNumberSequence,
    isProfileComplete,
    warehouseAddresses,
    brandNames,
    nonBranded,
  ];

  /// Standard authentic sample sellers representing the enterprise multi-tenant ecosystem
  static final List<SellerProfile> sampleSellers = [
    // 1. Primary Test & Production Seller
    SellerProfile(
      id: '6ab4ada822033f1670582bda',
      sellerCode: 'SLR-KKO-001',
      companyName: 'Krishi Kranti Organics Private Limited',
      tradeName: 'Krishi Kranti Organics',
      contactPerson: 'Suresh Bhai Patel',
      email: 'seller@krishikrantiorganics.com',
      phone: '+91 98251 77201',
      gstin: '24AABCK1234F1Z5',
      panNumber: 'AABCK1234F',
      licenseNumber: 'AGRI-BIO-GJ-8401',
      businessType: 'Private Limited',
      registeredAddress: 'Plot No. 42, GIDC Agro Industrial Park, Naroda',
      city: 'Ahmedabad',
      state: 'Gujarat',
      pincode: '382330',
      warehouseAddress: 'Krishi Kranti Fulfillment Hub, National Highway 8, Aslali, Ahmedabad',
      bankDetails: const SellerBankDetails(
        accountHolderName: 'Krishi Kranti Organics Pvt Ltd',
        bankName: 'HDFC Bank Ltd',
        accountNumber: '50200049281048',
        ifscCode: 'HDFC0000281',
        branch: 'Naroda Industrial Estate Branch',
        upiId: 'krishikranti@hdfcbank',
      ),
      commissionPercentage: 7.5,
      settlementCycle: 'Weekly (T+3)',
      rating: 4.9,
      totalProducts: 24,
      totalOrders: 1842,
      grossSalesValue: 4892400.0,
      status: 'VERIFIED',
      isVerified: true,
      joinedAt: DateTime(2025, 4, 15),
    ),

    // 2. Bharat Agro Chemicals Ltd
    SellerProfile(
      id: '6ab5c71982bfa034298101ab',
      sellerCode: 'SLR-BAC-002',
      companyName: 'Bharat Agro Chemicals Limited',
      tradeName: 'Bharat Agro Chemicals Ltd',
      contactPerson: 'Vikramaditya Sharma',
      email: 'partnerships@bharatagro.com',
      phone: '+91 99881 22345',
      gstin: '27AABCB9823M1Z8',
      panNumber: 'AABCB9823M',
      licenseNumber: 'CIB-RC-INS-2023-9912',
      businessType: 'Public Limited',
      registeredAddress: 'Corporate Tower 3, MIDC Industrial Area, Andheri East',
      city: 'Mumbai',
      state: 'Maharashtra',
      pincode: '400093',
      warehouseAddress: 'Bharat Agro Logistics Hub, Bhiwandi Warehousing Zone, Thane',
      bankDetails: const SellerBankDetails(
        accountHolderName: 'Bharat Agro Chemicals Limited',
        bankName: 'State Bank of India',
        accountNumber: '381920491823',
        ifscCode: 'SBIN0001824',
        branch: 'Commercial Branch, Fort, Mumbai',
        upiId: 'bharatagro@sbi',
      ),
      commissionPercentage: 9.0,
      settlementCycle: 'Bi-Weekly (T+5)',
      rating: 4.8,
      totalProducts: 48,
      totalOrders: 3410,
      grossSalesValue: 9812500.0,
      status: 'VERIFIED',
      isVerified: true,
      joinedAt: DateTime(2025, 6, 1),
    ),

    // 3. Kisan Care Biotech
    SellerProfile(
      id: '6ab7e90141fca928374162ec',
      sellerCode: 'SLR-KCB-003',
      companyName: 'Kisan Care Biotechnology LLP',
      tradeName: 'Kisan Care Biotech',
      contactPerson: 'Anil Kumar Choudhary',
      email: 'sales@kisancarebiotech.in',
      phone: '+91 94140 88219',
      gstin: '08AAPFK8819Q1ZP',
      panNumber: 'AAPFK8819Q',
      licenseNumber: 'RAJ-BIO-AGRI-1092',
      businessType: 'LLP',
      registeredAddress: 'Bio Park Phase II, Sitapura Industrial Area',
      city: 'Jaipur',
      state: 'Rajasthan',
      pincode: '302022',
      warehouseAddress: 'Sitapura Central Dispatch Yard, Tonk Road, Jaipur',
      bankDetails: const SellerBankDetails(
        accountHolderName: 'Kisan Care Biotechnology LLP',
        bankName: 'ICICI Bank Ltd',
        accountNumber: '184905001928',
        ifscCode: 'ICIC0001849',
        branch: 'Sitapura Branch, Jaipur',
        upiId: 'kisancare@icici',
      ),
      commissionPercentage: 8.0,
      settlementCycle: 'Weekly (T+3)',
      rating: 4.7,
      totalProducts: 16,
      totalOrders: 920,
      grossSalesValue: 2450800.0,
      status: 'VERIFIED',
      isVerified: true,
      joinedAt: DateTime(2025, 8, 10),
    ),

    // 4. Syngenta Crop Protection
    SellerProfile(
      id: '6ab8f21950dca827164928fe',
      sellerCode: 'SLR-SYN-004',
      companyName: 'Syngenta India Private Limited',
      tradeName: 'Syngenta Crop Protection',
      contactPerson: 'Deepak Deshmukh',
      email: 'agri.channels@syngenta.com',
      phone: '+91 20 6603 2000',
      gstin: '27AAACS1849E1ZS',
      panNumber: 'AAACS1849E',
      licenseNumber: 'MH-PUN-PEST-88192',
      businessType: 'Private Limited',
      registeredAddress: 'Amar Paradigm, S.No. 110/11/3, Baner Road',
      city: 'Pune',
      state: 'Maharashtra',
      pincode: '411045',
      warehouseAddress: 'Syngenta National Distribution Center, Chakan Phase 2, Pune',
      bankDetails: const SellerBankDetails(
        accountHolderName: 'Syngenta India Private Limited',
        bankName: 'Citibank N.A.',
        accountNumber: '003928174628',
        ifscCode: 'CITI0000004',
        branch: 'Corporate Banking, Mumbai',
        upiId: 'syngenta@citibank',
      ),
      commissionPercentage: 6.5,
      settlementCycle: 'Monthly (T+15)',
      rating: 4.9,
      totalProducts: 65,
      totalOrders: 6890,
      grossSalesValue: 28450000.0,
      status: 'VERIFIED',
      isVerified: true,
      joinedAt: DateTime(2025, 2, 20),
    ),

    // 5. GreenLeaf Bio-Solutions (KYC Pending)
    SellerProfile(
      id: '6ab9c018274a1928472619ab',
      sellerCode: 'SLR-GLB-005',
      companyName: 'GreenLeaf Bio-Solutions Enterprise',
      tradeName: 'GreenLeaf Organics',
      contactPerson: 'Mahesh Verma',
      email: 'mahesh@greenleafbio.com',
      phone: '+91 97110 33419',
      gstin: '07AAAFG8829R1Z3',
      panNumber: 'AAAFG8829R',
      licenseNumber: 'DL-AGRI-PENDING',
      businessType: 'Proprietorship',
      registeredAddress: 'Kh. No. 48, Alipur Industrial Area',
      city: 'Delhi',
      state: 'Delhi',
      pincode: '110036',
      warehouseAddress: 'Alipur Godown No. 4, GT Karnal Road, Delhi',
      bankDetails: const SellerBankDetails(
        accountHolderName: 'GreenLeaf Bio-Solutions',
        bankName: 'Axis Bank Ltd',
        accountNumber: '91802004819284',
        ifscCode: 'UTIB0000412',
        branch: 'Model Town Branch, Delhi',
        upiId: 'greenleaf@axisbank',
      ),
      commissionPercentage: 10.0,
      settlementCycle: 'Weekly (T+3)',
      rating: 4.2,
      totalProducts: 4,
      totalOrders: 45,
      grossSalesValue: 125000.0,
      status: 'KYC_PENDING',
      isVerified: false,
      joinedAt: DateTime(2026, 1, 14),
    ),
  ];
}
