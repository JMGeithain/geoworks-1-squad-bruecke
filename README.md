# Squad Brücke – Squad-Runner für GeoWorks 1.x

Ein Spiel nach dem Spielprinzip von TopWar, umgesetzt als eigenes
2D-Spiel für GeoWorks Ensemble 1.2: Eine Gruppe blauer Soldaten läuft
automatisch eine Brücke entlang und schießt nach vorn. Der Spieler
steuert die Gruppe nur links/rechts, wählt an Toren die bessere Seite,
zerstört Fässer für Verstärkung und bessere Waffen und weicht roten
Gegnern aus bzw. schießt sie ab. Alle Grafiken sind selbst gezeichnet
(Rechteck-/Ellipsen-Sprites mit Konturen und Schattierung) – keine
Original-TopWar-Grafiken oder -Assets. Alle Texte nutzen die
GeoWorks-Systemschrift **Berkeley** (Font-ID 0202h über `GrSetFont`,
`GrSetTextColor` und `GrDrawText`), die Schriftgröße hängt an der
Fensterbreite.

Gebaut wird mit dem
[pcgeos-1-sdk-v2](https://github.com/JMGeithain/pcgeos-1-sdk-v2)
(Ensemble-1.2-Profil, Kernel 622.3, UI 693.0, 8086-NASM). Projektaufbau
und Manifest folgen dem Uhr-Projekt `geoworks-clock`.

**Status: läuft laut Johannes' Retest vom 12.12.2026 auf deutschem
GeoWorks 1.2.8** (Icon vorhanden, Spiel startet; damals starkes
Flackern und grobe Grafik – beides ist in der aktuellen Version
behoben, siehe „Update 12.12.2026 – Systemschrift, Flacker-Fix,
feinere Grafik“ unten). `native_runtime_tested` bleibt im Manifest
auf `false`, bis Johannes die neue Version auf seinem System
gegengetestet hat. Verifiziert sind außerdem die Host-Tests unter
`tests/`, eine Layout-Simulation und ein Laufzeittest unter DOSBox
mit einer Kopie von Johannes' deutschem GeoWorks 1.2.8
(siehe `TESTBERICHT.md`).

## Vorschau

Simulierte Anzeige (kein GEOS-Screenshot, im Bild beschriftet),
groß und klein:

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
  Leertaste. Pause mit `P` (weiter mit Leertaste oder Klick),
  Neustart jederzeit mit `R`.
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
| Leertaste / Eingabe | Start, nach Pause weiter, nach Sieg weiter, nach Game Over Neustart |
| `P` | Pause (weiter mit Leertaste/Klick) |
| `R` | Neustart (Level 1) |

Geschossen wird automatisch; gesteuert wird nur die Position.

GeoWorks liefert Drücken und Loslassen einer Taste beide als Zeichen.
Die Einmal-Tasten Leertaste/Eingabe, `P` und `R` sind deshalb wie in
GeoWecker entprellt: Dieselbe Taste wirkt innerhalb von 0,35 s nur
einmal, eine andere Einmal-Taste sofort. Die Bewegungstasten
`A`/`J`/`D`/`L` und Pfeile links/rechts sind bewusst nicht
entprellt, damit Halten und schnelles Tippen die Gruppe weiter
stetig bewegen.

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

Der Spielzustand liegt im DGROUP ab Offset 82h: Die Prozessklasse bei
40h belegt 18 Byte plus 6 Byte je Methode, bei 8 Methoden endet die
Tabelle bei 82h (letztes Tabellenbyte 81h). Bei 82h–86h steht die
Tasten-Entprellung (letzte Einmal-Taste + Zeitpunkt), ab 87h der
übrige Spielzustand. Alle Figuren stehen in festen Arrays (8 Gegner,
10 Schüsse, 3 Fässer, 1 Torpaar, 3 Schadenszahlen) bis zum
DGROUP-Ende bei 100h.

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
der Installation legen, GEOS neu starten und „Squad Brücke“ im
GeoManager öffnen. Originalinstallation unverändert lassen.

Verifizierter Build vom 12.12.2026 (SDK-Commit `8ff60e9`, NASM 2.16.01,
ohne `--target-root`):

- `g1squad.geo`, 6396 Byte, Code-Ressource 5176 Byte
- SHA256 `fc0f398c02450c0c5a63bfff5132e73629753ced209160db3473d96d94a779cc`
- `sdk.pl inspect`: strukturell gültiges PC/GEOS-1.x-Format, Name
  `g1squad`, Langname „Squad Brücke“, Token `G1SQ`, Kernel 622.3,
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
| DGROUP frei ab 82h | Aus dem SDK-Builder abgeleitet (Klasse 40h + 18 + 6×8 Methoden = 82h) | Zustand würde Methodentabelle überschreiben; dann Arrays verkleinern und Zustand weiter nach hinten legen |

Alle Annahmen stehen auch im Kopf von `squad.nasm`.

## Tests

```sh
python3 -m unittest discover -s tests -v   # 28 Logiktests (inkl. Entprell-Modell)
python3 tests/check_source.py              # statischer Quellcheck
python3 tools/render_preview.py            # Vorschau-Bilder neu erzeugen
```

Die Host-Tests modellieren die Rechenvorschriften (Torwerte und
Begrenzung, Waffenwerte, Gegner-Skalierung, Kollisionen, Levelziel),
sie sind kein Lauf des GEOS-Programms.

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

Datei dieser Version: `g1squad.geo`, 10448 Byte, SHA256 `4a74c64b6296872d04e29297223b1d112e090ee161046989abd886352f32a140`,
gebaut mit NASM 3.02, `sdk.pl inspect` ohne Warnungen (11 Ressourcen).

## Update 12.12.2026 – Systemschrift, Flacker-Fix, feinere Grafik

Johannes' Retest der Icon-Version auf deutschem GeoWorks 1.2.8:
Alle drei Apps starten und haben Icons, Squad Brücke flackerte aber
stark und die Grafik war grob. Diese Version behebt beides:

- **Systemschrift:** Alle Texte (HUD Level/Punkte/Soldaten/Waffe,
  Start-/Pause-/Sieg-/Game-Over-Texte, Torzahlen +1/+3/-1/-2/X2,
  Fasszahlen, Schadenszahlen) zeichnet jetzt die GeoWorks-Systemschrift
  Berkeley (Font-ID 0202h) über die im SDK dokumentierten Ordinale
  `GrSetFont` (366), `GrSetTextColor` (359) und `GrDrawText` (330).
  Die eigene 5×7-Pixelschrift ist entfernt. Schriftgrößen hängen an
  der Fensterbreite (HUD Breite/34, Titel Breite/17, Torzahl Breite/24,
  klein Breite/32, jeweils begrenzt), damit nichts überläuft.
  Umlaute stehen als Bytes des GEOS-Zeichensatzes im Text
  (MacRoman-ähnlich: ü=9Fh, ä=8Ah, ö=9Ah, ß=A7h) und erscheinen
  korrekt („Squad Brücke“, „Fässer“, „nächstes Level“).
- **Flacker-Fix (Dirty Rects):** Kein kompletter Bildschirmneuaufbau
  pro Tick mehr. Pro Tick werden nur die Scroll-Markierungen
  (Plankenfugen, Mittelstreifen-Stücke, Geländerpfosten, Wasser-Glitzer)
  als schmale Streifen korrigiert, die alten Rechtecke der bewegten
  Objekte (Soldaten, Gegner, Schüsse, Tore, Fässer, Schadenszahlen)
  mit dem exakt wiederhergestellten Hintergrund übermalt und die
  Objekte an der neuen Position gezeichnet. HUD-Felder werden nur bei
  geändertem Wert neu gezeichnet, der Fortschrittsbalken nur um das
  geänderte Stück. Vollbild gibt es nur bei Expose, Größenänderung
  und Zustandswechsel; im Titel-/Pause-/Sieg-/Game-Over-Zustand
  zeichnet der Tick gar nichts. Pieptöne werden erst nach dem
  Zeichnen gespielt, damit ihre Wartezeit die Objekte nicht
  unsichtbar macht. Tick-Rate und Spielgeschwindigkeit sind
  unverändert (TimerSleep 4).
- **Feinere Grafik:** Soldaten mit Helm (Krempe, Glanz, Stern bzw.
  Spitze und Brauen beim Gegner), Gesicht, Weste, Gürtel, Armen,
  Beinen mit Schrittphase, Stiefeln, Gewehr mit Schaft/Lauf/Magazin
  und Schatten; Gegner rot und unterscheidbar. Brücke mit
  Plankenfugen, Gehwegen, doppeltem Geländer mit Pfosten und Kappen,
  Wasser mit Glitzer und Wellen. Tore mit Rahmen, Schattierung,
  Abwärtspfeilen, Pfosten mit gelben Kappen und großer Zahl mit
  Schatten. Fässer mit Dauben, Metallringen, Deckelrand, Zahl und
  Belohnungssymbol (Helme bzw. Gewehr mit Stern). Schüsse mit
  Leuchtspur, Mündungsfeuer als Stern, Trefferblitz als Rahmen um
  die Gruppe. Icon unverändert.
- **Steuerung:** Im DOSBox-Test kamen Tastendruck und -loslassen
  beide als Zeichen an (das angenommene Loslass-Flag trägt nicht).
  Darauf ist die Steuerung jetzt ausgelegt: `P` pausiert nur noch
  (weiter mit Leertaste/Klick), Leertaste im Spiel wird ignoriert
  (kein versehentlicher Neustart), Schrittweite kleiner.

Verifikation hier: SDK-Build und `sdk.pl inspect` ohne Warnungen,
21 Host-Tests plus statischer Quellcheck, Laufzeittest unter DOSBox
mit einer Kopie von Johannes' deutschem GeoWorks 1.2.8 (SVGA 800×600,
nur lokale Referenz, nichts davon im Projekt): Icon im GeoManager,
Titelschirm mit Berkeley-Schrift und korrekten Umlauten, Spiel
startet per Klick, Auto-Feuer, Tore +5/-1 und +2/X2, Fässer mit
Zahlen und Waffen-Upgrade (Pistole → Gewehr), Schadenszahlen,
Pause/Weiter, Level geschafft mit Punktestand, Fenster schließen
sauber. Frame-Vergleiche während des Spiels: kein Blau-Blitz-
Zwischenbild, Hintergrund und HUD stabil (HUD-Diff zwischen
aufeinanderfolgenden Frames nur der Fortschrittsbalken), nur
bewegte Objekte und Scroll-Markierungen ändern sich. Das ersetzt
nicht Johannes' Retest auf seinem System; `native_runtime_tested`
bleibt `false`.

