# y4pido_app

Aplicación Flutter para clientes de Y4Pido. El seguimiento distingue la búsqueda
automática de repartidor (`CONFIRMED`) de una asignación ya aceptada (`ASSIGNED`)
y habilita la ubicación del repartidor únicamente cuando corresponde.

## Getting Started

This project is a starting point for a Flutter application.

A few resources to get you started if this is your first Flutter project:

- [Lab: Write your first Flutter app](https://docs.flutter.dev/get-started/codelab)
- [Cookbook: Useful Flutter samples](https://docs.flutter.dev/cookbook)

For help getting started with Flutter development, view the
[online documentation](https://docs.flutter.dev/), which offers tutorials,
samples, guidance on mobile development, and a full API reference.

## Environment Variables

API base URLs are defined in the root `.env` file:

```env
AUTH_BASE_URL=https://yapido-auth-svc.onrender.com/api/v1
PRODUCTS_BASE_URL=https://yapido-products-svc.onrender.com/api/v1
ORDERS_BASE_URL=https://yapido-orders-svc.onrender.com/api/v1
NOTIFY_BASE_URL=https://yapido-notify-svc.onrender.com/api/v1
SOCKET_PATH=/ws
```

Run the app loading those variables:

```bash
flutter run --dart-define-from-file=.env
```

Build the release APK with the same environment:

```bash
flutter build apk --release --dart-define-from-file=.env
```
