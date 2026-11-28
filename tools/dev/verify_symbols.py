#!/usr/bin/env python3
"""Check that vanilla Lua symbols (Class.func) are defined in a vanilla media/lua tree.
Usage: python3 -I verify_symbols.py <vanilla_lua_dir> <sym> [<sym> ...]
A symbol 'A.b' counts as defined if some file contains 'function A.b(' / 'function A:b(' / 'A.b = ' / 'A:b' definition.
For plain globals ('ModData') it looks for 'ModData =' or table definition."""
import os, re, sys

root = sys.argv[1]
syms = sys.argv[2:]
texts = []
for dp, _, fns in os.walk(root):
    for fn in fns:
        if fn.endswith('.lua'):
            p = os.path.join(dp, fn)
            try:
                texts.append((p, open(p, encoding='utf-8', errors='replace').read()))
            except OSError:
                pass

for s in syms:
    if '.' in s:
        a, b = s.split('.', 1)
        pat = re.compile(r'function\s+%s\s*[.:]\s*%s\s*\(|\b%s\s*\.\s*%s\s*=' % (re.escape(a), re.escape(b), re.escape(a), re.escape(b)))
    else:
        pat = re.compile(r'\b%s\s*=' % re.escape(s))
    hits = [p for p, t in texts if pat.search(t)]
    print(('OK   ' if hits else 'MISS ') + s + (('  <- ' + os.path.relpath(hits[0], root)) if hits else ''))
