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


def swift_strings(line: str):
    """String literals on one line, with \\(…) interpolations of any nesting replaced by X."""
    i, n = 0, len(line)
    while i < n:
        if line[i] == '"':
            i += 1; buf = []
            while i < n and line[i] != '"':
                if line[i] == "\\" and i + 1 < n and line[i + 1] == "(":
                    depth, i = 1, i + 2
                    while i < n and depth:
                        if line[i] == "(": depth += 1
                        elif line[i] == ")": depth -= 1
                        elif line[i] == '"':           # nested literal inside the interpolation: skip it
                            i += 1
                            while i < n and line[i] != '"': i += 2 if line[i] == "\\" else 1
                        i += 1
                    buf.append("X")
                    continue
                if line[i] == "\\": buf.append(line[i:i + 2]); i += 2; continue
                buf.append(line[i]); i += 1
            yield "".join(buf)
        i += 1


def words(s: str) -> int:
    s = re.sub(r"\\\((?:[^()]|\([^()]*\))*\)", "X", s)   # Swift \(…)
    s = re.sub(r"\{[^{}]*\}", "X", s)                     # JSX {…}
    s = re.sub(r"\$\{[^{}]*\}", "X", s)
    return len([w for w in re.split(r"\s+", s.strip()) if re.search(r"[A-Za-z0-9X]", w)])


def copy_like(s: str) -> bool:
    t = s.strip()
    if " " not in t or "%" in t or "://" in t or t.startswith(("siesta ", "yyyy", "-")):
        return False
    return bool(re.match(r"^(\\\(|X\b|[A-Z“\"'])", t))


def allowed(s: str) -> bool:
    return any(a in s for a in ALLOW)


bad = []
for f in list((ROOT / "app/ios/Siesta").rglob("*.swift")) + list((ROOT / "app/ios/SiestaWidgets").rglob("*.swift")):
    for n, line in enumerate(f.read_text().splitlines(), 1):
        if line.strip().startswith("//") or "NSLog(" in line or "accessibilityLabel" in line and False:
            continue
        for s in swift_strings(line):
            if (copy_like(s) or s.startswith("X ")) and " " in s and words(s) > MAX and not allowed(s):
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
