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
# endet die Tabelle bei 82h, Zustand ab 82h (Entprellung 82h..86h,
# Spielzustand ab 87h) bis 0FFh.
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
documented = {149, 169, 184, 211, 212, 316, 324, 330, 336, 346, 355,
              359, 366, 440, 446, 447, 489}
used = {int(n) for n in re.findall(r"KCALL\s+(\d+)", src)}
undocumented = used - documented
if undocumented:
    errors.append(f"Nicht dokumentierte KCALL-Ordinale: {sorted(undocumented)}")

def body(label):
    m = re.search(rf"^{label}:\n(.*?)(?=^[A-Za-z_]\w*:)", src, re.M | re.S)
    return m.group(1) if m else ""

# Systemschrift statt eigener Pixel-Schrift: Berkeley 0202h ueber
# GrSetFont (366), GrSetTextColor (359), GrDrawText (330), keine Glyphen.
for needle, what in [("0x0202", "Berkeley Font-ID 0202h"),
                     ("KCALL 366", "GrSetFont"),
                     ("KCALL 359", "GrSetTextColor"),
                     ("KCALL 330", "GrDrawText")]:
    if needle not in src:
        errors.append(f"Systemschrift: {what} ({needle}) fehlt")
if "glyphs:" in src or "text_char" in src:
    errors.append("Eigene Pixel-Schrift (glyphs/text_char) noch vorhanden")

# Regression HUD-Ueberlagerung beim Maximieren: Die Punktgroesse muss
# als ganzes Byte in ST_FSIZE stehen. Frueher war sie als (pt-8) in
# 4 Bit gepackt und lief ab 24 pt ueber; get_pt lieferte dann 8 pt,
# die Breiten-Schaetzung rueckte den Cursor zu wenig vor und die
# HUD-Werte standen im Beschriftungstext (Johannes' Screenshot).
if "ST_FSIZE" not in offsets:
    errors.append("ST_FSIZE (eigenes Byte fuer Punktgroesse) fehlt")
if "mov [ST_FSIZE],al" not in src or "mov al,[ST_FSIZE]" not in src:
    errors.append("Punktgroesse wird nicht als ganzes Byte gespeichert/gelesen")
set_font = body("set_font_pt") if "set_font_pt" in defined else ""
if "sub bl,8" in set_font or "shl bl,1" in set_font:
    errors.append("Punktgroesse wird wieder in 4 Bit gepackt (Ueberlauf ab 24 pt)")

# Flacker-Fix: Der Tick darf kein Vollbild zeichnen. draw_all nur aus
# view_exposed/redraw_window/tick_play-Vollbildpfad; tick_play muss die
# Dirty-Rect-Reihenfolge Loeschen -> Update -> Markierungen -> Zeichnen
# einhalten und game_tick im Ruhezustand nichts zeichnen.
tick = body("tick_play")
order = [tick.find(x) for x in
         ("call scroll_markings", "call erase_dynamic", "call update_game",
          "call draw_dynamic", "call hud_update")]
if -1 in order or order != sorted(order):
    errors.append("tick_play: Dirty-Rect-Reihenfolge falsch")
game_tick = body("game_tick")
if "call draw_all" in game_tick:
    errors.append("game_tick zeichnet Vollbild (Flackern)")
for label in ("erase_dynamic", "paint_bg", "scroll_markings", "hud_update"):
    if label not in defined:
        errors.append(f"Dirty-Rect-Routine {label} fehlt")

# Regression Tasten-Entprellung (wie GeoWecker): GeoWorks liefert
# Druck und Loslassen beide als Zeichen. Einmal-Tasten (Leertaste/
# Eingabe, P, R) duerfen innerhalb 0,35 s nur einmal wirken;
# Bewegungstasten (A/J/D/L, Pfeile) muessen unentprellt bleiben
# (Halten/Dauerfeuer), duerfen also nicht durch key_debounce laufen.
if offsets.get("ST_LASTKEY") != 0x82 or offsets.get("ST_LASTKEY_CS") != 0x83:
    errors.append("Entprell-Zustand ST_LASTKEY/ST_LASTKEY_CS nicht bei 82h/83h")
if offsets.get("ST_FSIZE") != 0x87:
    errors.append("ST_FSIZE nicht mehr bei 87h (Entprellung wuerde kollidieren)")
debounce = body("key_debounce")
for needle, what in [("mov ah,0x2c", "DOS-Zeit INT 21h AH=2Ch"),
                     ("int 0x21", "DOS-Zeitaufruf"),
                     ("cmp ax,35", "0,35-s-Fenster (35 Hundertstel)"),
                     ("cmp bl,[ST_LASTKEY]", "nur dieselbe Taste entprellen"),
                     ("mov [ST_LASTKEY],bl", "angenommene Taste merken"),
                     ("mov [ST_LASTKEY_CS],si", "Zeitpunkt merken (low)"),
                     ("mov [ST_LASTKEY_CS+2],di", "Zeitpunkt merken (high)")]:
    if needle not in debounce:
        errors.append(f"Entprellung: {what} ({needle}) fehlt in key_debounce")
kbd = body("kbd_char")
if "call key_debounce" not in kbd or "jc .done" not in kbd:
    errors.append("kbd_char verwirft Entprell-Echos nicht (call/jc fehlt)")
# Reihenfolge: Bewegungstasten werden vor dem Entprell-Pfad abgehandelt.
oneshot_at = kbd.find(".oneshot:")
for move in ("je .left", "je .right"):
    if oneshot_at == -1 or kbd.find(move) > oneshot_at:
        errors.append("Bewegungstasten laufen durch die Entprellung "
                      "(Halten/Dauerfeuer waere kaputt)")
        break
if "mov al,' '" not in kbd:
    errors.append("Eingabe wird nicht auf Leertaste normalisiert")

if errors:
    print("\n".join(errors))
    sys.exit(1)
print(f"OK: {len(defined)} Labels, {methods} Methoden, "
      f"KCALL-Ordinale {sorted(used)}, "
      f"DGROUP {min(offsets.values()):#x}..{max(offsets.values()):#x} "
      f"(Methodentabelle endet {table_end:#x})")
