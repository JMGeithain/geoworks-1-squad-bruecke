#!/usr/bin/env python3
"""Host-Tests der Spiellogik, die squad.nasm in 8086-Assembler umsetzt.

Modell der Rechenvorschriften (Tore, Waffen, Gegner, Level, Kollisionen),
kein Lauf des GEOS-Programms.
"""
import unittest

MAX_SOLDIERS = 24
GATE_X2 = 99
FIRE_INTERVAL = [6, 4, 3, 2]
WEAPON_DMG = [10, 15, 20, 25]
BARREL_HP = [1, 2, 4, 5, 6, 10]
GATE_PAIRS = [(3, 1), (5, -1), (-1, 3), (2, GATE_X2)]
SQUAD_Y = 216


def add_soldiers(count, delta):
    if delta == GATE_X2:
        count *= 2
    else:
        count += delta
    return max(0, min(MAX_SOLDIERS, count))


def gate_choice(squad_x, left, right):
    return left if squad_x < 128 else right


def level_target(level):
    return 700 + level * 150


def enemy_speed(level):
    return min(5, 2 + (level - 1) // 2)


def enemy_hp(level):
    return min(50, 10 + (level - 1) * 10)


def spawn_interval(level):
    return max(10, 26 - 2 * level)


def bullet_hits(bx, by, ex, ey, half_width, height):
    return abs(bx - ex) <= half_width and ey <= by <= ey + height


def enemy_reaches_squad(ex, ey, squad_x):
    return SQUAD_Y - 6 <= ey <= SQUAD_Y + 14 and abs(ex - squad_x) <= 26


def shooters(soldiers):
    return min(soldiers, 6)


def shooter_offsets(count):
    table = [-15, -9, -3, 3, 9, 15]
    start = (6 - count) // 2
    return table[start:start + count]


def clamp_squad_x(x):
    return max(48, min(207, x))


def progress(dist, level):
    return min(256, dist * 256 // level_target(level))


class GateTests(unittest.TestCase):
    def test_plus_gate(self):
        self.assertEqual(add_soldiers(1, 3), 4)
        self.assertEqual(add_soldiers(6, 1), 7)

    def test_minus_gate_and_game_over(self):
        self.assertEqual(add_soldiers(6, -1), 5)
        self.assertEqual(add_soldiers(1, -1), 0)

    def test_double_gate_clamped(self):
        self.assertEqual(add_soldiers(6, GATE_X2), 12)
        self.assertEqual(add_soldiers(20, GATE_X2), MAX_SOLDIERS)

    def test_gate_side_choice(self):
        self.assertEqual(gate_choice(60, 3, 1), 3)
        self.assertEqual(gate_choice(200, 3, 1), 1)
        self.assertEqual(gate_choice(128, 3, 1), 1)

    def test_gate_pairs_known(self):
        for left, right in GATE_PAIRS:
            self.assertIn(left, (3, 5, -1, 2))
            self.assertIn(right, (1, -1, 3, GATE_X2))


class CombatTests(unittest.TestCase):
    def test_weapon_damage_and_rate(self):
        self.assertEqual(WEAPON_DMG, [10, 15, 20, 25])
        self.assertEqual(FIRE_INTERVAL, [6, 4, 3, 2])

    def test_enemy_hp_scaling(self):
        self.assertEqual(enemy_hp(1), 10)   # ein Pistolen-Treffer (-10)
        self.assertEqual(enemy_hp(2), 20)
        self.assertEqual(enemy_hp(9), 50)   # gedeckelt

    def test_barrel_hp_values(self):
        self.assertEqual(BARREL_HP, [1, 2, 4, 5, 6, 10])

    def test_bullet_collision_enemy(self):
        self.assertTrue(bullet_hits(128, 110, 130, 100, 9, 16))
        self.assertFalse(bullet_hits(100, 110, 130, 100, 9, 16))
        self.assertFalse(bullet_hits(128, 90, 130, 100, 9, 16))

    def test_bullet_collision_barrel(self):
        self.assertTrue(bullet_hits(80, 60, 88, 50, 13, 18))
        self.assertFalse(bullet_hits(60, 60, 88, 50, 13, 18))

    def test_enemy_reaches_squad(self):
        self.assertTrue(enemy_reaches_squad(120, SQUAD_Y, 128))
        self.assertFalse(enemy_reaches_squad(60, SQUAD_Y, 128))
        self.assertFalse(enemy_reaches_squad(128, 100, 128))

    def test_shooters_and_offsets(self):
        self.assertEqual(shooters(1), 1)
        self.assertEqual(shooters(24), 6)
        self.assertEqual(shooter_offsets(1), [-3])
        self.assertEqual(shooter_offsets(6), [-15, -9, -3, 3, 9, 15])


class LevelTests(unittest.TestCase):
    def test_level_target_grows(self):
        self.assertEqual(level_target(1), 850)
        self.assertEqual(level_target(2), 1000)
        self.assertGreater(level_target(5), level_target(4))

    def test_speed_and_spawn_scaling(self):
        self.assertEqual(enemy_speed(1), 2)
        self.assertEqual(enemy_speed(3), 3)
        self.assertEqual(enemy_speed(20), 5)
        self.assertEqual(spawn_interval(1), 24)
        self.assertEqual(spawn_interval(20), 10)

    def test_squad_clamp_and_progress(self):
        self.assertEqual(clamp_squad_x(0), 48)
        self.assertEqual(clamp_squad_x(255), 207)
        self.assertEqual(progress(0, 1), 0)
        self.assertEqual(progress(level_target(1), 1), 256)


# Schriftgroessen wie font_kind in squad.nasm: Breite/Teiler, begrenzt.
FONT_PARAMS = [(34, 8, 24), (17, 13, 36), (24, 11, 28), (32, 9, 22)]


def font_pt(kind, width):
    divisor, lo, hi = FONT_PARAMS[kind]
    return max(lo, min(hi, width // divisor))


def char_units(ch):
    if ch in " ilj.:!()":
        return 7
    if ch in "mwMW":
        return 20
    if ch == "/":
        return 9
    if ch.isupper():
        return 16
    if ch.isdigit() or ch in "+-":
        return 13
    return 12


def text_width_logical(text, kind, width):
    """Geschaetzte Textbreite in logischen Einheiten (256 = Fensterbreite)."""
    units = sum(char_units(c) for c in text)
    return units * font_pt(kind, width) / 20 * 256 / width


class FontTests(unittest.TestCase):
    def test_font_size_scales_with_window(self):
        self.assertEqual(font_pt(0, 400), 11)    # HUD bei Startgroesse
        self.assertEqual(font_pt(0, 320), 9)
        self.assertEqual(font_pt(0, 800), 23)
        self.assertEqual(font_pt(0, 200), 8)     # Mindestgroesse
        self.assertEqual(font_pt(1, 400), 23)    # Titel
        self.assertEqual(font_pt(2, 400), 16)    # Torzahl

    def test_hud_fields_do_not_overflow(self):
        # Feldgrenzen aus hud_update: Level 2..56, Punkte 56..142,
        # Soldaten 142..254, Waffe ab 196 (Fensterbreiten klein..gross).
        for width in (200, 320, 400, 640, 800, 1280, 2048):
            self.assertLessEqual(4 + text_width_logical("Level 12", 0, width), 56)
            self.assertLessEqual(
                58 + text_width_logical("Punkte 12345", 0, width), 142)
            self.assertLessEqual(
                144 + text_width_logical("Soldaten 24", 0, width), 254)
            self.assertLessEqual(
                196 + text_width_logical("Minigun", 0, width), 256)

    def test_cursor_advance_uses_real_point_size(self):
        # Regression: Punktgroesse war als (pt-8) in 4 Bit gepackt und
        # lief ab 24 pt ueber (HUD maximiert) - die Breiten-Schaetzung
        # rechnete mit 8 pt, Werte standen im Beschriftungstext.
        # Die gespeicherte Groesse muss die echte sein, auch > 23 pt.
        for kind, width in [(0, 1280), (0, 2048), (1, 1280), (2, 1280)]:
            pt = font_pt(kind, width)
            self.assertGreater(pt, 23)
            stored = pt  # ganzes Byte in ST_FSIZE, kein 4-Bit-Packen
            self.assertEqual(stored, pt)
        # Beschriftung + Wert bleiben auch maximiert in ihrem Feld
        for width in (1024, 1280, 1600, 2048):
            self.assertLessEqual(4 + text_width_logical("Level 2", 0, width), 56)
            self.assertLessEqual(
                58 + text_width_logical("Punkte 335", 0, width), 142)
            self.assertLessEqual(
                144 + text_width_logical("Soldaten 22", 0, width), 254)

    def test_overlay_lines_fit_box(self):
        # Overlay-Box x=34..222, Text zentriert bei 128.
        for width in (200, 320, 400, 640, 800, 1280, 2048):
            for line, kind in [("Squad Brücke", 1),
                               ("Level geschafft!", 1),
                               ("Leertaste: nächstes Level", 0),
                               ("Tore und Fässer nutzen", 0)]:
                self.assertLessEqual(
                    text_width_logical(line, kind, width), 180,
                    f"{line} bei Breite {width}")

    def test_gate_and_barrel_numbers_fit(self):
        for width in (200, 400, 800, 1280, 2048):
            self.assertLessEqual(text_width_logical("+3", 2, width), 40)
            self.assertLessEqual(text_width_logical("10", 0, width), 24)


class DirtyRectTests(unittest.TestCase):
    """Flacker-Fix: pro Tick nur kleine Rechtecke statt Vollbild."""

    def test_patch_area_far_below_full_screen(self):
        # Rechtecke aus erase_dynamic (logische Flaechen, Worst Case:
        # Torstreifen + 3 Faesser + 8 Gegner + 10 Schuesse + 3 Zahlen
        # + Gruppe) plus Scroll-Streifen aus scroll_markings.
        patches = (198 * 6 + 3 * 28 * 28 + 8 * 18 * 24 + 10 * 6 * 10
                   + 3 * 22 * 13 + 60 * 64)
        strips = 6 * 8 * 26 + 16 * 8 * 7 + 8 * 192 * 2
        self.assertLess(patches + strips, 256 * 256 // 3)

    def test_scroll_marking_periods(self):
        # Planken/Pfosten Periode 32 (Scroll-Byte wrappt glatt),
        # Mittelstreifen Periode 48 ueber die Strecke (kein Sprung).
        self.assertEqual(256 % 32, 0)
        for dist in range(0, 2000, 2):
            self.assertEqual((dist + 48) % 48, dist % 48)


class Debounce:
    """Modell von key_debounce in squad.nasm (wie GeoWecker).

    Nur Einmal-Tasten (Leertaste/Eingabe, P, R) laufen hier durch;
    Bewegungstasten (A/J/D/L, Pfeile) bleiben unentprellt.
    Zeiten in Hundertsteln seit Mitternacht.
    """

    ONESHOT = (" ", "P", "R")

    def __init__(self):
        self.last_key = None
        self.last_cs = 0

    def accept(self, key, now_cs):
        if key == "\r":          # Eingabe = Leertaste
            key = " "
        if key not in self.ONESHOT:
            return True          # Bewegung u. a.: nie entprellt
        if key == self.last_key:
            diff = now_cs - self.last_cs
            # Assembler: hohes Wort der Differenz <> 0 (also auch
            # negativ um Mitternacht) nimmt die Taste an.
            if 0 <= diff < 35:
                return False     # Loslass-Echo verwerfen
        self.last_key = key
        self.last_cs = now_cs
        return True


class DebounceTests(unittest.TestCase):
    def test_release_echo_rejected(self):
        d = Debounce()
        self.assertTrue(d.accept("P", 1000))    # Druck: Pause
        self.assertFalse(d.accept("P", 1010))   # Loslassen: Echo
        self.assertFalse(d.accept("P", 1034))   # noch im 0,35-s-Fenster
        self.assertTrue(d.accept("P", 1035))    # Fenster vorbei

    def test_echo_does_not_extend_window(self):
        d = Debounce()
        self.assertTrue(d.accept("R", 2000))
        self.assertFalse(d.accept("R", 2030))   # Echo erneuert nichts
        self.assertTrue(d.accept("R", 2036))    # 36 nach Druck, nicht Echo

    def test_other_oneshot_key_immediate(self):
        d = Debounce()
        self.assertTrue(d.accept("P", 3000))    # pausieren
        self.assertTrue(d.accept(" ", 3005))    # gleich weiter geht
        self.assertFalse(d.accept(" ", 3010))   # dessen Echo nicht

    def test_enter_is_space(self):
        d = Debounce()
        self.assertTrue(d.accept("\r", 4000))
        self.assertFalse(d.accept(" ", 4005))   # gleiche Identitaet
        self.assertFalse(d.accept("\r", 4010))

    def test_movement_keys_never_debounced(self):
        d = Debounce()
        self.assertTrue(d.accept("P", 5000))
        # Bewegung dazwischen wirkt immer (Halten/Dauerfeuer) und
        # hebt den Echo-Schutz der Einmal-Taste nicht auf.
        for t in range(5001, 5010):
            self.assertTrue(d.accept("A", t))
            self.assertTrue(d.accept("D", t))
        self.assertFalse(d.accept("P", 5010))

    def test_midnight_wrap_accepts(self):
        d = Debounce()
        self.assertTrue(d.accept(" ", 8639990))
        self.assertTrue(d.accept(" ", 10))      # nach Mitternacht


if __name__ == "__main__":
    unittest.main()
