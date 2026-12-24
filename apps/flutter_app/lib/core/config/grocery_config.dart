/// Independent environment-driven configuration for Universal Grocery ERP.
class GroceryConfig {
  GroceryConfig._();

  static const String apiBaseUrl = String.fromEnvironment(
    'GROCERY_API_BASE_URL',
    defaultValue: 'http://localhost:3100/api/v1',
  );
}
