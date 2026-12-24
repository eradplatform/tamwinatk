import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/network/dio_client.dart';
import '../domain/product_entity.dart';

/// Fetches active catalog products from GET /products.
final productsProvider = FutureProvider.autoDispose<List<ProductEntity>>((ref) async {
  final dio = ref.watch(dioProvider);
  final response = await dio.get('/products', queryParameters: {'limit': '100'});
  final items = (response.data['items'] as List<dynamic>? ?? []);
  return items.map((e) => ProductEntity.fromJson(e as Map<String, dynamic>)).toList();
});

/// Fetches nested product categories from GET /products/categories.
final categoriesProvider = FutureProvider.autoDispose<List<CategoryEntity>>((ref) async {
  final dio = ref.watch(dioProvider);
  final response = await dio.get('/products/categories');
  final rows = (response.data as List<dynamic>? ?? []);
  return rows.map((e) => CategoryEntity.fromJson(e as Map<String, dynamic>)).toList();
});

/// Fetches grocery units of measure from GET /products/units.
final unitsProvider = FutureProvider.autoDispose<List<UnitEntity>>((ref) async {
  final dio = ref.watch(dioProvider);
  final response = await dio.get('/products/units');
  final rows = (response.data as List<dynamic>? ?? []);
  return rows.map((e) => UnitEntity.fromJson(e as Map<String, dynamic>)).toList();
});
