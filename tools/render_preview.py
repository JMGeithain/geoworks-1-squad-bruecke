#!/usr/bin/env python3
"""Layout-Simulation des Spiels (kein GEOS-Screenshot).

Zeichnet eine Beispielszene mit denselben logischen Koordinaten (0..255)
und Farben wie squad.nasm: Bruecke mit Plankenfugen, Gelaender und
Pfosten, Soldatengruppe, Gegner, Faesser, Tore, Schuesse und
Schadenszahlen. Texte in einer Serifenschrift als Annaeherung an die
GeoWorks-Systemschrift Berkeley, die das Spiel per GrDrawText nutzt.
Erfordert Pillow. Ausgabe: preview-320.png und preview-640.png,
jeweils mit ehrlicher Beschriftung als Simulation.
"""
from PIL import Image, ImageDraw, ImageFont

BLUE = (0, 0, 170)
CYAN = (0, 170, 170)
LCYAN = (85, 255, 255)
RED = (170, 0, 0)
BROWN = (170, 85, 0)
GRAY = (170, 170, 170)
DGRAY = (85, 85, 85)
LBLUE = (85, 85, 255)
LRED = (255, 85, 85)
YELLOW = (255, 255, 85)
WHITE = (255, 255, 255)
BLACK = (0, 0, 0)
GREEN = (0, 170, 0)
LGREEN = (85, 255, 85)
SERIF = "/usr/share/fonts/truetype/dejavu/DejaVuSerif.ttf"
SERIF_BOLD = "/usr/share/fonts/truetype/dejavu/DejaVuSerif-Bold.ttf"


