#!/usr/bin/env python3
"""Migración masiva de estilos a CkColors.

Reemplaza:
  - AppPalette.X            → CkColors.Y           (mapping tabla)
  - Color(0xFFxxxxxx)       → CkColors.Y           (nearest match RGB)
  - Colors.X (literal)      → CkColors.Y           (mapping tabla)
  - Colors.X[NNN]           → CkColors.Y           (mapping shade)
  - Colors.X.shade(NNN)     → CkColors.Y

Auto-añade `import 'package:connek_frontend/core/theme/ck_tokens.dart';`
si el archivo termina usando CkColors y no lo importaba.

Uso:
  python3 tools/migrate_to_ck.py --dry-run        # solo reporte
  python3 tools/migrate_to_ck.py                  # aplica cambios
  python3 tools/migrate_to_ck.py --file PATH      # un solo archivo
"""

import argparse
import re
import sys
from collections import Counter
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
LIB = ROOT / "lib"
TOKENS_FILE = "lib/core/theme/ck_tokens.dart"
LEGACY_TOKENS_FILE = "lib/core/theme/app_tokens.dart"
EXCLUDE = {TOKENS_FILE, LEGACY_TOKENS_FILE}
CK_IMPORT = "import 'package:connek_frontend/core/theme/ck_tokens.dart';"

# ─────────────────────────────────────────────────────────────────────────────
# Catálogo CkColors (hex → token). Espejo de ck_tokens.dart.
# ─────────────────────────────────────────────────────────────────────────────

CK_COLORS = {
    # primary
    "E8EDFE": "primary50", "C3CFFC": "primary100", "87A0F8": "primary200",
    "4B70F5": "primary300", "2D52F0": "primary400", "1641D5": "primary500",
    "1335B8": "primary600", "0F2A95": "primary700", "0B2073": "primary800",
    "07154D": "primary900",
    # secondary
    "F5F3FF": "secondary50", "EDE9FE": "secondary100", "DDD6FE": "secondary200",
    "C4B5FD": "secondary300", "A78BFA": "secondary400", "8B5CF6": "secondary500",
    "7C3AED": "secondary600", "6D28D9": "secondary700", "5B21B6": "secondary800",
    "4C1D95": "secondary900",
    # neutral
    "FFFFFF": "neutral0", "F8FAFC": "neutral50", "F1F5F9": "neutral100",
    "E2E8F0": "neutral200", "CBD5E1": "neutral300", "94A3B8": "neutral400",
    "64748B": "neutral500", "475569": "neutral600", "334155": "neutral700",
    "1E293B": "neutral800", "0F172A": "neutral900", "000000": "neutral1000",
    # success
    "F0FDF4": "success50", "DCFCE7": "success100", "BBF7D0": "success200",
    "86EFAC": "success300", "4ADE80": "success400", "22C55E": "success500",
    "16A34A": "success600", "15803D": "success700", "166534": "success800",
    "14532D": "success900",
    # warning
    "FFFBEB": "warning50", "FEF3C7": "warning100", "FDE68A": "warning200",
    "FCD34D": "warning300", "FBBF24": "warning400", "F59E0B": "warning500",
    "D97706": "warning600", "B45309": "warning700", "92400E": "warning800",
    "78350F": "warning900",
    # error
    "FEF2F2": "error50", "FEE2E2": "error100", "FECACA": "error200",
    "FCA5A5": "error300", "F87171": "error400", "EF4444": "error500",
    "DC2626": "error600", "B91C1C": "error700", "991B1B": "error800",
    "7F1D1D": "error900",
    # info
    "EFF6FF": "info50", "DBEAFE": "info100", "BFDBFE": "info200",
    "93C5FD": "info300", "60A5FA": "info400", "3B82F6": "info500",
    "2563EB": "info600", "1D4ED8": "info700", "1E40AF": "info800",
    "1E3A8A": "info900",
}

# ─────────────────────────────────────────────────────────────────────────────
# Mapeos directos
# ─────────────────────────────────────────────────────────────────────────────

