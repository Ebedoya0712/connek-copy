#!/usr/bin/env python3
"""Mata el indigo residual + neutraliza gradients primary→secondary "locos".

Reemplazos:
  - Color(0xFF6366F1) (multi-línea o no) → CkColors.primary500
  - Color(0xFF4F46E5)                    → CkColors.primary600
  - Color(0xFF818CF8)                    → CkColors.primary400
  - Color(0xFF4338CA)                    → CkColors.primary700
  - Color(0xFF3730A3)                    → CkColors.primary800

  Gradients (en cualquier orden):
  - [CkColors.primary(500|600), CkColors.secondary(500|600)]
    → [CkColors.primary500, CkColors.primary700]
  - tres colores con primary+secondary mezclados → primary500/primary700
"""

import re
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
LIB = ROOT / "lib"
EXCLUDE = {"lib/core/theme/ck_tokens.dart", "lib/core/theme/app_tokens.dart"}

INDIGO_HEX = {
    "6366F1": "primary500",
    "4F46E5": "primary600",
    "818CF8": "primary400",
    "4338CA": "primary700",
    "3730A3": "primary800",
}

# Color(0x{FF}HEX) — single o multi-línea (con coma + whitespace).
COLOR_MULTI_RE = re.compile(
    r"const?\s*Color\(\s*0x(?:FF)?([0-9A-Fa-f]{6})\s*,?\s*\)",
    re.IGNORECASE,
)

# 2-color primary/secondary mix gradient.
GRAD2_RE = re.compile(
    r"\[\s*CkColors\.(primary|secondary)(50|100|200|300|400|500|600|700|800|900)\s*,\s*"
    r"CkColors\.(primary|secondary)(50|100|200|300|400|500|600|700|800|900)\s*,?\s*\]"
)

# 3-color version (often header bands). Same pattern but 3 elements.
GRAD3_RE = re.compile(
    r"\[\s*CkColors\.(primary|secondary)(\d+)\s*,\s*"
    r"CkColors\.(primary|secondary)(\d+)\s*,\s*"
    r"CkColors\.(primary|secondary)(\d+)\s*,?\s*\]"
)


def replace_color(src):
    def sub(m):
        h = m.group(1).upper()
        if h in INDIGO_HEX:
            return f"CkColors.{INDIGO_HEX[h]}"
        return m.group(0)
    return COLOR_MULTI_RE.sub(sub, src)


def replace_grad2(src):
    def sub(m):
        f1, f2 = m.group(1), m.group(3)
        # Only mutate if mixes primary AND secondary (the "indigo loco").
        if {f1, f2} == {"primary", "secondary"}:
            return "[CkColors.primary500, CkColors.primary700]"
        return m.group(0)
    return GRAD2_RE.sub(sub, src)


def replace_grad3(src):
    def sub(m):
        fams = {m.group(1), m.group(3), m.group(5)}
        if "secondary" in fams and "primary" in fams:
            return "[CkColors.primary500, CkColors.primary600, CkColors.primary700]"
        return m.group(0)
    return GRAD3_RE.sub(sub, src)


def main():
    changed = 0
    for p in LIB.rglob("*.dart"):
        rel = p.relative_to(ROOT).as_posix()
        if rel in EXCLUDE:
            continue
        src = p.read_text(encoding="utf-8")
        original = src
        src = replace_color(src)
        src = replace_grad3(src)
        src = replace_grad2(src)
        if src != original:
            changed += 1
            p.write_text(src, encoding="utf-8")
    print(f"Archivos modificados: {changed}")


if __name__ == "__main__":
    main()
