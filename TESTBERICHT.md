# Testbericht – Squad Brücke (GeoWorks 1.x)

Status: **noch nicht nativ getestet** – Vorlage für den ersten
Laufzeittest. Erst nach ausgefülltem Bericht darf
`native_runtime_tested` in `project.json` geändert werden.

## Getestete Datei

- Datei: `g1squad.geo`
- Größe: 6396 Byte
- SHA256: `fc0f398c02450c0c5a63bfff5132e73629753ced209160db3473d96d94a779cc`
- Gebaut: 12.12.2026 mit pcgeos-1-sdk-v2 (Commit `8ff60e9`),
  NASM 2.16.01, ohne `--target-root`
- Token: `G1SQ`, Kernel 622.3, UI 693.0

## Zielkonfiguration (ausfüllen)

- GeoWorks-/Ensemble-Version:
- DOS-Version / Emulator (falls zutreffend):
- Grafiktreiber / Auflösung:
- Installation: Testkopie, `g1squad.geo` in `WORLD` abgelegt: ja / nein
- Datum des Tests:
- Tester:

## Ablauf

1. GEOS sauber beenden, `g1squad.geo` in `WORLD` einer **Testkopie**
   der Installation legen, GEOS neu starten.
2. „Squad Bruecke“ im GeoManager öffnen.
3. Punkte unten der Reihe nach prüfen und abhaken; Auffälligkeiten
   (Fehler, Absturz, falsche Farben, Tempo) mit Uhrzeit notieren.

## Prüfpunkte

### Start und Darstellung

- [ ] Programm startet ohne Fehler, Titelschirm „SQUAD BRUECKE“ sichtbar
- [ ] Brücke erkennbar: Wasser an den Seiten, Straße mit Mittelstreifen,
      rote Geländer mit Pfosten
- [ ] Blaue Soldatengruppe unten, Zahl darüber, HUD oben
      (LEVEL / PUNKTE / SOLDATEN / Waffenname, Fortschrittsbalken)
- [ ] Farben plausibel (blau/rot/grau/gelb), nichts grob falsch

### Fenster

- [ ] Kleines Fenster: Spielfeld kompakt, aber erkennbar und spielbar
- [ ] Maximiertes Fenster: Anzeige groß, Layout skaliert mit
- [ ] Fenster verschieben, überdecken/freilegen: Bild wird korrekt
      neu gezeichnet, keine Reste
- [ ] Minimieren/Wiederherstellen: Spiel läuft danach weiter

### Steuerung und Spielablauf

- [ ] Leertaste startet das Spiel, Gruppe läuft automatisch
      (Straße scrollt), Auto-Feuer sichtbar (gelbe Schüsse, Mündungsfeuer)
- [ ] `A`/`D` bewegt die Gruppe links/rechts, Begrenzung an den
      Straßenrändern
- [ ] Pfeiltasten links/rechts bewegen die Gruppe (Annahme prüfen)
- [ ] Mausklick setzt die Gruppe auf die angeklickte x-Position
- [ ] Rote Gegner laufen entgegen, Treffer zeigen Schadenszahlen
      (z. B. `-10`), Gegner fallen um, Punkte steigen
- [ ] Gegner erreicht die Gruppe: 1 Soldat weniger, roter Blitz, `-1`
- [ ] Blaues Tor vermehrt die Gruppe (z. B. `+3`), rotes verringert
      sie (`-1`); Seite hängt von der Gruppenposition ab
- [ ] `X2`-Tor verdoppelt die Soldatenzahl (max. 24)
- [ ] Fass-Zahl sinkt pro Treffer; zerstörtes Fass gibt 2 Soldaten
      oder Waffen-Upgrade (Waffenname oben rechts wechselt,
      Feuerrate/Schaden steigen)
- [ ] Nicht zerstörtes Fass in der Gruppe kostet 1 Soldaten
- [ ] Fortschrittsbalken füllt sich; am Streckenende „LEVEL
      GESCHAFFT!“, Leertaste startet das nächste Level mit
      Soldaten/Waffe/Punkten, Gegner zäher/schneller
- [ ] Bei 0 Soldaten „GAME OVER“ mit Punktestand, Leertaste Neustart
- [ ] `P` pausiert und setzt fort, `R` startet neu
- [ ] Pieptöne bei Treffer/Belohnung hörbar (oder bewusst stumm)

### Beenden

- [ ] Fenster schließen beendet das Programm sauber, kein Hängen
- [ ] Erneutes Öffnen startet wieder mit Titelschirm

## Annahmen – Ergebnis

| Annahme | Trägt? (ja/nein) | Beobachtung |
|---|---|---|
| Selbstnachricht-Tick (`USE_POLL_LOOP`), Tempo ca. 15 Ticks/s | | |
| Tastatur 007Bh, `CX` = Zeichen, Loslassen in `DL` Bit 7 | | |
| Pfeiltasten als Zeichen 1Ch/1Dh | | |
| Maus 00C3h, `CX`/`DX` = Position | | |
| Lautsprecher über PIT/Port 61h (`USE_SPEAKER_BEEP`) | | |
| VGA-Palettenfarben | | |
| DGROUP ab 88h frei (Methodentabelle endet 82h) | | |

## Abschluss

- [ ] Alle Prüfpunkte OK → `native_runtime_tested` darf auf `true`
      gesetzt werden (mit diesem Bericht und Binärhash als Beleg)
- Offene Fehler / Wünsche:
