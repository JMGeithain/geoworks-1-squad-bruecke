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
2. „Squad Brücke“ im GeoManager öffnen.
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
| DGROUP ab 87h frei (Methodentabelle endet 82h) | | |

## Abschluss

- [ ] Alle Prüfpunkte OK → `native_runtime_tested` darf auf `true`
      gesetzt werden (mit diesem Bericht und Binärhash als Beleg)
- Offene Fehler / Wünsche:

## Update 12.12.2026 – Fehlerbehebung und Icon

Erster Test in Johannes' echter GeoWorks-1-Installation: Alle drei Apps
(Uhr, Squad Brücke, Kronenreich) stürzten ab und zeigten kein eigenes
Icon. Symptom hier: Blaues Viereck in einem großen Fenster, danach fror der Bildschirm ein.

Ursache: Stack-Fehler in `fill_lrect`/`frame_lrect`/`ellipse_lrect`: `add sp,14` statt 12 (x war schon per `pop` entfernt) – der Rücksprung landete falsch, das erste Hintergrund-Rechteck war alles, was gezeichnet wurde. Gemeinsam behoben in allen drei Apps:

- Eintrittsregister in `app_open` sichern/wiederherstellen, damit
  `ObjCallSuperNoLock` (489) AX=0A01h und die übrigen Parameter
  unverändert bekommt (wie in Johannes' laufender Schnecke-App,
  geoworks-1-snake).
- Stack-Bilanzen der Zeichenroutinen korrigiert.
- Pfeiltasten als VC-Codes 90h–93h (statt 1Ch–1Fh), wie Schnecke.
- GState-Handle (DI) in den Grafik-Wrappern frisch aus dem Zustand
  laden; Tick-Wiedereintrittsschutz (synchron zugestellte Ticks werden
  verworfen, wie Schnecke).
- Eigenes Icon: `icon.txt` (32×20, eigene Grafik) plus
  Moniker-Liste mit sechs Varianten (64×40/48×30 Farbe+Mono,
  64×18/48×14 Mono) als zusätzliche Ressourcen – Format wie in
  Johannes' geoworks-1-snake (`sdk-patch/icon-support.patch` dort).
  Die nötige SDK-Erweiterung (Icons.pm, Moniker-Liste in Objects.pm,
  `icon`/`window_hint`/`view.max_width|max_height` in project.json)
  liegt als `sdk-patch/icon-support.patch` bei; Vorschau:
  `icon-preview.png`.
- `window_hint` [7,2] und maximale Fenstergröße 2048×1536 wie Schnecke.

Verifikation hier: Laufzeittest unter DOSBox mit einer Kopie von
Johannes' deutschem GeoWorks 1.2.8 (SVGA 800×600): Icon erscheint im
GeoManager, App startet und ist bedienbar. Das ersetzt nicht den
Retest auf Johannes' System; `native_runtime_tested` bleibt `false`.

Aktuelle Datei: `g1squad.geo`, 10448 Byte, SHA256 `4a74c64b6296872d04e29297223b1d112e090ee161046989abd886352f32a140`,
gebaut mit NASM 3.02, `sdk.pl inspect` ohne Warnungen (11 Ressourcen).


## Update 12.12.2026 – Johannes' Retest und neue Version

Johannes' Retest der Icon-Version (10448 Byte) auf deutschem
GeoWorks 1.2.8: Alle drei Apps (Uhr, Squad Brücke, Kronenreich)
starten und haben eigene Icons; Squad Brücke flackerte stark und
die Grafik war grob.

Neue Version mit Systemschrift (Berkeley 0202h), Dirty-Rect-
Flacker-Fix und feinerer Grafik (Details in README):

- Datei: `g1squad.geo`
- Größe: 14324 Byte
- SHA256: `c15d8babb1ff7838fdf6b9d8c87427d3bb41064a733bfb70b3d7f833c05f21a5`
- Gebaut: 12.12.2026 mit pcgeos-1-sdk-v2 (inkl. `sdk-patch/icon-support.patch`),
  NASM 2.16.01, `sdk.pl inspect` ohne Warnungen, Code-Ressource 9080 Byte
- Token: `G1SQ`, Kernel 622.3, UI 693.0, Icon unverändert

### DOSBox-Laufzeittest (hier, 12.12.2026)

Testkopie unter `/tmp/geosquad-test` aus Johannes' deutschem
GeoWorks 1.2.8 (nur lokale Referenz, nichts davon ins Projekt
kopiert), DOSBox SVGA 800×600, `g1squad.geo` in `WORLD`:

- [x] Icon „Squad Brücke“ im GeoManager, Doppelklick startet
- [x] Titelschirm „Squad Brücke“ in Berkeley-Systemschrift,
      Umlaute korrekt (ü, ä), HUD Level/Punkte/Soldaten/Waffe lesbar,
      keine Überlappungen
