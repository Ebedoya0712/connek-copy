#!/usr/bin/env python3
"""Migra todos los GoogleFonts.X(...) y fontFamily literales a 'GoogleSansFlex'.

Reemplaza:
  GoogleFonts.inter(...)            → TextStyle(fontFamily: 'GoogleSansFlex', ...)
  GoogleFonts.outfit(...)           → TextStyle(fontFamily: 'GoogleSansFlex', ...)
  GoogleFonts.<otros>(...)          → idem
  GoogleFonts.interTextTheme(base)  → base.apply(fontFamily: 'GoogleSansFlex')
  GoogleFonts.getFont('X', ...)     → TextStyle(fontFamily: 'GoogleSansFlex', ...)
  fontFamily: 'Inter|Outfit|Roboto' → fontFamily: 'GoogleSansFlex'

Limpia el import de google_fonts si el archivo ya no lo necesita.
"""

import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
LIB = ROOT / "lib"
EXCLUDE = {"lib/core/theme/ck_tokens.dart"}

CK = "GoogleSansFlex"

# Familias que mapean a GoogleSansFlex.
SANS_FAMILIES = (
    "inter outfit roboto poppins libreFranklin kanit jetBrainsMono "
    "firaCode sourceCodePro"
).split()

# fontFamily literales reemplazables.
LITERAL_FAMILIES = ("Inter", "inter", "Outfit", "outfit", "Roboto", "roboto")

CALL_RE = re.compile(
    r"GoogleFonts\.(" + "|".join(SANS_FAMILIES) + r")\("
)
TEXT_THEME_RE = re.compile(
    r"GoogleFonts\.(" + "|".join(SANS_FAMILIES) + r")TextTheme\(([^)]*)\)"
)
GET_FONT_RE = re.compile(
    r"GoogleFonts\.getFont\(\s*['\"][^'\"]+['\"]\s*,?\s*"
)
LITERAL_RE = re.compile(
    r"fontFamily:\s*['\"](" + "|".join(LITERAL_FAMILIES) + r")['\"]"
)
IMPORT_RE = re.compile(r"^import\s+['\"]package:google_fonts/[^'\"]+['\"];\s*$", re.M)


def migrate_file(path: Path):
    rel = path.relative_to(ROOT).as_posix()
    if rel in EXCLUDE:
        return 0, []
    src = path.read_text(encoding="utf-8")
    original = src
    notes = []

    # 1. GoogleFonts.<sansFamily>TextTheme(base) → base.apply(fontFamily: ...)
    def text_theme_sub(m):
        notes.append("interTextTheme")
        base = m.group(2).strip()
        if not base:
            return f"const TextTheme().apply(fontFamily: '{CK}')"
        return f"({base}).apply(fontFamily: '{CK}')"

    src = TEXT_THEME_RE.sub(text_theme_sub, src)

    # 2. GoogleFonts.getFont('Name', ... → TextStyle(fontFamily: 'GoogleSansFlex', ...
    src = GET_FONT_RE.sub(f"TextStyle(fontFamily: '{CK}', ", src)

    # 3. GoogleFonts.<sansFamily>( → TextStyle(fontFamily: 'GoogleSansFlex',
    def call_sub(m):
        return f"TextStyle(fontFamily: '{CK}', "
    src = CALL_RE.sub(call_sub, src)

    # 4. fontFamily: 'Inter' → fontFamily: 'GoogleSansFlex'
    src = LITERAL_RE.sub(f"fontFamily: '{CK}'", src)

    # 5. Limpiar imports si ya no usa GoogleFonts.
    if "GoogleFonts" not in src:
        src = IMPORT_RE.sub("", src)

    if src != original:
        path.write_text(src, encoding="utf-8")
        return 1, notes
    return 0, notes


def main():
    changed = 0
    notes_count = {}
    for p in LIB.rglob("*.dart"):
        c, notes = migrate_file(p)
        changed += c
        for n in notes:
            notes_count[n] = notes_count.get(n, 0) + 1

    print(f"Archivos modificados: {changed}")
    if notes_count:
        print("Notas:")
        for k, v in notes_count.items():
            print(f"  {k}: {v}")


if __name__ == "__main__":
    main()