Aktuelle Datei: `g1squad.geo`, 14324 Byte, SHA256 `91a20ba4a5a2ab86989a22438cf4d601b9dc128c675ac6082c2c9347730d02a9`,
gebaut mit NASM 2.16.01, `sdk.pl inspect` ohne Warnungen (11 Ressourcen,
Code-Ressource 9080 Byte).


## Update 12.12.2026 – Programmname mit ü

Johannes' Retest der verbesserten Version: alles viel besser und
gut zu lesen, kein sichtbares Flackern mehr. Auf seinen Wunsch heißt
das Programm jetzt überall **„Squad Brücke“** statt „Squad Bruecke“:
GeoManager-Name, Fenstertitel, Startbildschirm und Langname in
`project.json`/`.geo`. Token `G1SQ` und Dateiname `g1squad.geo`
bleiben unverändert. Dafür konvertiert die SDK-Erweiterung
(`sdk-patch/icon-support.patch`) Umlaute im Langnamen von UTF-8 in
GEOS-Zeichensatz-Bytes (ü = 9Fh).

Verifikation: SDK-Build und `sdk.pl inspect` ohne Warnungen,
21 Host-Tests und statischer Quellcheck OK. DOSBox-Laufzeittest mit
Kopie des deutschen GeoWorks 1.2.8 (nur lokale Referenz):
„Squad Brücke“ im GeoManager und als Fenstertitel per Screenshot
geprüft. `native_runtime_tested` bleibt bis zu Johannes' Retest
`false`.

