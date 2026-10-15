# Informe de análisis: UX, Google Play y producto

**App:** Múltiples el Ponce (`y4pido_app`) · **Versión analizada:** `1.0.0+1` (commit `ae07022`) · **Fecha:** 14/10/2026

Este análisis se hizo leyendo el código fuente de la app cliente en Flutter, sin ejecutarla en un dispositivo. Cuando algo depende del backend o de la configuración real (por ejemplo, si el envío cuesta siempre lo mismo), está marcado como supuesto.

---

## 1. Resumen ejecutivo

La base técnica es buena: arquitectura por features, tiempo real con Socket.IO y FCM, idempotencia en la creación de pedidos, revalidación de disponibilidad antes de confirmar, estados de carga, vacío y error en casi todas las pantallas, y un sistema de diseño unificado. El seguimiento del pedido está bien resuelto.

Los problemas más serios no son visuales. Son de **flujo y de alcance**:

1. **No se puede crear una cuenta ni recuperar la contraseña desde la app.** Un usuario que la descarga de Play Store no tiene forma de usarla.
2. **El carrito se pierde** al salir de la pantalla del comercio, sin aviso.
3. **La dirección de entrega solo puede ser la ubicación GPS actual**, y al comercio le llega como coordenadas (`GPS -25.28, -57.64`). No se puede pedir para otro lugar ni elegir en el mapa, aunque esa función ya existe en "Pedido libre".
4. **No hay método de pago** ni forma de indicar con cuánto se paga (vuelto).
5. **Los servicios "con cita" se reservan sin fecha ni hora.**
6. **En pantallas de menos de 700 dp de alto desaparece la barra inferior**, y con ella el único acceso a "Pedidos".
7. **Bloqueantes para publicar:** el release se firma con la clave de debug, el `applicationId` tiene una errata (`com.app.pepdidos`), y no hay política de privacidad ni opción de eliminar la cuenta dentro de la app.

### Prioridades

| # | Problema | Impacto | Esfuerzo | Sección |
|---|---|---|---|---|
| 1 | Firma de release con clave debug / `applicationId` con errata | Bloquea la publicación | Bajo | 4.1 |
| 2 | Sin registro ni recuperación de contraseña | Bloquea la adquisición | Medio | 2.1 |
| 3 | Barra inferior oculta en pantallas < 700 dp | Usuarios sin acceso a sus pedidos | Bajo | 2.2 |
| 4 | Carrito volátil sin confirmación al salir | Pedidos abandonados | Bajo/Medio | 2.3 |
| 5 | Dirección solo por GPS, enviada como coordenadas | Errores de entrega, imposible pedir para otro lugar | Medio | 2.4 |
| 6 | Sin método de pago ni "pago con…" | Fricción y problemas en la entrega | Medio | 2.4 |
| 7 | Historial muestra "En camino" cuando está "En preparación" | Confusión, consultas al soporte | Bajo | 2.7 |
| 8 | Paneles de repartidor y comercio vacíos | Riesgo de rechazo en Play | Medio | 4.3 |
| 9 | Política de privacidad y eliminación de cuenta | Requisito de Play | Bajo/Medio | 4.2 |
| 10 | Costo del envío fijo en el cliente; costo del "Pedido libre" desconocido hasta enviarlo | Desconfianza | Medio | 2.4, 2.5 |

---

## 2. Flujos: qué mejorar y dónde hay ambigüedad

### 2.1 Acceso (login)

**Estado actual** ([login_page.dart](lib/features/auth/presentation/pages/login_page.dart)): solo correo y contraseña. No hay "Crear cuenta", "Olvidé mi contraseña" ni forma de explorar sin cuenta. El backend sí expone `POST /auth/register` y `POST /auth/password/reset/*` (ver [agent.md](agent.md)).

**Problemas**
- Quien instala la app desde la tienda llega a una pantalla sin salida. Es el principal punto de abandono.
- Un usuario que olvidó la contraseña no tiene forma de recuperarla.
- La pantalla exige un mínimo de 8 caracteres en la contraseña **al iniciar sesión**. Esa regla corresponde al registro. Si en el backend existen cuentas con contraseñas más cortas, esas personas no pueden entrar.
- Los errores se muestran en un diálogo modal con el título genérico "Error". Una credencial incorrecta debería verse en línea, debajo del campo.
- Falta el botón para mostrar u ocultar la contraseña.
- La pantalla tiene un hero con dos textos distintos ("Tu producto favorito en minutos" y "Bienvenido a El Ponce"). Compiten entre sí y no muestran la marca: falta el logo.

**Recomendaciones**
- Agregar **registro mínimo**: teléfono o correo y contraseña. El nombre y la dirección se piden más adelante, en el primer pedido, con *progressive disclosure*.
- Agregar **"¿Olvidaste tu contraseña?"** usando el endpoint que ya existe.
- Permitir **explorar sin cuenta** y pedir el login recién al tocar "Finalizar compra". Así la persona ve el catálogo antes de comprometerse. En Play esto también mejora la conversión de "instalación → primer uso".
- A mediano plazo, **login con Google** (en Android sale casi gratis) o login por OTP/WhatsApp, que en Paraguay suele funcionar mejor que correo y contraseña.

### 2.2 Inicio y navegación

