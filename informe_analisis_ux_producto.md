# Informe de análisis: UX, Google Play y producto

**App:** Múltiples el Ponce (`y4pido_app`) · **Versión analizada:** `1.0.0+1` (commit `9c1e160`) · **Fecha:** 16/10/2026 · **Revisión:** 3 (la 1 fue sobre `ae07022` el 14/10/2026; la 2, sobre `9c1e160`; la 3 agrega los requisitos de Google Play de las dos apps y el backend, sección 4)

Este análisis se hizo leyendo el código fuente de la app cliente en Flutter, sin ejecutarla en un dispositivo. Cuando algo depende del backend o de la configuración real (por ejemplo, si el envío cuesta siempre lo mismo), está marcado como supuesto.

**Estados usados en este informe:** **Resuelto** (ya está en el código) · **Parcial** (avanzó pero falta algo) · **Pendiente** (sin cambios).

---

## 0. Qué cambió desde la revisión anterior

El commit `9c1e160` resolvió buena parte de los hallazgos de acceso, cuenta y navegación:

| Cambio | Hallazgo que cubre | Estado |
|---|---|---|
| Pantalla **Crear cuenta** (nombre opcional, correo, contraseña) y **Continuar con Google** | No se podía crear cuenta desde la app | **Parcial**: falta recuperar la contraseña y explorar sin cuenta |
| Paso **Completa tu perfil** (nombre y teléfono, se puede omitir) después del alta con Google; edición desde Cuenta | No había perfil; saludo armado con el correo | **Resuelto** |
| El login ya no exige 8 caracteres; errores en línea (banner) en lugar de diálogo; botón mostrar/ocultar contraseña | Validación de contraseña y errores en el login | **Resuelto** |
| Barra inferior siempre visible | En pantallas < 700 dp se perdía el acceso a Pedidos | **Resuelto** |
| Pestaña **Cuenta** en lugar de Notificaciones; "Cerrar sesión" movido ahí, con confirmación | Logout expuesto en la AppBar; Notificaciones duplicada | **Resuelto** |
| Saludo con el nombre del perfil, o "¡Hola!" si no hay | "Hola Ventas", "Hola Zequi20" | **Resuelto** |
| **Eliminar mi cuenta** dentro de la app (`DELETE /auth/me`), con consecuencias explicadas | Requisito de Play | **Parcial**: falta la URL web y la opción para repartidor y comercio |
| Enlace a **Política de privacidad** en Cuenta y en Crear cuenta | Requisito de Play | **Parcial**: solo aparece si `PRIVACY_POLICY_URL` está configurada, y hoy no lo está en `.env` |
| **Cancelar pedido** mientras el comercio no lo aceptó, con confirmación y reintento ante conflicto de versión | No se podía cancelar | **Resuelto** |
| Teléfono precargado desde el perfil en Pedido libre, con opción de guardarlo | Teléfono escrito a mano cada vez | **Resuelto** (solo en Pedido libre; el checkout de catálogo sigue sin pedirlo) |
| En el historial, los pedidos cancelados ya no muestran la barra de progreso | Cancelados se veían como "Empaquetado" | **Parcial**: "En preparación" sigue apareciendo como "En camino" |

**Sin cambios:** firma de release, `applicationId`, carrito, checkout (dirección, pago, envío), servicios con cita, contacto con el repartidor, paneles de repartidor y comercio, notificaciones, nombres y tono, analytics y Crashlytics.

---

## 1. Resumen ejecutivo

La base técnica es buena: arquitectura por features, tiempo real con Socket.IO y FCM, idempotencia en la creación de pedidos, revalidación de disponibilidad antes de confirmar, estados de carga, vacío y error en casi todas las pantallas, y un sistema de diseño unificado. Con el último commit, el acceso y la gestión de la cuenta quedaron al nivel esperable para una app de consumo, y los flujos nuevos vienen con tests.

Los problemas que siguen abiertos son de **checkout, confianza y publicación**:

1. **El release se sigue firmando con la clave de debug y el `applicationId` tiene una errata** (`com.app.pepdidos`). Ahora es más urgente: el inicio de sesión con Google depende de registrar el SHA-1 del `applicationId` definitivo.
2. **El carrito se pierde** al salir de la pantalla del comercio, sin aviso.
3. **La dirección de entrega solo puede ser la ubicación GPS actual**, y al comercio le llega como coordenadas. No se puede pedir para otro lugar ni elegir en el mapa, aunque esa función ya existe en "Pedido libre".
4. **No hay método de pago** ni forma de indicar con cuánto se paga (vuelto).
5. **El checkout de catálogo no pide ni usa el teléfono**, aunque ahora el perfil lo guarda.
6. **Los servicios "con cita" se reservan sin fecha ni hora.**
7. **No se puede recuperar la contraseña.** Ahora que se pueden crear cuentas con correo, este hueco va a afectar a más gente.
8. **La política de privacidad está implementada pero oculta** mientras no se configure su URL.

### Prioridades