def render(width, height, path):
    footer = max(16, height // 24)
    img = Image.new("RGB", (width, height + footer), BLUE)
    d = ImageDraw.Draw(img)
    sx = width / 256
    sy = height / 256

    def rect(x, y, w, h, color):
        d.rectangle((x * sx, y * sy, (x + w) * sx - 1, (y + h) * sy - 1),
                    fill=color)

    def frame(x, y, w, h, color):
        d.rectangle((x * sx, y * sy, (x + w) * sx - 1, (y + h) * sy - 1),
                    outline=color)

    def font(pt_at_400, bold=False):
        # Punktgroesse wie im Spiel: an Fensterbreite gekoppelt,
        # angegeben fuer die Startbreite 400
        return ImageFont.truetype(SERIF_BOLD if bold else SERIF,
                                  max(8, int(pt_at_400 * width / 400)))

    def text(x, y, s, color=WHITE, pt=11, bold=False, center=None,
             shadow=False):
        f = font(pt, bold)
        if center is not None:
            tw = d.textlength(s, font=f)
            x = center - tw / sx / 2
        if shadow:
            d.text(((x * sx) + 1, (y * sy) + 1), s, fill=BLACK, font=f)
        d.text((x * sx, y * sy), s, fill=color, font=f)

    # Wasser mit Glitzer und Wellen
    for i in range(8):
        y = (i * 53 + 40) % 256
        rect(2 + (i * 37) % 13, y, 5, 2, CYAN)
        rect(8 + (i * 37) % 13, (y + 11) % 256, 4, 1, LCYAN)
        rect(238 + (i * 29) % 14, y, 4, 2, CYAN)
        rect(231 + (i * 29) % 14, (y + 11) % 256, 4, 1, LCYAN)
    # Strasse, Gehwege, Gelaender, Pfosten, Plankenfugen, Mittelstreifen
    rect(28, 0, 4, 256, DGRAY)
    rect(32, 0, 192, 256, GRAY)
    rect(224, 0, 4, 256, DGRAY)
    for y in range(8, 256, 32):
        rect(32, y, 192, 2, DGRAY)
    for y in range(-24, 256, 48):
        rect(126, y + 20, 4, 24, WHITE)
    rect(25, 0, 3, 256, RED)
    rect(228, 0, 3, 256, RED)
    rect(25, 0, 1, 256, LRED)
    rect(228, 0, 1, 256, LRED)
    rect(31, 0, 1, 256, GRAY)
    rect(224, 0, 1, 256, GRAY)
    for y in range(8, 256, 32):
        rect(23, y, 6, 4, RED)
        rect(227, y, 6, 4, RED)
        rect(23, y, 6, 1, BROWN)
        rect(227, y, 6, 1, BROWN)

    def soldier(cx, top, helmet, uniform, enemy=False):
        rect(cx - 6, top + 17, 13, 2, DGRAY)          # Schatten
        rect(cx - 4, top + 11, 3, 5, uniform)         # Beine
        rect(cx + 1, top + 11, 3, 5, uniform)
        rect(cx - 5, top + 16, 4, 2, BLACK)           # Stiefel
        rect(cx + 1, top + 15, 4, 2, BLACK)
        rect(cx - 7, top + 7, 2, 5, uniform)          # Arme
        rect(cx + 5, top + 7, 2, 5, uniform)
        rect(cx - 7, top + 12, 2, 2, BROWN)           # Haende
        rect(cx + 5, top + 11, 2, 2, BROWN)
        rect(cx - 5, top + 6, 11, 6, uniform)         # Oberkoerper
        rect(cx - 3, top + 7, 7, 4, DGRAY)            # Weste
        rect(cx - 3, top + 7, 7, 1, helmet)           # Bruststreifen
        rect(cx - 5, top + 11, 11, 1, BLACK)          # Guertel
        frame(cx - 5, top + 6, 11, 6, BLACK)
        rect(cx - 3, top + 3, 7, 4, BROWN)            # Kopf
        rect(cx - 2, top + 5, 1, 1, BLACK)            # Augen
        rect(cx + 1, top + 5, 1, 1, BLACK)
        if enemy:
            rect(cx - 2, top + 4, 2, 1, BLACK)        # Brauen
            rect(cx + 1, top + 4, 2, 1, BLACK)
            rect(cx - 1, top - 2, 2, 2, DGRAY)        # Helmspitze
        rect(cx - 5, top, 11, 4, helmet)              # Helm
        rect(cx - 6, top + 3, 13, 2, helmet)          # Krempe
        rect(cx - 4, top + 1, 4, 1, WHITE)            # Glanz
        if not enemy:
            rect(cx - 1, top + 1, 2, 2, YELLOW)       # Helmstern
        d.ellipse(((cx - 6) * sx, (top - 1) * sy,
                   (cx + 7) * sx, (top + 5) * sy), outline=BLACK)
        if enemy:                                     # Gewehr nach unten
            rect(cx + 6, top + 4, 3, 5, BROWN)
            rect(cx + 7, top + 8, 2, 9, DGRAY)
            rect(cx + 7, top + 17, 2, 1, BLACK)
            rect(cx + 8, top + 6, 2, 3, BLACK)
        else:                                         # Gewehr nach oben
            rect(cx + 6, top + 6, 3, 5, BROWN)
            rect(cx + 7, top - 2, 2, 9, DGRAY)
            rect(cx + 7, top - 3, 2, 1, BLACK)
            rect(cx + 8, top + 8, 2, 3, BLACK)

    def barrel(cx, top, hp, weapon=False):
        if weapon:
            rect(cx - 11, top - 5, 5, 3, BROWN)
            rect(cx - 8, top - 6, 15, 2, DGRAY)
            rect(cx + 7, top - 6, 2, 2, BLACK)
            rect(cx, top - 4, 2, 3, BLACK)
            rect(cx + 8, top - 9, 3, 3, YELLOW)
        else:
            for ox in (-8, 1):
                rect(cx + ox, top - 8, 7, 4, LBLUE)
                rect(cx + ox - 1, top - 5, 9, 2, LBLUE)
                rect(cx + ox + 1, top - 7, 3, 1, WHITE)
                d.ellipse(((cx + ox - 1) * sx, (top - 9) * sy,
                           (cx + ox + 8) * sx, (top - 3) * sy),
                          outline=BLACK)
        rect(cx - 11, top + 17, 22, 2, DGRAY)         # Schatten
        rect(cx - 12, top, 24, 17, BROWN)             # Koerper
        rect(cx - 10, top - 1, 20, 3, BROWN)          # Deckel
        for ox in (-8, -4, 3, 7):                     # Dauben
            rect(cx + ox, top, 1, 17, DGRAY)
        rect(cx - 10, top + 1, 1, 15, WHITE)          # Glanz
        rect(cx - 12, top + 2, 24, 2, DGRAY)          # Ringe
        rect(cx - 12, top + 13, 24, 2, DGRAY)
        rect(cx - 12, top + 2, 24, 1, GRAY)
        rect(cx - 12, top + 13, 24, 1, GRAY)
        d.ellipse(((cx - 12) * sx, (top - 2) * sy,
                   (cx + 12) * sx, (top + 3) * sy), outline=BLACK)
        frame(cx - 12, top, 24, 17, BLACK)
        text(0, top + 4, str(hp), WHITE, pt=11, center=cx, shadow=True)

    def gate_half(left, top, value):
        color = LBLUE if value >= 0 else LRED
        dark = BLUE if value >= 0 else RED
        rect(left, top, 96, 18, color)
        rect(left, top + 15, 96, 3, dark)
        rect(left, top, 2, 18, dark)
        rect(left, top, 96, 1, WHITE)
        for ox in (16, 70):                           # Pfeile nach unten
            rect(left + ox, top + 3, 10, 2, WHITE)
            rect(left + ox + 2, top + 5, 6, 2, WHITE)
            rect(left + ox + 4, top + 7, 2, 2, WHITE)
        frame(left, top, 96, 18, WHITE)
        frame(left + 2, top + 2, 92, 14, dark)
        rect(left, top - 3, 3, 24, dark)              # Pfosten
        rect(left + 93, top - 3, 3, 24, dark)
        rect(left, top - 3, 1, 24, WHITE)
        rect(left + 93, top - 3, 1, 24, WHITE)
        rect(left - 1, top - 4, 5, 2, YELLOW)         # Kappen
        rect(left + 92, top - 4, 5, 2, YELLOW)
        label = f"+{value}" if value >= 0 else str(value)
        text(0, top + 3, label, WHITE, pt=16, center=left + 48,
             shadow=True)

    # Tore +3 / +1, Faesser, Gegner, Schuesse, Schadenszahlen
    gate_half(32, 150, 3)
    gate_half(128, 150, 1)
    barrel(70, 108, 1, weapon=True)
    barrel(88, 62, 2)
    barrel(182, 58, 4)
    barrel(128, 38, 6)
    for ex, ey in [(64, 84), (150, 76), (104, 52), (196, 96), (128, 96)]:
        soldier(ex, ey, RED, RED, enemy=True)
    for bx, by in [(118, 150), (128, 140), (138, 158), (128, 182)]:
        rect(bx - 1, by + 3, 2, 4, LRED)
        rect(bx - 1, by, 2, 5, YELLOW)
        rect(bx - 1, by - 1, 2, 2, WHITE)
    text(0, 118, "-10", WHITE, pt=12, center=96, shadow=True)
    text(0, 104, "-10", LRED, pt=12, center=157, shadow=True)
    # Blaue Gruppe (6 Soldaten, Formation wie im Code)
    formation = [(0, -6), (-10, 0), (10, 0), (-5, 6), (5, 6), (-15, 8)]
    for dx, dy in formation:
        soldier(128 + dx, 216 + dy, LBLUE, BLUE)
    rect(123, 202, 3, 2, LRED)                        # Muendungsfeuer
    rect(130, 202, 3, 2, LRED)
    rect(126, 200, 4, 7, YELLOW)
    rect(127, 201, 2, 4, WHITE)
    text(0, 189, "6", WHITE, pt=12, center=128, shadow=True)
    # HUD: schwarzer Balken, Goldlinie, Fortschritt, Berkeley-Texte
    rect(0, 0, 256, 24, BLACK)
    rect(0, 23, 256, 1, YELLOW)
    text(4, 2, "Level 1", WHITE, pt=11)
    text(58, 2, "Punkte 120", WHITE, pt=11)
    text(144, 2, "Soldaten 6", WHITE, pt=11)
    text(4, 13, "A/D / Maus - P Pause", GRAY, pt=12)
    text(196, 12, "Gewehr", YELLOW, pt=11)
    rect(0, 24, 256, 3, DGRAY)
    rect(0, 24, 90, 3, LGREEN)
    rect(0, 26, 90, 1, GREEN)
    # Ehrliche Beschriftung
    d.rectangle((0, height, width, height + footer), fill=BLACK)
    label = "Layout-Simulation – kein GEOS-Screenshot"
    f = ImageFont.truetype(SERIF, max(10, footer - 5))
    tw = d.textlength(label, font=f)
    d.text(((width - tw) / 2, height + 2), label, fill=WHITE, font=f)
    img.save(path)
    print(f"{path}: {width}x{height + footer}")


if __name__ == "__main__":
    render(320, 384, "preview-320.png")
    render(640, 768, "preview-640.png")
