import '../../core/models/product.dart';
import '../../domain/repositories/product_repository.dart';
import '../datasources/product_local_datasource.dart';
import '../datasources/product_remote_datasource.dart';

class ProductRepositoryImpl implements ProductRepository {
  final ProductRemoteDataSource remoteDataSource;
  final ProductLocalDataSource? localDataSource;

  ProductRepositoryImpl({
    required this.remoteDataSource,
    this.localDataSource,
  });

  @override
  Future<ProductPageData> getProducts({
    int page = 0,
    int size = 20,
  }) async {
    final responseDto = await remoteDataSource.getProducts(
      page: page,
      size: size,
    );
    final data = responseDto.data!;
    // Asynchronously update local cache so next restarts load with 0ms delay
    localDataSource?.cachePage(page, size, data);
    return data;
  }

  @override
  Future<List<Product>> getAllProducts() async {
    try {
      final List<Product> all = [];
      int page = 0;
      const int pageSize = 500;
      int totalPages = 1;

      while (page < totalPages) {
        final pageData = await getProducts(page: page, size: pageSize);
        all.addAll(pageData.content);
        totalPages = pageData.totalPages;
        page++;
        if (pageData.content.isEmpty || page >= 10) break;
      }
      if (all.isNotEmpty) {
        try {
          await localDataSource?.cacheFullCatalog(all);
        } catch (_) {}
      }
      return all;
    } catch (_) {
      final cachedFull = await localDataSource?.getCachedFullCatalog();
      if (cachedFull != null && cachedFull.isNotEmpty) return cachedFull;
      final cached = await getCachedProducts(page: 0, size: 100) ??
          await getCachedProducts(page: 0, size: 20);
      return cached?.content ?? [];
    }
  }

  @override
  Future<List<Product>?> getCachedFullCatalog() async {
    return localDataSource?.getCachedFullCatalog();
  }

  @override
  Future<ProductPageData?> getCachedProducts({
    int page = 0,
    int size = 20,
  }) async {
    return localDataSource?.getCachedPage(page, size);
  }

  @override
  Future<void> updateLocalProduct(Product product) async {
    await localDataSource?.updateCachedProduct(product);
  }

  @override
  Future<Product> assignCollections({
    required String productId,
    required List<String> collectionIds,
    required List<String> subCollectionIds,
  }) async {
    final updatedProduct = await remoteDataSource.assignCollections(
      productId: productId,
      collectionIds: collectionIds,
      subCollectionIds: subCollectionIds,
    );
    await localDataSource?.updateCachedProduct(updatedProduct);
    return updatedProduct;
  }

  @override
  Future<int> bulkAssignCollections(List<Map<String, dynamic>> updates) async {
    return remoteDataSource.bulkAssignCollections(updates);
  }

  @override
  Future<Product> createProduct(Product product) async {
    final created = await remoteDataSource.createProduct(
      product.toAdminCreatePayload(),
    );
    await localDataSource?.updateCachedProduct(created);
    return created;
  }

  @override
  Future<Product> updateProduct(Product product) async {
    final updated = await remoteDataSource.updateProduct(
      product.id,
      product.toAdminUpdatePayload(),
    );
    await localDataSource?.updateCachedProduct(updated);
    return updated;
  }

  @override
  Future<Product> assignSeller({
    required String productId,
    required String sellerId,
  }) async {
    final updated = await remoteDataSource.updateProduct(productId, {'sellerId': sellerId});
    await localDataSource?.updateCachedProduct(updated);
    return updated;
  }

  @override
  Future<void> deleteProductPermanently(String productId) async {
    await remoteDataSource.deleteProductPermanently(productId);
    await localDataSource?.removeCachedProduct(productId);
  }

  @override
  Future<void> deleteMultipleProductsPermanently(List<String> productIds) async {
    await remoteDataSource.deleteMultipleProductsPermanently(productIds);
    for (final id in productIds) {
      await localDataSource?.removeCachedProduct(id);
    }
  }

  @override
  Future<Product> updateProductAvailability({
    required String productId,
    required bool isAvailable,
  }) async {
    final updated = await remoteDataSource.updateProductAvailability(productId, isAvailable);
    await localDataSource?.updateCachedProduct(updated);
    return updated;
  }

  @override
  Future<Product> updateProductStatus({
    required String productId,
    required String status,
  }) async {
    final updated = await remoteDataSource.updateProductStatus(productId, status);
    await localDataSource?.updateCachedProduct(updated);
    return updated;
  }

  @override
  Future<List<Product>> bulkUpdateProductStatus({
    required List<String> productIds,
    required String status,
  }) async {
    final updated = await remoteDataSource.bulkUpdateProductStatus(productIds, status);
    for (final p in updated) {
      await localDataSource?.updateCachedProduct(p);
    }
    return updated;
  }

  @override
  Future<Product> setDefaultVariant({
    required String productId,
    required String variantId,
    bool isDefault = true,
  }) async {
    final updated = await remoteDataSource.setDefaultVariant(
      productId: productId,
      variantId: variantId,
      isDefault: isDefault,
    );
    await localDataSource?.updateCachedProduct(updated);
    return updated;
  }

  @override
  Future<Product> uploadProductImages({
    required String productId,
    required List<List<int>> filesBytes,
    required List<String> fileNames,
  }) async {
    final updated = await remoteDataSource.uploadProductImages(productId, filesBytes, fileNames);
    await localDataSource?.updateCachedProduct(updated);
    return updated;
  }

  @override
  Future<Product> deleteProductImages({
    required String productId,
    required List<String> imageIds,
  }) async {
    final updated = await remoteDataSource.deleteProductImages(productId, imageIds);
    await localDataSource?.updateCachedProduct(updated);
    return updated;
  }
}
