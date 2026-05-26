# `core/utils/`

Funciones puras agnósticas del dominio. **Nada acá conoce ningún feature.** Si una función formatea algo específico de un dominio (estado de booking, tipo de pago), va en ese feature, no acá.

## Estructura

```
utils/
├─ format/
│  ├─ date.dart       DateTime → "May 12, 2026", "hace 3 días", etc.
│  ├─ currency.dart   números → moneda local (CAD/MXN/USD)
│  └─ phone.dart      "5145551234" → "+1 (514) 555-1234"
└─ validators/
   ├─ email.dart      isEmail(string) → bool
   ├─ password.dart   isStrongPassword(string) → bool
   └─ phone.dart      isPhone(string) → bool
```

## Reglas

- Sin estado. Sin contexto. Sin Riverpod.
- Las usan los widgets de form de los features.
