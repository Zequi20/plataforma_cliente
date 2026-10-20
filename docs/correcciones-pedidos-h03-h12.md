# Pedidos H03–H12 y F01–F05 en y4pido_app

Implementación sobre `079e34f`, consumiendo el contrato publicado en `Y4pido-api/docs/correcciones-h03-h13-f01-f05.md` (H01/H02 en `correcciones-h01-h02.md`). Fuentes: auditoría `y4pido_repartidor/docs/auditoria-flujo-pedidos-2026-10-19.md` y sus reproducciones. Nada está confirmado en Git.

## Resumen

| Hallazgo | Qué cambió en la app | Pruebas |
| --- | --- | --- |
| H03 · intento estable | Un intento por compra: clave + cuerpo exactos, guardados de forma privada por cuenta antes de enviar y reutilizados tras timeout, respuesta perdida, doble toque, cierre de pantalla, reinicio o renovación del token. Conciliación por replay o por pedidos activos. | `order_submission_service_test`, `checkout_purchase_commitment_test` (H03), `audit_order_flow_corrections_test` |
| H04 · importe aceptado | Sin envío fijo de G. 7.000. Subtotal, envío, total y moneda salen de `POST /orders/quote`; el pedido envía `acceptedAmounts` y el `unitPrice` cotizado. Si la cotización cambia antes del POST, se muestra y se pide confirmar de nuevo. | `checkout_purchase_commitment_test` (H04), `order_api_contract_test` |
| H05 · modalidades | Mismo contrato que la API (`DELIVERY`, `PICKUP`/`local`, `BOTH`; valor desconocido no habilita nada) aplicado a **todos** los ítems; se prefiere `fulfillment` de products-svc. | `checkout_purchase_commitment_test` (H05), `audit_order_flow_corrections_test`, regresión de modalidades |
| H06 · comercio cerrado | El 409 `MERCHANT_CLOSED` (en cotización o creación) conserva carrito y selección y lo explica; no se crea nada. | `checkout_purchase_commitment_test` (H06) |
| H07 · precios históricos | Las líneas se muestran por `lineId` sin agrupar por producto. La ampliación cotiza los ítems nuevos, muestra total actual + agregado = nuevo total y envía ese total aceptado. | `order_addition_and_payment_test` |
| H08/H09 · pago | Efectivo o transferencia en catálogo y pedido libre; efectivo declarado opcional; vuelto estimado solo con total cotizado; `paymentStatus` de la API en confirmación y seguimiento; resolución de `CASH_AMOUNT_PENDING` con `PATCH /orders/{id}/payment`. Transferencia = método elegido, nunca "pagado". | `checkout_purchase_commitment_test` (H08/H09), `order_addition_and_payment_test` |
| H10 · contacto y referencia | Teléfono del pedido (precargado del perfil, sin sobrescribir lo que el cliente escribe) y referencia de entrega; se muestran en confirmación y seguimiento. | `checkout_purchase_commitment_test` (H10), `order_addition_and_payment_test` |
| H11 · listas | Historial con todos los activos (todas las páginas de `scope=active`) y el historial paginado con `nextCursor` y "Cargar pedidos anteriores"; sin duplicados; se reinicia al cambiar de cuenta. | `orders_history_viewmodel_test`, `order_api_contract_test` |
| H12 · moneda | `CurrencyFormatter.format(importe, moneda)`: solo PYG usa `₲`; otra moneda (pedidos históricos) conserva su código. `CURRENCY_NOT_SUPPORTED` se trata como ítem no disponible. | `audit_order_flow_corrections_test` |

## H03: comportamiento de conciliación

`OrderSubmissionService` (`lib/features/orders/application/`) es la única vía para crear pedidos.

