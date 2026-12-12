#!/usr/bin/env python3
"""Layout-Simulation des Spiels (kein GEOS-Screenshot).

Zeichnet eine Beispielszene mit denselben logischen Koordinaten (0..255)
und Farben wie squad.nasm: Bruecke, Soldatengruppe, Gegner, Faesser,
Tore, Schuesse und Schadenszahlen. Erfordert Pillow.
Ausgabe: preview-320.png und preview-640.png.
"""
from PIL import Image, ImageDraw

BLUE = (0, 0, 170)
CYAN = (0, 170, 170)
RED = (170, 0, 0)
BROWN = (170, 85, 0)
GRAY = (170, 170, 170)
DGRAY = (85, 85, 85)
LBLUE = (85, 85, 255)
LRED = (255, 85, 85)
YELLOW = (255, 255, 85)
WHITE = (255, 255, 255)
BLACK = (0, 0, 0)
LGREEN = (85, 255, 85)


def render(width, height, path):
    img = Image.new("RGB", (width, height), BLUE)
    d = ImageDraw.Draw(img)
    sx = width / 256
    sy = height / 256

    def rect(x, y, w, h, color):
        d.rectangle((x * sx, y * sy, (x + w) * sx - 1, (y + h) * sy - 1),
                    fill=color)

    def text(x, y, s, color=WHITE):
        d.text((x * sx, y * sy), s, fill=color)

    # Wasser-Glitzer
    for i in range(8):
        y = (i * 53 + 40) % 256
        rect(3 + (i * 37) % 24, y, 7, 2, CYAN)
        rect(246, y, 7, 2, CYAN)
    # Strasse, Gehwege, Gelaender
    rect(32, 0, 192, 256, GRAY)
    rect(28, 0, 4, 256, DGRAY)
    rect(224, 0, 4, 256, DGRAY)
    rect(25, 0, 2, 256, RED)
    rect(229, 0, 2, 256, RED)
    for y in range(0, 256, 32):
        rect(23, y + 8, 6, 4, LRED)
        rect(227, y + 8, 6, 4, LRED)
    # Mittelstreifen
    for y in range(-24, 256, 48):
        rect(126, y + 20, 4, 24, WHITE)

    def soldier(cx, top, helmet, legs):
        rect(cx - 6, top + 15, 13, 3, DGRAY)
        rect(cx - 4, top + 12, 3, 5, legs)
        rect(cx + 1, top + 12, 3, 5, legs)
        rect(cx - 5, top + 6, 10, 7, WHITE)
        rect(cx + 5, top + 2, 2, 8, BLACK)
        d.ellipse(((cx - 6) * sx, (top - 1) * sy,
                   (cx + 6) * sx, (top + 7) * sy), fill=helmet)

    def barrel(cx, top, hp, weapon=False):
        if weapon:
            rect(cx - 9, top - 6, 16, 3, LBLUE)
            rect(cx + 2, top - 3, 3, 3, LBLUE)
        else:
            rect(cx - 7, top - 7, 6, 6, LBLUE)
            rect(cx + 1, top - 7, 6, 6, LBLUE)
        rect(cx - 12, top, 24, 17, BROWN)
        rect(cx - 7, top, 2, 17, DGRAY)
        rect(cx + 5, top, 2, 17, DGRAY)
        d.rectangle(((cx - 12) * sx, top * sy, (cx + 12) * sx - 1,
                     (top + 17) * sy - 1), outline=BLACK)
        text(cx - 3 - (3 if hp >= 10 else 0), top + 5, str(hp))

    def gate_half(left, top, value):
        color = LBLUE if value >= 0 else LRED
        post = BLUE if value >= 0 else RED
        rect(left, top, 96, 18, color)
        d.rectangle((left * sx, top * sy, (left + 96) * sx - 1,
                     (top + 18) * sy - 1), outline=WHITE)
        rect(left, top - 3, 3, 24, post)
        rect(left + 93, top - 3, 3, 24, post)
        label = f"+{value}" if value >= 0 else str(value)
        text(left + 41, top + 5, label)

    # Tore +3 / +1 wie im Screenshot
    gate_half(32, 150, 3)
    gate_half(128, 150, 1)
    # Faesser mit Zahlen, Waffe auf dem 1er-Fass
    barrel(70, 108, 1, weapon=True)
    barrel(88, 62, 2)
    barrel(182, 58, 4)
    barrel(128, 34, 6)
    # Rote Gegner
    for ex, ey in [(64, 84), (150, 76), (104, 52), (196, 96), (128, 96)]:
        soldier(ex, ey, RED, RED)
    # Schuesse und Schadenszahlen
    for bx, by in [(118, 150), (128, 140), (138, 158), (128, 182)]:
        rect(bx, by, 2, 6, YELLOW)
    text(96, 118, "-10")
    text(150, 104, "-10", LRED)
    # Blaue Gruppe (6 Soldaten, Formation wie im Code)
    formation = [(0, -6), (-10, 0), (10, 0), (-5, 6), (5, 6), (-15, 8)]
    for dx, dy in formation:
        soldier(128 + dx, 216 + dy, LBLUE, BLUE)
    rect(126, 200, 4, 7, YELLOW)  # Muendungsfeuer
    text(124, 190, "6")
    # HUD
    rect(0, 0, 256, 24, BLACK)
    text(4, 3, "LEVEL 1")
    text(58, 3, "PUNKTE 120")
    text(140, 3, "SOLDATEN 6")
    text(196, 13, "GEWEHR", YELLOW)
    rect(0, 24, 256, 3, DGRAY)
    rect(0, 24, 90, 3, LGREEN)
    img.save(path)
    print(f"{path}: {width}x{height}")


if __name__ == "__main__":
    render(320, 384, "preview-320.png")
    render(640, 768, "preview-640.png")