**Estado actual** ([home_page.dart](lib/features/catalog/presentation/pages/home_page.dart)): un saludo, un buscador, la tarjeta "Pedir de cualquier lugar", la grilla de categorías y la lista de comercios. La barra inferior tiene Inicio, Explorar, Pedidos y Notificaciones.

**Problemas**
- **Crítico:** la barra inferior solo aparece si la pantalla mide al menos 700 dp de alto ([home_page.dart:162](lib/features/catalog/presentation/pages/home_page.dart#L162)). En teléfonos chicos, o con tamaño de pantalla o de fuente aumentado, desaparece. Como el acceso a "Pedidos" desde la AppBar está comentado, **el usuario se queda sin forma de ver sus pedidos**.
- **"Cerrar sesión" está en la AppBar, al lado de la campana** ([home_page.dart:240](lib/features/catalog/presentation/pages/home_page.dart#L240)), sin confirmación. Un toque por error cierra la sesión. Además ocupa un lugar muy visible para una acción poco frecuente.
- **El saludo se arma con el correo** ([home_page.dart:264](lib/features/catalog/presentation/pages/home_page.dart#L264)). `juan.perez@` se muestra como "Hola Juan", pero `zequi20@` termina en "Hola Zequi20" y `ventas@` en "Hola Ventas".
- **Notificaciones aparece dos veces:** como pestaña en la barra inferior y como campana en la AppBar. Son dos puntos de entrada para lo mismo y se pierde una pestaña que podría ser "Cuenta".
- **"Explorar" e "Inicio + buscador" llevan a la misma pantalla** ([explore_page.dart](lib/features/catalog/presentation/pages/explore_page.dart) es un *wrapper* de `HomeSearchPage`). El usuario no entiende en qué se diferencian.
- **Los comercios cerrados no se pueden tocar** y no dicen cuándo abren. "Cerrado" sin horario es un callejón sin salida.
- **No hay sección de cuenta para el cliente:** ni perfil, ni direcciones, ni teléfono, ni ayuda, ni términos.
- La lista de comercios no tiene orden ni filtro visible (abiertos primero, más rápidos, mejor valorados).

**Recomendaciones**
- Mostrar siempre la barra inferior (eliminar la condición de altura).
- Reorganizar las pestañas en **Inicio · Buscar · Pedidos · Cuenta**. Las notificaciones quedan en la campana, que ya existe. "Cerrar sesión" pasa a Cuenta, con confirmación.
- Pedir el **nombre** del usuario (en el registro o en el primer pedido) y usarlo en el saludo. Si no hay nombre, usar un saludo neutro ("¡Hola!").
- Ordenar con los **abiertos primero**. En los cerrados, mostrar "Abre a las 18:00" y dejar ver el catálogo en modo lectura (o permitir programar el pedido; ver 6).
- Si hay un pedido en curso, mostrar un **banner persistente "Tu pedido está en camino · Ver"** arriba del Inicio. Es el patrón que usan PedidosYa, Rappi y Uber Eats, y evita tener que buscarlo en Pedidos.

### 2.3 Comercio y carrito

**Estado actual** ([commerce_page.dart](lib/features/catalog/presentation/pages/commerce_page.dart)): cabecera del comercio, buscador interno, filtro Todos/Productos/Servicios, tarjetas con botón "Agregar al carrito" o un stepper, y una barra inferior con el total y "Ver resumen del pedido".

**Problemas**
- **El carrito se guarda en el estado local de la pantalla.** Si el usuario vuelve atrás para comparar con otro comercio, mira un pedido o se le cierra la app, pierde el carrito sin aviso. No hay ningún `PopScope` en el proyecto.
- **Tocar un producto abre un `AlertDialog` técnico** ([commerce_page.dart:782](lib/features/catalog/presentation/pages/commerce_page.dart#L782)) con campos como "Tipo", "Estado" y **"Moneda"** ([L1055](lib/features/catalog/presentation/pages/commerce_page.dart#L1055)). Para el usuario, "Moneda: PYG" es ruido. Además el diálogo no permite agregar el producto: hay que cerrarlo y buscar el botón.
- **Desde la búsqueda global, tocar un producto abre el comercio pero no lleva a ese producto.** El usuario tiene que buscarlo de nuevo.
- En servicios, el botón "Reserva agregada" es un `FilledButton` que **quita la reserva al tocarlo**. Un botón con estado de "hecho" que en realidad deshace la acción es ambiguo.
- La barra inferior dice "Ver resumen del pedido", pero lleva a una pantalla con formulario de dirección, modalidad y notas. El texto promete menos de lo que pide.
- No hay notas por producto ("sin cebolla", "marca X") ni variantes u opciones (tamaño, sabor).
- No hay un mínimo de compra visible, aunque esto es un supuesto: depende del modelo de negocio.

**Recomendaciones**
- Llevar el carrito a un **provider global persistido**: un carrito por comercio, guardado localmente. Si el usuario sale con ítems, preguntar "¿Vaciar carrito?" o, mejor, conservarlo y mostrar un acceso "Carrito (3)" en Inicio.
- Reemplazar el diálogo por un **bottom sheet de producto**: foto grande, descripción, precio, selector de cantidad, nota opcional y el botón "Agregar · Gs. 25.000". Quitar "Moneda" y "Tipo".
- Desde la búsqueda, abrir directamente ese bottom sheet (o hacer scroll y resaltar el producto).
- En servicios, usar el mismo patrón que en productos ("Agregado ✓" más un botón secundario "Quitar"), o un toggle claramente identificado.
- Renombrar el botón a **"Continuar"** o **"Ir a pagar"**, que es lo que el usuario espera encontrar después.

### 2.4 Checkout

**Estado actual** ([checkout_page.dart](lib/features/orders/presentation/pages/checkout_page.dart)): datos del comercio, verificación de disponibilidad, ítems, modalidad (delivery o retiro), dirección (solo con "Usar mi ubicación actual"), notas, total y "Finalizar compra".

**Problemas**
- **La dirección solo puede ser el GPS actual.** El campo muestra "Ubicación actual seleccionada" ([L224](lib/features/orders/presentation/pages/checkout_page.dart#L224)) y al backend llega `"GPS -25.286700, -57.647000"` ([L297](lib/features/orders/presentation/pages/checkout_page.dart#L297)). Esto tiene tres consecuencias:
  - No se puede pedir para la oficina, la casa de un familiar ni ningún lugar donde no estés parado en ese momento.
  - Si el GPS tiene poca precisión (interiores, edificios), el punto queda mal y el usuario no puede corregirlo.
  - El comercio y el repartidor reciben coordenadas sin calle, número, piso ni referencia.
  - En "Pedido libre" ya existen un selector en mapa ([location_selection_page.dart](lib/features/orders/presentation/pages/location_selection_page.dart)) y la búsqueda por texto con geocoding. **Tenemos el componente, pero no se usa en el flujo principal.**
- **El permiso de ubicación se pide apenas se abre el checkout** ([L118](lib/features/orders/presentation/pages/checkout_page.dart#L118)), sin explicar para qué. Esto empeora la tasa de aceptación y, si el usuario lo rechaza, no puede completar el pedido.
- **El costo de envío está fijo en el cliente** (`_deliveryFee = 7000`, dos veces en el archivo). Si el backend calcula otro valor, el total mostrado y el cobrado no coinciden. Esto es un supuesto: hay que confirmar contra el backend.
- **No hay método de pago.** No se puede elegir entre efectivo, transferencia o tarjeta ni indicar "pago con Gs. 100.000". En delivery con efectivo, esto genera problemas con el vuelto en la puerta.
- **No se puede cambiar la cantidad en el resumen**, solo quitar los ítems no disponibles. Para ajustar hay que volver.
- **Servicios "Con cita" sin fecha ni hora.** El producto muestra "Con cita" y el botón dice "Reservar servicio", pero nunca se pregunta cuándo.
- No se pide **teléfono de contacto**, aunque "Pedido libre" sí lo pide. Si el repartidor no encuentra la dirección, no tiene a quién llamar (salvo que el backend lo tome del perfil; a confirmar).
- El título de la AppBar es "Resumen del pedido", pero la pantalla es un checkout completo.

**Recomendaciones**
- **Dirección:** reutilizar `LocationSelectionPage` y el geocoding. El flujo sería: (a) direcciones guardadas, (b) "Usar mi ubicación" con ajuste del pin en el mapa, (c) búsqueda por texto. Agregar los campos "Referencia" y "Piso/Depto". Enviar al backend la dirección legible y, aparte, las coordenadas.
- **Pedir el permiso de ubicación en contexto:** primero una tarjeta "¿A dónde lo llevamos?" con el botón "Usar mi ubicación" y, solo cuando el usuario lo toca, el diálogo del sistema.
- **Costo de envío desde el backend**, idealmente calculado por distancia y mostrado antes de confirmar.
- **Método de pago:** como mínimo, "Efectivo (¿con cuánto pagás?)" y "Transferencia". Más adelante, pasarela local (Bancard, etc.).
- Stepper de cantidad dentro del resumen.
- Para servicios con cita: **selector de fecha y franja horaria**.
- Botón final con el monto: **"Confirmar pedido · Gs. 57.000"**. Evita sorpresas y refuerza la decisión.

### 2.5 Pedido libre ("Pedir de cualquier lugar")

**Estado actual** ([custom_delivery_page.dart](lib/features/orders/presentation/pages/custom_delivery_page.dart)): un formulario guiado en cinco pasos (Retiro → Entrega → Qué retirar → Datos → Revisión), con búsqueda de dirección, mapa y "Usar mi ubicación". Es el flujo mejor diseñado de la app.

**Problemas**
- **La misma función tiene tres nombres:** "Pedir de cualquier lugar" en Inicio, "Pedido libre" en la AppBar y el historial, y "Solicitar envío" en el botón final. El usuario no sabe si son la misma cosa.
- **Se mezcla voseo con tuteo:** "Indicá origen y destino" en Inicio contra "Indica dónde debemos…" en el resto de la app.
- **El costo se conoce recién después de enviar el pedido.** El usuario se compromete a ciegas y, en un servicio de mandados, el precio es lo primero que se mira.
- **Terminar este flujo lleva directo al seguimiento**, mientras que el pedido de catálogo pasa por una pantalla de confirmación. Dos flujos de compra que terminan distinto.
- El teléfono se escribe a mano cada vez.
- El ícono de la tarjeta en Inicio es una puerta (`door_front_door_outlined`), que no comunica "mandado" ni "envío". Además, la tarjeta usa un gradiente con colores fijos (`0xFF3500A8`, `0xFF2053C7`) fuera del sistema de diseño y no se adapta al modo oscuro.

**Recomendaciones**
- Elegir **un solo nombre** (sugerencia: **"Mandados"** o **"Envíos"**, que son términos conocidos en el mercado) y usarlo en todos lados.
- Definir **tuteo o voseo** para toda la app. Si el público es paraguayo, el voseo puede sonar más cercano, pero tiene que ser consistente.
- **Mostrar el costo estimado del envío antes de confirmar**, apenas se completan origen y destino.
- Unificar el final de ambos flujos: la misma pantalla de confirmación y después el seguimiento.
- Guardar el teléfono en el perfil y precargarlo.

### 2.6 Seguimiento del pedido

**Estado actual** ([order_tracking_page.dart](lib/features/orders/presentation/pages/order_tracking_page.dart)): estado, línea de tiempo, datos del pedido, tarjeta "Buscando repartidor", mapa con la ubicación del repartidor, mensajes del repartidor (solo lectura) y "Agregar más ítems de este comercio".

**Lo que funciona bien:** actualización en tiempo real, mapa del repartidor solo cuando corresponde, y textos de estado claros y empáticos en [order_status_presenter.dart](lib/features/orders/presentation/utils/order_status_presenter.dart).

**Problemas**
- **No hay forma de contactar a nadie.** No se puede llamar ni escribir por WhatsApp al repartidor o al comercio, y los mensajes del repartidor se marcan como "solo lectura" ([operational_message_history_card.dart:42](lib/features/orders/presentation/widgets/operational_message_history_card.dart#L42)). Si el repartidor pregunta "¿cuál es el portón?", el cliente no puede responder.
- **No se puede cancelar el pedido**, ni siquiera mientras sigue en estado "Recibido".
- **No se ve quién es el repartidor:** ni nombre, ni foto, ni vehículo o patente.
- **Al pasar a entregado se abre sola la pantalla de "Confirmación"** ([L178](lib/features/orders/presentation/pages/order_tracking_page.dart#L178)), con el título genérico "Confirmación". Es raro que una pantalla se abra sin que el usuario haga nada, y el título no dice qué se está confirmando.
- **En retiro en local**, `ASSIGNED` se muestra como "En preparación" e `IN_TRANSIT` como "Listo para retirar". Funciona, pero la línea de tiempo puede mostrar pasos que no aplican al retiro (conviene revisarla).
- La AppBar muestra "Pedido #<id>". Si el id es un UUID o un número largo, no aporta nada.

**Recomendaciones**
- Agregar botones **"Llamar"** y **"WhatsApp"** al repartidor y al comercio, con `url_launcher` y números enmascarados si es necesario.
- Habilitar **respuestas rápidas del cliente** ("Ya bajo", "Tocá timbre", "Estoy en la puerta"). El backend y el viewmodel ya soportan `sendOperationalMessage` y existe `OperationalMessageSelector`, pero no se usa en la UI (ver 6).
- **Cancelar** mientras el comercio no haya confirmado el pedido.
- Mostrar una **tarjeta del repartidor** con nombre, foto y vehículo.
- Al entregarse el pedido, mostrar **en la misma pantalla** el estado final y una **calificación del pedido** (ver 6), en lugar de abrir otra pantalla automáticamente.
- Usar un número de pedido corto y amigable (por ejemplo `#A3F2`), si el backend lo permite.

### 2.7 Historial de pedidos

**Estado actual** ([order_history_page.dart](lib/features/orders/presentation/pages/order_history_page.dart)): lista con buscador, chips de modalidad, fecha y total, una barra de progreso de tres pasos y el botón "Pedir de nuevo".

**Problemas**
- **La barra de progreso contradice el estado real.** Usa sus propias etiquetas ("Empaquetado → En camino → Entregado", [L590](lib/features/orders/presentation/pages/order_history_page.dart#L590)) y su propia lógica, que considera `PREPARING` como paso 1, **"En camino"** ([L577](lib/features/orders/presentation/pages/order_history_page.dart#L577)). Un pedido en preparación aparece "en camino" en el historial y "en preparación" en el detalle. Además:
  - Un pedido **cancelado** se ve como "Empaquetado", el primer paso.
  - Un pedido de **retiro en local** muestra "En camino" y "Entregado".
- No se separan **los pedidos en curso de los anteriores**. El que importa ahora queda mezclado con los viejos.
- "Pedir de nuevo" está muy bien. En los pedidos libres, el botón dice "Pedido libre", que no es una acción.

**Recomendaciones**
- Usar `OrderStatusPresenter` (el mismo del detalle) como **única fuente de verdad** para etiquetas y pasos. En cancelados, mostrar un chip rojo "Cancelado" en lugar de la barra.
- Agrupar en **"En curso"** y **"Anteriores"**.
- En los pedidos libres, el botón debería ser "Repetir envío" (precargando origen y destino) u ocultarse.

### 2.8 Notificaciones y feedback

- **El centro de notificaciones vive solo en memoria** ([notification_center_viewmodel.dart](lib/features/notifications/presentation/viewmodels/notification_center_viewmodel.dart)): al cerrar la app, la lista se vacía. Una pestaña dedicada que casi siempre aparece vacía ("Todo al día") genera desconfianza. Hay que persistirla localmente o traerla del backend, o eliminar la pestaña y dejar solo la campana.
- **El permiso de notificaciones se pide justo después del login** ([notification_device_service.dart:122](lib/features/notifications/data/notification_device_service.dart#L122)), sin contexto. El mejor momento es **después del primer pedido**: "¿Te avisamos cuando tu pedido salga?". Así la aceptación sube mucho.
- **La encuesta de experiencia aparece por cantidad de sesiones** (3 sesiones, [experience_feedback_prompt_policy.dart](lib/features/experience_feedback/domain/experience_feedback_prompt_policy.dart)), no por un buen momento. Puede interrumpir a alguien que está a mitad de un pedido. Conviene dispararla **después de una entrega exitosa** y, si la puntuación es 4 o 5, derivar a la **reseña en Play** con la In-App Review API (ver 5).

---

## 3. Leyes de UX: dónde se falla y cómo corregirlo

| Ley / principio | Dónde se incumple | Cómo corregirlo |
|---|---|---|
| **Ley de Jakob** (los usuarios esperan que tu app funcione como las que ya usan) | Dirección solo por GPS; carrito que se pierde; producto en diálogo en lugar de bottom sheet; sin método de pago; sin contacto con el repartidor. PedidosYa y Bolt Food resolvieron todo esto y es lo que el usuario espera. | Adoptar los patrones del mercado: direcciones guardadas con mapa, carrito persistente, bottom sheet de producto, chat o llamada al repartidor. |
| **Ley de Hick** (más opciones, más tiempo para decidir) | Inicio con cuatro bloques compitiendo; Explorar y el buscador duplicados; Notificaciones en dos lugares; filtros de entrega con seis opciones (≤15, ≤20, ≤30, ≤45, ≤60, Todos). | Una sola entrada a la búsqueda; reducir el filtro de tiempo a "Rápido (≤20 min)" y "Todos"; sacar la pestaña Notificaciones. |
| **Ley de Fitts** (los objetivos frecuentes deben ser grandes y estar cerca) | "Cerrar sesión", acción rara y destructiva, está en la AppBar al alcance del pulgar. "Pedidos", acción frecuente, desaparece en pantallas chicas. | Mover "Cerrar sesión" a Cuenta. Barra inferior siempre visible. Botón principal del checkout fijo abajo (ya está bien). |
| **Ley de Tesler** (la complejidad no desaparece, alguien la absorbe) | El usuario absorbe la complejidad de la dirección (tiene que estar físicamente en el lugar) y del precio (no sabe cuánto paga en Pedido libre). | Que el sistema la absorba: mapa con pin ajustable, direcciones guardadas, costo calculado antes de confirmar. |
| **Efecto pico-final** (se recuerda el mejor momento y el final) | El final de la experiencia es una pantalla que se abre sola con un título genérico. No hay celebración, calificación ni "pedir de nuevo" en ese momento. | Al entregarse: animación breve, "¡Llegó tu pedido!", calificación con un toque y "Pedir de nuevo". |
| **Efecto Zeigarnik** (lo incompleto se recuerda y motiva) | El carrito abandonado se borra; no hay recordatorio de pedidos en curso en Inicio. | Banner "Tenés un carrito en [Comercio] · Continuar" y banner de pedido en curso. |
| **Ley de Postel** (sé flexible con lo que aceptás) | El login exige 8 caracteres al entrar; el teléfono no acepta formatos variados (a confirmar); la dirección no acepta texto libre en el checkout. | Validaciones estrictas solo al crear datos; al consumirlos, aceptar formatos razonables. |
| **Consistencia y estándares** (Nielsen #4) | Tres nombres para Pedido libre; voseo y tuteo mezclados; estados diferentes en historial y detalle; dos finales de compra distintos; "Ver resumen" lleva a un checkout. | Glosario único (sección 5.3) y una sola fuente de verdad para los estados. |
| **Prevención de errores** (Nielsen #5) | Salir del comercio borra el carrito sin preguntar; "Reserva agregada" deshace la reserva al tocarla; logout sin confirmación. | Confirmar o conservar en lugar de borrar; botones cuya etiqueta describa lo que hacen. |
| **Visibilidad del estado del sistema** (Nielsen #1) | Si el backend está en un plan gratuito con *cold start* (se ven URLs de Render y Railway en `.env`), la primera carga puede tardar entre 30 y 60 s y la app solo muestra un spinner. Supuesto a confirmar. | Skeletons en lugar de spinner, un mensaje "Estamos despertando el servidor…" pasados los 5 s y, sobre todo, un hosting sin *cold start* para producción. |
| **Reconocer antes que recordar** (Nielsen #6) | Teléfono y dirección se escriben cada vez; no hay favoritos ni comercios recientes. | Perfil con datos guardados, "Tus comercios" y "Volver a pedir" en Inicio. |
| **Accesibilidad** (WCAG / Material) | Solo 14 usos de `Semantics` en toda la app; 34 tamaños o alturas fijos que pueden romperse con fuente grande; la barra inferior se oculta justamente cuando el usuario agranda la pantalla; el texto blanco al 82 % sobre el gradiente puede no tener contraste suficiente. | Probar con fuente al 200 % y TalkBack; quitar alturas fijas en textos; verificar contraste 4.5:1. |

---

## 4. Google Play: qué se revisa y en qué estado está la app

### 4.1 Bloqueantes técnicos

| Punto | Estado | Acción |
|---|---|---|
| **Firma de release** | `signingConfig = signingConfigs.getByName("debug")` en [build.gradle.kts:38](android/app/build.gradle.kts#L38). Play rechaza los AAB firmados con la clave de debug. | Crear un keystore de upload, configurar `key.properties` (fuera del repo) y activar Play App Signing. |
| **`applicationId`** | `com.app.pepdidos` ([L25](android/app/build.gradle.kts#L25)): tiene una errata y es genérico. **No se puede cambiar después de publicar.** | Definir uno definitivo antes del primer upload (por ejemplo `py.com.elponce.app`). Actualizar `namespace`, Firebase (`google-services.json`) y el bundle id de iOS. |
| **Formato** | El README documenta `flutter build apk`. Play exige **AAB** para apps nuevas. | `flutter build appbundle --release --dart-define-from-file=.env` |
| **Versión** | `1.0.0+1`. | Llevar un esquema de `versionCode` incremental (CI o un script). |
| **Target API** | Lo toma de Flutter (`flutter.targetSdkVersion`). Play exige targetSdk 35 o superior para apps nuevas en 2025-2026. | Verificar que la versión de Flutter usada lo cumpla, o fijarlo explícitamente. |
| **Ícono adaptativo** | No existe `mipmap-anydpi-v26`. En Android 8+ el ícono puede verse recortado o dentro de un fondo blanco. | Generar un ícono adaptativo (foreground + background) y uno **monocromático** para Android 13+ (íconos temáticos). |
| **Ícono de notificación** | Se usa `@mipmap/ic_launcher` (a color). Android lo muestra como un cuadrado blanco. | Crear un `ic_stat_notification` monocromático y transparente. |
| **Nombre de la app** | El manifiesto dice "Múltiples el Ponce" y la app usa "El Ponce" en la AppBar y en el login. | Unificar. El nombre en el launcher debería ser corto y el mismo que se ve dentro de la app. |

### 4.2 Políticas y declaraciones

| Requisito | Estado | Acción |
|---|---|---|
| **Política de privacidad** (obligatoria si se recopilan datos personales o la ubicación) | No hay enlace en la app. | Publicar una URL, cargarla en Play Console y enlazarla desde Cuenta y desde el login o registro. |
| **Eliminación de cuenta** (obligatoria si la app permite crear cuentas; Play también pide una URL web para solicitarla) | No existe. | "Eliminar mi cuenta" en Cuenta, más un formulario web. Necesario en cuanto se agregue el registro (2.1). |
| **Formulario de seguridad de los datos** | A completar. | Declarar: correo, teléfono, ubicación precisa (funcionalidad de la app), historial de compras, token FCM e ID de dispositivo, y feedback. Indicar que los datos viajan cifrados (HTTPS). |
| **Ubicación** | Solo en primer plano (correcto, sin `ACCESS_BACKGROUND_LOCATION`). Se pide al abrir el checkout, sin contexto. | Pedirla en contexto (ver 2.4). No hace falta una declaración especial porque no es en segundo plano. |
| **Notificaciones (Android 13+)** | `POST_NOTIFICATIONS` declarado. Se pide al iniciar sesión. | Pedirlo en contexto, después del primer pedido. |
| **Acceso para revisores** | La app no se puede usar sin cuenta y no hay registro. **Play rechaza si el revisor no puede entrar.** | Cargar credenciales de prueba en "Acceso a la app" de Play Console, o habilitar el registro o la exploración sin cuenta. |
| **Clasificación de contenido** | A completar. | Cuestionario IARC: app de compras, sin contenido sensible. Si se venden **alcohol o tabaco** (categorías como "Bebidas" o "Kiosco"), hay que declararlo y verificar la edad. |
| **Prueba cerrada (cuentas personales nuevas)** | — | Si la cuenta de desarrollador es personal y fue creada después de noviembre de 2023: **12 testers durante 14 días** en prueba cerrada antes de producción. Hay que planificarlo. |

### 4.3 Calidad y funcionalidad mínima

- **Paneles de Repartidor y Comercio vacíos.** [courier_home_page.dart](lib/features/courier/presentation/pages/courier_home_page.dart) y [merchant_home_page.dart](lib/features/merchant/presentation/pages/merchant_home_page.dart) muestran secciones placeholder ("Sin información disponible", "Esta sección está preparada para mostrar datos cuando el servicio los provea"). Si un revisor entra con esos roles, puede rechazar la app por **funcionalidad mínima o contenido incompleto**. Opciones:
  - (a) Publicar **solo la app cliente**. Si alguien entra con otro rol, mostrar "Usá la app de repartidores" o un panel web.
  - (b) Completar esos paneles antes de publicar.
  - (c) Separar en **apps distintas** (cliente / repartidor / comercio), que es lo que hace el mercado.
- **"Oferta del día" placeholder** ([home_search_page.dart:281](lib/features/catalog/presentation/pages/home_search_page.dart#L281)): está fija en el código, sin contenido real, y además el modo `servicesOnly` es inalcanzable (nadie lo invoca). Hay que eliminarla o alimentarla desde el backend. Una promoción falsa puede verse como engañosa.
- **Android vitals:** Play penaliza la visibilidad si los ANR superan el 0,47 % o los crashes el 1,09 %. Hoy **no hay Crashlytics** ni reporte de errores. Conviene agregar `firebase_crashlytics` antes del lanzamiento, ya que Firebase está integrado.
- **Rendimiento del buscador:** [home_product_search_viewmodel.dart](lib/features/catalog/presentation/viewmodels/home_product_search_viewmodel.dart) descarga **todos los productos y servicios de todos los comercios** (2 × N requests) para buscar del lado del cliente. Con 10 comercios es aceptable; con 50 o más es lento, consume datos móviles y afecta la batería y los vitals. Hace falta un endpoint de búsqueda en el backend.

### 4.4 Ficha de la tienda (ASO)

- **Título** (máx. 30 caracteres): marca más función, por ejemplo "El Ponce: Delivery y Mandados".
- **Descripción corta** (80 caracteres): beneficio directo, por ejemplo "Pedí a comercios de tu barrio y seguí al repartidor en vivo."
- **Capturas:** mostrar los diferenciales (seguimiento en mapa, mandados de cualquier lugar, repetir pedido) con textos superpuestos. Hoy no habría mucho que mostrar en la pestaña Notificaciones ni en la cuenta.
- **Gráfico destacado** de 1024×500 y video corto opcional.
- **Categoría:** "Comida y bebida" o "Compras", según el catálogo predominante.

---

## 5. Producto: cómo hacerla más vendible

### 5.1 Propuesta de valor

Hoy la app comunica tres mensajes distintos: "Tu producto favorito en minutos", "Entregas rápidas, seguimiento en vivo y compras sencillas" y "Pide fácil, rápido y con tracking en vivo". Ninguno dice **por qué usar El Ponce en lugar de PedidosYa o Bolt Food.**

Hay dos diferenciadores reales en el producto:

1. **Mandados de cualquier lugar.** Es un servicio que las grandes plataformas no resuelven bien a escala local.
2. **Comercios del barrio y servicios** (no solo comida): el catálogo admite servicios, citas y modalidad a domicilio o en local.

**Recomendación:** construir el mensaje sobre eso. Por ejemplo, *"Todo lo que necesitás en [ciudad], hasta tu puerta. Pedí a comercios locales o mandanos a buscar lo que sea."* Usar ese mensaje en el login, el onboarding, la ficha de Play y Inicio.

### 5.2 Palancas de conversión y retención

| Palanca | Por qué vende | Esfuerzo |
|---|---|---|
| **Explorar sin cuenta** | El usuario ve el valor antes del registro. Es el mayor salto de conversión posible hoy. | Medio |
| **Precio transparente antes de confirmar** (envío y total final) | Elimina la principal razón de abandono en delivery. | Medio |
| **Carrito persistente y "Volver a pedir" en Inicio** | Las compras recurrentes son el núcleo del negocio local. | Bajo |
| **Valoraciones de comercios** | El campo `rating` **ya viene del backend y no se muestra** en ningún lado. Es prueba social gratis. | Bajo |
| **Promociones reales** | Existe toda la infraestructura de `PromoBanner`, `PromoHeroCard` y `PromoData` con acciones (comercio, categoría, URL), pero **solo se usa en un placeholder**. Con un endpoint de promociones se pueden hacer campañas sin publicar una versión nueva. | Medio (backend) |
| **Cupones / primer pedido sin costo de envío** | Incentivo clásico de adquisición. | Medio |
| **Referidos** ("Invitá y ganá Gs. 10.000") | Crecimiento orgánico, que en mercados locales funciona muy bien. | Medio/Alto |
| **Notificaciones de marketing segmentadas** (FCM ya integrado) | Reactivación: "Hace 2 semanas que no pedís en [Comercio]". Requiere permiso explícito y opción de desactivarlas. | Medio |
| **Reseñas en Play con la In-App Review API** | Más estrellas y mejor ranking en la tienda. Se dispara después de una entrega y una buena calificación. | Bajo |
| **Programar pedidos / comercios cerrados** | Convierte el "Cerrado" en una venta futura. | Medio |

### 5.3 Marca y tono

- **Nombre:** "Múltiples el Ponce" (launcher), "El Ponce" (UI) e "y4pido" (código y backend). Hay que definir uno solo para el público y usarlo en todos lados.
- **Tono:** definir **voseo** (más local) o **tuteo** y aplicarlo a todos los textos. Hoy hay mezcla.
- **Glosario sugerido** (una palabra por concepto):

| Concepto | Usar | Evitar |
|---|---|---|
| Pedido desde cualquier lugar | **Mandado** / **Envío** | Pedido libre, Pedir de cualquier lugar, Solicitar envío |
| Pasar a pagar | **Continuar** → **Confirmar pedido** | Ver resumen del pedido, Finalizar compra |
| Lista de compra | **Carrito** | Ítems seleccionados, reservas activas |
| Elemento del catálogo | **Producto** / **Servicio** | Ítem (es jerga interna) |

- **Logo:** no aparece en el login ni en Inicio, donde hoy se usa un ícono genérico de Material (`delivery_dining`). Sumar la identidad visual a la splash screen, el login y la AppBar.

### 5.4 Métricas a instrumentar

No hay analytics en la app. Sin datos no se puede priorizar. Con **Firebase Analytics** (Firebase ya está integrado) se puede medir el embudo:

`app_open → view_commerce → add_to_cart → begin_checkout → set_address → place_order → order_delivered → reorder`

Conviene sumar `custom_delivery_started` y `custom_delivery_submitted`, la tasa de aceptación de permisos (ubicación, notificaciones) y el tiempo hasta el primer pedido.

---

## 6. Características útiles que no se están explotando

Cosas que **ya existen en el código o en el backend** y no llegan al usuario, o llegan a medias:

| Característica | Dónde está | Qué falta para aprovecharla |
|---|---|---|
| **Selector de ubicación en mapa + geocoding** | [location_selection_page.dart](lib/features/orders/presentation/pages/location_selection_page.dart), [location_geocoding_service.dart](lib/core/location/location_geocoding_service.dart) | Solo se usa en Pedido libre. Integrarlo al checkout (2.4) y, con eso, ofrecer **direcciones guardadas**. |
| **Envío de mensajes operativos** | `sendOperationalMessage` en el repositorio y el viewmodel; `OperationalMessageSelector`, `OperationalMessageCharacterCounter` | El widget existe pero no se usa. El cliente solo lee. Habilitar respuestas rápidas del cliente. |
| **Rating del comercio** | `Commerce.rating` ([commerce.dart](lib/features/catalog/domain/entities/commerce.dart)) | Se parsea y no se muestra. Agregarlo a la tarjeta del comercio y usarlo como orden o filtro. |
| **Sistema de promociones** | [promo_widgets.dart](lib/core/widgets/promo_widgets.dart), [promo_models.dart](lib/core/ui/promo_models.dart) (con `PromoActionType.commerce/category/url/screen`) | Endpoint de campañas y un carrusel en Inicio. |
| **Modo "Servicios"** | `HomeSearchPage(servicesOnly: true)` | Nadie lo invoca. O se expone como acceso directo "Servicios" en Inicio, o se elimina. |
| **Metadatos de servicios** (duración, con o sin cita, modalidad) | `Product.serviceDurationMinutes`, `serviceRequiresAppointment`, `serviceMode` | Se muestran como chips, pero no se usan para **agendar**. Agregar un selector de fecha y hora. |
| **"Agregar ítems a un pedido en curso"** | `addItemsToOrder` y el botón en el seguimiento | Es un diferencial poco común. Hacerlo más visible ("¿Te olvidaste algo? Agregalo sin costo extra de envío"). |
| **"Pedir de nuevo"** | Historial | Llevarlo a Inicio ("Tus pedidos frecuentes"), no solo dentro de Pedidos. |
| **Ubicación del repartidor en vivo** | `CourierLocationMap` y realtime | Calcular y mostrar el **ETA dinámico** ("Llega en ~8 min") con la distancia, en lugar de solo el mapa. |
| **Feedback de experiencia** | `experience_feedback` | Hoy evalúa "la app en general". Reutilizarlo para **calificar cada pedido** (comercio y repartidor) al entregarse y derivar las buenas calificaciones a Play. |
| **Notificaciones en tiempo real** (socket + FCM) | `notifications_realtime_service` | Persistir el historial; agregar tipos promocionales con opt-in. |
| **Modo oscuro** | Tema completo definido | Existe, pero algunos componentes usan colores fijos (la tarjeta de Pedido libre). Revisar y, ya que está, agregar un selector en Cuenta. |
| **Endpoints de auth no usados** | `register`, `password/reset/*`, `PATCH /users/:id` (correo y teléfono) | Registro, recuperación de contraseña y edición de perfil. |

---

## 7. Hoja de ruta sugerida

### Sprint 1: preparar la publicación y corregir lo crítico (1-2 semanas)
- [ ] Keystore de release y Play App Signing; `applicationId` definitivo; build AAB.
- [ ] Ícono adaptativo, ícono de notificación monocromático y nombre unificado.
- [ ] Barra inferior siempre visible.
- [ ] Mover "Cerrar sesión" a una nueva pestaña **Cuenta**, con confirmación, enlace a la política de privacidad y versión de la app.
- [ ] Corregir la barra de progreso del historial usando `OrderStatusPresenter`.
- [ ] Eliminar el placeholder "Oferta del día" y decidir qué hacer con los paneles de repartidor y comercio.
- [ ] Unificar nombres (glosario) y tono (voseo o tuteo).
- [ ] Mostrar el rating del comercio y el horario de los cerrados.
- [ ] Crashlytics y Analytics básicos.

### Sprint 2: acceso y checkout (2-3 semanas)
- [ ] Registro, recuperación de contraseña y exploración sin cuenta.
- [ ] Eliminación de cuenta (in-app y web).
- [ ] Carrito persistente con aviso al salir.
- [ ] Dirección: mapa, búsqueda y direcciones guardadas, más referencia y teléfono.
- [ ] Permisos en contexto (ubicación en el checkout, notificaciones después del primer pedido).
- [ ] Costo de envío desde el backend y precio estimado en Mandados antes de confirmar.
- [ ] Método de pago (efectivo con vuelto o transferencia).
- [ ] Bottom sheet de producto con cantidad y nota.

### Sprint 3: confianza y retención (2-3 semanas)
- [ ] Contacto con el repartidor (llamada, WhatsApp, respuestas rápidas).
- [ ] Tarjeta del repartidor y ETA dinámico.
- [ ] Cancelación mientras el pedido está en "Recibido".
- [ ] Calificación del pedido al entregarse más In-App Review.
- [ ] Banner de pedido en curso y "Volver a pedir" en Inicio.
- [ ] Agenda para servicios con cita.

### Después
- [ ] Promociones desde el backend, cupones y referidos.
- [ ] Endpoint de búsqueda en el backend.
- [ ] Pedidos programados.
- [ ] Login con Google u OTP.
- [ ] Apps separadas para repartidor y comercio, o completar sus paneles.
- [ ] Auditoría de accesibilidad (TalkBack, fuente al 200 %, contraste).
