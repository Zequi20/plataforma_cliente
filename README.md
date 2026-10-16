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
NOTIFY_SOCKET_PATH=/ws
```

Optional variables (each feature stays hidden while its value is empty):

```env
# OAuth client ID of type "Web" (the backend's GOOGLE_CLIENT_IDS audience).
GOOGLE_SERVER_CLIENT_ID=
# OAuth client ID of type "iOS". Also add its reversed ID as a URL scheme
# (CFBundleURLTypes) in ios/Runner/Info.plist before enabling it.
GOOGLE_IOS_CLIENT_ID=
# Public URL of the privacy policy, linked from Cuenta and Crear cuenta.
PRIVACY_POLICY_URL=
```

"Continuar con Google" on Android needs an Android OAuth client for the
final `applicationId` with the SHA-1 of every signing key: debug, upload and
Play App Signing. Without the Play App Signing SHA-1, sign-in works in
development and fails only in the build downloaded from Play.

Run the app loading those variables:

```bash
flutter run --dart-define-from-file=.env
```

Build the release APK with the same environment (local testing only):

```bash
flutter build apk --release --dart-define-from-file=.env
```

## Publishing to Google Play

Play only accepts App Bundles signed with the upload key. Create the keystore
once, keep it and its passwords backed up outside the repository (updates must
be signed with the same key), and point `android/key.properties` at it:

```bash
cp android/key.properties.example android/key.properties   # then fill it in
flutter build appbundle --release --dart-define-from-file=.env
```

Without `android/key.properties`, `flutter build appbundle` stops with an error
instead of producing a bundle signed with the debug key. Raise `version` in
`pubspec.yaml` (the number after `+` is the `versionCode`) before every upload.

`PRIVACY_POLICY_URL` must point to the policy served by auth-svc
(`<auth host>/legal/privacidad`); the same URL goes in Play Console, together
with `<auth host>/legal/eliminar-cuenta` as the account deletion URL.

## Mensajería operativa compartida

Los contratos de `OperationalMessage` y `OperationalMessagePage` viven en
`lib/features/orders/domain/entities/operational_message.dart`. El repositorio de pedidos expone
`listOperationalMessages` y `sendOperationalMessage`; la implementación API usa
`GET/POST /orders/{orderId}/messages` y traduce los errores RFC 9457 a
`OperationalMessageException` con estados (`validation`, `forbidden`, `orderStateConflict`, red,
servidor, etc.).

El estado de pantalla se consume mediante
`operationalMessagesViewModelProvider(orderId)`. Expone carga, historial vacío, error, paginación,
envío en curso/exitoso/fallido y marcado local como leído. Los componentes reutilizables están en
`lib/features/orders/presentation/widgets/`: `OperationalMessageCard`,
`OperationalMessageSelector`, `OperationalMessageCharacterCounter` y
`OperationalMessageStatusIndicator`.

El seguimiento del cliente integra `OperationalMessageHistoryCard`, con
historial cronológico paginado, estado vacío/error, indicador de no leídos y
vista de solo lectura. Las notificaciones push con plantilla
`order.operational_message.customer` conservan el pedido y mensaje asociados,
actualizan el historial abierto y permiten navegar directamente al seguimiento.

Para entrega en tiempo real, la app cliente abre además un Socket.IO autenticado
contra `NOTIFY_BASE_URL` (se elimina `/api/v1` para la conexión), usando
`NOTIFY_SOCKET_PATH`. El backend valida el Bearer durante el handshake y vincula
el socket a la sala privada del usuario. El evento `notifications.push` se
transforma al mismo modelo que FCM para evitar duplicados; si la app está en
segundo plano o cerrada, FCM entrega la notificación y su pulsación abre el
pedido correspondiente.
