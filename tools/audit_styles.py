#!/usr/bin/env python3
"""Audita estilos del proyecto y genera docs/style-audit.md.

Extrae:
  - Tokens AppPalette.X usados (frecuencia + archivos)
  - Hex inline Color(0xFFxxxxxx) con frecuencia
  - Clustering por proximidad RGB para proponer paleta derivada (CkColors).

Uso: python3 tools/audit_styles.py
"""

import re
import sys
from collections import Counter, defaultdict
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
LIB = ROOT / "lib"
OUT = ROOT / "docs" / "style-audit.md"

EXCLUDE_FILES = {"lib/core/theme/ck_tokens.dart", "lib/core/theme/app_tokens.dart"}

HEX_RE = re.compile(r"Color\(0x([0-9A-Fa-f]{6,8})\)")
PALETTE_RE = re.compile(r"AppPalette\.([a-zA-Z0-9]+)")
FLUTTER_COLORS_RE = re.compile(
    r"Colors\.(black|white|grey|red|blue|green|yellow|orange|purple|pink|amber|teal|cyan|indigo|lime|brown)\b"
)


def hex_to_rgb(h):
    if len(h) == 8:
        h = h[2:]  # drop alpha
    return tuple(int(h[i : i + 2], 16) for i in (0, 2, 4))


def rgb_distance(a, b):
    return sum((x - y) ** 2 for x, y in zip(a, b)) ** 0.5


def cluster_hex(counts, threshold=30):
    """Agrupa hex similares (RGB distance < threshold). Devuelve lista de
    clusters ordenados por peso total (suma de frecuencias)."""
    items = [(h, c, hex_to_rgb(h)) for h, c in counts.items()]
    items.sort(key=lambda x: -x[1])
    clusters = []
    for h, c, rgb in items:
        placed = False
        for cl in clusters:
            if rgb_distance(rgb, cl["centroid"]) < threshold:
                cl["members"].append((h, c))
                cl["weight"] += c
                # recalc centroid weighted
                total = sum(cm[1] for cm in cl["members"])
                cl["centroid"] = tuple(
                    sum(hex_to_rgb(m[0])[i] * m[1] for m in cl["members"]) / total
                    for i in range(3)
                )
                placed = True
                break
        if not placed:
            clusters.append({"centroid": rgb, "members": [(h, c)], "weight": c})
    clusters.sort(key=lambda x: -x["weight"])
    return clusters


def name_cluster(centroid):
    """Heurística simple para asignar un nombre semántico al cluster."""
    r, g, b = centroid
    # neutrales (varianza baja)
    if max(r, g, b) - min(r, g, b) < 15:
        avg = (r + g + b) / 3
        if avg > 240:
            return "neutral.white"
        if avg > 220:
            return "neutral.50"
        if avg > 190:
            return "neutral.100"
        if avg > 150:
            return "neutral.300"
        if avg > 110:
            return "neutral.500"
        if avg > 70:
            return "neutral.700"
        if avg > 30:
            return "neutral.800"
        return "neutral.900/black"

    # cromáticos: dominant channel
    if r > g and r > b:
        if g > 100 and b < 80:
            return "warning/amber"
        if b > 100:
            return "accent.pink"
        return "feedback.error"
    if g > r and g > b:
        return "feedback.success"
    if b > r and b > g:
        if r > 90:
            return "accent.violet/indigo"
        return "primary.blue"
    return "neutral.mid"