APPPALETTE_MAP = {
    "white": "neutral0", "black": "neutral1000",
    "neutral50": "neutral50", "neutral100": "neutral100", "neutral200": "neutral200",
    "neutral300": "neutral300", "neutral400": "neutral400", "neutral500": "neutral500",
    "neutral600": "neutral600", "neutral700": "neutral700", "neutral800": "neutral800",
    "neutral900": "neutral900",
    "blue50": "info50", "blue100": "info100", "blue400": "info400",
    "blue500": "info500", "blue600": "info600", "blueAccent": "info500",
    "navy950": "neutral900", "navy900": "neutral900", "navy800": "primary800",
    "navy700": "primary700",
    "purple950": "secondary900", "purple900": "secondary900",
    "purple800": "secondary800", "purple600": "secondary600",
    "green400": "success400", "green500": "success500", "green600": "success600",
    "red400": "error400", "red500": "error500",
    "amber400": "warning400", "amber500": "warning500",
}

# Colors.X literal de Flutter → CkColors. transparent queda fuera (permitido).
COLORS_BASE_MAP = {
    "white": "neutral0", "black": "neutral1000", "grey": "neutral500",
    "red": "error500", "green": "success500", "blue": "info500",
    "amber": "warning500", "orange": "warning500", "purple": "secondary500",
    "teal": "success500", "indigo": "primary500", "lime": "success400",
    "brown": "neutral700", "yellow": "warning400", "pink": "secondary400",
    "cyan": "info400",
}

# Colors.X[NNN] / Colors.X.shadeNNN → CkColors. Solo grey por ahora (lo más usado).
COLORS_SHADE_MAP = {
    "grey": {
        "50": "neutral50", "100": "neutral100", "200": "neutral200",
        "300": "neutral300", "400": "neutral400", "500": "neutral500",
        "600": "neutral600", "700": "neutral700", "800": "neutral800",
        "900": "neutral900",
    },
    "red": {
        "50": "error50", "100": "error100", "200": "error200", "300": "error300",
        "400": "error400", "500": "error500", "600": "error600", "700": "error700",
        "800": "error800", "900": "error900",
    },
    "blue": {
        "50": "info50", "100": "info100", "200": "info200", "300": "info300",
        "400": "info400", "500": "info500", "600": "info600", "700": "info700",
        "800": "info800", "900": "info900",
    },
    "green": {
        "50": "success50", "100": "success100", "200": "success200", "300": "success300",
        "400": "success400", "500": "success500", "600": "success600", "700": "success700",
        "800": "success800", "900": "success900",
    },
    "amber": {
        "50": "warning50", "100": "warning100", "200": "warning200", "300": "warning300",
        "400": "warning400", "500": "warning500", "600": "warning600", "700": "warning700",
        "800": "warning800", "900": "warning900",
    },
    "purple": {
        "50": "secondary50", "100": "secondary100", "200": "secondary200",
        "300": "secondary300", "400": "secondary400", "500": "secondary500",
        "600": "secondary600", "700": "secondary700", "800": "secondary800",
        "900": "secondary900",
    },
    "indigo": {
        "50": "primary50", "100": "primary100", "200": "primary200", "300": "primary300",
        "400": "primary400", "500": "primary500", "600": "primary600", "700": "primary700",
        "800": "primary800", "900": "primary900",
    },
    "orange": {
        "50": "warning50", "100": "warning100", "200": "warning200", "300": "warning300",
        "400": "warning400", "500": "warning500", "600": "warning600", "700": "warning700",
        "800": "warning800", "900": "warning900",
    },
    "teal": {
        "50": "success50", "100": "success100", "200": "success200", "300": "success300",
        "400": "success400", "500": "success500", "600": "success600", "700": "success700",
        "800": "success800", "900": "success900",
    },
    "cyan": {
        "50": "info50", "100": "info100", "200": "info200", "300": "info300",
        "400": "info400", "500": "info500", "600": "info600", "700": "info700",
        "800": "info800", "900": "info900",
    },
    "pink": {
        "50": "secondary50", "100": "secondary100", "200": "secondary200",
        "300": "secondary300", "400": "secondary400", "500": "secondary500",
        "600": "secondary600", "700": "secondary700", "800": "secondary800",
        "900": "secondary900",
    },
    "yellow": {
        "50": "warning50", "100": "warning100", "200": "warning200", "300": "warning300",
        "400": "warning400", "500": "warning500", "600": "warning600", "700": "warning700",
        "800": "warning800", "900": "warning900",
    },
}

