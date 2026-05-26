#!/usr/bin/env python3
"""Migra Colors.whiteN / Colors.blackN (alpha shades de Flutter) a CkColors
con .withValues(alpha:).

Mappings (Flutter → Ck):
  Colors.white10  → CkColors.neutral0.withValues(alpha: 0.10)
  Colors.white12  → CkColors.neutral0.withValues(alpha: 0.12)
  Colors.white24  → CkColors.neutral0.withValues(alpha: 0.24)
  Colors.white30  → CkColors.neutral0.withValues(alpha: 0.30)
  Colors.white38  → CkColors.neutral0.withValues(alpha: 0.38)
  Colors.white54  → CkColors.neutral0.withValues(alpha: 0.54)
  Colors.white60  → CkColors.neutral0.withValues(alpha: 0.60)
  Colors.white70  → CkColors.neutral0.withValues(alpha: 0.70)

  Colors.black12  → CkColors.neutral1000.withValues(alpha: 0.12)
  Colors.black26  → CkColors.neutral1000.withValues(alpha: 0.26)
  Colors.black38  → CkColors.neutral1000.withValues(alpha: 0.38)
  Colors.black45  → CkColors.neutral1000.withValues(alpha: 0.45)
  Colors.black54  → CkColors.neutral1000.withValues(alpha: 0.54)
  Colors.black87  → CkColors.neutral1000.withValues(alpha: 0.87)
"""

import re
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
LIB = ROOT / "lib"
EXCLUDE = {"lib/core/theme/ck_tokens.dart", "lib/core/theme/app_tokens.dart"}
CK_IMPORT = "import 'package:connek_frontend/core/theme/ck_tokens.dart';"

# Suffixes válidos según la doc de Flutter Colors.
WHITE_SUFFIXES = ("10", "12", "24", "30", "38", "54", "60", "70")
BLACK_SUFFIXES = ("12", "26", "38", "45", "54", "87")

WHITE_RE = re.compile(r"\bColors\.white(" + "|".join(WHITE_SUFFIXES) + r")\b")
BLACK_RE = re.compile(r"\bColors\.black(" + "|".join(BLACK_SUFFIXES) + r")\b")


def to_alpha(suffix: str) -> str:
    # 70 → 0.70, 12 → 0.12, etc.
    if len(suffix) == 1:
        return f"0.0{suffix}"
    return f"0.{suffix}"


def replace(src: str) -> str:
    src = WHITE_RE.sub(
        lambda m: f"CkColors.neutral0.withValues(alpha: {to_alpha(m.group(1))})",
        src,
    )
    src = BLACK_RE.sub(
        lambda m: f"CkColors.neutral1000.withValues(alpha: {to_alpha(m.group(1))})",
        src,
    )
    return src


def ensure_import(src: str) -> str:
    if "CkColors" not in src:
        return src
    if CK_IMPORT in src:
        return src
    lines = src.splitlines(keepends=True)
    insert_at = 0
    for i, line in enumerate(lines):
        if line.startswith("import "):
            insert_at = i + 1
        # Stop scanning past first non-import block.
        elif insert_at > 0 and line.strip() and not line.startswith("import "):
            break
    if insert_at == 0:
        return CK_IMPORT + "\n" + src
    lines.insert(insert_at, CK_IMPORT + "\n")
    return "".join(lines)


def main():
    changed = 0
    refs = 0
    for p in LIB.rglob("*.dart"):
        rel = p.relative_to(ROOT).as_posix()
        if rel in EXCLUDE:
            continue
        src = p.read_text(encoding="utf-8")
        # Skip part-of files (no imports allowed).
        if re.search(r"^part of ", src, re.M):
            new = replace(src)
        else:
            new = ensure_import(replace(src))
        if new != src:
            count = len(WHITE_RE.findall(src)) + len(BLACK_RE.findall(src))
            refs += count
            changed += 1
            p.write_text(new, encoding="utf-8")
    print(f"Archivos modificados: {changed}")
    print(f"Refs migradas: {refs}")


if __name__ == "__main__":
    main()
