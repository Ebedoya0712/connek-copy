# Style proposal — Connek (Ck tokens)

Propuesta basada en la auditoría real del código (`docs/style-audit.md`) +
los 3 valores que ya confirmaste del Figma.

**Anclas confirmadas por usuario:**
- Primary 100 = `#C3CFFC`
- Primary 200 = `#87A0F8`
- Primary 300 = `#4B70F5`

**Anclas observadas en el código (cluster analysis):**
- Indigo `#6366F1` — 468 ocurrencias (brand de facto)
- Violet `#8B5CF6` — 183 ocurrencias (accent de facto)
- Green `#22C55E` — 211 ocurrencias (success)
- Red `#EF4444` — 281 ocurrencias (error)
- Amber `#F59E0B` — 195 ocurrencias (warning)
- Blue `#3B82F6` — 230 ocurrencias (info)
- Slate-ish darks `#1A1D21`/`#1F2937`/`#0F172A` — 788 weight (neutral.dark)
- Slate-ish lights `#F8FAFC`/`#F3F4F6`/`#F1F5F9` — 402 weight (neutral.light)

---

## 1. Paleta — `CkColors`

### Primary (azul) — extrapolado de tus 3 anclas
Hue ≈ 224°, sat alta. Las anclas 100/200/300 son tuyas; 50 y 400–900 los derivo
manteniendo la curva HSL.

| Token | Hex | Uso típico |
|---|---|---|
| `primary50` | `#E8EDFE` | hover/selected sutil |
| `primary100` | `#C3CFFC` ✓ | chip/badge background |
| `primary200` | `#87A0F8` ✓ | borders, low-emphasis |
| `primary300` | `#4B70F5` ✓ | hover/secondary action |
| `primary400` | `#2D52F0` | — |
| `primary500` | `#1641D5` | **brand main / botones** |
| `primary600` | `#1335B8` | hover/pressed |
| `primary700` | `#0F2A95` | text on light bg |
| `primary800` | `#0B2073` | dark mode brand |
| `primary900` | `#07154D` | extreme contrast |

### Secondary (violet) — basado en `#8B5CF6` (Tailwind violet)
| Token | Hex |
|---|---|
| `secondary50` | `#F5F3FF` |
| `secondary100` | `#EDE9FE` |
| `secondary200` | `#DDD6FE` |
| `secondary300` | `#C4B5FD` |
| `secondary400` | `#A78BFA` |
| `secondary500` | `#8B5CF6` |
| `secondary600` | `#7C3AED` |
| `secondary700` | `#6D28D9` |
| `secondary800` | `#5B21B6` |
| `secondary900` | `#4C1D95` |

### Accent (indigo) — basado en `#6366F1` (el brand de facto del código)
Mantiene vivo el color más usado para que la migración no rompa identidad visual.
| Token | Hex |
|---|---|
| `accent50` | `#EEF2FF` |
| `accent100` | `#E0E7FF` |
| `accent200` | `#C7D2FE` |
| `accent300` | `#A5B4FC` |
| `accent400` | `#818CF8` |
| `accent500` | `#6366F1` |
| `accent600` | `#4F46E5` |
| `accent700` | `#4338CA` |
| `accent800` | `#3730A3` |
| `accent900` | `#312E81` |

### Neutral (slate) — coincide con clusters reales del código
| Token | Hex | Uso típico |
|---|---|---|
| `neutral0` | `#FFFFFF` | white pure |
| `neutral50` | `#F8FAFC` | scaffold light |
| `neutral100` | `#F1F5F9` | card background |
| `neutral200` | `#E2E8F0` | dividers, borders sutiles |
| `neutral300` | `#CBD5E1` | borders |
| `neutral400` | `#94A3B8` | muted text |
| `neutral500` | `#64748B` | secondary text |
| `neutral600` | `#475569` | body text |
| `neutral700` | `#334155` | strong text |
| `neutral800` | `#1E293B` | dark surface |
| `neutral900` | `#0F172A` | scaffold dark |
| `neutral1000` | `#000000` | black pure |

### Feedback — 4 escalas semánticas (success / warning / error / info)
Cada una con 9 shades. Centroides anclados en los hex más usados del código.