def main():
    hex_counts = Counter()
    hex_files = defaultdict(set)
    palette_counts = Counter()
    palette_files = defaultdict(set)
    flutter_counts = Counter()
    flutter_files = defaultdict(set)

    total_files = 0
    for path in LIB.rglob("*.dart"):
        rel = path.relative_to(ROOT).as_posix()
        if rel in EXCLUDE_FILES:
            continue
        total_files += 1
        src = path.read_text(encoding="utf-8", errors="ignore")
        for m in HEX_RE.finditer(src):
            h = m.group(1).upper()
            hex_counts[h] += 1
            hex_files[h].add(rel)
        for m in PALETTE_RE.finditer(src):
            tok = m.group(1)
            palette_counts[tok] += 1
            palette_files[tok].add(rel)
        for m in FLUTTER_COLORS_RE.finditer(src):
            tok = m.group(1)
            flutter_counts[tok] += 1
            flutter_files[tok].add(rel)

    clusters = cluster_hex(hex_counts, threshold=30)

    OUT.parent.mkdir(parents=True, exist_ok=True)
    lines = []
    push = lines.append

    push("# Style audit — Connek")
    push("")
    push(f"Archivos `.dart` analizados (excluyendo tokens): **{total_files}**")
    push(
        f"- Hex inline distintos: **{len(hex_counts)}** | total ocurrencias: **{sum(hex_counts.values())}**"
    )
    push(
        f"- Tokens `AppPalette.*` distintos: **{len(palette_counts)}** | total ocurrencias: **{sum(palette_counts.values())}**"
    )
    push(
        f"- `Colors.*` literal: **{len(flutter_counts)}** distintos | total: **{sum(flutter_counts.values())}**"
    )
    push(f"- Clusters detectados (RGB distance < 30): **{len(clusters)}**")
    push("")

    push("## 1. Tokens `AppPalette.*` en uso")
    push("")
    push("| Token | Refs | Archivos |")
    push("|---|---:|---:|")
    for tok, n in palette_counts.most_common():
        push(f"| `AppPalette.{tok}` | {n} | {len(palette_files[tok])} |")
    push("")

    push("## 2. `Colors.*` literal de Flutter en uso")
    push("")
    push("Estos también violan la regla del design system. Deben mapearse a `CkColors`.")
    push("")
    push("| `Colors.X` | Refs | Archivos |")
    push("|---|---:|---:|")
    for tok, n in flutter_counts.most_common():
        push(f"| `Colors.{tok}` | {n} | {len(flutter_files[tok])} |")
    push("")

    push("## 3. Clusters hex propuestos para `CkColors`")
    push("")
    push(
        "Cada cluster agrupa hex con distancia RGB < 30. El centroide es el promedio "
        "ponderado por frecuencia. El nombre es una sugerencia heurística — tú decides "
        "el nombre final del token en el Figma."
    )
    push("")
    push("| # | Nombre sugerido | Centroide | Peso | Miembros |")
    push("|---:|---|---|---:|---|")
    for i, cl in enumerate(clusters[:60], 1):
        r, g, b = (int(round(x)) for x in cl["centroid"])
        centroid_hex = f"#{r:02X}{g:02X}{b:02X}"
        name = name_cluster(cl["centroid"])
        members_str = ", ".join(f"#{h[-6:]} ({c})" for h, c in cl["members"][:6])
        if len(cl["members"]) > 6:
            members_str += f", … (+{len(cl['members']) - 6})"
        push(f"| {i} | `{name}` | `{centroid_hex}` | {cl['weight']} | {members_str} |")
    push("")
    if len(clusters) > 60:
        push(f"_… {len(clusters) - 60} clusters adicionales omitidos por brevedad._")
        push("")

    push("## 4. Top 30 hex individuales más usados")
    push("")
    push("| Hex | Refs | Archivos donde aparece (top 3) |")
    push("|---|---:|---|")
    for h, n in hex_counts.most_common(30):
        files = sorted(hex_files[h])[:3]
        push(f"| `#{h[-6:]}` | {n} | {', '.join(files)} |")
    push("")

    push("## 5. Propuesta de paleta derivada (`CkColors`)")
    push("")
    push("Dart sugerido — copiar/pegar al `ck_tokens.dart` después de validar nombres:")
    push("")
    push("```dart")
    push("class CkColors {")
    push("  CkColors._();")
    for i, cl in enumerate(clusters[:25], 1):
        r, g, b = (int(round(x)) for x in cl["centroid"])
        centroid_hex = f"{r:02X}{g:02X}{b:02X}"
        suggested = name_cluster(cl["centroid"]).replace(".", "").replace("/", "Or")
        push(f"  static const Color {suggested}{i} = Color(0xFF{centroid_hex}); // peso={cl['weight']}")
    push("}")
    push("```")
    push("")

    OUT.write_text("\n".join(lines), encoding="utf-8")
    print(f"OK: {OUT}")
    print(
        f"  {total_files} archivos · {sum(hex_counts.values())} hex · "
        f"{sum(palette_counts.values())} AppPalette · {sum(flutter_counts.values())} Colors.* · "
        f"{len(clusters)} clusters"
    )


if __name__ == "__main__":
    main()