# Overrides explícitos para hex frecuentes que están lejos del centroide más
# cercano pero tienen un destino semántico obvio (emerald → success, sky → info,
# teal → info, pink → secondary, etc.). Sobreescribe al nearest-match.
HEX_OVERRIDES = {
    # Emerald (Tailwind) → success
    "10B981": "success500", "059669": "success600", "047857": "success700",
    "065F46": "success800", "064E3B": "success900", "ECFDF5": "success50",
    "D1FAE5": "success100", "A7F3D0": "success200", "6EE7B7": "success300",
    "34D399": "success400", "10A37F": "success600",
    # Teal → success (más cálido) o info — uso success por ser usado para "ok/conexión"
    "14B8A6": "success500", "0D9488": "success600", "0F766E": "success700",
    "115E59": "success800", "134E4A": "success900", "F0FDFA": "success50",
    "CCFBF1": "success100", "99F6E4": "success200", "5EEAD4": "success300",
    "2DD4BF": "success400", "249689": "success600",
    # Sky / Cyan → info
    "0EA5E9": "info500", "0284C7": "info600", "0369A1": "info700",
    "075985": "info800", "0C4A6E": "info900", "F0F9FF": "info50",
    "E0F2FE": "info100", "BAE6FD": "info200", "7DD3FC": "info300",
    "38BDF8": "info400", "06B6D4": "info500", "0891B2": "info600",
    "0063FB": "info600", "1573FF": "info500", "007AFF": "info500",
    "1A73E8": "info600", "3498DB": "info500", "4F87C9": "info400",
    # Pink / Fuchsia / Rose → secondary
    "EC4899": "secondary500", "DB2777": "secondary600", "BE185D": "secondary700",
    "9D174D": "secondary800", "831843": "secondary900", "FDF2F8": "secondary50",
    "FCE7F3": "secondary100", "FBCFE8": "secondary200", "F9A8D4": "secondary300",
    "F472B6": "secondary400", "FF66CC": "secondary400",
    # Orange (Tailwind) → warning
    "F97316": "warning500", "EA580C": "warning600", "C2410C": "warning700",
    "9A3412": "warning800", "7C2D12": "warning900", "FFF7ED": "warning50",
    "FFEDD5": "warning100", "FED7AA": "warning200", "FDBA74": "warning300",
    "FB923C": "warning400", "FF9966": "warning400", "FB8C00": "warning500",
    # Yellow → warning
    "EAB308": "warning500", "CA8A04": "warning600", "F9A825": "warning500",
    # Red puros / coral
    "FF0000": "error500", "FF4B4B": "error400", "FF5252": "error400",
    "F43F5E": "error500", "E11D48": "error600", "EA4335": "error500",
    # Greens menos comunes
    "00C853": "success500", "25D366": "success500", "1FC16B": "success500",
    "00FFCC": "success300", "02D39A": "success500", "84CC16": "success400",
    # Indigo / brand purples
    "6B4EFF": "primary500", "6C63FF": "primary500", "7C5CFF": "primary400",
    "8B92A1": "neutral500", "8896A6": "neutral500", "9AA0A6": "neutral400",
    # Slate/zinc/stone neutrals
    "9CA3AF": "neutral400", "A1A1AA": "neutral400", "D4D4D8": "neutral300",
    "E4E4E7": "neutral200", "F4F4F5": "neutral100", "FAFAFA": "neutral50",
    "F3F4F6": "neutral100", "E5E7EB": "neutral200", "374151": "neutral700",
    "3F3F46": "neutral700", "27272A": "neutral800", "18181B": "neutral900",
    "09090B": "neutral900", "0A0A0A": "neutral900", "0B0F19": "neutral900",
    "F9FAFB": "neutral50", "6B7280": "neutral500", "71717A": "neutral500",
    "9CA3AF": "neutral400", "6B6B6B": "neutral500", "B4B4B4": "neutral400",
    "717182": "neutral500", "1A1A2E": "neutral900", "1F2937": "neutral800",
    "1A1A1A": "neutral900", "1A1D21": "neutral800", "1A1D23": "neutral800",
    "1C1F26": "neutral800", "0D0F11": "neutral900", "0A1628": "neutral900",
    "0B1220": "neutral900", "080A10": "neutral900", "020617": "neutral900",
    "1E1B4B": "primary900", "4B39EF": "primary500", "515BD4": "primary500",
    "4A2C40": "neutral800", "12325A": "primary800", "252D45": "neutral800",
    "F1F2F5": "neutral100", "F8FAFC": "neutral50", "F1F5F9": "neutral100",
    "94A3B8": "neutral400", "64748B": "neutral500", "475569": "neutral600",
    "334155": "neutral700",
}

