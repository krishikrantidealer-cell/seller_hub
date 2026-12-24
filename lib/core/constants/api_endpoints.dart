class ApiEndpoints {
  /// Base URL for the backend API, configurable via --dart-define=API_BASE_URL=https://...
  static const String baseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'https://ebs-biocrop-backend-925275374871.asia-south1.run.app',
  );

  /// Authentication
  static const String loginPassword = '/api/v1/auth/password/login';
  static const String refreshToken = '/api/v1/auth/token/refresh';

  /// Orders
  static const String adminOrders = '/api/v1/admin/orders';
  static String adminOrderById(String orderId) => '/api/v1/admin/orders/$orderId';
  static String adminEditOrder(String orderId) => '/api/v1/admin/orders/$orderId';
  static String adminCreateOrderForCustomer(String customerId) =>
      '/api/v1/admin/orders/customers/$customerId/create';
  static String adminOrderConfirm(String orderId) => '/api/v1/admin/orders/$orderId/confirm';
  static String adminOrderShiprocketShipment(String orderId) =>
      '/api/v1/admin/orders/$orderId/shipment/shiprocket';
  static String adminOrderLabel(String orderId) => '/api/v1/admin/orders/$orderId/label';
  static String adminOrderSyncTracking(String orderId) =>
      '/api/v1/admin/orders/$orderId/sync-tracking';
  static String adminOrderRtoRestock(String orderId) =>
      '/api/v1/admin/orders/$orderId/rto/restock';
  static String adminOrderCancel(String orderId) => '/api/v1/admin/orders/$orderId/cancel';

  /// Products
  static const String products = '/api/v1/products';
  static const String adminProducts = '/api/v1/admin/products';
  static const String adminProductsBulkCollections = '/api/v1/admin/products/collections/bulk';
  static const String adminProductsReorder = '/api/v1/admin/products/reorder';
  static const String adminProductsPermanent = '/api/v1/admin/products/permanent';
  static String adminProduct(String productId) => '/api/v1/admin/products/$productId';
  static String adminProductPermanent(String productId) =>
      '/api/v1/admin/products/$productId/permanent';
  static String adminProductAvailability(String productId) =>
      '/api/v1/admin/products/$productId/availability';
  static String adminProductStatus(String productId) =>
      '/api/v1/admin/products/$productId/status';
  static const String adminProductsBulkStatus = '/api/v1/admin/products/status/bulk';
  static String adminProductVariantDefault(String productId, String variantId) =>
      '/api/v1/admin/products/$productId/variants/$variantId/default';
  static String adminProductReview(String productId) =>
      '/api/v1/admin/products/$productId/review';
  static String adminProductImages(String productId) =>
      '/api/v1/admin/products/$productId/images';

  /// Collections
  static const String collections = '/api/v1/collections';
  static const String adminCollections = '/api/v1/admin/collections';
  static String productCollections(String productId) =>
      '/api/v1/admin/products/$productId/collections';
  static String adminCollectionImage(String collectionId) =>
      '/api/v1/admin/collections/$collectionId/image';
  static String adminSubCollectionImage(String collectionId, String subCollectionId) =>
      '/api/v1/admin/collections/$collectionId/subcollections/$subCollectionId/image';
  static const String adminCollectionUploadImage =
      '/api/v1/admin/collections/upload-image';
  static String adminSubCollectionsReorder(String collectionId) =>
      '/api/v1/admin/collections/$collectionId/subcollections/reorder';

  /// Categories
  static const String categories = '/api/v1/categories';

  /// Brands
  static const String adminBrands = '/api/v1/admin/brands';
  static String adminBrand(String brandId) => '/api/v1/admin/brands/$brandId';
  static String adminBrandVisibility(String brandId) =>
      '/api/v1/admin/brands/$brandId/visibility';
  static const String adminBrandsRecalculate = '/api/v1/admin/brands/recalculate';
  static const String adminBrandsUploadLogo = '/api/v1/admin/brands/upload-logo';
  static const String adminCategories = '/api/v1/admin/categories';
  static String adminCategoryImage(String categoryId) =>
      '/api/v1/admin/categories/$categoryId/image';

  // Hero Banners
  static const String adminBanners = '/api/v1/admin/banners';

  // Centralized Merchandising Studio
  static const String adminMerchandisingSurfaces = '/api/v1/admin/merchandising/surfaces';
  static String adminMerchandisingDetail(String surfaceKey, {String mode = 'draft'}) =>
      '/api/v1/admin/merchandising/surfaces/detail?surfaceKey=${Uri.encodeQueryComponent(surfaceKey)}&mode=$mode';
  static String adminMerchandisingDraft(String surfaceKey) =>
      '/api/v1/admin/merchandising/surfaces/draft?surfaceKey=${Uri.encodeQueryComponent(surfaceKey)}';
  static String adminMerchandisingPublish(String surfaceKey) =>
      '/api/v1/admin/merchandising/surfaces/publish?surfaceKey=${Uri.encodeQueryComponent(surfaceKey)}';
  static String adminMerchandisingVisibility(String surfaceKey) =>
      '/api/v1/admin/merchandising/surfaces/visibility?surfaceKey=${Uri.encodeQueryComponent(surfaceKey)}';
  static String adminMerchandisingSnapshots(String surfaceKey) =>
      '/api/v1/admin/merchandising/surfaces/snapshots?surfaceKey=${Uri.encodeQueryComponent(surfaceKey)}';
  static String adminMerchandisingRevert(String surfaceKey, int version, {bool publishNow = false}) =>
      '/api/v1/admin/merchandising/surfaces/revert/$version?surfaceKey=${Uri.encodeQueryComponent(surfaceKey)}&publishNow=$publishNow';
  static const String adminMerchandisingBulkPlace = '/api/v1/admin/merchandising/bulk-place';
  static String adminMerchandisingProductPlacements(String productId) =>
      '/api/v1/admin/merchandising/products/$productId/placements';
  static const String adminBannersReorder = '/api/v1/admin/banners/reorder';
  static String adminBannerById(String bannerId) => '/api/v1/admin/banners/$bannerId';
  static String adminBannerImage(String bannerId) => '/api/v1/admin/banners/$bannerId/image';
  static String adminBannerUploadUrl(String bannerId) => '/api/v1/admin/banners/$bannerId/upload-url';
  static String adminBannerConfirmMedia(String bannerId) => '/api/v1/admin/banners/$bannerId/confirm-media';
  static String adminBannerToggle(String bannerId) => '/api/v1/admin/banners/$bannerId/toggle';

  // Technical Names
  static const String technicalNames = '/api/v1/technical-names';
  static const String sellerTechnicalNames = '/api/v1/seller/technical-names';
  static const String adminTechnicalNames = '/api/v1/admin/technical-names';
  static String adminTechnicalNameById(String id) =>
      '/api/v1/admin/technical-names/$id';
  static const String adminTechnicalNamesImport =
      '/api/v1/admin/technical-names/import';

  // Variant Labels
  static const String variantLabels = '/api/v1/variant-labels';
  static String variantLabelById(String id) => '/api/v1/variant-labels/$id';

  /// Admin Users (Sellers & Customers)
  static const String adminUsers = '/api/v1/admin/users';
  static const String adminCreateCustomer = '/api/v1/admin/users/customers';
  static const String adminCreateSeller = '/api/v1/admin/users/sellers';
  static const String adminSellerUploadLogo = '/api/v1/admin/users/sellers/upload-logo';
  static String adminSellerDashboard(String userId) => '/api/v1/admin/users/$userId/dashboard';
  static String adminUserBlock(String userId) => '/api/v1/admin/users/$userId/block';
  static String adminUserById(String userId) => '/api/v1/admin/users/$userId';
  static String adminUserDeletion(String userId) => '/api/v1/admin/users/$userId/deletion';
  static String adminUserPermanentDeletion(String userId) => '/api/v1/admin/users/$userId/permanent';
  static String adminSellerDocuments(String userId) => '/api/v1/admin/users/$userId/kyc-documents';
  static String adminSellerDocumentDownload(String userId, String documentType, int index) =>
      '/api/v1/admin/users/$userId/kyc-documents/$documentType/$index';

  /// Sales Agents & Enterprise Access Management (RBAC)
  static const String authMe = '/api/v1/auth/me';
  static const String adminSalesAgents = '/api/v1/admin/sales-agents';
  static String adminSalesAgentPermissions(String id) => '/api/v1/admin/sales-agents/$id/permissions';
  static String adminSalesAgentStatus(String id) => '/api/v1/admin/sales-agents/$id/status';
  static String adminSalesAgentById(String id) => '/api/v1/admin/sales-agents/$id';
  static const String adminAccessOverview = '/api/v1/admin/access/overview';
  static const String adminAccessPermissionsCatalog = '/api/v1/admin/access/permissions-catalog';
  static const String adminAccessRoles = '/api/v1/admin/access/roles';
  static String adminAccessRoleById(String id) => '/api/v1/admin/access/roles/$id';
  static String adminAccessRoleDuplicate(String id) => '/api/v1/admin/access/roles/$id/duplicate';
  static const String adminAccessStaff = '/api/v1/admin/access/staff';
  static String adminAccessStaffById(String id) => '/api/v1/admin/access/staff/$id';
  static String adminAccessStaffAccess(String id) => '/api/v1/admin/access/staff/$id/access';
  static String adminAccessStaffRevokeSessions(String id) => '/api/v1/admin/access/staff/$id/revoke-sessions';
  static const String adminAccessTempGrants = '/api/v1/admin/access/temp-grants';
  static String adminAccessTempGrantRevoke(String id) => '/api/v1/admin/access/temp-grants/$id/revoke';
  static const String adminAccessAuditLogs = '/api/v1/admin/access/audit-logs';

  /// Marketing Attribution & Intelligence
  static const String adminMarketingOverview = '/api/v1/admin/marketing/overview';
  static const String adminMarketingTrends = '/api/v1/admin/marketing/trends';
  static const String adminMarketingLiveVisitors = '/api/v1/admin/marketing/live-visitors';
  static const String adminMarketingChannels = '/api/v1/admin/marketing/channels';
  static const String adminMarketingCampaigns = '/api/v1/admin/marketing/campaigns';
  static const String adminMarketingLandingPages = '/api/v1/admin/marketing/landing-pages';
  static const String adminMarketingOrders = '/api/v1/admin/marketing/orders';
  static String adminMarketingOrderAttribution(String orderId) =>
      '/api/v1/admin/marketing/orders/$orderId/attribution';
  static String adminMarketingLeadAttribution(String leadType, String leadId) =>
      '/api/v1/admin/marketing/leads/$leadType/$leadId/attribution';
  static const String adminMarketingExportCsv = '/api/v1/admin/marketing/export.csv';
  static const String adminMarketingExportChannelsCsv = '/api/v1/admin/marketing/export/channels.csv';
  static const String adminMarketingExportCampaignsCsv = '/api/v1/admin/marketing/export/campaigns.csv';
  static const String adminMarketingRules = '/api/v1/admin/marketing/rules';
  static String adminMarketingRuleById(String id) => '/api/v1/admin/marketing/rules/$id';
  static const String adminMarketingDeliveries = '/api/v1/admin/marketing/deliveries';
  static String adminMarketingRetryDelivery(String id) =>
      '/api/v1/admin/marketing/deliveries/$id/retry';

  /// Locations (Indian States, Cities & PIN Code Lookup)
  static const String indiaStates = '/api/v1/locations/india/states';
  static String indiaCities(String state) =>
      '/api/v1/locations/india/cities?state=${Uri.encodeQueryComponent(state)}';
  static String pincodeLookup(String pincode) => '/api/v1/locations/pincode/$pincode';
}