| # | Problema | Impacto | Esfuerzo | Estado | Sección |
|---|---|---|---|---|---|
| 1 | Firma de release con clave debug / `applicationId` con errata | Bloquea la publicación y Google Sign-In en producción | Bajo | **Resuelto en el código** (falta crear el keystore; el ID se mantiene) | 4.1 |
| 2 | Política de privacidad oculta y eliminación de cuenta sin URL web | Requisito de Play | Bajo | **Resuelto en el código** (falta desplegar y configurar `LEGAL_*`) | 4.2 |
| 3 | Sin recuperación de contraseña ni exploración sin cuenta | Usuarios bloqueados, menor conversión | Medio | **Parcial** | 2.1 |
| 4 | Carrito volátil sin confirmación al salir | Pedidos abandonados | Bajo/Medio | **Pendiente** | 2.3 |
| 5 | Dirección solo por GPS, enviada como coordenadas; teléfono no se pide en el checkout | Errores de entrega, imposible pedir para otro lugar | Medio | **Pendiente** | 2.4 |
| 6 | Sin método de pago ni "pago con…" | Fricción y problemas en la entrega | Medio | **Pendiente** | 2.4 |
| 7 | Historial muestra "En camino" cuando está "En preparación" | Confusión, consultas al soporte | Bajo | **Parcial** | 2.7 |
| 8 | Paneles de repartidor y comercio vacíos | Eran inalcanzables; se reemplazaron por una pantalla de derivación | Bajo | **Resuelto** | 4.3 |
| 9 | Costo del envío fijo en el cliente; costo del "Pedido libre" desconocido hasta enviarlo | Desconfianza | Medio | **Pendiente** | 2.4, 2.5 |
| 10 | Sin contacto con el repartidor ni el comercio | Entregas fallidas | Bajo (ya está `url_launcher`) | **Pendiente** | 2.6 |
| — | Sin registro / barra inferior oculta / logout expuesto / sin cancelación | — | — | **Resuelto** | 0 |

---

## 2. Flujos: qué mejorar y dónde hay ambigüedad

### 2.1 Acceso (login y registro)

**Estado actual** ([login_page.dart](lib/features/auth/presentation/pages/login_page.dart), [register_page.dart](lib/features/auth/presentation/pages/register_page.dart), [profile_form_page.dart](lib/features/auth/presentation/pages/profile_form_page.dart)):
- **Login:** botón "Continuar con Google" (si está configurado) y "Entrar con email", que despliega el formulario. Errores en un banner en línea, botón para mostrar la contraseña y enlace a "Crear cuenta".
- **Registro mínimo:** nombre (opcional), correo y contraseña de al menos 8 caracteres.
- **Después del alta con Google:** paso "Completa tu perfil" (nombre y teléfono), que se puede omitir.

**Resuelto:** registro, login con Google, validación de contraseña solo en el alta, errores en línea, mostrar contraseña, perfil con nombre y teléfono.

