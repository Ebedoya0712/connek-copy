#!/usr/bin/env python3
"""Forza CkColors.neutral900 como dark bg en TODOS los `final bg = isDark ?`
y `final scaffoldBg = isDark ?` patterns dentro de pages/views.

Ej:  final bg = isDark ? CkColors.neutral800 : CkColors.neutral50;
     →           ↓
     final bg = isDark ? CkColors.neutral900 : CkColors.neutral50;
"""

import re
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
LIB = ROOT / "lib"
TARGET_DIRS = ("pages", "views", "presentation/pages", "presentation/views")

# Match el lado dark del ternario.
PATTERN = re.compile(
    r"isDark\s*\?\s*CkColors\.neutral(800|1000)\b"
)

# También Scaffold(backgroundColor: CkColors.neutral800) directos.
SCAFFOLD = re.compile(
    r"(\bScaffold\([^)]*backgroundColor:\s*)CkColors\.neutral(800|1000)\b"
)


def process(path: Path):
    rel = path.relative_to(ROOT).as_posix()
    if not any(f"/{d}/" in rel for d in TARGET_DIRS):
        return 0
    src = path.read_text(encoding="utf-8")
    new = PATTERN.sub("isDark ? CkColors.neutral900", src)
    new = SCAFFOLD.sub(r"\1CkColors.neutral900", new)
    if new != src:
        path.write_text(new, encoding="utf-8")
        diff = sum(1 for a, b in zip(src.splitlines(), new.splitlines()) if a != b)
        return diff
    return 0


def main():
    total = 0
    files = 0
    for p in LIB.rglob("*.dart"):
        n = process(p)
        if n > 0:
            files += 1
            total += n
            print(f"  {p.relative_to(ROOT)} → {n} líneas")
    print(f"\nArchivos: {files} · líneas: {total}")


if __name__ == "__main__":
    main()
