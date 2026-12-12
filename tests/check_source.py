#!/usr/bin/env python3
"""Statischer Check der NASM-Quelle ohne SDK-Ausführung.

Prüft: definierte vs. referenzierte Labels, doppelte Labels,
80186+-Instruktionen (Ziel ist 8086), DGROUP-Belegung und dass nur
im SDK dokumentierte Kernel-Ordinale per KCALL benutzt werden.
Ersetzt weder NASM noch den SDK-Build.
"""
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
src = (ROOT / "squad.nasm").read_text(encoding="utf-8")
lines = src.splitlines()

defined = {}
current_global = None
errors = []
for nr, line in enumerate(lines, 1):
    code = line.split(";")[0].rstrip()
    m = re.match(r"^([A-Za-z_][\w]*):", code)
    if m:
        current_global = m.group(1)
        if current_global in defined:
            errors.append(f"Zeile {nr}: Label {current_global} doppelt")
        defined[current_global] = nr
        continue
    m = re.match(r"^\s*(\.[\w]+):", code)
    if m and current_global:
        name = current_global + m.group(1)
        if name in defined:
            errors.append(f"Zeile {nr}: Label {name} doppelt")
        defined[name] = nr

current_global = None
for nr, line in enumerate(lines, 1):
    code = line.split(";")[0].rstrip()
    m = re.match(r"^([A-Za-z_][\w]*):", code)
    if m:
        current_global = m.group(1)
    for target in re.findall(
            r"\b(?:call|jmp|je|jne|jz|jnz|jb|jae|ja|jbe|jc|jnc)\s+(\.?[A-Za-z_][\w]*)",
            code):
        name = current_global + target if target.startswith(".") else target
        if name not in defined:
            errors.append(f"Zeile {nr}: Sprungziel {target} nicht definiert")

for nr, line in enumerate(lines, 1):
    code = line.split(";")[0]
    if re.search(r"\bpush\s+(word|byte)\s+-?\d", code):
        errors.append(f"Zeile {nr}: push imm ist kein 8086-Befehl")
    if re.search(r"\b(shl|shr|sar|rol|ror)\s+\w+,\s*[2-9]\b", code):
        errors.append(f"Zeile {nr}: Shift mit Immediate >1 ist kein 8086-Befehl")
    if re.search(r"\b(pusha|popa|enter|leave|movzx|movsx|imul\s+\w+,\s*\w+,\s*-?\d|rsp|rbp)", code):
        errors.append(f"Zeile {nr}: Instruktion/Register nicht auf 8086 verfügbar")

# DGROUP: Prozessklasse 40h + 18 Byte + 6 Byte je Methode; bei 8 Methoden
# endet die Tabelle bei 82h, Zustand ab 88h bis 0FFh.
offsets = {}
for name, value in re.findall(r"%define\s+(ST_\w+|ENEMIES|BULLETS|BARRELS|GATE|FLOATERS)\s+0x([0-9a-fA-F]+)", src):
    offsets[name] = int(value, 16)
methods = len(re.findall(r"^G1_METHOD", src, re.M))
table_end = 0x40 + 18 + 6 * methods
if offsets:
    lo, hi = min(offsets.values()), max(offsets.values())
    if lo < table_end or hi > 0xFF:
        errors.append(
            f"DGROUP-Belegung {lo:#x}..{hi:#x} kollidiert mit "
            f"Methodentabelle (Ende {table_end:#x}) oder überschreitet 0FFh")
    # Figuren-Arrays dürfen nicht überlappen / über 100h laufen
    arrays = [("ENEMIES", 24), ("BULLETS", 20), ("BARRELS", 12),
              ("GATE", 4), ("FLOATERS", 12)]
    spans = sorted((offsets[n], offsets[n] + size, n) for n, size in arrays)
    for (a0, a1, an), (b0, _b1, bn) in zip(spans, spans[1:]):
        if a1 > b0:
            errors.append(f"Array {an} überlappt {bn}")
    if spans[-1][1] > 0x100:
        errors.append("Figuren-Arrays laufen über DGROUP-Ende 100h")

# Nur dokumentierte Kernel-Ordinale?
documented = {149, 169, 184, 211, 212, 316, 324, 336, 346, 355,
              440, 446, 447, 489}
used = {int(n) for n in re.findall(r"KCALL\s+(\d+)", src)}
undocumented = used - documented
if undocumented:
    errors.append(f"Nicht dokumentierte KCALL-Ordinale: {sorted(undocumented)}")

if errors:
    print("\n".join(errors))
    sys.exit(1)
print(f"OK: {len(defined)} Labels, {methods} Methoden, "
      f"KCALL-Ordinale {sorted(used)}, "
      f"DGROUP {min(offsets.values()):#x}..{max(offsets.values()):#x} "
      f"(Methodentabelle endet {table_end:#x})")
