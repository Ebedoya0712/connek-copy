#!/usr/bin/env python3
"""Remueve overrides de Scaffold(backgroundColor: dark) en pages/views.

Solo actúa sobre Scaffold(...) cuyo backgroundColor sea un neutral oscuro
(neutral800/900/1000). Deja Colors.transparent y otros colores intactos.
"""

import re
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
LIB = ROOT / "lib"

DARK_TOKENS = ("CkColors.neutral800", "CkColors.neutral900", "CkColors.neutral1000")
TARGET_DIRS = ("pages", "views")

# Match ' Scaffold( ... backgroundColor: CkColors.neutralN, ... '
# Realistically just delete the backgroundColor line if within 8 lines after Scaffold(
SCAFFOLD_OPEN = re.compile(r"\bScaffold\s*\(")
BG_LINE = re.compile(
    r"^(\s*)backgroundColor:\s*(CkColors\.neutral(?:800|900|1000))\s*,\s*$"
)


def process(path: Path):
    rel = path.relative_to(ROOT).as_posix()
    if not any(f"/{d}/" in rel for d in TARGET_DIRS):
        return 0
    src = path.read_text(encoding="utf-8")
    lines = src.splitlines(keepends=True)
    out = []
    inside_scaffold = 0  # depth counter
    removed = 0
    for line in lines:
        # Track Scaffold open depth (rough — counts lines after Scaffold( within 12 lines).
        if SCAFFOLD_OPEN.search(line):
            inside_scaffold = 12
        if inside_scaffold > 0 and BG_LINE.match(line):
            removed += 1
            inside_scaffold -= 1
            continue  # skip this line
        if inside_scaffold > 0:
            inside_scaffold -= 1
        out.append(line)
    if removed:
        path.write_text("".join(out), encoding="utf-8")
    return removed


def main():
    total = 0
    files = 0
    for p in LIB.rglob("*.dart"):
        n = process(p)
        if n > 0:
            files += 1
            total += n
            print(f"  {p.relative_to(ROOT)} → -{n}")
    print(f"\nArchivos modificados: {files} · líneas removidas: {total}")


if __name__ == "__main__":
    main()
