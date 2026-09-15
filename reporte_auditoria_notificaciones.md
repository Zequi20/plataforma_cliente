# Auditoría completa de notificaciones

**Fecha:** 2026-09-14  
**Alcance:** `Y4pido-api`, `y4pido_app` (Cliente), `y4pido_repartidor` (Repartidor) y `y4pido_comercio`.

## Resumen ejecutivo

La infraestructura de notificaciones existe y está conectada mediante Outbox + Redis Streams + `notify-svc` + BullMQ + Firebase Cloud Messaging, con Socket.IO para tiempo real.

No puede afirmarse que todos los escenarios estén cubiertos correctamente. Se identificaron fallos importantes:

- Los eventos de estado usan IDs de perfil de comercio/repartidor donde `notify-svc` espera IDs de usuario FCM.
- El Repartidor no registra el token FCM después de un login nuevo.
- El Repartidor no implementa navegación al pulsar notificaciones.
- El chat sólo existe en dirección Repartidor → Cliente.
- La deduplicación Socket/FCM no es estable para estados y asignaciones del Cliente.
- Hay rutas de pérdida de eventos ante fallos del outbox o del enqueue.

Esta auditoría fue estática. No se validó entrega real contra Firebase, Redis y PostgreSQL de producción.

## 1. Arquitectura actual

El flujo principal es:

```text
Operación de pedido
↓
orders-svc persiste estado/historial + OutboxEvent
↓
outbox-dispatcher publica en Redis Stream orders.events
↓
notify-svc/StreamConsumer
↓
deduplicación eventId + userId
↓
BullMQ push-send
↓
Firebase Cloud Messaging
```

En paralelo:

```text
notify-svc
↓
Socket.IO notifications.push
↓
Cliente conectado
↓
Centro de notificaciones / actualización de mensajes
```

Archivos principales:

- [orders-svc/order-service.ts](/home/epereira/Documentos/repos/Y4pido-api/apps/orders-svc/src/modules/orders/order-service.ts:1442)
- [orders-svc/outbox-dispatcher.ts](/home/epereira/Documentos/repos/Y4pido-api/apps/orders-svc/src/workers/outbox-dispatcher.ts:30)
- [notify-svc/stream-consumer.ts](/home/epereira/Documentos/repos/Y4pido-api/apps/notify-svc/src/workers/stream-consumer.ts:123)
- [notify-svc/template-builder.ts](/home/epereira/Documentos/repos/Y4pido-api/apps/notify-svc/src/modules/notifications/template-builder.ts:86)
- [notify-svc/push-queue.ts](/home/epereira/Documentos/repos/Y4pido-api/apps/notify-svc/src/modules/notifications/push-queue.ts:32)
- [notify-svc/notify-gateway.ts](/home/epereira/Documentos/repos/Y4pido-api/apps/notify-svc/src/ws/notify-gateway.ts:45)

### Servicios y receptores

- **Cliente:** FCM, Socket.IO de pedidos y Socket.IO de notificaciones.
- **Repartidor:** FCM y Socket.IO de pedidos/ofertas. No conecta al gateway `notifications.push`.
- **Comercio:** panel web con envío manual; no es un receptor móvil equivalente.
- **notify-svc:** microservicio específico para push, registro de dispositivos y bridge Socket.IO.

## 2. Tokens FCM

### Cliente

- Registra el token al iniciar o restaurar sesión.
- Escucha `onTokenRefresh`.
- Elimina el token durante logout.
- Usa `DeviceToken` con `fcmToken` único y múltiples dispositivos por usuario.
- Envía siempre `platform: 'android'`, incluso en iOS.

Archivos:

- [Cliente/notification_device_service.dart](/home/epereira/Documentos/repos/Y4pido_app/lib/features/notifications/data/notification_device_service.dart:42)
- [Cliente/auth_viewmodel.dart](/home/epereira/Documentos/repos/Y4pido_app/lib/features/auth/presentation/viewmodels/auth_viewmodel.dart:107)

### Repartidor

- Tiene registro, refresh y logout.
- La restauración de sesión utiliza `_applySession()` y registra el token.
- El login fresco actualiza directamente el estado y no llama a `registerForSession()`.

Archivo:

- [Repartidor/auth_viewmodel.dart](/home/epereira/Documentos/repos/y4pido_repartidor/lib/features/auth/presentation/viewmodels/auth_viewmodel.dart:124)

