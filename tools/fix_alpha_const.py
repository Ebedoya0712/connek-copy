#!/usr/bin/env python3
"""Convierte CkColors.neutral{0,1000}.withValues(alpha: 0.NN) → CkColors.{whiteNN,blackNN}
const-safe. Resuelve los errores `Methods can't be invoked in constant expressions`.
"""

import re
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
LIB = ROOT / "lib"
EXCLUDE = {"lib/core/theme/ck_tokens.dart"}

WHITE_RE = re.compile(
    r"CkColors\.neutral0\.withValues\(\s*alpha:\s*0\.(10|12|24|30|38|54|60|70)\s*\)"
)
BLACK_RE = re.compile(
    r"CkColors\.neutral1000\.withValues\(\s*alpha:\s*0\.(12|26|38|45|54|87)\s*\)"
)


def main():
    changed = 0
    refs = 0
    for p in LIB.rglob("*.dart"):
        rel = p.relative_to(ROOT).as_posix()
        if rel in EXCLUDE:
            continue
        src = p.read_text(encoding="utf-8")
        new = WHITE_RE.sub(lambda m: f"CkColors.white{m.group(1)}", src)
        new = BLACK_RE.sub(lambda m: f"CkColors.black{m.group(1)}", new)
        if new != src:
            count = len(WHITE_RE.findall(src)) + len(BLACK_RE.findall(src))
            refs += count
            changed += 1
            p.write_text(new, encoding="utf-8")
    print(f"Archivos: {changed} · Refs: {refs}")


if __name__ == "__main__":
    main()
