#!/bin/zsh
# Fails when Strings.swift and the English table disagree: a missing or unused key,
# a different number of %@, a call passing the wrong number of arguments, or any
# format specifier other than %@ (String(format:) would read garbage or crash).
set -euo pipefail
cd "$(dirname "$0")/.."
plutil -lint -s Resources/en.lproj/Localizable.strings
[[ -f Resources/vi.lproj/Localizable.strings ]] || { echo "Thiếu Resources/vi.lproj/Localizable.strings" >&2; exit 1; }
python3 - <<'PY'
import re, subprocess, json, sys

src = open("Sources/KBAndroidTransfer/Support/Strings.swift").read()
call = re.compile(r'\b([tf])\("([\w.\-]+)", "((?:[^"\\]|\\.)*)"')

def arg_count(start):
    """Top-level arguments after the value literal, up to the call's closing parenthesis."""
    depth, count, i, in_str = 0, 0, start, False
    while i < len(src):
        c = src[i]
        if in_str:
            if c == "\\": i += 1
            elif c == '"': in_str = False
        elif c == '"': in_str = True
        elif c in "([{": depth += 1
        elif c in ")]}":
            if depth == 0: return count
            depth -= 1
        elif c == "," and depth == 0: count += 1
        i += 1
    return count

vi, args = {}, {}
for m in call.finditer(src):
    kind, key, value = m.groups()
    vi[key] = value
    args[key] = arg_count(m.end()) if kind == "f" else 0

en = json.loads(subprocess.check_output(
    ["plutil", "-convert", "json", "-o", "-", "Resources/en.lproj/Localizable.strings"]))
vi_table = json.loads(subprocess.check_output(
    ["plutil", "-convert", "json", "-o", "-", "Resources/vi.lproj/Localizable.strings"]))

bad_spec = re.compile(r'%(?!@|%)')
problems = []
problems += [f"vi.lproj must stay empty (Vietnamese lives in Strings.swift): {k}" for k in vi_table]
for k, v in vi.items():
    if k not in en:
        problems.append(f"missing English: {k}")
        continue
    for lang, text in (("vi", v), ("en", en[k])):
        if bad_spec.search(text):
            problems.append(f"only %@ is allowed ({lang}): {k}")
        if text.count("%@") != args[k]:
            problems.append(f"{lang} has {text.count('%@')} %@ but the call passes {args[k]}: {k}")
problems += [f"unused English key: {k}" for k in en if k not in vi]

for p in problems:
    print(p, file=sys.stderr)
print(f"{len(vi)} keys checked, {len(problems)} problems")
sys.exit(1 if problems else 0)
PY