| Shade | success (green) | warning (amber) | error (red) | info (blue) |
|---|---|---|---|---|
| 50 | `#F0FDF4` | `#FFFBEB` | `#FEF2F2` | `#EFF6FF` |
| 100 | `#DCFCE7` | `#FEF3C7` | `#FEE2E2` | `#DBEAFE` |
| 200 | `#BBF7D0` | `#FDE68A` | `#FECACA` | `#BFDBFE` |
| 300 | `#86EFAC` | `#FCD34D` | `#FCA5A5` | `#93C5FD` |
| 400 | `#4ADE80` | `#FBBF24` | `#F87171` | `#60A5FA` |
| **500** | **`#22C55E`** | **`#F59E0B`** | **`#EF4444`** | **`#3B82F6`** |
| 600 | `#16A34A` | `#D97706` | `#DC2626` | `#2563EB` |
| 700 | `#15803D` | `#B45309` | `#B91C1C` | `#1D4ED8` |
| 800 | `#166534` | `#92400E` | `#991B1B` | `#1E40AF` |
| 900 | `#14532D` | `#78350F` | `#7F1D1D` | `#1E3A8A` |

---

## 2. Tipografía — `CkTypography`

**Roles ya decididos:**
- Display + Headlines + Titles → **Google Sans Flex**
- Body + Labels → **Inter**

### Escala (Material 3 ajustado)

| Token | Familia | Size / Line height | Weight | Uso |
|---|---|---|---|---|
| `displayLarge` | Google Sans Flex | 57 / 64 | 400 | Hero (rare) |
| `displayMedium` | Google Sans Flex | 45 / 52 | 400 | Empty state hero |
| `displaySmall` | Google Sans Flex | 36 / 44 | 600 | Page hero (Color/Typography titles) |
| `headlineLarge` | Google Sans Flex | 32 / 40 | 700 | Section title large |
| `headlineMedium` | Google Sans Flex | 28 / 36 | 700 | Section title medium |
| `headlineSmall` | Google Sans Flex | 24 / 32 | 700 | Page title (default) |
| `titleLarge` | Google Sans Flex | 22 / 28 | 600 | Card title large |
| `titleMedium` | Google Sans Flex | 16 / 24 | 600 | Card title default |
| `titleSmall` | Google Sans Flex | 14 / 20 | 600 | Card title small |
| `bodyLarge` | Inter | 16 / 24 | 400 | Texto principal párrafo |
| `bodyMedium` | Inter | 14 / 20 | 400 | Texto default UI |
| `bodySmall` | Inter | 12 / 16 | 400 | Caption, helper text |
| `labelLarge` | Inter | 14 / 20 | 600 | Botones, tabs |
| `labelMedium` | Inter | 12 / 16 | 600 | Badges, chips |
| `labelSmall` | Inter | 11 / 16 | 500 | Status text, micro-labels |

---

## 3. Spacing — `CkSpacing` (sp8/9/10)

Ya tienes confirmado: sp0=0, sp1=2, sp2=4, sp3=8, sp4=12, sp5=16, sp6=20, sp7=24.

| Token | Valor (px) | Uso típico |
|---|---:|---|
| `sp0` | 0 | reset |
| `sp1` | 2 | hairline gap |
| `sp2` | 4 | inline gap mínimo |
| `sp3` | 8 | gap atomic |
| `sp4` | 12 | gap entre elementos |
| `sp5` | 16 | padding card default |
| `sp6` | 20 | padding card grande |
| `sp7` | 24 | padding section |
| **`sp8`** | **32** | section gap |
| **`sp9`** | **48** | hero spacing |
| **`sp10`** | **64** | page-level macro |

Curva: 0 → 2 → 4 → 8 → 12 → 16 → 20 → 24 → 32 → 48 → 64.
Salto a 48/64 al final para cubrir layouts grandes (hero, page padding) sin
saturar la escala intermedia con valores poco distinguibles.

---

## Decisión final

Si esto te suena, lo aplico **todo** al `ck_tokens.dart`, monto las fonts en
`assets/fonts/` (Google Sans Flex variable + Inter de Google Fonts), y registro
las familias en `pubspec.yaml`. Luego entramos al barrido de migración con un
script que mapea cada hex de la auditoría → token Ck.