Aktuelle Datei: `g1squad.geo`, 14324 Byte, SHA256
`91a20ba4a5a2ab86989a22438cf4d601b9dc128c675ac6082c2c9347730d02a9`.
Kein GitHub-Upload erfolgt.


## Update 12.12.2026 – HUD-Überlagerung beim Maximieren behoben

Johannes' Fehlerbericht: Beim Vergrößern/Maximieren standen die
HUD-Werte oben im Beschriftungstext („Level“, „Punkte“, „Soldaten“),
im kleinen Modus war alles gut. Ursache war nicht das Layout, sondern
die gespeicherte Punktgröße: Sie lag als (pt−8) in 4 Bit gepackt im
Farb-Byte und lief ab 24 pt über (HUD maximiert = 24 pt). Die
Breiten-Schätzung für den Textcursor rechnete dann mit 8 pt und
rückte den Cursor viel zu wenig vor, sodass der Wert auf der
Beschriftung landete.

Fix: Die Punktgröße steht jetzt als ganzes Byte in einer eigenen
DGROUP-Zelle (`ST_FSIZE`, Offset 87h, Methodentabelle endet bei
82h); Textfarbe und Punktgröße sind getrennt. Zusätzlich löscht das
Level-Feld nur noch bis zur Punkte-Spalte (x=56) statt 2 Einheiten
darüber. Dieselbe Fehlerklasse wurde bei Kronenreich und Uhr
geprüft: Dort steht die Punktgröße bereits in einem eigenen Byte
bzw. Beschriftung und Wert werden als ein Text gezeichnet – keine
Änderung nötig, beide im DOSBox-Test klein und groß ohne
Überlagerung geprüft.