### Backend

`DeviceToken` almacena:

- `userId`
- `fcmToken`
- `platform`
- `lastSeenAt`

El registro usa `upsert` por token y los tokens marcados por Firebase como inválidos se eliminan.

## 3. Estados reales de pedidos

El contrato compartido define:

- `PLACED`
- `CONFIRMED`
- `ASSIGNED`
- `PICKED_UP`
- `DELIVERED`
- `CANCELED`

Flujo DELIVERY:

```text
PLACED → CONFIRMED → ASSIGNED → PICKED_UP → DELIVERED
```

Flujo PICKUP:

```text
PLACED → CONFIRMED → DELIVERED
```

Pedido libre (`CUSTOM`):

- Se crea como `CUSTOM`, `DELIVERY`, `PLACED`.
- Usa confirmación automática.
- Continúa con asignación, confirmación de precio, retiro y entrega.

Fuentes:

- [order-status-contract.json](/home/epereira/Documentos/repos/Y4pido-api/packages/shared/src/order-status-contract.json:2)
- [orders-svc/schema.prisma](/home/epereira/Documentos/repos/Y4pido-api/apps/orders-svc/prisma/schema.prisma:8)

## 4. Matriz de cobertura

`✅` correcto, `⚠️` parcial/riesgo, `❌` inexistente o no cubierto.

| Caso | Push | Socket | Foreground | Background | App cerrada | Navegación | Estado |
|---|---:|---:|---:|---:|---:|---:|---|
| Pedido normal creado | ⚠️ | ✅ | ✅ | ✅ | ✅ | ✅ Cliente | Destinatario comercio incorrecto |
| Normal `PLACED → CONFIRMED` manual | ⚠️ | ✅ | ✅ | ✅ | ✅ | ✅ Cliente | Destinatario comercio incorrecto |
| Normal `PLACED → CONFIRMED` automático | ❌ intencional | ✅ | ✅ vía socket | ❌ push | ❌ push | — | Sin aviso push |
| Normal asignado | ⚠️ | ✅ | ✅ | ✅ | ✅ | ✅ Cliente | Comercio incorrecto; courier correcto en assignment |
| Normal `ASSIGNED → PICKED_UP` | ⚠️ | ✅ | ✅ | ✅ | ✅ | ✅ Cliente | Courier/comercio pueden ser incorrectos |
| Normal `PICKED_UP → DELIVERED` | ⚠️ | ✅ | ✅ | ✅ | ✅ | ✅ Cliente | Courier/comercio pueden ser incorrectos |
| Normal cancelado | ⚠️ | ✅ | ✅ | ✅ | ✅ | ✅ Cliente | Destinatarios de perfil incorrectos |
| Pedido PICKUP creado/confirmado/retirado | ⚠️ | ✅ | ✅ | ✅ | ✅ | ✅ Cliente | Mismo problema de comercio |
| Pedido libre creado | ✅ Cliente | ✅ Cliente | ✅ | ✅ | ✅ | ✅ Cliente | Correcto para cliente |
| Pedido libre auto-confirmado | ❌ intencional | ✅ Cliente | ✅ vía socket | ❌ push | ❌ push | — | Sin push de confirmación |
| Pedido libre asignado | ✅ Cliente + courier | ✅ | ✅ | ✅ | ✅ | ✅ Cliente | Courier correcto; cliente correcto |
| Precio libre confirmado | ✅ Cliente | ✅ | ✅ | ✅ | ✅ | ✅ Cliente | Correcto |
| Pedido libre retirado/entregado/cancelado | ⚠️ | ✅ | ✅ | ✅ | ✅ | ✅ Cliente | Courier enviado con ID de perfil |
| Oferta de courier creada | ✅ Courier | ✅ Courier | ✅ | ✅ | ✅ | ❌ | No abre pedido |
| Oferta cerrada | ❌ | ✅ Courier | ✅ | ❌ | ❌ | — | Sólo sincronización |
| Cambio de hora estimada | ✅ Cliente | ✅ Cliente | ✅ | ✅ | ✅ | ✅ Cliente | Correcto |
| Items actualizados | ❌ | ✅ | ✅ | ❌ | ❌ | — | Sin push |
| Pedido eliminado | ❌ | ✅ | ✅ | ❌ | ❌ | — | Sin push |
| Courier → Cliente, mensaje operativo | ✅ Cliente | ✅ Cliente | ✅ | ✅ | ✅ | ✅ Cliente | Correcto, unidireccional |
| Cliente → Courier | ❌ | ❌ | ❌ | ❌ | ❌ | ❌ | Funcionalidad inexistente |

