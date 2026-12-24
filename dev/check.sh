#!/bin/bash
# Syntax, logic and translations. Needs luajit (or LUAJIT=/path/to/luajit) and python3.
set -e
cd "$(dirname "$0")/.."; L=${LUAJIT:-luajit}
for f in main.lua _meta.lua tapadura_config.example.lua tapadura/*.lua spec/*.lua; do "$L" -e "assert(loadfile('$f'))"; done; echo "syntax ok"
"$L" spec/run.lua
python3 - <<'P'
import re, glob, sys
s = open('tapadura/i18n.lua', encoding='utf8').read()
keys = set(re.findall(r'\["((?:[^"\\]|\\.)*)"\] =', s)); used = set()
for f in glob.glob('tapadura/*.lua') + ['main.lua', '_meta.lua']:
    used |= set(re.findall(r'[^\w]_\("((?:[^"\\]|\\.)*)"', open(f, encoding='utf8').read()))
missing = sorted(used - keys - {'Tapadura'})
print('missing Spanish texts:', missing); sys.exit(bool(missing))
P
