# Squad Brücke – Squad-Runner für GeoWorks 1.x

Ein Spiel nach dem Spielprinzip von TopWar, umgesetzt als eigenes
2D-Spiel für GeoWorks Ensemble 1.2: Eine Gruppe blauer Soldaten läuft
automatisch eine Brücke entlang und schießt nach vorn. Der Spieler
steuert die Gruppe nur links/rechts, wählt an Toren die bessere Seite,
zerstört Fässer für Verstärkung und bessere Waffen und weicht roten
Gegnern aus bzw. schießt sie ab. Alle Grafiken sind selbst gezeichnet
(einfache Rechteck-/Ellipsen-Sprites und eine eigene 5×7-Schrift) –
keine Original-TopWar-Grafiken oder -Assets.

Gebaut wird mit dem
[pcgeos-1-sdk-v2](https://github.com/JMGeithain/pcgeos-1-sdk-v2)
(Ensemble-1.2-Profil, Kernel 622.3, UI 693.0, 8086-NASM). Projektaufbau
und Manifest folgen dem Uhr-Projekt `geoworks-clock`.

**Status: noch nicht nativ getestet.** `native_runtime_tested` steht im
Manifest auf `false`. Gebaut und strukturell geprüft ist die `.geo`
(siehe „Build“), verifiziert sind die Host-Tests unter `tests/` und eine
Layout-Simulation. Der erste Laufzeittest unter einer echten
Ensemble-1.2-Installation steht noch aus (siehe `TESTBERICHT.md`).

## Vorschau

Simulierte Anzeige (kein GEOS-Screenshot), groß und klein:

![Squad Brücke, große Anzeige](preview-640.png)

![Squad Brücke, kleine Anzeige](preview-320.png)

## Spielfunktionen

- **Gruppe:** Start mit 3 Soldaten, bis zu 24. Gezeichnet werden bis zu
  12 Soldaten in Formation, die Zahl steht über der Gruppe. Bis zu
  6 Soldaten schießen gleichzeitig geradeaus nach vorn (Auto-Feuer).
- **Gegner:** Rote Soldaten laufen der Gruppe entgegen. Treffer zeigen
  Schadenszahlen (z. B. `-10`), Gegner fallen um (+10 Punkte). Erreicht
  ein Gegner die Gruppe, verliert man 1 Soldaten (roter Blitz, `-1`).
- **Tore:** Blaue Tore vermehren die Gruppe (`+1`, `+3`, `+5` oder
  `X2` = verdoppeln), rote verringern sie (`-1`, `-2`). Die Seite wird
  durch die Position der Gruppe gewählt, wenn die Torlinie erreicht ist.
- **Fässer:** Zahl auf dem Fass = noch nötige Treffer (1, 2, 4, 5, 6
  oder 10). Zerstört man ein Fass, gibt es +25 Punkte und eine
  Belohnung: 2 Soldaten (blaue Köpfe über dem Fass) oder ein
  Waffen-Upgrade (Waffensymbol über dem Fass). Ein nicht zerstörtes
  Fass, das in die Gruppe fährt, kostet 1 Soldaten.
- **Waffen:** Pistole (Schaden 10) → Gewehr (15) → MG (20) → Minigun
  (25), jeweils mit höherer Feuerrate. Name steht oben rechts.
- **Level:** Ziel ist das Streckenende (Fortschrittsbalken oben).
  Danach geht es mit Soldaten, Waffe und Punkten ins nächste Level:
  Gegner werden zäher (10 → 20 → … → max. 50 Trefferpunkte), schneller
  und erscheinen häufiger, die Strecke wird länger.
- **Ende:** Bei 0 Soldaten ist das Spiel vorbei; Neustart mit
  Leertaste. Pause mit `P`, Neustart jederzeit mit `R`.
- **Skalierendes Layout:** Logische Koordinaten 0×0 bis 255×255 werden
  auf die Fenstergröße abgebildet (gelesen über das dokumentierte
  `GrGetWinBounds`). Kleines Fenster ist spielbar, maximiert groß.
  Ein echtes Vollbild ohne Fensterrahmen gibt der SDK-Adapter nicht
  her – **maximiertes Fenster ist der Vollbild-Modus**. Startgröße
  400×480 (SDK-Grenze für das Startfenster: max. 640×480).

## Bedienung

| Eingabe | Wirkung |
|---|---|
| `A` / `J` / Pfeil links | Gruppe nach links |
| `D` / `L` / Pfeil rechts | Gruppe nach rechts |
| Mausklick | Gruppe auf angeklickte x-Position setzen |
| Leertaste / Eingabe | Start, nach Sieg weiter, nach Game Over Neustart |
| `P` | Pause an/aus |
| `R` | Neustart (Level 1) |

Geschossen wird automatisch; gesteuert wird nur die Position.

## Projektstruktur

| Datei | Inhalt |
|---|---|
| `project.json` | SDK-Manifest: Name `g1squad`, Token `G1SQ`, Startgröße 400×480 |
| `squad.nasm` | Gesamtes Spiel (8086-NASM, eine Datei wie das SDK-Beispiel) |
| `g1squad.geo` | Gebaute Anwendung (6396 Byte, Hash siehe unten); Kopie samt `build-report.json` unter `build/` |
| `tools/render_preview.py` | Layout-Simulation (kein GEOS-Screenshot) |
| `preview-320.png`, `preview-640.png` | Simulierte Anzeige klein/groß |
| `tests/test_logic.py` | Host-Tests der Spiellogik (Tore, Kampf, Level) |
| `tests/check_source.py` | Statischer Check: Labels, 8086-Befehle, Ordinale, DGROUP |
| `TESTBERICHT.md` | Vorlage für den ersten Laufzeittest |

Der Spielzustand liegt im DGROUP ab Offset 88h: Die Prozessklasse bei
40h belegt 18 Byte plus 6 Byte je Methode, bei 8 Methoden endet die
Tabelle bei 82h. Alle Figuren stehen in festen Arrays (8 Gegner,
10 Schüsse, 3 Fässer, 1 Torpaar, 3 Schadenszahlen) in den 120 Byte
bis zum DGROUP-Ende bei 100h.

## Build

Voraussetzung ist NASM (hier 2.16.01) und das SDK. Der
Anwendungs-Build braucht keine Zielinstallation; `--target-root` ist
optional und prüft zusätzlich eine eigene Ensemble-1.2-Installation.

```sh
cd pcgeos-1-sdk-v2
perl sdk.pl check --project ../geoworks-topwar
perl sdk.pl build --project ../geoworks-topwar
perl sdk.pl inspect build/g1squad/g1squad.geo --summary
```

Ergebnis ist `build/g1squad/g1squad.geo` im SDK-Arbeitsverzeichnis.
Zum Testen GEOS sauber beenden, die Datei in `WORLD` einer **Testkopie**
der Installation legen, GEOS neu starten und „Squad Bruecke“ im
GeoManager öffnen. Originalinstallation unverändert lassen.

Verifizierter Build vom 12.12.2026 (SDK-Commit `8ff60e9`, NASM 2.16.01,
ohne `--target-root`):

- `g1squad.geo`, 6396 Byte, Code-Ressource 5176 Byte
- SHA256 `fc0f398c02450c0c5a63bfff5132e73629753ced209160db3473d96d94a779cc`
- `sdk.pl inspect`: strukturell gültiges PC/GEOS-1.x-Format, Name
  `g1squad`, Langname „Squad Bruecke“, Token `G1SQ`, Kernel 622.3,
  UI-Import 693.0, keine Warnungen
- `target_verification: null`, `runtime_tested: false` – kein
  Laufzeittest, da hier keine Ensemble-1.2-Installation vorhanden ist

## Annahmen – bitte beim ersten Laufzeittest prüfen

Das SDK belegt nur 32 Kernel-Aufrufe; dieses Spiel benutzt
ausschließlich dokumentierte Ordinale (149, 169, 184, 211, 212, 316,
324, 336, 346, 355, 440, 446, 447, 489). Für ein Spiel fehlen im
belegten Ausschnitt aber Timer-Start und die genauen Eingabeparameter.
Diese Punkte sind in `squad.nasm` als Annahmen markiert und einzeln
abschaltbar (`USE_POLL_LOOP`, `USE_SPEAKER_BEEP`):

| Annahme | Umsetzung | Wenn sie nicht trägt |
|---|---|---|
| Periodischer Tick | Selbstnachricht `MSG_GAME_TICK` (0B01h) per `ObjMessage` an den eigenen Prozess (Handle:0) mit `MF_FORCE_QUEUE` (4000h), dazwischen `TimerSleep` mit 4 Ticks (ca. 15 Ticks/s bei 60 Ticks/s) | Spiel steht oder läuft zu schnell/langsam; Tick-Wert in `game_tick` anpassen oder `USE_POLL_LOOP` auf 0 (dann nur Neuzeichnen bei Eingabe) |
| Tastatur | Nachricht 007Bh, `CX` = Zeichen, `DL` Bit 7 = Taste losgelassen; Pfeiltasten als Zeichen 1Ch/1Dh angenommen | `A`/`D` bzw. `J`/`L` und Maus funktionieren weiter; Pfeiltasten ggf. ohne Wirkung |
| Maus | Nachricht 00C3h, `CX`/`DX` = Position der Auswahl | Klicksteuerung ohne Wirkung, Tastatur bleibt |
| Lautsprecher | PIT Kanal 2 + Port 61h wie unter DOS, kurze Pieptöne bei Treffer/Belohnung | Mit `USE_SPEAKER_BEEP` auf 0 abschalten |
| Farben | VGA-Palettenindizes (1 = blau, 4 = rot, 7 = grau, 9 = hellblau, 12 = hellrot, 14 = gelb, 15 = weiß) | Farben wirken anders, Spiel bleibt spielbar |
| DGROUP frei ab 88h | Aus dem SDK-Builder abgeleitet (Klasse 40h + 18 + 6×8 Methoden = 82h) | Zustand würde Methodentabelle überschreiben; dann Arrays verkleinern und Zustand weiter nach hinten legen |

Alle Annahmen stehen auch im Kopf von `squad.nasm`.

## Tests

```sh
python3 -m unittest discover -s tests -v   # 15 Logiktests
python3 tests/check_source.py              # statischer Quellcheck
python3 tools/render_preview.py            # Vorschau-Bilder neu erzeugen
```

Die Host-Tests modellieren die Rechenvorschriften (Torwerte und
Begrenzung, Waffenwerte, Gegner-Skalierung, Kollisionen, Levelziel),
sie sind kein Lauf des GEOS-Programms.
