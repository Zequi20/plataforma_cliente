# y4pido_app

A new Flutter project.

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
AUTH_BASE_URL=http://localhost:3001/api/v1
PRODUCTS_BASE_URL=http://localhost:3004/api/v1
ORDERS_BASE_URL=http://localhost:3002/api/v1
NOTIFY_BASE_URL=http://localhost:3003/api/v1
```

Run the app loading those variables:

```bash
flutter run --dart-define-from-file=.env
```