**Pendiente**
- **No hay "¿Olvidaste tu contraseña?".** El backend ya tiene `POST /auth/password/reset/*`, y el repositorio incluso trata esas rutas como públicas, pero no hay pantalla. Con el registro por correo habilitado, es el siguiente punto de bloqueo.
- **No se puede explorar sin cuenta.** El usuario tiene que registrarse antes de ver un solo comercio.
- **El botón de Google hoy no aparece:** depende de `GOOGLE_SERVER_CLIENT_ID`, que no está en `.env`. Además, en Android necesita un cliente OAuth con el SHA-1 de cada clave de firma (debug, upload y Play App Signing) del `applicationId` **definitivo** (ver 4.1). Si se configura con `com.app.pepdidos` y después se cambia, hay que rehacerlo.
- **El hero del login sigue duplicado:** "Tu producto favorito en minutos" ([login_page.dart:387](lib/features/auth/presentation/pages/login_page.dart#L387)) compite con "Bienvenido a El Ponce" ([L106](lib/features/auth/presentation/pages/login_page.dart#L106)), y en lugar del logo se usa un ícono genérico.
- **Crear cuenta no muestra un texto de consentimiento.** Falta algo como "Al crear tu cuenta aceptás los Términos y la Política de privacidad". Hoy el enlace a la política solo aparece si está configurado y no se presenta como condición.
- Detalle menor: con Google disponible, quien entra con correo necesita un toque extra ("Entrar con email"). Es un patrón aceptado; se puede recordar el último método usado.

**Recomendaciones**
- Pantalla **"Recuperar contraseña"** desde el login, con el endpoint existente.
- **Explorar sin cuenta** y pedir el login recién al tocar "Continuar" en el carrito.
- Configurar Google **después** de fijar el `applicationId` y la firma de release.
- Un solo mensaje y el logo en el login. Texto de consentimiento bajo el botón "Crear cuenta".
- A mediano plazo, login por OTP o WhatsApp, que en Paraguay suele funcionar mejor que correo y contraseña.

### 2.2 Inicio, navegación y cuenta

**Estado actual** ([home_page.dart](lib/features/catalog/presentation/pages/home_page.dart), [account_page.dart](lib/features/auth/presentation/pages/account_page.dart)): saludo con el nombre, buscador, tarjeta "Pedir de cualquier lugar", categorías y comercios. La barra inferior tiene **Inicio · Explorar · Pedidos · Cuenta** y las notificaciones quedaron en la campana. Cuenta muestra nombre, correo, teléfono, política de privacidad, cerrar sesión (con confirmación) y eliminar cuenta.

**Resuelto:** barra inferior siempre visible, logout en Cuenta con confirmación, saludo con el nombre del perfil, Notificaciones ya no aparece duplicada.

**Pendiente**
- **"Explorar" e "Inicio + buscador" llevan a la misma pantalla** ([explore_page.dart](lib/features/catalog/presentation/pages/explore_page.dart) es un *wrapper* de `HomeSearchPage`). El usuario no entiende en qué se diferencian. La pestaña podría llamarse "Buscar" y la barra de Inicio llevar a ella.
- **Los comercios cerrados no se pueden tocar** y no dicen cuándo abren.
- La lista de comercios no tiene orden ni filtro visible (abiertos primero, más rápidos, mejor valorados).
- No hay **banner de pedido en curso** en Inicio.
- **A Cuenta le falta contenido:** versión de la app, ayuda o contacto con soporte, términos y condiciones, y preferencias de notificaciones. Cuando existan, también "Mis direcciones" y "Métodos de pago".

**Recomendaciones**
- Renombrar "Explorar" a **"Buscar"** y unificar el punto de entrada.
- Ordenar con los **abiertos primero**. En los cerrados, mostrar "Abre a las 18:00" y dejar ver el catálogo en modo lectura (o permitir programar el pedido).
- **Banner persistente "Tu pedido está en camino · Ver"** arriba del Inicio mientras haya un pedido activo.
- Completar Cuenta con "Ayuda", "Términos", "Notificaciones" y la versión al pie.

### 2.3 Comercio y carrito

**Estado: Pendiente (sin cambios).**

**Estado actual** ([commerce_page.dart](lib/features/catalog/presentation/pages/commerce_page.dart)): cabecera del comercio, buscador interno, filtro Todos/Productos/Servicios, tarjetas con botón "Agregar al carrito" o un stepper, y una barra inferior con el total y "Ver resumen del pedido".

**Problemas**
- **El carrito se guarda en el estado local de la pantalla.** Si el usuario vuelve atrás, mira un pedido o se le cierra la app, pierde el carrito sin aviso. No hay ningún `PopScope` en el proyecto.
- **Tocar un producto abre un `AlertDialog` técnico** ([commerce_page.dart:782](lib/features/catalog/presentation/pages/commerce_page.dart#L782)) con campos como "Tipo", "Estado" y **"Moneda"** ([L1055](lib/features/catalog/presentation/pages/commerce_page.dart#L1055)). El diálogo tampoco permite agregar el producto.
- **Desde la búsqueda global, tocar un producto abre el comercio pero no lleva a ese producto.**
- En servicios, el botón "Reserva agregada" es un `FilledButton` que **quita la reserva al tocarlo**.
- La barra inferior dice "Ver resumen del pedido", pero lleva a una pantalla con formulario de dirección, modalidad y notas.
- No hay notas por producto ni variantes u opciones (tamaño, sabor).

**Recomendaciones**
- Llevar el carrito a un **provider global persistido** (uno por comercio). Si el usuario sale con ítems, conservarlo y mostrar "Carrito (3)" en Inicio, o al menos preguntar antes de vaciarlo.
- Reemplazar el diálogo por un **bottom sheet de producto**: foto, descripción, precio, cantidad, nota opcional y "Agregar · Gs. 25.000".
- Desde la búsqueda, abrir directamente ese bottom sheet.
- En servicios, usar "Agregado ✓" más un botón secundario "Quitar".
- Renombrar el botón a **"Continuar"**.

### 2.4 Checkout

**Estado: Pendiente (sin cambios en el archivo).**

**Estado actual** ([checkout_page.dart](lib/features/orders/presentation/pages/checkout_page.dart)): datos del comercio, verificación de disponibilidad, ítems, modalidad (delivery o retiro), dirección (solo con "Usar mi ubicación actual"), notas, total y "Finalizar compra".

**Problemas**
- **La dirección solo puede ser el GPS actual.** El campo muestra "Ubicación actual seleccionada" ([L224](lib/features/orders/presentation/pages/checkout_page.dart#L224)) y al backend llega `"GPS -25.286700, -57.647000"` ([L297](lib/features/orders/presentation/pages/checkout_page.dart#L297)). Esto tiene tres consecuencias:
  - No se puede pedir para un lugar donde no estés parado en ese momento.
  - Si el GPS tiene poca precisión, el punto queda mal y no se puede corregir.
  - El comercio y el repartidor reciben coordenadas sin calle, número ni referencia.
  - El selector en mapa ([location_selection_page.dart](lib/features/orders/presentation/pages/location_selection_page.dart)) y el geocoding ya existen en "Pedido libre".
- **El checkout no usa el teléfono del perfil.** Pedido libre lo precarga y ofrece guardarlo; el pedido de catálogo ni lo pide. El texto del perfil promete "el repartidor puede llamarte si lo necesita", pero en el flujo principal ese dato no viaja con el pedido (salvo que el backend lo tome del perfil: a confirmar).
- **El permiso de ubicación se pide apenas se abre el checkout** ([L118](lib/features/orders/presentation/pages/checkout_page.dart#L118)), sin explicar para qué.
- **El costo de envío está fijo en el cliente** (`_deliveryFee = 7000`, dos veces en el archivo). Supuesto a confirmar contra el backend.
- **No hay método de pago** ni "pago con Gs. 100.000".
- **No se puede cambiar la cantidad en el resumen.**
- **Servicios "Con cita" sin fecha ni hora.**
- El título de la AppBar es "Resumen del pedido", pero la pantalla es un checkout completo.

**Recomendaciones**
- **Dirección:** reutilizar `LocationSelectionPage` y el geocoding. Ofrecer direcciones guardadas, "Usar mi ubicación" con ajuste del pin y búsqueda por texto. Agregar "Referencia" y "Piso/Depto". Enviar la dirección legible y, aparte, las coordenadas.
- **Teléfono:** reutilizar el mismo patrón de Pedido libre (precargado desde el perfil y "Guardar en mi perfil").
- **Permiso de ubicación en contexto:** pedirlo recién cuando el usuario toca "Usar mi ubicación".
- **Costo de envío desde el backend**, mostrado antes de confirmar.
- **Método de pago:** "Efectivo (¿con cuánto pagás?)" y "Transferencia" como mínimo.
- Stepper de cantidad en el resumen y selector de fecha y franja horaria para servicios con cita.
- Botón final con el monto: **"Confirmar pedido · Gs. 57.000"**.

### 2.5 Pedido libre ("Pedir de cualquier lugar")

**Estado actual** ([custom_delivery_page.dart](lib/features/orders/presentation/pages/custom_delivery_page.dart)): formulario guiado en cinco pasos (Retiro → Entrega → Qué retirar → Datos → Revisión), con búsqueda de dirección, mapa y "Usar mi ubicación". Sigue siendo el flujo mejor diseñado.

**Resuelto:** el teléfono se precarga desde el perfil y, si se escribe uno nuevo, se ofrece "Guardar este teléfono en mi perfil".

**Pendiente**
- **La misma función tiene tres nombres:** "Pedir de cualquier lugar" en Inicio, "Pedido libre" en la AppBar y el historial, y "Solicitar envío" en el botón final.
- **Queda un solo texto en voseo:** "Indicá origen y destino" ([home_page.dart:444](lib/features/catalog/presentation/pages/home_page.dart#L444)). Todas las pantallas nuevas (registro, perfil, cuenta, eliminación) están en tuteo, así que la app ya eligió el tuteo de hecho. Si se mantiene, alcanza con cambiar ese texto. Si se prefiere el voseo, hay que reescribir todo.
- **El costo se conoce recién después de enviar el pedido.**
- **Terminar este flujo lleva directo al seguimiento**, mientras que el pedido de catálogo pasa por una pantalla de confirmación.
- El ícono de la tarjeta es una puerta ([L424](lib/features/catalog/presentation/pages/home_page.dart#L424)) y el gradiente usa colores fijos ([L408](lib/features/catalog/presentation/pages/home_page.dart#L408)), fuera del sistema de diseño y sin modo oscuro.

**Recomendaciones**
- Un solo nombre (**"Mandados"** o **"Envíos"**) en todos lados.
- Mostrar el costo estimado antes de confirmar.
- Unificar el final de ambos flujos.

### 2.6 Seguimiento del pedido

**Estado actual** ([order_tracking_page.dart](lib/features/orders/presentation/pages/order_tracking_page.dart)): estado, línea de tiempo, datos del pedido, "Buscando repartidor", mapa del repartidor, mensajes del repartidor (solo lectura), "Agregar más ítems de este comercio" y, mientras el comercio no lo aceptó, **"Cancelar pedido"**.

**Resuelto:** cancelación. Tiene confirmación ("¿Cancelar el pedido? El comercio todavía no lo aceptó."), el botón aparece solo cuando corresponde (`PLACED`), reintenta una vez ante conflicto de versión y explica el motivo si ya no se puede cancelar.

**Pendiente**
- **No hay forma de contactar a nadie.** No se puede llamar ni escribir por WhatsApp al repartidor o al comercio, y los mensajes del repartidor son de solo lectura ([operational_message_history_card.dart:42](lib/features/orders/presentation/widgets/operational_message_history_card.dart#L42)). Ahora `url_launcher` ya está en las dependencias, así que "Llamar" y "WhatsApp" cuestan muy poco.
- **No se ve quién es el repartidor** (nombre, foto, vehículo).
- **Al pasar a entregado se abre sola la pantalla "Confirmación"** ([L182](lib/features/orders/presentation/pages/order_tracking_page.dart#L182)).
- La AppBar muestra "Pedido #<id>". Si el id es largo, no aporta nada.

**Recomendaciones**
- Botones **"Llamar"** y **"WhatsApp"** al repartidor y al comercio.
- **Respuestas rápidas del cliente** con `OperationalMessageSelector` y `sendOperationalMessage`, que ya existen (ver 6).
- **Cancelación:** avisar antes cuánto tiempo hay para cancelar ("Podés cancelar hasta que el comercio lo acepte") y preguntar el motivo con opciones rápidas. El motivo es información valiosa para producto.
- Tarjeta del repartidor; estado final y calificación en la misma pantalla al entregarse.

### 2.7 Historial de pedidos

**Estado actual** ([order_history_page.dart](lib/features/orders/presentation/pages/order_history_page.dart)): lista con buscador, chips, fecha y total, barra de progreso de tres pasos y "Pedir de nuevo".

**Resuelto:** los pedidos cancelados ya no muestran la barra; queda solo el chip de estado.

**Pendiente**
- **La barra sigue contradiciendo el estado real** en los demás casos. Usa sus propias etiquetas ("Empaquetado → En camino → Entregado", [L595](lib/features/orders/presentation/pages/order_history_page.dart#L595)) y considera `PREPARING` como **"En camino"** ([L582](lib/features/orders/presentation/pages/order_history_page.dart#L582)). Un pedido de **retiro en local** también muestra "En camino" y "Entregado".
- No se separan los pedidos **en curso** de los anteriores.
- En los pedidos libres, el botón dice "Pedido libre", que no es una acción.

**Recomendaciones**
- Usar `OrderStatusPresenter` como **única fuente de verdad** para la barra, igual que se hizo con los cancelados.
- Agrupar en **"En curso"** y **"Anteriores"**.
- En pedidos libres, "Repetir envío" u ocultar el botón.

### 2.8 Notificaciones y feedback

- **Resuelto:** ya no hay una pestaña de Notificaciones que casi siempre aparecía vacía. Quedó la campana.
- **Pendiente:** el centro de notificaciones sigue **solo en memoria** ([notification_center_viewmodel.dart](lib/features/notifications/presentation/viewmodels/notification_center_viewmodel.dart)): al cerrar la app, la lista de la campana se vacía.
- **Pendiente:** el permiso de notificaciones se sigue pidiendo **justo después del login** ([notification_device_service.dart:122](lib/features/notifications/data/notification_device_service.dart#L122)). Con el registro nuevo, el usuario recién creado ve en seguida el paso de perfil y luego el diálogo del sistema. Conviene pedirlo después del primer pedido.
- **Pendiente:** la encuesta de experiencia sigue disparándose por cantidad de sesiones ([experience_feedback_prompt_policy.dart](lib/features/experience_feedback/domain/experience_feedback_prompt_policy.dart)). Es mejor dispararla después de una entrega exitosa y derivar las puntuaciones de 4 y 5 a la reseña en Play.

---

## 3. Leyes de UX: dónde se falla y cómo corregirlo

| Ley / principio | Estado | Dónde se incumple hoy | Cómo corregirlo |
|---|---|---|---|
| **Ley de Jakob** (los usuarios esperan que funcione como las apps que ya usan) | **Parcial** | Ya están el registro, el login con Google y la cancelación. Faltan dirección con mapa, carrito persistente, bottom sheet de producto, método de pago y contacto con el repartidor. | Adoptar los patrones del mercado en el checkout y el seguimiento. |
| **Ley de Hick** (más opciones, más tiempo para decidir) | **Parcial** | Resuelto: Notificaciones duplicada. Queda: Explorar duplica el buscador; el filtro de entrega tiene seis opciones. | Una sola entrada a la búsqueda; filtro "Rápido (≤20 min)" / "Todos". |
| **Ley de Fitts** (los objetivos frecuentes deben ser grandes y estar cerca) | **Resuelto** | Logout fuera de la AppBar y Pedidos siempre visible. | — |
| **Ley de Tesler** (la complejidad no desaparece, alguien la absorbe) | **Pendiente** | El usuario absorbe la complejidad de la dirección (tiene que estar en el lugar) y del precio (Pedido libre). | Mapa con pin ajustable, direcciones guardadas, costo calculado antes de confirmar. |
| **Efecto pico-final** (se recuerda el mejor momento y el final) | **Pendiente** | El final es una pantalla que se abre sola con un título genérico. | "¡Llegó tu pedido!", calificación con un toque y "Pedir de nuevo". |
| **Efecto Zeigarnik** (lo incompleto se recuerda y motiva) | **Pendiente** | El carrito abandonado se borra; no hay banner de pedido en curso. | Banner de carrito y de pedido activo en Inicio. |
| **Ley de Postel** (sé flexible con lo que aceptás) | **Resuelto en buena parte** | El login ya no exige 8 caracteres y el teléfono acepta varios formatos y se normaliza. Queda la dirección, que no acepta texto libre en el checkout. | Texto libre más geocoding en el checkout. |
| **Consistencia y estándares** (Nielsen #4) | **Pendiente** | Tres nombres para Pedido libre; un texto en voseo; estados distintos en historial y detalle; dos finales de compra distintos. | Glosario único (5.3) y una sola fuente de verdad para los estados. |
| **Prevención de errores** (Nielsen #5) | **Parcial** | Resuelto: confirmación en logout, cancelación y eliminación de cuenta. Queda: salir del comercio borra el carrito; "Reserva agregada" deshace la reserva al tocarla. | Conservar el carrito o confirmar antes de vaciarlo; botones cuya etiqueta describa lo que hacen. |
| **Visibilidad del estado del sistema** (Nielsen #1) | **Pendiente** | Si el backend está en un plan con *cold start* (Render, Railway), la primera carga puede tardar entre 30 y 60 s con solo un spinner. Supuesto. | Skeletons, mensaje pasados los 5 s y un hosting sin *cold start* para producción. |
| **Reconocer antes que recordar** (Nielsen #6) | **Parcial** | Resuelto: teléfono guardado en el perfil (lo usa Pedido libre). Queda: direcciones, comercios favoritos o recientes, y el teléfono en el checkout. | Direcciones guardadas, "Tus comercios" y "Volver a pedir" en Inicio. |
| **Accesibilidad** (WCAG / Material) | **Parcial** | Resuelto: la barra inferior ya no desaparece al agrandar la pantalla. Queda: poco uso de `Semantics`, alturas fijas en textos y contraste del texto blanco sobre el gradiente. | Probar con fuente al 200 % y TalkBack; verificar contraste 4.5:1. |

---

## 4. Google Play: qué se revisa y en qué estado está el sistema

> **Revisión 3 (16/10/2026):** esta sección cubre las dos apps y el backend. Los cambios de esta revisión están en la app cliente, en `y4pido_repartidor` y en `Y4pido-api`, sin commitear.

### 4.1 Bloqueantes técnicos

| Punto | Estado | Detalle |
|---|---|---|
| **Firma de release** | **Resuelto en el código** | Ambas apps leen la clave de subida de `android/key.properties` (ver `android/key.properties.example`). Sin ese archivo, `flutter build appbundle` se detiene con un error en lugar de generar un bundle firmado con debug. Verificado: sin el archivo falla; con un keystore de prueba genera un AAB firmado con esa clave. **Falta crear el keystore real** (paso manual, 4.6). |
| **`applicationId`** | **Decidido** | Se mantiene `com.app.pepdidos` en la app cliente y `com.y4pido.repartidor` en la del repartidor. |
| **Formato** | **Resuelto** | Los README de ambas apps documentan `flutter build appbundle` y el aumento de `versionCode` antes de cada envío. |
| **Target API** | **Resuelto** | targetSdk 36 (Flutter 3.41.9) en ambas apps. |
| **Ícono de notificación** | **Resuelto** | `ic_stat_notification` monocromático (glifo `delivery_dining` de Material Icons, licencia Apache 2.0) en las cinco densidades de ambas apps, usado por FCM y por las notificaciones locales. Verificado dentro del AAB. |
| **Permisos** | **Sin acciones** | Ninguna app pide ubicación en segundo plano ni el ID de publicidad, así que no hacen falta declaraciones especiales. |
| **Ícono adaptativo** | **Pendiente (recomendado)** | No es un requisito de Play, pero sin `mipmap-anydpi-v26` el ícono puede verse recortado en Android 8+. |
| **Nombre de la app** | **Pendiente (recomendado)** | "Múltiples el Ponce" / "El Ponce" en la app cliente, "El Ponce driver" en la del repartidor. |

### 4.2 Políticas y declaraciones

| Requisito | Estado | Detalle |
|---|---|---|
| **Política de privacidad** | **Resuelto en el código** | auth-svc sirve `GET /legal/privacidad`, que cubre las dos apps: datos recopilados, finalidad, terceros (Firebase, Google Sign-In, OpenStreetMap, geocodificación del sistema, nube), conservación, eliminación, seguridad, derechos y menores. Las dos apps ya tienen `PRIVACY_POLICY_URL` en `.env` apuntando ahí. La página responde 503 hasta configurar `LEGAL_BRAND_NAME`, `LEGAL_ENTITY_NAME` y `LEGAL_CONTACT_EMAIL`. **Hoy la URL da 404 porque el backend nuevo no está desplegado.** |
| **Eliminación de cuenta en la app** | **Resuelto** | Cliente: inmediata desde Cuenta. Repartidor: la pantalla explica que la baja la hace operaciones y abre el formulario web, porque el backend no deja que un repartidor se elimine solo. |
| **URL web de eliminación** | **Resuelto en el código** | `GET/POST /legal/eliminar-cuenta`: explica qué se borra y qué se conserva y guarda la solicitud (con límite de envíos y campo trampa contra bots). Un admin la resuelve con `PATCH /api/v1/account-deletion-requests/{id}`; `COMPLETED` borra la cuenta de cualquier rol. Antes, el borrado del admin (`DELETE /users/:id`) solo desactivaba la cuenta sin borrar datos. |
| **Borrado real de los datos asociados** | **Resuelto en el código** | Al eliminar una cuenta, `auth.user.deleted` hace que: notify-svc borre tokens, valoraciones e historial de notificaciones; orders-svc borre dirección, referencia, coordenadas, teléfono, notas, detalle del pedido libre y mensajes de los pedidos terminados, y anonimice los que estaban en curso cuando terminan. Se conservan productos, montos y fechas para contabilidad, y la política lo declara. |
| **Formulario de seguridad de los datos** | **Pendiente (Play Console)** | Respuestas sugeridas en 4.5. |
| **Clasificación de contenido** | **Pendiente (Play Console)** | Cuestionario IARC en cada app. Si se venden alcohol o tabaco, declararlo. |
| **Acceso para revisores** | **Pendiente (Play Console)** | App cliente: el revisor puede registrarse, pero conviene dar credenciales. App del repartidor: **obligatorio** dar una cuenta de repartidor de prueba, porque no hay registro. |
| **Prueba cerrada** | **Pendiente (Play Console)** | Si la cuenta de desarrollador es personal y nueva: 12 testers durante 14 días por app antes de producción. |

### 4.3 Calidad y funcionalidad mínima

- **Paneles vacíos de comercio y repartidor en la app cliente: resuelto.** Corrección al informe anterior: nunca fueron alcanzables, porque el login ya rechaza las cuentas que no son de cliente con un mensaje de derivación. Igual se eliminaron y `AuthGate` muestra una pantalla de derivación ("Esta app es para clientes") como resguardo.
- **"Oferta del día" placeholder:** sigue en el código, pero es inalcanzable. Conviene eliminarla.
- **Crashlytics:** no es un requisito, pero sin él no se ven los crashes y ANR que Play usa para bajar la visibilidad.

### 4.4 Ficha de la tienda (ASO)

- **Título** (máx. 30 caracteres): por ejemplo "El Ponce: Delivery y Mandados".
- **Descripción corta** (80 caracteres): por ejemplo "Pedí a comercios de tu barrio y seguí al repartidor en vivo."
- **Capturas:** seguimiento en mapa, mandados, repetir pedido y, ahora, "Continuar con Google" como señal de alta rápida.
- **Gráfico destacado** de 1024×500.
- **Categoría:** "Comida y bebida" o "Compras".

### 4.5 Formulario de seguridad de los datos: respuestas sugeridas

Preguntas generales, iguales en las dos apps: **se recopilan datos**, **se cifran en tránsito** (HTTPS) y **el usuario puede pedir que se eliminen** (URL: `<host de auth>/legal/eliminar-cuenta`). Ninguna app usa los datos para publicidad ni analítica.

| Tipo de dato (Play Console) | App cliente | App del repartidor | Finalidad |
|---|---|---|---|
| Correo electrónico | Obligatorio | Obligatorio | Gestión de la cuenta |
| Nombre | Opcional | Opcional | Funcionalidad, gestión de la cuenta |
| Número de teléfono | Opcional | Opcional | Funcionalidad (coordinar la entrega) |
| ID de usuario (cuenta de Google) | Opcional, solo si se habilita Google | — | Gestión de la cuenta |
| Ubicación precisa | Sí | Sí | Funcionalidad (dirección de entrega / seguimiento) |
| Historial de compras | Sí | — | Funcionalidad |
| Otros mensajes en la app | — | Sí (mensajes al cliente) | Funcionalidad |
| Otro contenido generado por el usuario | Opcional (valoraciones) | Opcional (valoraciones) | Mejora de la app |
| ID de dispositivo u otros ID | Sí (token de FCM) | Sí (token de FCM) | Funcionalidad (notificaciones) |

**Sobre "compartir":** la dirección del cliente va al comercio y al repartidor, y la ubicación del repartidor la ve el cliente. Play no exige declarar como "compartidos" los datos que se transfieren por una acción del propio usuario (hacer el pedido), ni los que van a proveedores que procesan por cuenta de la empresa (Firebase, la nube). Si hay dudas, declararlos como compartidos para funcionalidad de la app es la opción conservadora.

### 4.6 Pasos manuales que faltan

**Backend**
1. Desplegar `Y4pido-api` y correr las migraciones nuevas en auth-svc (`20261017120000_add_account_deletion_requests`) y orders-svc (`20261017130000_add_customer_data_erasure`).
2. Configurar en auth-svc `LEGAL_BRAND_NAME`, `LEGAL_ENTITY_NAME` (razón social que responde por los datos) y `LEGAL_CONTACT_EMAIL`. Ya están declaradas en `render.yaml`; en Railway hay que cargarlas a mano.
3. Abrir `<host de auth>/legal/privacidad` y `/legal/eliminar-cuenta` y revisar el texto. **Conviene que lo revise un abogado**: está escrito a partir de lo que hace el código, pero no es asesoramiento legal.
4. Definir quién atiende las solicitudes de baja: hoy se resuelven por API (`GET/PATCH /api/v1/account-deletion-requests`) y el dashboard no tiene pantalla para eso.

**Apps**
5. Crear un keystore de subida por app (`keytool`, ver `android/key.properties.example`), guardarlo fuera del repo con sus contraseñas y completar `android/key.properties`. Activar Play App Signing al subir el primer bundle.
6. Si se quiere Google Sign-In: cliente OAuth Android con el SHA-1 de la clave de subida y el de Play App Signing, y cargar `GOOGLE_SERVER_CLIENT_ID`.
7. `flutter build appbundle --release --dart-define-from-file=.env` en cada app.

**Play Console (por app)**
8. URL de la política de privacidad y URL de eliminación de cuenta.
9. Formulario de seguridad de los datos (4.5), clasificación de contenido, público objetivo (no infantil) y "sin anuncios".
10. Acceso a la app: credenciales de prueba (obligatorias en la del repartidor).
11. Ficha: ícono de 512×512, gráfico de 1024×500, capturas.
12. Prueba cerrada si aplica (12 testers, 14 días).

---

## 5. Producto: cómo hacerla más vendible

### 5.1 Propuesta de valor

**Estado: Pendiente.** La app sigue comunicando tres mensajes distintos ("Tu producto favorito en minutos", "Entregas rápidas, seguimiento en vivo y compras sencillas" y "Pide fácil, rápido y con tracking en vivo"), y ninguno dice **por qué usar El Ponce en lugar de PedidosYa o Bolt Food.**

Hay dos diferenciadores reales:

1. **Mandados de cualquier lugar.**
2. **Comercios del barrio y servicios**, no solo comida.

**Recomendación:** construir el mensaje sobre eso, por ejemplo *"Todo lo que necesitás en [ciudad], hasta tu puerta. Pedí a comercios locales o mandanos a buscar lo que sea."*, y usarlo en el login, la ficha de Play y el Inicio.

### 5.2 Palancas de conversión y retención

| Palanca | Por qué vende | Esfuerzo | Estado |
|---|---|---|---|
| **Registro rápido / Google** | Menos fricción en el alta. | — | **Resuelto** (falta configurar el client ID) |
| **Explorar sin cuenta** | El usuario ve el valor antes del registro. | Medio | **Pendiente** |
| **Precio transparente antes de confirmar** | Elimina la principal razón de abandono en delivery. | Medio | **Pendiente** |
| **Carrito persistente y "Volver a pedir" en Inicio** | Las compras recurrentes son el núcleo del negocio local. | Bajo | **Pendiente** |
| **Valoraciones de comercios** | `rating` ya viene del backend y no se muestra. | Bajo | **Pendiente** |
| **Promociones reales** | La infraestructura de `PromoBanner` y `PromoData` existe y no se usa. | Medio (backend) | **Pendiente** |
| **Cupones / primer pedido sin costo de envío** | Incentivo de adquisición, ahora que hay registro en la app. | Medio | **Pendiente** |
| **Referidos** | Crecimiento orgánico. Requiere el registro, que ya existe. | Medio/Alto | **Pendiente** |
| **Notificaciones de marketing segmentadas** | Reactivación. Requiere opt-in y un interruptor en Cuenta. | Medio | **Pendiente** |
| **Reseñas en Play con la In-App Review API** | Más estrellas y mejor ranking. | Bajo | **Pendiente** |
| **Programar pedidos / comercios cerrados** | Convierte el "Cerrado" en una venta futura. | Medio | **Pendiente** |

### 5.3 Marca y tono

- **Nombre:** "Múltiples el Ponce" (launcher), "El Ponce" (UI) e "y4pido" (código y backend). Definir uno solo para el público.
- **Tono:** la app quedó prácticamente en **tuteo**. Queda un solo texto en voseo ("Indicá origen y destino"). Si se decide pasar a voseo por cercanía local, conviene hacerlo de una vez para toda la app.
- **Glosario sugerido:**

| Concepto | Usar | Evitar |
|---|---|---|
| Pedido desde cualquier lugar | **Mandado** / **Envío** | Pedido libre, Pedir de cualquier lugar, Solicitar envío |
| Pasar a pagar | **Continuar** → **Confirmar pedido** | Ver resumen del pedido, Finalizar compra |
| Lista de compra | **Carrito** | Ítems seleccionados, reservas activas |
| Elemento del catálogo | **Producto** / **Servicio** | Ítem |
| Pestaña de búsqueda | **Buscar** | Explorar (si hace lo mismo que el buscador) |

- **Logo:** sigue sin aparecer en el login ni en Inicio.

### 5.4 Métricas a instrumentar

**Estado: Pendiente.** No hay analytics. Con Firebase Analytics conviene medir el embudo:

`app_open → sign_up (método) → profile_completed / profile_skipped → view_commerce → add_to_cart → begin_checkout → set_address → place_order → order_delivered → reorder`

Además: `order_cancelled` (con motivo, cuando se agregue), `account_deleted`, `custom_delivery_started` y `custom_delivery_submitted`, la tasa de aceptación de permisos y el tiempo hasta el primer pedido. Con el registro nuevo, la proporción entre Google y correo y cuántos omiten el perfil sirven para decidir qué pedir y cuándo.

---

## 6. Características útiles que no se están explotando

| Característica | Dónde está | Qué falta | Estado |
|---|---|---|---|
| **Teléfono del perfil** | [profile_form_page.dart](lib/features/auth/presentation/pages/profile_form_page.dart), `AppUser.phone` | Lo usa Pedido libre, pero no el checkout de catálogo. Precargarlo y enviarlo con el pedido. | **Nuevo** |
| **`url_launcher`** | Agregado en `pubspec.yaml` para la política de privacidad | Usarlo también para "Llamar" y "WhatsApp" en el seguimiento y "Ayuda" en Cuenta. | **Nuevo** |
| **Recuperación de contraseña** | `POST /auth/password/reset/*` en el backend; el repositorio ya trata esas rutas como públicas | Falta la pantalla. | **Pendiente** |
| **Selector de ubicación en mapa + geocoding** | [location_selection_page.dart](lib/features/orders/presentation/pages/location_selection_page.dart), [location_geocoding_service.dart](lib/core/location/location_geocoding_service.dart) | Integrarlo al checkout y ofrecer direcciones guardadas. | **Pendiente** |
| **Envío de mensajes operativos** | `sendOperationalMessage`, `OperationalMessageSelector`, `OperationalMessageCharacterCounter` | Habilitar respuestas rápidas del cliente. | **Pendiente** |
| **Rating del comercio** | `Commerce.rating` ([commerce.dart](lib/features/catalog/domain/entities/commerce.dart)) | Mostrarlo y usarlo para ordenar. | **Pendiente** |
| **Sistema de promociones** | [promo_widgets.dart](lib/core/widgets/promo_widgets.dart), [promo_models.dart](lib/core/ui/promo_models.dart) | Endpoint de campañas y carrusel en Inicio. | **Pendiente** |
| **Modo "Servicios"** | `HomeSearchPage(servicesOnly: true)` | Exponerlo como acceso directo o eliminarlo. | **Pendiente** |
| **Metadatos de servicios** | `serviceDurationMinutes`, `serviceRequiresAppointment`, `serviceMode` | Usarlos para agendar. | **Pendiente** |
| **"Agregar ítems a un pedido en curso"** | `addItemsToOrder` | Hacerlo más visible. | **Pendiente** |
| **"Pedir de nuevo"** | Historial | Llevarlo a Inicio. | **Pendiente** |
| **Ubicación del repartidor en vivo** | `CourierLocationMap` | ETA dinámico ("Llega en ~8 min"). | **Pendiente** |
| **Feedback de experiencia** | `experience_feedback` | Reutilizarlo para calificar cada pedido y derivar a Play. | **Pendiente** |
| **Notificaciones en tiempo real** | `notifications_realtime_service` | Persistir el historial de la campana. | **Pendiente** |
| **Modo oscuro** | Tema completo | Corregir los colores fijos y agregar un selector en Cuenta. | **Pendiente** |
| **Endpoints de auth** | `register`, `google`, `PATCH /auth/me`, `DELETE /auth/me` | Ya se usan todos, salvo `password/reset`. | **Resuelto en buena parte** |

---

## 7. Hoja de ruta sugerida

### Sprint 1: preparar la publicación y corregir lo crítico
- [x] Firma de release desde `key.properties` y build AAB (falta crear el keystore real y activar Play App Signing). El `applicationId` se mantiene.
- [ ] Cliente OAuth de Google con el `applicationId` final y los SHA-1 de upload y Play App Signing; cargar `GOOGLE_SERVER_CLIENT_ID`.
- [x] Política de privacidad servida por auth-svc y `PRIVACY_POLICY_URL` cargada en ambas apps (falta desplegar y configurar `LEGAL_*`).
- [x] Página web para solicitar la eliminación de cuenta, resolución por admin y borrado de datos en orders-svc y notify-svc.
- [x] Ícono de notificación monocromático.
- [ ] Ícono adaptativo y nombre unificado.
- [x] Barra inferior siempre visible.
- [x] Pestaña **Cuenta** con "Cerrar sesión" (con confirmación) y enlace a la política de privacidad.
- [ ] Completar Cuenta: versión de la app, ayuda y términos.
- [ ] Barra de progreso del historial con `OrderStatusPresenter` (cancelados ya resuelto; falta el resto).
- [x] Paneles de repartidor y comercio reemplazados por una pantalla de derivación.
- [ ] Eliminar el placeholder "Oferta del día".
- [ ] Unificar nombres (glosario) y corregir el único texto en voseo.
- [ ] Mostrar el rating del comercio y el horario de los cerrados.
- [ ] Crashlytics y Analytics básicos.

### Sprint 2: acceso y checkout
- [x] Registro (correo y Google) y perfil con nombre y teléfono.
- [ ] Recuperación de contraseña.
- [ ] Exploración sin cuenta.
- [x] Eliminación de cuenta dentro de la app (cliente).
- [x] Eliminación de cuenta para repartidor (solicitud web) y anonimización de pedidos en curso cuando terminan.
- [ ] Carrito persistente con aviso al salir.
- [ ] Dirección: mapa, búsqueda y direcciones guardadas, más referencia.
- [ ] Teléfono del perfil en el checkout.
- [ ] Permisos en contexto (ubicación en el checkout, notificaciones después del primer pedido).
- [ ] Costo de envío desde el backend y precio estimado en Mandados antes de confirmar.
- [ ] Método de pago (efectivo con vuelto o transferencia).
- [ ] Bottom sheet de producto con cantidad y nota.

### Sprint 3: confianza y retención
- [ ] Contacto con el repartidor (llamada, WhatsApp, respuestas rápidas).
- [ ] Tarjeta del repartidor y ETA dinámico.
- [x] Cancelación mientras el pedido está en "Recibido".
- [ ] Motivo de cancelación y aviso del plazo para cancelar.
- [ ] Calificación del pedido al entregarse más In-App Review.
- [ ] Banner de pedido en curso y "Volver a pedir" en Inicio.
- [ ] Agenda para servicios con cita.

### Después
- [ ] Promociones desde el backend, cupones y referidos.
- [ ] Endpoint de búsqueda en el backend.
- [ ] Pedidos programados.
- [x] Login con Google.
- [ ] Login por OTP o WhatsApp.
- [ ] Apps separadas para repartidor y comercio, o completar sus paneles.
- [ ] Auditoría de accesibilidad (TalkBack, fuente al 200 %, contraste).