## 5. Pedidos normales

Los eventos generados por `orders-svc` incluyen:

- `orders.order.created`
- `orders.order.assigned`
- `orders.order.offer_created`
- `orders.order.offer_closed`
- `orders.order.status_changed`
- `orders.order.estimated_delivery_updated`
- `orders.order.price_confirmed`
- `orders.order.items_updated`
- `orders.order.deleted`

`notify-svc` crea notificaciones push para creación, asignación, cambio de estado, cambio de hora estimada y confirmación de precio. Los eventos de items actualizados y eliminación sólo usan Socket.IO.

La confirmación automática `PLACED → CONFIRMED` se excluye explícitamente de push para evitar ruido, aunque sí actualiza la UI por socket.

## 6. Pedidos libres / “Pedir de cualquier lugar”

El tipo técnico es `OrderType.CUSTOM`, con `merchantId: null`, `customRequest` y `priceStatus: PENDING`.

La creación notifica al Cliente. La confirmación automática no genera push. La asignación incluye `courierUserId`, por lo que el push de asignación al Repartidor sí puede dirigirse correctamente. Las transiciones posteriores vuelven a usar `courierId` de perfil, generando el problema de destinatario descrito más adelante.

La confirmación del precio genera un push específico al Cliente con `orderId`, `total` y `currency`.

## 7. Chat Cliente ↔ Repartidor

La implementación actual es únicamente:

```text
Repartidor → Cliente
```

El endpoint de mensajes valida que el remitente sea el repartidor asignado y que el pedido esté en estado activo. Luego:

```text
mensaje persistido en OrderOperationalMessage
↓
orders.order.operational_message_created
↓
notify-svc
↓
push + notifications.push al Cliente
```

Archivos:

- [orders route](/home/epereira/Documentos/repos/Y4pido-api/apps/orders-svc/src/routes/orders.ts:1127)
- [order-service.ts](/home/epereira/Documentos/repos/Y4pido-api/apps/orders-svc/src/modules/orders/order-service.ts:933)
- [template-builder.ts](/home/epereira/Documentos/repos/Y4pido-api/apps/notify-svc/src/modules/notifications/template-builder.ts:112)

El Cliente invalida el historial de mensajes cuando recibe FCM o Socket.IO. Las notificaciones incluyen `orderId` y `messageId`, y al pulsarlas abren `OrderTrackingPage`.

No existe endpoint, modelo, servicio o UI para:

```text
Cliente → Repartidor
```

Además, el Repartidor no tiene navegación desde una notificación al pedido asociado.

## 8. Foreground, background y terminated

### Cliente

Foreground:

- Escucha `FirebaseMessaging.onMessage`.
- Agrega la notificación al centro.
- Muestra `AppToast`.
- Invalida el historial de mensajes operativos.

Background/terminated:

- Registra `firebaseMessagingBackgroundHandler`.
- FCM con `notification` puede ser mostrado por el sistema.
- Mensajes data-only usan notificación local.
- `getInitialMessage()` y `onMessageOpenedApp` están implementados.
- La navegación abre el pedido mediante `orderId`.

Archivos:

- [Cliente/main.dart](/home/epereira/Documentos/repos/Y4pido_app/lib/main.dart:9)
- [notification_presentation_service.dart](/home/epereira/Documentos/repos/Y4pido_app/lib/features/notifications/data/notification_presentation_service.dart:16)
- [remote_notification_interaction_source.dart](/home/epereira/Documentos/repos/Y4pido_app/lib/features/notifications/data/remote_notification_interaction_source.dart:25)
- [notification_navigation.dart](/home/epereira/Documentos/repos/Y4pido_app/lib/features/notifications/presentation/navigation/notification_navigation.dart:11)

Observación: `NotificationPresentationService.initialize()` no se llama explícitamente al iniciar la app; normalmente se inicializa desde el handler background o al consultar una interacción local.

### Repartidor

Foreground:

- Convierte FCM en notificación de centro y toast.
- No ofrece acción para abrir el pedido.

