#!/usr/bin/env python3
"""Unifica el background de TODAS las pages/views de buy a Theme.of(context).
scaffoldBackgroundColor. Mata las inconsistencias `final bg = isDark ? ...`.

Patrones reemplazados:
  final bg = isDark ? CkColors.neutralX : CkColors.neutralY;
  → final bg = Theme.of(context).scaffoldBackgroundColor;

  final bgColor = isDark ? ... : ...;
  → final bgColor = Theme.of(context).scaffoldBackgroundColor;

  Scaffold(backgroundColor: isDark ? CkColors.neutralX : CkColors.neutralY, ...)
  → Scaffold(backgroundColor: Theme.of(context).scaffoldBackgroundColor, ...)
"""

import re
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
BUY = ROOT / "lib" / "features" / "buy"

# `final bg = isDark ? ... : ...;`  o `final bgColor = ...`
VAR_RE = re.compile(
    r"final\s+(bg|bgColor|scaffoldBg|backgroundColor)\s*=\s*"
    r"isDark\s*\?\s*CkColors\.\w+\s*:\s*CkColors\.\w+\s*;"
)

# Inline en Scaffold(): backgroundColor: isDark ? CkColors.neutralX : CkColors.neutralY,
INLINE_RE = re.compile(
    r"backgroundColor:\s*isDark\s*\?\s*CkColors\.\w+\s*:\s*CkColors\.\w+,"
)


def process(path: Path):
    src = path.read_text(encoding="utf-8")
    new = src
    # Variables (preservar el nombre de la var).
    new = VAR_RE.sub(
        lambda m: f"final {m.group(1)} = Theme.of(context).scaffoldBackgroundColor;",
        new,
    )
    # Inline Scaffold backgroundColor.
    new = INLINE_RE.sub(
        "backgroundColor: Theme.of(context).scaffoldBackgroundColor,",
        new,
    )
    if new != src:
        path.write_text(new, encoding="utf-8")
        return 1
    return 0


def main():
    changed = 0
    for p in BUY.rglob("*.dart"):
        if process(p):
            changed += 1
            print(f"  ✓ {p.relative_to(ROOT)}")
    print(f"\nArchivos modificados en buy/: {changed}")


if __name__ == "__main__":
    main()
