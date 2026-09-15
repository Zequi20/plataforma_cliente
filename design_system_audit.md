# Auditoría y consolidación del sistema visual

## Hallazgos

- Cliente y Repartidor viven en el mismo shell Flutter y ya compartían Material 3, pero las pantallas de rol usaban paddings, superficies y radios propios.
- `lib/core/ui/app_tokens.dart` existía, aunque la paleta estaba expuesta con nombres de identidad (`franceBlue`) y no con los roles semánticos del producto.
- Inputs, botones, chips, tarjetas, toasts y navegación se definían en distintos lugares; esto hacía difícil ajustar densidad y contraste de forma consistente.
- La lógica funcional de ambos roles está separada de la presentación y no requiere cambios para aplicar el lenguaje visual común.

## Decisiones

- La paleta semántica común vive en `AppColors`: `primary`, `primaryDark`, `primaryLight`, `background`, `surface`, `surfaceSecondary`, `textPrimary`, `textSecondary`, `border`, `success`, `warning` y `error`.
- Radios, espaciados, alturas, escala tipográfica, sombras y elevaciones viven en el mismo módulo de tokens.
- `AppTheme` concentra las recetas de inputs, botones, chips, tarjetas y navegación inferior; `ThemeData` las aplica a Cliente, Repartidor y Comercio.
- Se mantienen aliases `franceBlue*` para no romper widgets o pruebas existentes durante la migración.
- Cliente conserva su foco en descubrimiento y compra; Repartidor y Comercio usan encabezados de rol con la misma geometría, pero con iconografía y copy propios.

## Verificación

`flutter analyze` queda sin errores después de la consolidación. Las APIs, estados, navegación, sockets y modelos no fueron modificados.