Verifikation: 22 Host-Tests (inkl. Regressionstest für den
Cursor-Vorschub bei >23 pt und HUD-Felder bis 2048 px Breite),
statischer Check mit neuer Regression (kein 4-Bit-Packen der
Punktgröße), SDK-Build und `sdk.pl inspect` ohne Warnungen.
DOSBox-Laufzeittest mit Kopie des deutschen GeoWorks 1.2.8
(SVGA 800×600, nur lokale Referenz): Squad Brücke in Startgröße
und in großer Startgröße (640×480) ohne Überlagerung; zusätzlich
eine Testvariante mit 28-pt-HUD-Schrift (größer als die 24 pt beim
Maximieren auf Johannes' System) – Werte stehen sauber hinter den
Beschriftungen. Kronenreich und Uhr ebenfalls klein und groß
(640×480) ohne Überlagerung. `native_runtime_tested` bleibt bis zu
Johannes' Retest `false`.

Aktuelle Datei: `g1squad.geo`, 14292 Byte, SHA256
`3878a6359e6cc3d5b2d456f9d92a97307d01b6a8140baabc99c0d4a78d8e53b9`.
Kein GitHub-Upload erfolgt.


## Update 17.12.2026 – Tasten-Entprellung wie GeoWecker

GeoWorks 1.2.8 liefert Drücken und Loslassen einer Taste beide als
Zeichen (das Loslass-Flag trägt nicht). Bisher war die Steuerung nur
darauf ausgelegt (`P` pausiert nur, Leertaste im Spiel wird
ignoriert, kleine Schrittweite), ein Loslass-Echo konnte eine
Einmal-Taste aber trotzdem ein zweites Mal auslösen (z. B. `R`
startete beim Loslassen gleich noch einmal neu). Jetzt gilt wie in
GeoWecker: Die Einmal-Tasten **Leertaste/Eingabe** (Start, nach
Pause/Sieg weiter, nach Game Over Neustart), **`P`** (Pause) und
**`R`** (Neustart) werden nur einmal je 0,35 s angenommen (dieselbe
Taste, Zeitbasis DOS-Uhr `INT 21h AH=2Ch` in Hundertsteln,
`key_debounce` in `squad.nasm`; Eingabe zählt als Leertaste). Eine
andere Einmal-Taste wirkt sofort (z. B. `P` pausieren und gleich mit
Leertaste weiter), ein Echo verlängert das Fenster nicht.

Die Bewegungstasten **`A`/`J`/Pfeil links** und **`D`/`L`/Pfeil
rechts** bleiben bewusst unentprellt: Halten (Tastenwiederholung)
und schnelles Tippen müssen die Gruppe weiter stetig bewegen, sonst
wäre die Steuerung träge; ein Loslass-Echo bewegt sie nur um die
bisherige kleine Schrittweite weiter. Maussteuerung, Spielablauf,
Anzeige, Berkeley-Schrift und „Squad Brücke“ mit ü sind unverändert;
die bisherigen Schutzregeln (`P` pausiert nur, Leertaste im Spiel
ignoriert) bleiben zusätzlich bestehen. Der Entprell-Zustand liegt
im DGROUP bei 82h–86h (letzte Taste + Zeitpunkt als Doppelwort),
direkt vor `ST_FSIZE` bei 87h – kein Spielfeld-Array wurde
verschoben.

Verifikation: 28 Host-Tests (inkl. 6 Entprell-Modelltests: Echo,
Fensterende, andere Taste sofort, Eingabe = Leertaste, Bewegung
nie entprellt, Mitternacht), statischer Check inkl. Entprell-
Regression, SDK-Build und `sdk.pl inspect` ohne Warnungen,
SDK-Tests 739/739. Basebox-Laufzeittest mit eigener Testkopie des
deutschen GeoWorks 1.2.8 (800×600, `g1squad.geo` in `WORLD`):
Start über GeoManager-Icon „Squad Brücke“, Titelschirm in Berkeley
mit ü, Maus-Start und Maus-Position, jede dokumentierte Taste
geprüft (`A`/`D`/`J`/`L`/Pfeile bewegen, `A` gehalten fährt an den
linken Rand, `P` pausiert genau einmal, Leertaste und Eingabe
setzen fort, `R` startet neu Punkte/Soldaten zurückgesetzt),
kleines Fenster und maximiert ohne HUD-Überlagerung (Level/Punkte/
Soldaten/Waffe sauber getrennt), Frame-Vergleich maximiert ohne
Leer- oder Blitzframe (HUD-Diff nur Fortschrittsbalken), Schließen
sauber zurück im GeoManager, Neustart über Icon wieder mit
Titelschirm. Ehrliche Grenze: In Basebox bekam die App die Tastatur
erst nach einem Klick in die Spielfläche (Fokus, wie bisher), der
Leertaste-Start ab Titelschirm war so nicht isoliert prüfbar –
geprüft sind Maus-Start und Leertaste/Eingabe-Weiter aus der Pause
(derselbe `start_play`-Pfad). Ob das Loslass-Echo auf Johannes'
System jetzt überall nur einmal wirkt, muss sein Retest zeigen;
`native_runtime_tested` bleibt `false`.

Aktuelle Datei: `g1squad.geo`, 14436 Byte, SHA256
`2f1be5d8ea9c4f16a7795080e8b45a2851de7792838017b2fd9e6b01485428c0`
(vorher 14292 Byte), gebaut mit NASM 3.02, `sdk.pl inspect` ohne
Warnungen (11 Ressourcen, Code-Ressource 9198 Byte).
Kein GitHub-Upload erfolgt.
