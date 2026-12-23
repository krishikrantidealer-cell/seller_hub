import '../../core/models/product.dart';

abstract class ProductRepository {
  /// Fetch paginated products from {{baseUrl}}/api/v1/products?page=...&size=...
  Future<ProductPageData> getProducts({
    int page = 0,
    int size = 20,
  });

  /// Fetch all catalog products across pages (bounded by backend MAX_SIZE 100 per request)
  Future<List<Product>> getAllProducts();

  /// Retrieve locally cached full catalog across all pages (0ms) on startup / restart
  Future<List<Product>?> getCachedFullCatalog();

  /// Immediately retrieve locally cached products (0ms) on startup / restart
  Future<ProductPageData?> getCachedProducts({
    int page = 0,
    int size = 20,
  });

  /// Update cached product locally in persistent storage
  Future<void> updateLocalProduct(Product product);

  /// Assign storefront collections and sub-collections to a product
  Future<Product> assignCollections({
    required String productId,
    required List<String> collectionIds,
    required List<String> subCollectionIds,
  });

  /// Bulk assign/unassign storefront collections for multiple products in one request
  Future<int> bulkAssignCollections(List<Map<String, dynamic>> updates);

  /// Create / assign a product to a seller via POST /api/v1/admin/products
  Future<Product> createProduct(Product product);

  /// Update an existing product listing via PATCH /api/v1/admin/products/{productId}
  Future<Product> updateProduct(Product product);

  /// Assign a product to a seller, or move it to another one. Only the seller is sent, so newer
  /// changes to the rest of the product are never overwritten.
  Future<Product> assignSeller({
    required String productId,
    required String sellerId,
  });

  /// Permanently delete a product listing via unified DELETE /api/v1/admin/products/permanent
  Future<void> deleteProductPermanently(String productId);

  /// Permanently delete multiple product listings via unified DELETE /api/v1/admin/products/permanent
  Future<void> deleteMultipleProductsPermanently(List<String> productIds);

  /// Toggle product availability (in stock / out of stock) via PATCH /api/v1/admin/products/{productId}/availability
  Future<Product> updateProductAvailability({
    required String productId,
    required bool isAvailable,
  });

  /// Update product publication status (DRAFT, PUBLISHED, ARCHIVED, ACTIVE, INACTIVE) via PATCH /api/v1/admin/products/{productId}/status
  Future<Product> updateProductStatus({
    required String productId,
    required String status,
  });

  /// Bulk update product publication status via PATCH /api/v1/admin/products/status/bulk
  Future<List<Product>> bulkUpdateProductStatus({
    required List<String> productIds,
    required String status,
  });

  /// Set or unset a variant as the default for a product via PATCH /api/v1/admin/products/{productId}/variants/{variantId}/default
  Future<Product> setDefaultVariant({
    required String productId,
    required String variantId,
    bool isDefault = true,
  });

  /// Upload product images via POST /api/v1/admin/products/{productId}/images
  Future<Product> uploadProductImages({
    required String productId,
    required List<List<int>> filesBytes,
    required List<String> fileNames,
  });

  /// Delete product images via DELETE /api/v1/admin/products/{productId}/images
  Future<Product> deleteProductImages({
    required String productId,
    required List<String> imageIds,
  });
}
