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


if __name__ == "__main__":
    unittest.main()
