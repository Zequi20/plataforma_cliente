class AppEnv {
  const AppEnv._();

  static const String authBaseUrl = String.fromEnvironment(
    'AUTH_BASE_URL',
    defaultValue: 'http://localhost:3001/api/v1',
  );

  static const String productsBaseUrl = String.fromEnvironment(
    'PRODUCTS_BASE_URL',
    defaultValue: 'http://localhost:3004/api/v1',
  );

  static const String ordersBaseUrl = String.fromEnvironment(
    'ORDERS_BASE_URL',
    defaultValue: 'http://localhost:3002/api/v1',
  );

  static const String notifyBaseUrl = String.fromEnvironment(
    'NOTIFY_BASE_URL',
    defaultValue: 'http://localhost:3003/api/v1',
  );
}