- [x] Start per Klick, Auto-Feuer mit Leuchtspur, Mündungsfeuer
- [x] A/D bewegt die Gruppe, Begrenzung an den Straßenrändern
- [x] Gegner rot mit Helmspitze/Gewehr nach unten, Schadenszahlen,
      Punkte steigen, Soldatenverlust mit `-1`
- [x] Tore +5/-1 und +2/X2 mit Pfeilen und großer Zahl, Seite wirkt
- [x] Fässer mit Ringen/Zahl (1, 4, 5, 6 gesehen), Waffen-Upgrade
      Pistole → Gewehr im HUD, Soldaten-Belohnung
- [x] Pause mit `P` (Overlay „Pause / Leertaste: weiter“),
      Weiter mit Leertaste, Neustart mit `R`
- [x] „Level geschafft!“ mit Punkte: 110 bzw. 200, Soldaten/Waffe
      bleiben, Fortschrittsbalken voll
- [x] Fenster schließen beendet sauber, zurück im GeoManager
- [x] Flackern: 16 Rapid-Frames während des Spiels verglichen –
      kein Blau-Blitz-Zwischenbild (Straßenbereich bleibt grau,
      Blauanteil ~1 % nur vom Tor), HUD-Diff zwischen Frames
      höchstens 8 Pixel (Fortschrittsbalken), Gruppe in keinem
      Frame komplett verschwunden; nur bewegte Objekte und
      Scroll-Markierungen ändern sich
- [ ] Maximiertes Fenster: Maximieren ließ sich per Automation
      nicht auslösen; Größenänderung läuft über denselben
      Vollbild-Pfad wie Expose und ist von Johannes zu prüfen
- [ ] Game Over (0 Soldaten) im DOSBox-Test nicht erreicht;
      Overlay-Text „Spiel vorbei“ analog zum Sieg-Overlay

Erkenntnisse aus dem Test, die in den Code eingeflossen sind:
`GrDrawText`-y ist die Glyphen-Oberkante; Umlaute als
GEOS-Zeichensatz-Bytes (ü=9Fh, ä=8Ah); Tastendruck und -loslassen
kommen beide als Zeichen an, daher pausiert `P` nur noch und
Leertaste im Spiel wird ignoriert.

### Retest durch Johannes (offen)

- [ ] Neue `g1squad.geo` (14324 Byte, Hash oben) in `WORLD` einer
      Testkopie legen, GeoWorks neu starten
- [ ] Flackern weg bzw. deutlich weniger? Hintergrund/HUD stabil?
- [ ] Berkeley-Schrift überall lesbar, Umlaute korrekt?
- [ ] Grafik feiner, Soldaten/Gegner/Tore/Fässer unterscheidbar?
- [ ] Maximiertes Fenster: Layout und Schriftgröße passend?
- [ ] Pause mit `P`, Weiter mit Leertaste; Tempo wie vorher?
- [ ] Erst nach diesem Retest `native_runtime_tested` ändern


## Update 12.12.2026 – Programmname „Squad Brücke“

Johannes' Retest der verbesserten Version: alles viel besser und
gut zu lesen, kein sichtbares Flackern mehr. Programmname auf
seinen Wunsch überall mit ü: „Squad Brücke“ (GeoManager,
Fenstertitel, Startbildschirm, Langname; Token/Dateiname
unverändert). SDK-Erweiterung konvertiert Umlaute im Langnamen in
GEOS-Bytes (ü = 9Fh).

- [x] DOSBox-Test (Kopie GeoWorks 1.2.8): „Squad Brücke“ im
      GeoManager und als Fenstertitel (Screenshot)
- [x] Host-Tests 21 OK, statischer Check OK, Inspect ohne Warnungen
- [ ] Johannes' Retest dieser Version auf seinem System

Getestete Datei: `g1squad.geo`, 14324 Byte, SHA256
`91a20ba4a5a2ab86989a22438cf4d601b9dc128c675ac6082c2c9347730d02a9`.
Kein GitHub-Upload.


## Update 12.12.2026 – HUD-Überlagerung beim Maximieren

Johannes' Fehlerbericht (Screenshot): Beim Vergrößern/Maximieren
standen die Zahlen oben im HUD-Text („Level“, „Punkte“,
„Soldaten“ überlagert), im kleinen Modus alles super. Ursache:
Punktgröße als (pt−8) in 4 Bit gepackt, Überlauf ab 24 pt
(HUD maximiert), Breiten-Schätzung rechnete mit 8 pt, Cursor
rückte zu wenig vor. Fix: eigenes Byte `ST_FSIZE` (87h) für die
Punktgröße; Level-Löschfeld endet jetzt an der Punkte-Spalte.
Kronenreich und Uhr auf dieselbe Fehlerklasse geprüft: Punktgröße
dort bereits eigenes Byte bzw. ein Text für Beschriftung+Wert,
keine Änderung nötig.