1. **Antes de enviar** se guarda el intento (`OrderCreationAttempt`: clave UUID, cuenta, tipo, cuerpo exacto, fecha) en almacenamiento seguro, bajo una entrada por cuenta. No guarda tokens: renovar el token conserva el intento.
2. **Resultado definitivo** (2xx, o 4xx del manejador: importes, comercio, modalidad, moneda, validación): el intento se cierra. La API libera la clave en esos 4xx, así que no queda nada creado.
3. **Resultado incierto** (sin respuesta, timeout, 5xx, 409 "Duplicate idempotency key", 409 "Idempotency conflict", 401/403/429): el intento queda abierto. La pantalla muestra "Tienes un pedido sin confirmar" y bloquea otra compra.
4. **Verificar pedido** reenvía el mismo cuerpo con la misma clave. Si la API responde con el pedido (`x-idempotent-replay: true`), se informa el número y no se crea otro.
5. **Otro carrito** mientras hay un intento abierto: se rechaza localmente (`OrderSubmissionBlocked`) hasta resolverlo.
6. **Ventana de 24 h** (con 10 min de margen): después ya no se reenvía automáticamente. "Revisar mis pedidos" lista los pedidos activos creados alrededor del intento (mismo comercio o pedido libre) y el cliente descarta el intento si comprobó que no existe.
7. **Otra cuenta** en el mismo dispositivo no lee, muestra ni reenvía el intento. Si el almacenamiento seguro no responde (3 s) o no existe, el intento vive en memoria hasta cerrar la app.

Un doble toque se une al envío en curso; el botón también queda deshabilitado mientras envía.

## Contrato consumido

`POST /orders/quote`, `POST /orders` con `acceptedAmounts`, `items[].unitPrice`, `addressReference`, `contactPhone`, `paymentMethod`, `cashAmount`; `POST /orders/custom/quote`; `POST /orders/custom` con pago; `PATCH /orders/{id}/items` con `acceptedAmounts.total` y pago; `PATCH /orders/{id}/payment`; `GET /orders?roleScope=customer&scope=active|history&cursor=`. Campos leídos: `subtotal`, `deliveryFee`, `paymentStatus`, `changeDue`, `contactPhone`, `addressReference`, `items[].lineId`, `items[].type`, `nextCursor`, `hasMore`, y los `code` de problema (`ORDER_AMOUNTS_CHANGED` con `quote`/`preview`, `MERCHANT_CLOSED`, `MERCHANT_NOT_FOUND`, `FULFILLMENT_TYPE_NOT_ALLOWED`, `FULFILLMENT_TYPES_INCOMPATIBLE`, `PRODUCT_FULFILLMENT_MODE_INVALID`, `CURRENCY_NOT_SUPPORTED`, `CASH_AMOUNT_TOO_LOW`, `PAYMENT_NOT_UPDATABLE`).

## Discrepancias de contrato para la API

1. **409 de idempotencia sin `code`.** "Duplicate idempotency key" (en curso) e "Idempotency conflict" (otro cuerpo) solo se distinguen por `title`. Pedido: `code: IDEMPOTENCY_IN_PROGRESS` / `IDEMPOTENCY_KEY_REUSED`.
2. **Sin cotización para ampliaciones.** La app calcula `total actual + subtotal cotizado` con importes del servidor y la API confirma o devuelve `preview`; un `POST /orders/{id}/items/quote` haría la vista previa autoritativa sin un intento fallido.
3. **Comercio cerrado al ampliar (D10).** `POST /orders/quote` exige comercio abierto; `PATCH /orders/{id}/items` no. La app usa la cotización, así que hoy no deja ampliar con el comercio cerrado aunque la API lo permitiría.
4. **Pedido libre sin `addressReference`.** `POST /orders/custom` no tiene ese campo; la referencia sigue viajando en `notes`.
5. **Conciliación después de 24 h.** No existe consulta por clave o identificador de intento; la app compara pedidos activos por fecha y comercio, que es una aproximación.

## F01–F05 en la app

| Tema | Implementado | Pendiente (decisión de negocio, sin simular) |
| --- | --- | --- |
| F01 servicios | Modalidad por ítem con el contrato de la API; duración y "con cita" solo informativos; los textos ya no dicen "reserva" ("Agregar servicio", "Servicio • …"). | Tipo de prestación (traslado, visita, en local), elección de cita, capacidad (D6). |
| F02 preparación | Estados y etiquetas existentes. | "Listo para retirar" separado y su aviso (D4). |
| F03 espera/incidencias | Cancelación del cliente solo en `PLACED` (existente). | Vencimiento sin repartidor, cancelación posterior, incidencias (D5). |
| F04 pedido libre | Estimación del envío **antes** de crear; el vuelto no se calcula hasta el precio final; aviso de que compra y precio final se confirman después. | Aprobar/rechazar la propuesta con desglose (D3); la API aún no ofrece esos endpoints. |
| F05 stock | No se promete reserva: la API informa `stockReservation: NONE`. | Stock, cupos y parcialidad (D7). |

Además: activar `ORDERS_REQUIRE_ACCEPTED_AMOUNTS=true` en la API cuando esta versión esté publicada (D8); ampliaciones del comercio sin aceptación del cliente (D9).

## Verificación

| Suite | Antes (`079e34f`) | Después | Evidencia |
| --- | --- | --- | --- |
| `flutter test` completo | 201 aprobadas, 6 fallidas | **248 aprobadas**, 8 omitidas (contrato en vivo sin variables), 2 fallidas | [antes](evidencias-pedidos-h03-h12/suite-antes.txt), [después](evidencias-pedidos-h03-h12/suite-despues.txt) |
| Sondas de la auditoría (cliente) | 3/3 reproducen los defectos | sustituidas por expectativas corregidas, 5/5 | [base](evidencias-pedidos-h03-h12/sondas-auditoria-base-079e34f.txt) |
| Contrato en vivo (API real local) | — | **8/8** | [ensayo](evidencias-pedidos-h03-h12/contrato-en-vivo.txt) |

- De los 6 fallos previos se corrigieron 4: los dos recorridos de regresión ("servicio solo a domicilio…" y "pedido libre…") tocaban elementos tapados por la barra inferior; se llevan al área visible con `ensureVisible` antes del toque, sin esperas fijas. Las dos pruebas de historial/ampliación de `widget_test.dart` buscaban un botón que la UI ya no muestra (ahora pestaña "Pedidos") y abrían un pedido entregado, que muestra el comprobante en vez del seguimiento.
- Siguen fallando **2 pruebas previas de la pantalla de inicio** ("Closed commerces are hidden…", "Home commerce filters…"): el listado de comercios quedó fuera del área inicial y la acción de búsqueda está comentada en la UI. No tocan pedidos y no se modificaron.
- `dart format` y `flutter analyze` sin avisos en los archivos tocados. Dos archivos ajenos ya estaban sin formatear en la base y se dejaron como estaban.

**Ensayo en vivo** (`test/live/orders_api_live_contract_test.dart`, se omite si falta `LIVE_ORDERS_BASE_URL` y solo acepta loopback): auth-svc, products-svc y orders-svc del checkout de la API, ejecutados en local con PostgreSQL 18.4 y Redis 7.2.5 de prueba y datos ficticios. Verificó cotización G. 20.000 + 10.000 = 30.000, replay real con la misma clave, rechazo del total G. 27.000, comercio cerrado en delivery y pickup, servicio `local` solo retiro, ampliación con cambio real de precio (líneas `3×5.000` y `1×8.000`, total G. 33.000), efectivo insuficiente y actualización a transferencia, cursor de activos y pedido libre (estimación previa, USD rechazado, vuelto desconocido). Es distinto de las pruebas con dobles, que cubren la UI.

**Límites:** no se probó en dispositivo ni contra servicios desplegados; el almacenamiento seguro se probó con su simulación de pruebas y con el almacén en memoria; no se reprodujo en vivo un 409 "en curso" (cubierto con dobles); la app de repartidores no se modificó.