Background/terminated:

- No registra handler background.
- No procesa `onMessageOpenedApp`.
- No procesa `getInitialMessage`.
- `AppNotification` no conserva `orderId`.

## 9. Payload FCM

El formato actual es equivalente a:

```json
{
  "notification": {
    "title": "...",
    "body": "..."
  },
  "data": {
    "template": "...",
    "source": "...",
    "orderId": "...",
    "status": "...",
    "fulfillmentType": "..."
  }
}
```

Según el evento también se envían:

- `messageId`, `messageType`, `createdAt`
- `offerId`, `expiresAt`
- `total`, `currency`
- fechas de entrega estimada
- token de recuperación para reset de contraseña

El payload contiene suficiente información para Cliente en pedidos y mensajes operativos, pero no una identidad estable común para deduplicar todos los eventos.

No se usan tipos explícitos `ORDER_STATUS`, `FREE_ORDER_STATUS` y `CHAT_MESSAGE`; se utiliza `template/source`.

## 10. Problemas encontrados

### P0/P1 — Destinatarios push incorrectos

**Flujo:** pedidos normales y pedidos libres después de asignación.

`Order.merchantId` y `Order.courierId` son IDs de perfil. `notify-svc` busca tokens por `DeviceToken.userId`.

`ORDER_ASSIGNED` incluye `courierUserId`, pero `ORDER_STATUS_CHANGED` sólo incluye `courierId`. `merchantId` se utiliza directamente como `userId` en creación, asignación y estados.

**Impacto:**

- Cliente: normalmente correcto.
- Courier en asignación: correcto cuando se usa `courierUserId`.
- Courier en cambios posteriores: potencialmente incorrecto.
- Comercio: potencialmente incorrecto en creación, asignación y estados.

**Recomendación:** transportar `merchantUserId` y `courierUserId`, o resolver perfiles contra usuarios antes de consultar tokens.

### P1 — Token no registrado después del login fresco del Repartidor

El login del Repartidor no utiliza el camino que llama a `registerForSession()`. Una instalación nueva puede quedar sin token FCM registrado hasta restaurar la sesión.

### P1/P2 — Sin navegación de notificaciones en Repartidor

El Repartidor no procesa pulsaciones FCM/locales ni conserva el `orderId` en la entidad de notificación. Las ofertas y asignaciones pueden mostrarse sin abrir el pedido correspondiente.

### P1 — Chat unidireccional

No existe Cliente → Repartidor. La funcionalidad actual es mensajería operativa Courier → Cliente, no un chat bidireccional.

### P1 — Pérdida potencial después de `ensureDedup`

`StreamConsumer` registra la deduplicación antes de `pushQueue.enqueue()`. Si el enqueue falla, el reintento puede encontrar el registro de deduplicación y omitir definitivamente la notificación.

### P1 — Outbox FAILED sin reintento automático

Si falla `redis.xadd`, el outbox pasa a `FAILED`. El dispatcher siguiente sólo selecciona `PENDING`, por lo que un fallo transitorio puede dejar el evento sin publicar.

### P2 — Duplicados Socket/FCM en Cliente

Los eventos Socket.IO no incluyen `event.id`. Para estados y asignaciones, Socket y FCM generan IDs distintos, por lo que el mismo evento puede aparecer dos veces en el centro.

Los mensajes operativos sí tienen una identidad estable:

```text
operational_message:{orderId}:{messageId}
```

### P2 — Permiso manual demasiado amplio

El rol `MERCHANT` tiene `notifications:send` y puede enviar contenido arbitrario a IDs de usuarios. `/notify/test` no valida relación con comercio, pedido o destinatario.

### P2 — Plataforma FCM siempre Android

Cliente y Repartidor reportan `platform: 'android'` también en dispositivos iOS.

### P2 — Inicialización Firebase no protegida

`Firebase.initializeApp()` no tiene fallback. Una configuración inválida puede impedir el arranque de la app, aunque el resto del negocio no dependa de FCM.

## 11. Lenguaje mostrado al usuario

Las plantillas conocidas convierten estados técnicos a textos naturales. Los resolvers de Cliente y Repartidor también evitan mostrar valores como `PICKED_UP`, `IN_TRANSIT` o `CANCELED` directamente.

Archivos:

- [order-status-copy.ts](/home/epereira/Documentos/repos/Y4pido-api/apps/notify-svc/src/modules/notifications/order-status-copy.ts:35)
- [Cliente notification_copy_resolver.dart](/home/epereira/Documentos/repos/Y4pido_app/lib/features/notifications/data/notification_copy_resolver.dart:18)
- [Repartidor notification_copy_resolver.dart](/home/epereira/Documentos/repos/y4pido_repartidor/lib/features/notifications/data/notification_copy_resolver.dart:20)

Riesgo residual: el envío manual de Comercio permite escribir enums, códigos o IDs sin una validación semántica.

## 12. Manejo de errores

Correcto:

- Firebase clasifica tokens inválidos y los elimina.
- Fallos transitorios se reintentan hasta cinco veces mediante BullMQ.
- El push es asíncrono y no bloquea la transacción de negocio.
- `NotificationLog` registra resultados y errores.

Riesgos:

- Outbox `FAILED` sin recovery automático.
- No se observa `XAUTOCLAIM` para mensajes pendientes de Redis Streams.
- Un consumidor caído puede dejar entradas pendientes.
- En modo local `PUSH_PROVIDER=noop`, los logs pueden indicar `SENT` aunque no haya entrega Firebase.

En Render, producción define `PUSH_PROVIDER=firebase` en [render.yaml](/home/epereira/Documentos/repos/Y4pido-api/render.yaml:283).

## 13. Seguridad

Correcto:

- Socket.IO autentica el JWT.
- El gateway valida acceso a rooms de pedidos.
- Sólo el courier asignado puede enviar mensajes operativos.
- El historial de mensajes sólo se entrega al cliente propietario.
- Los tokens FCM no se devuelven al cliente.

Problema:

- El endpoint manual de notificaciones no impone relación entre remitente, pedido y destinatario.
- Un usuario con `notifications:send` puede indicar destinatarios arbitrarios.

## 14. Notificaciones duplicadas

El backend emite Socket.IO después de encolar el push. En Cliente:

- Socket actualiza el centro de notificaciones.
- FCM foreground actualiza el centro y muestra toast.
- No existe una identidad común para estados/asignaciones.

Esto puede producir duplicados en el centro, aunque el mensaje operativo sí se deduplica por `orderId + messageId`.

En Repartidor, las asignaciones y ofertas usan IDs estables basados en pedido/oferta, por lo que la deduplicación local es mejor; aun así, no existe navegación al tocar la notificación.

## 15. Verificación ejecutada

### Cliente

```text
flutter analyze
No issues found
```

### Backend notify-svc

```text
pnpm --filter @apipedidos/notify-svc test
```

Resultado:

- 8 archivos de tests pasaron.
- 31 tests pasaron.
- 3 suites de integración no completaron porque `pnpm prisma migrate deploy` falló en el entorno.
- El fallo de setup produjo además un error secundario `closeServer is not a function`.

No se validó entrega real contra Firebase, Redis y PostgreSQL de producción.

## 16. Recomendaciones

1. Corregir la conversión perfil → usuario para `merchantId` y `courierId`.
2. Hacer que el login del Repartidor registre el token igual que la restauración.
3. Implementar navegación de notificaciones en Repartidor con `orderId`.
4. Propagar `event.id` por Socket.IO y rediseñar la deduplicación alrededor de una identidad estable.
5. Evitar registrar deduplicación antes de confirmar el enqueue.
6. Añadir reintentos/recovery para outbox `FAILED` y entradas pendientes de Redis Streams.
7. Decidir explícitamente si el producto requiere chat Cliente ↔ Repartidor.
8. Restringir el envío manual por rol, comercio, pedido y destinatarios autorizados.
9. Enviar la plataforma real (`android`/`ios`) al registrar el token.
10. Añadir pruebas end-to-end con Redis, migraciones y un proveedor FCM simulado.

## Conclusión

La cobertura es **parcial**.

El flujo Repartidor → Cliente para mensajes operativos está razonablemente conectado, pero:

- los cambios de estado no garantizan destinatario correcto para comercio y courier;
- el Repartidor tiene huecos en registro y navegación;
- el chat Cliente → Repartidor no está implementado;
- existen riesgos de duplicación y pérdida ante fallos de infraestructura.

Por lo tanto, no debe declararse que todos los escenarios de notificación están cubiertos.