- [x] Host-Tests 22 OK (inkl. Regression Cursor-Vorschub >23 pt,
      HUD-Felder bis 2048 px), statischer Check OK (inkl.
      Regression gegen 4-Bit-Packen), Inspect ohne Warnungen
- [x] DOSBox-Test (Kopie GeoWorks 1.2.8, SVGA 800×600):
      Squad Brücke Startgröße – HUD sauber
- [x] Squad Brücke große Startgröße 640×480 – HUD sauber
- [x] Squad-Testvariante mit 28-pt-HUD-Schrift (über den 24 pt
      beim Maximieren) – Werte hinter den Beschriftungen,
      keine Überlagerung
- [x] Kronenreich klein und 640×480 – HUD Level/Züge/Punkte/Ziel
      ohne Überlagerung
- [x] Uhr klein und 640×480 – Texte ohne Überlagerung,
      „SA., 12. DEZ. 2026“, Wochentage MO.–SO.
- [ ] Johannes' Retest: maximiertes Fenster, HUD-Werte stehen
      sauber hinter Level/Punkte/Soldaten

Getestete Datei: `g1squad.geo`, 14292 Byte, SHA256
`3878a6359e6cc3d5b2d456f9d92a97307d01b6a8140baabc99c0d4a78d8e53b9`.
Kein GitHub-Upload.


## Update 17.12.2026 – Tasten-Entprellung wie GeoWecker

GeoWorks liefert Drücken und Loslassen beide als Zeichen. Die
Einmal-Tasten Leertaste/Eingabe, `P` und `R` wirken jetzt wie in
GeoWecker nur einmal je 0,35 s (dieselbe Taste, DOS-Zeit
`INT 21h AH=2Ch`, Eingabe = Leertaste); eine andere Einmal-Taste
wirkt sofort. Bewegungstasten `A`/`J`/`D`/`L` und Pfeile links/
rechts bleiben bewusst unentprellt (Halten/Dauerfeuer), Maus,
Spielablauf, Anzeige, Berkeley und „Squad Brücke“ mit ü unverändert.
Entprell-Zustand im DGROUP 82h–86h vor `ST_FSIZE` (87h).

- [x] Host-Tests 28 OK (inkl. 6 Entprell-Modelltests), statischer
      Check inkl. Entprell-Regression OK, SDK-Build + Inspect ohne
      Warnungen, SDK-Tests 739/739
- [x] Basebox-Test (eigene Testkopie, deutsches GeoWorks 1.2.8,
      800×600, `G1SQUAD.GEO` in `WORLD`, Hash wie unten): Start über
      GeoManager-Icon „Squad Brücke“, Titelschirm Berkeley mit ü,
      HUD klein ohne Überlagerung
- [x] Maus: Klick startet, Klick setzt Gruppe auf x-Position
- [x] Tasten einzeln: `A`/`D`/`J`/`L`/Pfeil links/Pfeil rechts
      bewegen die Gruppe; `A` 1,6 s gehalten fährt stetig an den
      linken Rand (Dauerfeuer erhalten)
- [x] `P` pausiert genau einmal (Overlay „Pause / Leertaste:
      weiter / R: Neustart“, kein sofortiges Weiter durch Echo),
      Leertaste setzt fort, erneut `P` + Eingabe setzt fort,
      `R` startet neu (Punkte 35 → 0, Soldaten 8 → 3)
- [x] Maximiert: HUD Level/Punkte/Soldaten/Pistole sauber getrennt,
      keine Überlagerung; 8 Frames verglichen, kein Leer-/Blitz-
      frame, HUD-Diff nur Fortschrittsbalken (9–36 von 39000 Pixeln)
- [x] Schließen (Alt+F4) sauber zurück im GeoManager, Neustart über
      Icon wieder Titelschirm, danach Spiel + Pause erneut OK
- [ ] Leertaste-Start ab Titelschirm in Basebox nicht isoliert
      prüfbar: Tastatur kam erst nach Klick in die Spielfläche an
      (Fokus, wie bisher); Maus-Start und Leertaste/Eingabe-Weiter
      aus der Pause sind geprüft (gleicher `start_play`-Pfad)
- [ ] Johannes' Retest auf seinem System: wirkt jede Einmal-Taste
      (Leertaste/Eingabe, `P`, `R`) jetzt genau einmal, Bewegung
      mit Halten wie bisher, maximiert HUD sauber? Erst danach
      `native_runtime_tested` ändern

Getestete Datei: `g1squad.geo`, 14436 Byte, SHA256
`2f1be5d8ea9c4f16a7795080e8b45a2851de7792838017b2fd9e6b01485428c0`
(vorher 14292 Byte, `3878a635…`), NASM 3.02, Code-Ressource
9198 Byte, 11 Ressourcen. Kein GitHub-Upload.
