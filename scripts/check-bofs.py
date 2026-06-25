#!/usr/bin/env python3
"""Verify every BOF binary referenced by an .axs script actually exists on disk.

For each `bof_path = ax.script_dir() + "<rel>"` line found in any .axs file under
docker/ext-kit-dist/, resolve <rel> against the .axs file's own directory,
substitute "x64" for the dynamic ax.arch(id) placeholder, and stat it.
"""
import re
import sys
from pathlib import Path

ROOT = Path("/home/kali/Desktop/AA-osep_toolkit_docker/docker/ext-kit-dist")
PAT = re.compile(r'bof_path\s*=\s*ax\.script_dir\(\)\s*\+\s*"([^"]+)"')

ok = 0
missing = []
seen = set()

for axs in ROOT.rglob("*.axs"):
    text = axs.read_text(errors="replace")
    for m in PAT.finditer(text):
        rel = m.group(1).replace('." + ax.arch(id) + ".o', '.x64.o')
        if not rel.endswith((".o", ".dll", ".exe")):
            continue
        full = (axs.parent / rel).resolve()
        key = (str(axs), rel)
        if key in seen:
            continue
        seen.add(key)
        if full.exists():
            ok += 1
        else:
            missing.append((axs.relative_to(ROOT), rel, full))

print(f"BOF references checked: {ok + len(missing)}")
print(f"  OK:      {ok}")
print(f"  Missing: {len(missing)}")
for axs_rel, rel, full in missing:
    print(f"  ✗ {axs_rel}  →  {rel}")
    print(f"      expected at: {full}")

sys.exit(1 if missing else 0)