# ─────────────────────────────────────────────────────────────────────────────
# Helpers
# ─────────────────────────────────────────────────────────────────────────────


def hex_to_rgb(h):
    h = h.upper()
    if len(h) == 8:
        h = h[2:]
    return tuple(int(h[i : i + 2], 16) for i in (0, 2, 4))


def rgb_distance(a, b):
    return sum((x - y) ** 2 for x, y in zip(a, b)) ** 0.5


# Pre-compute Ck color RGB for nearest-match.
CK_RGB = {hex_to_rgb(h): name for h, name in CK_COLORS.items()}


def nearest_ck(hex_str):
    """Returns CkColors.name (string) closest to the given hex."""
    target = hex_to_rgb(hex_str)
    best_name = None
    best_dist = float("inf")
    for rgb, name in CK_RGB.items():
        d = rgb_distance(target, rgb)
        if d < best_dist:
            best_dist = d
            best_name = name
    return best_name, best_dist


# ─────────────────────────────────────────────────────────────────────────────
# Sustitutores
# ─────────────────────────────────────────────────────────────────────────────

HEX_RE = re.compile(r"(?:const\s+)?Color\(0x([0-9A-Fa-f]{6,8})\)")
APPPALETTE_RE = re.compile(r"\bAppPalette\.([a-zA-Z0-9]+)\b")
COLORS_INDEXED_RE = re.compile(r"\bColors\.([a-zA-Z]+)\[(\d{2,3})\]")
COLORS_SHADE_RE = re.compile(r"\bColors\.([a-zA-Z]+)\.shade(\d{2,3})\b")
COLORS_LITERAL_RE = re.compile(
    r"\bColors\.(black|white|grey|red|blue|green|yellow|orange|purple|pink|amber|teal|cyan|indigo|lime|brown)\b"
)


def replace_hex(src, stats):
    def sub(m):
        hex_raw = m.group(1).upper()
        # Preservar alpha si existe (8 chars).
        if len(hex_raw) == 8 and not hex_raw.startswith("FF"):
            stats["hex_with_alpha"] += 1
            return m.group(0)  # no migrar — usuario debe decidir alpha vs withValues
        rgb_hex = hex_raw[-6:]
        if rgb_hex in CK_COLORS:
            stats["hex_exact"] += 1
            return f"CkColors.{CK_COLORS[rgb_hex]}"
        if rgb_hex in HEX_OVERRIDES:
            stats["hex_override"] += 1
            return f"CkColors.{HEX_OVERRIDES[rgb_hex]}"
        name, dist = nearest_ck(rgb_hex)
        if dist <= 50:
            stats["hex_nearest_ok"] += 1
            return f"CkColors.{name}"
        stats[f"hex_far_{rgb_hex}"] += 1
        # Demasiado lejos: dejar como está y reportar.
        return m.group(0)

    return HEX_RE.sub(sub, src)


def replace_apppalette(src, stats):
    def sub(m):
        tok = m.group(1)
        ck = APPPALETTE_MAP.get(tok)
        if ck:
            stats["apppalette_ok"] += 1
            return f"CkColors.{ck}"
        stats[f"apppalette_unknown_{tok}"] += 1
        return m.group(0)

    return APPPALETTE_RE.sub(sub, src)


def replace_colors_indexed(src, stats):
    def sub(m):
        base = m.group(1).lower()
        shade = m.group(2)
        ck = COLORS_SHADE_MAP.get(base, {}).get(shade)
        if ck:
            stats["colors_indexed_ok"] += 1
            return f"CkColors.{ck}"
        stats[f"colors_indexed_unknown_{base}{shade}"] += 1
        return m.group(0)

    return COLORS_INDEXED_RE.sub(sub, src)


