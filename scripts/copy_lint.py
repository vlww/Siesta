"""User-facing strings over 6 words fail (scripts/check_copy.sh). Alert and call text is allow-listed.

Swift: every string literal that reads like copy (starts with a capital letter or an interpolation and has
a space). Console: JSX text and capitalized string literals in src/ (the /presenter page is excluded).
An interpolation like \\(x) or {x} counts as one word.
"""
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
MAX = 6
ALLOW = [l.strip() for l in (ROOT / "scripts/copy_allow.txt").read_text().splitlines()
         if l.strip() and not l.startswith("#")]


def words(s: str) -> int:
    s = re.sub(r"\\\((?:[^()]|\([^()]*\))*\)", "X", s)   # Swift \(…)
    s = re.sub(r"\{[^{}]*\}", "X", s)                     # JSX {…}
    s = re.sub(r"\$\{[^{}]*\}", "X", s)
    return len([w for w in re.split(r"\s+", s.strip()) if re.search(r"[A-Za-z0-9X]", w)])


def copy_like(s: str) -> bool:
    t = s.strip()
    if " " not in t or "%" in t or "://" in t or t.startswith(("siesta ", "yyyy", "-")):
        return False
    return bool(re.match(r"^(\\\(|[A-Z“\"'])", t))


def allowed(s: str) -> bool:
    return any(a in s for a in ALLOW)


bad = []
for f in list((ROOT / "app/ios/Siesta").rglob("*.swift")) + list((ROOT / "app/ios/SiestaWidgets").rglob("*.swift")):
    for n, line in enumerate(f.read_text().splitlines(), 1):
        if line.strip().startswith("//") or "NSLog(" in line or "accessibilityLabel" in line and False:
            continue
        for m in re.finditer(r'"((?:[^"\\]|\\.|\\\((?:[^()]|\([^()]*\))*\))*)"', line):
            s = m.group(1)
            if copy_like(s) and words(s) > MAX and not allowed(s):
                bad.append(f"{f.relative_to(ROOT)}:{n}: ({words(s)}) {s}")

for f in (ROOT / "dashboard-v2/src").rglob("*.tsx"):
    if "presenter" in f.parts:
        continue
    text = f.read_text()
    for n, line in enumerate(text.splitlines(), 1):
        if line.strip().startswith("//"):
            continue
        cands = re.findall(r">\s*([^<>{}]*[A-Za-z][^<>]*?)\s*<", line)
        cands += [m for m in re.findall(r'"([^"]+)"', line) + re.findall(r"'([^']+)'", line) + re.findall(r"`([^`]+)`", line) if copy_like(m)]
        for s in cands:
            if "=" in s or "&&" in s or "=>" in s:
                continue
            if words(s) > MAX and not allowed(s):
                bad.append(f"{f.relative_to(ROOT)}:{n}: ({words(s)}) {s.strip()}")

if bad:
    print(f"OVER {MAX} WORDS:")
    print("\n".join(bad))
    sys.exit(1)
print(f"ok  no user-facing string over {MAX} words")