def replace_colors_shade(src, stats):
    def sub(m):
        base = m.group(1).lower()
        shade = m.group(2)
        ck = COLORS_SHADE_MAP.get(base, {}).get(shade)
        if ck:
            stats["colors_shade_ok"] += 1
            return f"CkColors.{ck}"
        stats[f"colors_shade_unknown_{base}{shade}"] += 1
        return m.group(0)

    return COLORS_SHADE_RE.sub(sub, src)


def replace_colors_literal(src, stats):
    def sub(m):
        base = m.group(1).lower()
        ck = COLORS_BASE_MAP.get(base)
        if ck:
            stats["colors_literal_ok"] += 1
            return f"CkColors.{ck}"
        return m.group(0)

    return COLORS_LITERAL_RE.sub(sub, src)


def ensure_import(src, stats):
    if "CkColors" not in src and "CkSpacing" not in src and "CkRadius" not in src and "CkTypography" not in src:
        return src
    if CK_IMPORT in src:
        return src
    stats["import_added"] += 1
    # Insertar después del primer bloque de imports flutter/material.
    lines = src.splitlines(keepends=True)
    insert_at = 0
    for i, line in enumerate(lines):
        if line.startswith("import "):
            insert_at = i + 1
    if insert_at == 0:
        return CK_IMPORT + "\n" + src
    lines.insert(insert_at, CK_IMPORT + "\n")
    return "".join(lines)


# ─────────────────────────────────────────────────────────────────────────────
# Main
# ─────────────────────────────────────────────────────────────────────────────


def migrate_file(path: Path, dry_run: bool, global_stats: Counter):
    rel = path.relative_to(ROOT).as_posix()
    if rel in EXCLUDE:
        return
    src = path.read_text(encoding="utf-8")
    original = src
    file_stats = Counter()

    src = replace_apppalette(src, file_stats)
    src = replace_colors_indexed(src, file_stats)
    src = replace_colors_shade(src, file_stats)
    src = replace_colors_literal(src, file_stats)
    src = replace_hex(src, file_stats)
    src = ensure_import(src, file_stats)

    if src != original:
        global_stats.update(file_stats)
        global_stats["files_changed"] += 1
        if not dry_run:
            path.write_text(src, encoding="utf-8")
        else:
            print(f"[dry] {rel}: {sum(v for k, v in file_stats.items() if not k.startswith('hex_far_') and not k.endswith('_unknown'))}")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--dry-run", action="store_true")
    ap.add_argument("--file", default=None, help="solo este archivo (relativo a repo root)")
    args = ap.parse_args()

    stats = Counter()

    if args.file:
        targets = [ROOT / args.file]
    else:
        targets = list(LIB.rglob("*.dart"))

    for p in targets:
        if not p.exists():
            print(f"skip (no existe): {p}")
            continue
        migrate_file(p, args.dry_run, stats)

    print()
    print("─" * 60)
    print(f"MODE: {'DRY-RUN' if args.dry_run else 'APPLIED'}")
    print(f"Archivos modificados: {stats['files_changed']}")
    print(f"Imports añadidos:     {stats['import_added']}")
    print(f"AppPalette migrados:  {stats['apppalette_ok']}")
    print(f"Hex exactos:          {stats['hex_exact']}")
    print(f"Hex overrides:        {stats['hex_override']}")
    print(f"Hex nearest (≤50):    {stats['hex_nearest_ok']}")
    print(f"Hex con alpha (skip): {stats['hex_with_alpha']}")
    print(f"Colors[NNN] migrados: {stats['colors_indexed_ok']}")
    print(f"Colors.shadeNNN:      {stats['colors_shade_ok']}")
    print(f"Colors.X literal:     {stats['colors_literal_ok']}")
    print()
    # Reportar lejanos para revisión manual.
    far = sorted(
        (k.replace("hex_far_", ""), v) for k, v in stats.items() if k.startswith("hex_far_")
    )
    if far:
        print(f"⚠ {len(far)} hex distintos sin match cercano (dist > 30) — revisión manual:")
        for h, c in sorted(far, key=lambda x: -x[1])[:30]:
            print(f"   #{h}: {c}x")
    unknown = sorted(
        (k, v) for k, v in stats.items() if "_unknown" in k
    )
    if unknown:
        print(f"⚠ {len(unknown)} tokens sin mapping:")
        for k, v in unknown[:20]:
            print(f"   {k}: {v}x")


if __name__ == "__main__":
    main()
