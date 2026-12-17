; SPDX-License-Identifier: MIT
; Squad Brücke - Squad-Runner fuer GeoWorks Ensemble 1.2 (pcgeos-1-sdk-v2)
; Spielprinzip wie TopWar (automatisch laufende Soldatengruppe auf einer
; Bruecke, Auto-Feuer, Tore, Faesser), aber komplett eigene 2D-Grafik und
; eigener Code - keine Original-Assets.
;
; Zielprofil des SDK: Ensemble 1.2, Kernel 622.3, UI 693.0, CPU 8086.
; Nur im SDK dokumentierte Kernel-Ordinale per KCALL:
;   149 GeodeGetProcessHandle, 169 ObjMessage, 184 TimerSleep,
;   211/212 GrCreateState/GrDestroyState, 316 GrDrawRect,
;   324 GrDrawEllipse, 330 GrDrawText, 336 GrFillRect,
;   346 GrSetLineColor, 355 GrSetAreaColor, 359 GrSetTextColor,
;   366 GrSetFont, 440 GrGetWinBounds, 446/447 GrBegin/EndUpdate,
;   489 ObjCallSuperNoLock.
; Alle Texte nutzen die GeoWorks-Systemschrift Berkeley (Font-ID 0202h)
; ueber GrSetFont/GrSetTextColor/GrDrawText. Die Schriftgroesse haengt
; an der Fensterbreite (siehe font_kind). Umlaute stehen als Bytes des
; GEOS-Zeichensatzes im Text (MacRoman-aehnlich: ue=9Fh, ae=8Ah,
; oe=9Ah, ss=A7h; im DOSBox-Test geprueft, siehe TESTBERICHT.md).
; Nicht im SDK belegt, als Annahme markiert (siehe README):
;   - periodische Selbstnachricht MSG_GAME_TICK per ObjMessage an den
;     eigenen Prozess (Handle:0) mit MF_FORCE_QUEUE=4000h (USE_POLL_LOOP)
;   - Tastatur-/Mausnachrichten 007Bh/00C3h mit den Parametern spaeterer
;     PC/GEOS-Versionen (CX=Zeichen bzw. CX/DX=Position)
;   - PC-Lautsprecher-Piepton ueber PIT/Port 61h (USE_SPEAKER_BEEP)
;   - GrDrawText-y ist die Oberkante der Glyphen (im DOSBox-Test mit
;     deutschem GeoWorks 1.2.8 gemessen, kein Versatz noetig).
; Alle Annahmen sind einzeln abschaltbar.
;
; Flackerfrei durch Dirty Rects: Pro Tick wird NICHT das ganze Bild neu
; aufgebaut. Vor dem Update werden nur die Rechtecke der bewegten
; Objekte mit dem Hintergrund uebermalt (paint_bg stellt Wasser, Bruecke
; und Markierungen exakt wieder her), danach werden die Scroll-
; Markierungen (Plankenfugen, Mittelstreifen, Gelaenderpfosten,
; Wasser-Glitzer) um ihre Verschiebung korrigiert und die Objekte an
; der neuen Position gezeichnet. HUD-Felder werden nur bei geaendertem
; Wert neu gezeichnet, der Fortschrittsbalken nur um das geaenderte
; Stueck. Vollbild nur bei Expose, Groessenaenderung und Zustands-
; wechsel (Start/Pause/Sieg/Game Over). In den Pausen-Zustaenden
; zeichnet der Tick gar nichts.
;
; DGROUP-Belegung: Prozessklasse bei 40h, 18 Byte Kopf plus 6 Byte je
; Methode (siehe SDK-Builder). Bei 8 Methoden endet die Tabelle bei 82h,
; der Spielzustand liegt daher ab 82h bis 0FFh (126 Byte): 82h..86h
; Entprellung der Einmal-Tasten, ab 87h der bisherige Spielzustand.
; Alle Spielfiguren stehen in festen Arrays in diesem Bereich.
;
; Tasten-Entprellung wie in GeoWecker: GeoWorks 1.2.8 liefert
; Druecken UND Loslassen beide als Zeichen (DL-Bit7 traegt nicht).
; Die Einmal-Tasten Leertaste/Eingabe, P und R werden daher nur
; einmal je 0,35 s angenommen (dieselbe Taste, DOS-Zeit INT 21h
; AH=2Ch in Hundertsteln). Die Bewegungstasten A/J/D/L und Pfeile
; links/rechts bleiben bewusst unentprellt, damit Halten und
; schnelles Tippen die Gruppe weiter stetig bewegen (Dauerfeuer).
%include "ensemble12.inc"

%define PROCESS_CLASS   0x40
%define USE_POLL_LOOP   1
%define USE_SPEAKER_BEEP 1
%define MSG_GAME_TICK   0x0b01
%define MF_FORCE_QUEUE  0x4000

; Farben (VGA-Palettenindizes, wie im SDK-/Uhr-Beispiel angenommen)
%define COL_BLACK 0
%define COL_BLUE  1
%define COL_GREEN 2
%define COL_CYAN  3
%define COL_RED   4
%define COL_BROWN 6
%define COL_GRAY  7
%define COL_DGRAY 8
%define COL_LBLUE 9
%define COL_LGREEN 10
%define COL_LCYAN 11
%define COL_LRED  12
%define COL_YELLOW 14
%define COL_WHITE 15

; Spielzustaende
%define GS_TITLE 0
%define GS_PLAY  1
%define GS_PAUSE 2
%define GS_WIN   3
%define GS_OVER  4

; Logisches Spielfeld 256x256, Strasse x=32..223, Gruppe bei y=216.
; HUD-Balken oben y=0..27; Spielfiguren bleiben darunter (y>=28).
%define ROAD_L 32
%define ROAD_R 224
%define SQUAD_Y 216
%define MAX_SOLDIERS 24
%define GATE_X2 99              ; Torwert-Sentinel: Soldaten verdoppeln

; Dirty-Bits in ST_DIRTY
%define DIRTY_FULL    1         ; Vollbild neu zeichnen
%define DIRTY_OVERLAY 2         ; Overlay-Box (einmal) zeichnen
%define DIRTY_HUD     4         ; alle HUD-Felder erzwingen
%define DIRTY_SQUAD   8         ; Gruppe wurde per Eingabe bewegt
%define DIRTY_BEEP_HIT 16       ; Treffer-Piepton nach dem Zeichnen
%define DIRTY_BEEP_GOOD 32      ; Belohnungs-Piepton nach dem Zeichnen

; Zustand im DGROUP ab 82h (Methodentabelle endet bei 82h, d. h.
; letztes Tabellenbyte ist 81h; SDK-Builder: 40h+18+6*8=82h)
%define ST_LASTKEY  0x82        ; db letzte angenommene Einmal-Taste
                                ;    (Entprellung, 0 = keine)
%define ST_LASTKEY_CS 0x83      ; dd Zeitpunkt dieser Taste in
                                ;    Hundertsteln seit Mitternacht
                                ;    (83h..86h, direkt vor ST_FSIZE)
%define ST_FSIZE    0x87        ; db Berkeley-Punktgroesse (eigenes Byte:
                                ; in 4 Bit gepackt lief sie ab 24 pt ueber,
                                ; die Breiten-Schaetzung rechnete dann mit
                                ; 8 pt und HUD-Werte standen im Text)
%define ST_WIN      0x88        ; dw Fensterhandle, 0 = keins
%define ST_W        0x8a        ; dw Fensterbreite
%define ST_H        0x8c        ; dw Fensterhoehe
%define ST_GSTATE   0x8e        ; dw aktueller GState
%define ST_MAGIC    0x90        ; db 0A5h = Zustand initialisiert
%define ST_POLL     0x91        ; db Poll-Schleife aktiv
%define ST_STATE    0x92        ; db GS_*
%define ST_LEVEL    0x93        ; db Level ab 1
%define ST_SCORE    0x94        ; dw Punktestand
%define ST_SOLDIERS 0x96        ; db Soldatenzahl
%define ST_WEAPON   0x97        ; db Waffenstufe 0..3
%define ST_FIRE_CD  0x98        ; db Ticks bis zum naechsten Schuss
%define ST_SPAWN_CD 0x99        ; db Ticks bis zum naechsten Gegner
%define ST_BARREL_CD 0x9a       ; db Ticks bis zum naechsten Fass
%define ST_GATE_CD  0x9b        ; db Ticks bis zum naechsten Tor
%define ST_DIST     0x9c        ; dw zurueckgelegte Strecke im Level
%define ST_RNG      0x9e        ; dw Zufallszustand (LCG)
%define ST_SQUAD_X  0xa0        ; db Gruppenmitte x (logisch)
%define ST_SCROLL   0xa1        ; db Scrollphase fuer Markierungen
%define ST_FX       0xa2        ; db Muendungsfeuer (low) + Blitz (high)
%define ST_DIRTY    0xa3        ; db DIRTY_*-Bits
%define ST_TX       0xa4        ; dw Textcursor x (Bildschirm)
%define ST_TY       0xa6        ; dw Textcursor y (Bildschirm, Grundlinie)
%define ST_TFONT    0xa8        ; db Textfarbe (Palettenindex, low Nibble)
%define ST_HUD_SCORE 0xa9       ; dw zuletzt gezeichneter Punktestand
%define ST_TMP1     0xab        ; db Arbeitsbyte
%define ST_TMP2     0xac        ; db Arbeitsbyte
%define ST_TMP3     0xad        ; db Arbeitsbyte (Richtung/Phase)
%define ST_PREV_SQUAD_X 0xae    ; db Gruppen-x vor Eingabe-Bewegung
%define ST_HUD_LEVEL 0xaf       ; db zuletzt gezeichnetes Level
; Figuren-Arrays, hp=0 bzw. Sentinel = inaktiv
%define ENEMIES     0xb0        ; 8 Gegner a 3 Byte: x, y, hp
%define BULLETS     0xc8        ; 10 Schuesse a 2 Byte: x, y (x=255 frei)
%define BARRELS     0xdc        ; 3 Faesser a 4 Byte: x, y, hp, Belohnung
%define GATE        0xe8        ; 1 Torpaar: y, links, rechts, aktiv
%define FLOATERS    0xec        ; 3 Schadenszahlen a 4 Byte: x, y, wert, ttl
%define NUMBUF      0xf8        ; 6 Byte Zahlenpuffer fuer GrDrawText
%define ST_HUD_PROG 0xfe        ; db zuletzt gezeichneter Fortschritt
%define ST_HUD_WS   0xff        ; db Waffe (2 Bit) + Soldaten (5 Bit), alt

G1_METHOD 0x0a01, app_open
G1_METHOD 0x0a03, app_close
G1_METHOD 0x0004, meta_attach
G1_METHOD 0x0049, view_exposed
G1_METHOD 0x0057, view_closed
G1_METHOD 0x007b, kbd_char
G1_METHOD 0x00c3, start_select
G1_METHOD MSG_GAME_TICK, game_tick

; ---------------------------------------------------------------- Lebenszyklus
app_open:
 push es
 pop ds
 ; Eintrittsregister sichern: ObjCallSuperNoLock braucht AX=0A01h
 ; (Nachricht) unveraendert, wie in Johannes' laufender Schnecke-App.
 push ax
 push cx
 push dx
 push bp
 push si
 push di
 cmp byte [ST_MAGIC],0xa5
 je .ready
 mov byte [ST_MAGIC],0xa5
 mov word [ST_WIN],0
 mov byte [ST_POLL],0
 mov word [ST_W],400
 mov word [ST_H],480
 mov word [ST_RNG],0x2a6d
 mov byte [ST_TFONT],0x0f        ; Textfarbe weiss als Startwert
 mov byte [ST_FSIZE],13          ; 13 pt als Startwert
 mov byte [ST_LASTKEY],0         ; Entprellung: noch keine Taste
 mov word [ST_LASTKEY_CS],0
 mov word [ST_LASTKEY_CS+2],0
 call reset_game
.ready:
 pop di
 pop si
 pop bp
 pop dx
 pop cx
 pop ax
 mov di,PROCESS_CLASS
 KCALL 489                       ; ObjCallSuperNoLock
 retf

app_close:
 mov byte [ST_POLL],0
 mov word [ST_WIN],0
 mov byte [ST_DIRTY],DIRTY_FULL|DIRTY_HUD
 xor cx,cx                       ; kein eigener Zustandsblock zu sichern
 retf

meta_attach:
 mov di,PROCESS_CLASS
 KCALL 489
 retf

view_closed:
 mov byte [ST_POLL],0
 mov word [ST_WIN],0
 mov byte [ST_DIRTY],DIRTY_FULL|DIRTY_HUD
 mov di,PROCESS_CLASS
 KCALL 489
 retf

view_exposed:
 mov [ST_WIN],cx                 ; CX = Fensterhandle
 mov di,cx
 KCALL 211                       ; GrCreateState -> DI
 mov [ST_GSTATE],di
 KCALL 446                       ; GrBeginUpdate
 call update_bounds
 call draw_all
 KCALL 447                       ; GrEndUpdate
 mov di,[ST_GSTATE]
 KCALL 212                       ; GrDestroyState
%if USE_POLL_LOOP
 cmp byte [ST_POLL],0
 jne .done
 mov byte [ST_POLL],1
 call queue_tick
%endif
.done:
 retf

; ------------------------------------------------------------ Periodischer Tick
; Das SDK belegt keinen Timer-Start. Ersatz: Selbstnachricht an den eigenen
; Prozess, dazwischen TimerSleep. Siehe README, Abschnitt Annahmen.
; Gezeichnet wird nur, was sich geaendert hat (Dirty Rects); im Titel-,
; Pause-, Sieg- und Game-Over-Zustand zeichnet der Tick nichts, solange
; kein Dirty-Bit gesetzt ist.
game_tick:
 cmp byte [ST_POLL],1            ; 0=aus, 2=Tick laeuft schon (synchron
 jne .done                       ; zugestellt, wie Schnecke-App abfangen)
 cmp word [ST_WIN],0
 je .stop
 mov byte [ST_POLL],2
 cmp byte [ST_STATE],GS_PLAY
 jne .idle
 call tick_play
 jmp .sleep
.idle:
 cmp byte [ST_DIRTY],0
 je .sleep
 call redraw_window              ; nur Overlay/Vollbild nach Zustandswechsel
.sleep:
 mov ax,4                        ; ca. 15 Ticks/s bei 60 Ticks/s (Annahme)
 KCALL 184                       ; TimerSleep
 cmp byte [ST_POLL],2            ; waehrend Sleep geschlossen?
 jne .done
 mov byte [ST_POLL],1
 cmp word [ST_WIN],0
 je .stop
 call queue_tick
.done:
 retf
.stop:
 mov byte [ST_POLL],0
 retf

queue_tick:
 KCALL 149                       ; GeodeGetProcessHandle -> BX
 xor si,si                       ; Prozess-Optr = Handle:0
 mov ax,MSG_GAME_TICK
 xor cx,cx
 xor dx,dx
 xor bp,bp
 mov di,MF_FORCE_QUEUE
 KCALL 169                       ; ObjMessage
 ret

; Ein Spieltick mit Dirty Rects. Reihenfolge ist wichtig, damit die
; Objekte moeglichst kurz unsichtbar sind:
; 1. Scroll +2 und Scroll-Markierungen korrigieren (Objekte stehen noch),
; 2. alte Objekt-Rechtecke mit Hintergrund uebermalen (neuer Scroll),
; 3. Spiellogik (bewegt alles), Objekte sofort neu zeichnen,
; 4. geaenderte HUD-Felder, ggf. Overlay, Pieptoene erst danach.
tick_play:
 cmp word [ST_WIN],0
 je .done
 mov di,[ST_WIN]
 KCALL 211                       ; GrCreateState -> DI
 mov [ST_GSTATE],di
 call update_bounds              ; AL=1 bei Groessenaenderung
 cmp al,0
 jne .full
 test byte [ST_DIRTY],DIRTY_FULL
 jnz .full
 add byte [ST_SCROLL],2
 add word [ST_DIST],2
 call scroll_markings
 call erase_dynamic
 call update_game
 call draw_dynamic
 call hud_update
 test byte [ST_DIRTY],DIRTY_OVERLAY
 jz .clear
 call draw_overlay
.clear:
 call play_pending_beeps
 mov byte [ST_DIRTY],0
 jmp .destroy
.full:
 add byte [ST_SCROLL],2
 add word [ST_DIST],2
 call update_game
 call draw_all                   ; loescht Dirty-Bits bis auf Pieptoene
 call play_pending_beeps
 mov byte [ST_DIRTY],0
.destroy:
 mov di,[ST_GSTATE]
 KCALL 212                       ; GrDestroyState
.done:
 ret

; Neuzeichnen nach Eingabe/Zustandswechsel: nur das Noetige.
redraw_window:
 cmp word [ST_WIN],0
 je .done
 mov di,[ST_WIN]
 KCALL 211                       ; GrCreateState -> DI
 mov [ST_GSTATE],di
 call update_bounds
 cmp al,0
 jne .full
 test byte [ST_DIRTY],DIRTY_FULL
 jnz .full
 test byte [ST_DIRTY],DIRTY_SQUAD
 jz .overlay
 cmp byte [ST_STATE],GS_PLAY
 jne .overlay
 ; Gruppe wurde bewegt: altes Rechteck loeschen, Dynamik neu zeichnen
 ; (Objekte im Rechteck wuerden sonst bis zum naechsten Tick fehlen).
 call erase_squad_patch
 call draw_dynamic
 and byte [ST_DIRTY],~DIRTY_SQUAD & 0xff
.overlay:
 test byte [ST_DIRTY],DIRTY_OVERLAY
 jz .hud
 call draw_overlay
 and byte [ST_DIRTY],~DIRTY_OVERLAY & 0xff
.hud:
 test byte [ST_DIRTY],DIRTY_HUD
 jz .destroy
 call hud_update                 ; loescht DIRTY_HUD selbst
 jmp .destroy
.full:
 call draw_all
.destroy:
 mov di,[ST_GSTATE]
 KCALL 212                       ; GrDestroyState
.done:
 ret

; Fenstergröße lesen; AL=1, wenn sie sich geaendert hat (dann Vollbild).
update_bounds:
 push bx
 push cx
 push dx
 push si
 push bp
 mov di,[ST_GSTATE]
 KCALL 440                       ; GrGetWinBounds -> AX,BX,CX,DX
 sub cx,ax
 sub dx,bx
 cmp cx,200
 jb .fallback_w
 cmp cx,2048
 ja .fallback_w
 jmp .width_ok
.fallback_w:
 mov cx,480
.width_ok:
 cmp dx,240
 jb .fallback_h
 cmp dx,2048
 ja .fallback_h
 jmp .height_ok
.fallback_h:
 mov dx,560
.height_ok:
 xor al,al
 cmp cx,[ST_W]
 je .same_w
 mov [ST_W],cx
 mov al,1
.same_w:
 cmp dx,[ST_H]
 je .same_h
 mov [ST_H],dx
 mov al,1
.same_h:
 pop bp
 pop si
 pop dx
 pop cx
 pop bx
 ret

; ------------------------------------------------------------------ Spielstart
; Neues Spiel: Level 1, 3 Soldaten, Pistole, Punkte 0.
reset_game:
 mov byte [ST_STATE],GS_TITLE
 mov byte [ST_LEVEL],1
 mov word [ST_SCORE],0
 mov byte [ST_SOLDIERS],3
 mov byte [ST_WEAPON],0
 call reset_level
 ret

; Level zuruecksetzen, Soldaten/Waffe/Punkte bleiben (naechstes Level).
reset_level:
 mov word [ST_DIST],0
 mov byte [ST_SQUAD_X],128
 mov byte [ST_PREV_SQUAD_X],128
 mov byte [ST_SCROLL],0
 mov byte [ST_FIRE_CD],0
 mov byte [ST_SPAWN_CD],20
 mov byte [ST_BARREL_CD],70
 mov byte [ST_GATE_CD],45
 mov byte [ST_FX],0
 mov byte [ST_DIRTY],DIRTY_FULL|DIRTY_HUD
 xor bx,bx
.clear_enemies:
 mov byte [ENEMIES+bx+2],0
 add bx,3
 cmp bx,24
 jb .clear_enemies
 xor bx,bx
.clear_bullets:
 mov byte [BULLETS+bx],255
 add bx,2
 cmp bx,20
 jb .clear_bullets
 xor bx,bx
.clear_barrels:
 mov byte [BARRELS+bx+2],0
 add bx,4
 cmp bx,12
 jb .clear_barrels
 mov byte [GATE+3],0
 xor bx,bx
.clear_floaters:
 mov byte [FLOATERS+bx+3],0
 add bx,4
 cmp bx,12
 jb .clear_floaters
 ret

start_play:
 cmp byte [ST_STATE],GS_PLAY
 je .already                     ; Leertaste/Klick im Spiel ignorieren
 cmp byte [ST_STATE],GS_WIN
 je .next_level
 cmp byte [ST_STATE],GS_PAUSE
 je .resume
 call reset_game
 mov byte [ST_STATE],GS_PLAY
 ret
.next_level:
 inc byte [ST_LEVEL]
 call reset_level
 mov byte [ST_STATE],GS_PLAY
 ret
.resume:
 mov byte [ST_STATE],GS_PLAY
 mov byte [ST_DIRTY],DIRTY_FULL|DIRTY_HUD
.already:
 ret

; Zufallszahl: LCG, Rueckgabe AL. Zerstoert AX/BX.
rand:
 mov ax,[ST_RNG]
 mov bx,251
 mul bx
 add ax,11
 mov [ST_RNG],ax
 mov al,ah
 ret

; AL = Zufalls-x auf der Strasse (48..207)
rand_road_x:
 call rand
 xor ah,ah
 mov bl,160
 div bl                          ; AH = Rest 0..159
 mov al,ah
 add al,48
 ret

; --------------------------------------------------------------------- Eingabe
; Annahme spaeterer PC/GEOS-Versionen: CX=Zeichen (CL), DX=Flags,
; BP=Scan/Toggle. GeoWorks 1.2.8 liefert aber Druck und Loslassen
; beide als Zeichen (DL-Bit7 traegt nicht, in DOSBox- und Basebox-
; Tests gesehen, wie bei GeoWecker). Ohne Entprellung wuerde jede
; Einmal-Taste doppelt wirken (z. B. R startet beim Loslassen gleich
; noch einmal neu, Leertaste/P koennten einen Zustandswechsel
; doppelt ausloesen). Daher laufen Leertaste/Eingabe, P und R ueber
; key_debounce (dieselbe Taste innerhalb 0,35 s nur einmal). Die
; Bewegungstasten A/J/D/L und Pfeile links/rechts sind davon
; ausgenommen: Halten (Tastenwiederholung) und schnelles Tippen
; muessen die Gruppe weiter stetig bewegen; ein Loslass-Echo bewegt
; sie nur um die kleine Schrittweite weiter, wie bisher. Andere
; Tasten aendern den Entprell-Zustand nicht, eine Bewegung zwischen
; Druck und Loslassen einer Einmal-Taste hebt deren Echo-Schutz
; also nicht auf. Die bisherigen Schutzregeln bleiben zusaetzlich
; bestehen (P pausiert nur, Leertaste im Spiel wird ignoriert).
kbd_char:
 test dl,0x80
 jnz .done                       ; Loslassen ignorieren, falls markiert
 mov al,cl
 cmp al,0x93                     ; VC_LEFT (wie Schnecke-App)
 je .left
 cmp al,0x92                     ; VC_RIGHT
 je .right
 cmp al,'a'
 jb .upper
 cmp al,'z'
 ja .upper
 sub al,32
.upper:
 cmp al,'A'
 je .left
 cmp al,'J'
 je .left
 cmp al,'D'
 je .right
 cmp al,'L'
 je .right
 cmp al,13                       ; Eingabe = Leertaste (gleiche Wirkung,
 jne .not_enter                  ; daher auch dieselbe Entprell-Identitaet)
 mov al,' '
.not_enter:
 cmp al,' '
 je .oneshot
 cmp al,'P'
 je .oneshot
 cmp al,'R'
 je .oneshot
 jmp .done
.oneshot:
 call key_debounce               ; CF=1: Loslass-Echo, verwerfen
 jc .done
 cmp al,' '
 je .start
 cmp al,'P'
 je .pause
 jmp .restart                    ; nur noch R uebrig
.left:
 cmp byte [ST_STATE],GS_PLAY
 jne .done
 call note_squad_move
 sub byte [ST_SQUAD_X],6
 cmp byte [ST_SQUAD_X],48
 jae .redraw
 mov byte [ST_SQUAD_X],48
 jmp .redraw
.right:
 cmp byte [ST_STATE],GS_PLAY
 jne .done
 call note_squad_move
 add byte [ST_SQUAD_X],6
 cmp byte [ST_SQUAD_X],207
 jbe .redraw
 mov byte [ST_SQUAD_X],207
 jmp .redraw
.start:
 call start_play
 jmp .redraw
.pause:
 cmp byte [ST_STATE],GS_PLAY
 jne .done                       ; nur pausieren, weiter mit Leertaste
 mov byte [ST_STATE],GS_PAUSE
 or byte [ST_DIRTY],DIRTY_OVERLAY
 jmp .redraw
.restart:
 call reset_game
 mov byte [ST_STATE],GS_PLAY
.redraw:
 call redraw_window
.done:
 retf

; Entprellung der Einmal-Tasten wie in GeoWecker: dieselbe Taste
; innerhalb von 35 Hundertsteln (0,35 s) nur einmal annehmen, weil
; GeoWorks Druck und Loslassen beide als Zeichen liefert. Eine
; andere Einmal-Taste wirkt sofort (z. B. P pausieren und gleich
; mit Leertaste weiter). Eingabe AL = Taste (Leertaste/P/R, Eingabe
; ist schon auf Leertaste normalisiert); Rueckgabe AL = Taste,
; CF=1 heisst Echo verwerfen. Zeitbasis ist die DOS-Uhr
; (INT 21h AH=2Ch: CH=Std, CL=Min, DH=Sek, DL=Hundertstel), wie in
; GeoWecker. Der gespeicherte Zeitpunkt wird nur bei angenommener
; Taste erneuert, ein Echo verlaengert das Fenster also nicht.
; Um Mitternacht ist die Differenz negativ (hohes Wort <> 0) und
; die Taste wird angenommen, wie in GeoWecker.
key_debounce:
 push bx
 push cx
 push dx
 push si
 push di
 push ax                         ; Taste sichern (AL)
 mov ah,0x2c
 int 0x21                        ; CH=Std CL=Min DH=Sek DL=Hundertstel
 push dx                         ; Sekunde/Hundertstel sichern
 xor ah,ah
 mov al,ch                       ; Stunde
 mov bx,60
 mul bx                          ; AX = Stunde*60
 xor ch,ch
 add ax,cx                       ; + Minute
 mov bx,60
 mul bx                          ; DX:AX = Minuten*60 (Sekunden ohne Sek.)
 mov bx,100
 push dx                         ; hohes Wort sichern
 mul bx                          ; AX = low*100, DX = Uebertrag
 mov si,ax                       ; SI = low der Hundertstel
 mov di,dx                       ; DI = Uebertrag
 pop ax                          ; AX = hohes Wort der Sekunden
 mul bx                          ; AX = high*100
 add di,ax                       ; DI:SI = Hundertstel seit Mitternacht
 pop dx                          ; DH=Sekunde, DL=Hundertstel
 xor ah,ah
 mov al,dh
 mov bx,100
 mul bx                          ; AX = Sekunde*100
 add si,ax
 adc di,0
 xor ah,ah
 mov al,dl                       ; Hundertstel
 add si,ax
 adc di,0                        ; DI:SI = jetzt (Hundertstel)
 pop ax                          ; Taste zurueck
 mov bl,al
 cmp bl,[ST_LASTKEY]
 jne .accept                     ; andere Taste: sofort annehmen
 mov ax,si
 sub ax,[ST_LASTKEY_CS]
 mov dx,di
 sbb dx,[ST_LASTKEY_CS+2]
 jnz .accept                     ; >655 Hundertstel oder Mitternacht
 cmp ax,35
 jb .reject                      ; Loslass-Echo derselben Taste
.accept:
 mov [ST_LASTKEY],bl
 mov [ST_LASTKEY_CS],si
 mov [ST_LASTKEY_CS+2],di
 mov al,bl
 clc
 jmp .out
.reject:
 mov al,bl
 stc
.out:
 pop di
 pop si
 pop dx
 pop cx
 pop bx
 ret

; Vor einer Eingabe-Bewegung die alte Gruppenposition merken, damit nur
; ihr Rechteck geloescht werden muss (kein Vollbild, kein Geisterbild).
note_squad_move:
 test byte [ST_DIRTY],DIRTY_SQUAD
 jnz .done
 mov al,[ST_SQUAD_X]
 mov [ST_PREV_SQUAD_X],al
 or byte [ST_DIRTY],DIRTY_SQUAD
.done:
 ret

; Annahme: CX=x, DX=y der Auswahl. Klick startet bzw. setzt die Gruppe
; auf die angeklickte x-Position (Maussteuerung links/rechts).
start_select:
 cmp byte [ST_STATE],GS_PLAY
 je .move
 call start_play
 jmp .redraw
.move:
 call note_squad_move
 mov ax,cx                       ; logisch x = CX*256/W
 mov cx,256
 mul cx                          ; DX:AX = CX*256
 mov cx,[ST_W]
 cmp cx,0
 je .redraw
 div cx                          ; AX = logisch x
 cmp ax,48
 jae .lo_ok
 mov ax,48
.lo_ok:
 cmp ax,207
 jbe .hi_ok
 mov ax,207
.hi_ok:
 mov [ST_SQUAD_X],al
.redraw:
 call redraw_window
 retf

; ------------------------------------------------------------- PC-Lautsprecher
; Annahme: PIT Kanal 2 + Port 61h wie unter DOS. Abschaltbar, siehe Kopf.
; AX = Teiler (1193182/Frequenz). Kurz piepen, Spiel laeuft danach weiter.
speaker_beep:
 push ax
 push cx
 mov al,0xb6
 out 0x43,al
 pop cx
 pop ax
 out 0x42,al
 mov al,ah
 out 0x42,al
 in al,0x61
 or al,0x03
 out 0x61,al
 mov ax,2                        ; ca. 0,03 s bei 60 Ticks/s
 KCALL 184                       ; TimerSleep
 in al,0x61
 and al,0xfc
 out 0x61,al
 ret

; Pieptoene nur vormerken: speaker_beep schlaeft kurz, das darf nicht
; zwischen Loeschen und Neuzeichnen der Objekte passieren.
beep_hit:
 or byte [ST_DIRTY],DIRTY_BEEP_HIT
 ret

beep_good:
 or byte [ST_DIRTY],DIRTY_BEEP_GOOD
 ret

play_pending_beeps:
%if USE_SPEAKER_BEEP
 test byte [ST_DIRTY],DIRTY_BEEP_GOOD
 jz .hit
 and byte [ST_DIRTY],~DIRTY_BEEP_GOOD & 0xff
 mov ax,1356                     ; ca. 880 Hz
 call speaker_beep
.hit:
 test byte [ST_DIRTY],DIRTY_BEEP_HIT
 jz .done
 and byte [ST_DIRTY],~DIRTY_BEEP_HIT & 0xff
 mov ax,2712                     ; ca. 440 Hz
 call speaker_beep
.done:
%endif
 ret

; ------------------------------------------------------------------ Spiellogik
; AL = |AL-BL|
absdiff:
 cmp al,bl
 jae .sub
 xchg al,bl
.sub:
 sub al,bl
 ret

add_score:                        ; AX = Punkte dazu
 add [ST_SCORE],ax
 ret

; Schadens-/Bonusanzeige: AL=x, AH=y, BL=Wert (vorzeichenbehaftet, z. B. -10)
spawn_floater:
 push bx
 push si
 mov si,FLOATERS
 mov cx,3
.find:
 cmp byte [si+3],0
 je .found
 add si,4
 loop .find
 jmp .done
.found:
 mov [si],al
 mov [si+1],ah
 pop bx
 push bx
 mov [si+2],bl
 mov byte [si+3],14
.done:
 pop si
 pop bx
 ret

; Soldatenzahl aendern: AL = Delta (vorzeichenbehaftet) oder GATE_X2.
; Begrenzung 0..MAX_SOLDIERS, bei 0 ist das Spiel vorbei.
add_soldiers:
 cmp al,GATE_X2
 je .double
 cbw                             ; AX = Delta mit Vorzeichen
 xor bh,bh
 mov bl,[ST_SOLDIERS]
 add ax,bx
 jmp .clamp
.double:
 xor ah,ah
 mov al,[ST_SOLDIERS]
 shl al,1
.clamp:
 cmp ax,0
 jge .lo_ok
 xor ax,ax
.lo_ok:
 cmp ax,MAX_SOLDIERS
 jbe .hi_ok
 mov ax,MAX_SOLDIERS
.hi_ok:
 mov [ST_SOLDIERS],al
 cmp al,0
 jne .done
 mov byte [ST_STATE],GS_OVER
 or byte [ST_DIRTY],DIRTY_OVERLAY
.done:
 ret

; AX = Zielstrecke des Levels
level_target:
 xor ah,ah
 mov al,[ST_LEVEL]
 mov bx,150
 mul bx
 add ax,700
 ret

; AL = Gegnertempo (logische Einheiten pro Tick)
enemy_speed:
 xor ah,ah
 mov al,[ST_LEVEL]
 dec al
 shr al,1
 add al,2
 cmp al,5
 jbe .done
 mov al,5
.done:
 ret

; AL = Gegner-Trefferpunkte des Levels
enemy_hp:
 xor ah,ah
 mov al,[ST_LEVEL]
 dec al
 mov bl,10
 mul bl
 add al,10
 cmp al,50
 jbe .done
 mov al,50
.done:
 ret

spawn_enemy:
 xor bx,bx
.find:
 cmp byte [ENEMIES+bx+2],0
 je .found
 add bx,3
 cmp bx,24
 jb .find
 ret
.found:
 push bx
 call rand_road_x
 pop bx
 mov [ENEMIES+bx],al
 mov byte [ENEMIES+bx+1],30      ; unterhalb des HUD-Balkens
 push bx
 call enemy_hp
 pop bx
 mov [ENEMIES+bx+2],al
 ret

spawn_barrel:
 xor bx,bx
.find:
 cmp byte [BARRELS+bx+2],0
 je .found
 add bx,4
 cmp bx,12
 jb .find
 ret
.found:
 push bx
 call rand_road_x
 pop bx
 mov [BARRELS+bx],al
 mov byte [BARRELS+bx+1],38      ; Belohnungssymbol bleibt unter HUD
 push bx
 call rand
 pop bx
 xor ah,ah
 push bx
 mov bl,6
 div bl                          ; AH = 0..5
 mov bl,ah
 xor bh,bh
 mov al,[cs:barrel_hp_table+bx]
 pop bx
 mov [BARRELS+bx+2],al
 push bx
 call rand
 pop bx
 and al,1                        ; Belohnung: 0=2 Soldaten, 1=Waffe
 cmp byte [ST_WEAPON],3
 jb .reward
 xor al,al                       ; Waffe schon maximal: Soldaten
.reward:
 mov [BARRELS+bx+3],al
 ret

spawn_gate:
 cmp byte [GATE+3],0
 jne .done
 push bx
 call rand
 pop bx
 and al,3
 xor ah,ah
 mov bx,ax
 shl bx,1
 mov al,[cs:gate_table+bx]
 mov [GATE+1],al
 mov al,[cs:gate_table+bx+1]
 mov [GATE+2],al
 mov byte [GATE],34              ; Pfostenkappen unterhalb des HUD
 mov byte [GATE+3],1
.done:
 ret

; Auto-Feuer: bis zu 6 Soldaten schiessen geradeaus nach vorn.
fire_bullets:
 push bp
 mov bp,sp
 xor ax,ax
 push ax                     ; [bp-2] Schuetzenzaehler
 xor bh,bh
 mov bl,[ST_WEAPON]
 mov al,[cs:fire_interval+bx]
 mov [ST_FIRE_CD],al
 and byte [ST_FX],0xf0
 or byte [ST_FX],2               ; Muendungsfeuer 2 Ticks
 xor ah,ah
 mov al,[ST_SOLDIERS]
 cmp al,6
 jbe .shooters
 mov al,6
.shooters:
 mov [ST_TMP1],al                ; Anzahl Schuetzen
 mov al,6
 sub al,[ST_TMP1]
 shr al,1
 mov [ST_TMP2],al                ; Startindex in Offsettabelle
.shooter_loop:
 mov bx,[bp-2]
 cmp bl,[ST_TMP1]
 jae .done
 xor bx,bx                       ; freien Schussplatz suchen
.find_bullet:
 cmp byte [BULLETS+bx],255
 je .found
 add bx,2
 cmp bx,20
 jb .find_bullet
 jmp .done
.found:
 push bx                         ; Schussindex
 mov bx,[bp-2]
 xor bh,bh
 add bl,[ST_TMP2]
 mov al,[cs:shooter_offsets+bx]
 add al,[ST_SQUAD_X]
 pop bx                          ; Schussindex
 mov [BULLETS+bx],al
 mov byte [BULLETS+bx+1],SQUAD_Y-8
 inc word [bp-2]
 jmp .shooter_loop
.done:
 add sp,2
 pop bp
 ret

; Ein Spieltick (nur im Zustand GS_PLAY). Scroll/Strecke hat tick_play
; schon erhoeht (Markierungen und Loeschrechtecke brauchen den neuen
; Scroll, bevor die Objekte bewegt werden).
update_game:
 test byte [ST_FX],0x0f
 jz .muzzle_done
 dec byte [ST_FX]
.muzzle_done:
 test byte [ST_FX],0xf0
 jz .flash_done
 sub byte [ST_FX],0x10
.flash_done:
 ; Ziel erreicht?
 call level_target
 cmp [ST_DIST],ax
 jb .not_won
 mov byte [ST_STATE],GS_WIN
 or byte [ST_DIRTY],DIRTY_OVERLAY
 mov ax,100
 call add_score
 call beep_good
 ret
.not_won:
 ; Gegner spawnen, Intervall sinkt mit Level
 dec byte [ST_SPAWN_CD]
 jnz .spawn_done
 call spawn_enemy
 mov al,26
 sub al,[ST_LEVEL]
 shl al,1
 cmp al,10
 jae .spawn_cd
 mov al,10
.spawn_cd:
 mov [ST_SPAWN_CD],al
.spawn_done:
 dec byte [ST_BARREL_CD]
 jnz .barrel_done
 call spawn_barrel
 mov byte [ST_BARREL_CD],110
.barrel_done:
 dec byte [ST_GATE_CD]
 jnz .gate_done
 call spawn_gate
 mov byte [ST_GATE_CD],150
.gate_done:
 ; Feuern
 cmp byte [ST_FIRE_CD],0
 je .fire
 dec byte [ST_FIRE_CD]
 jmp .bullets
.fire:
 call fire_bullets
.bullets:
 call update_bullets
 cmp byte [ST_STATE],GS_PLAY
 jne .done
 call update_enemies
 cmp byte [ST_STATE],GS_PLAY
 jne .done
 call update_barrels
 cmp byte [ST_STATE],GS_PLAY
 jne .done
 call update_gate
 call update_floaters
.done:
 ret

update_bullets:
 xor bx,bx                       ; Schussindex
.loop:
 cmp bx,20
 jae .done
 cmp byte [BULLETS+bx],255
 je .next
 sub byte [BULLETS+bx+1],7
 cmp byte [BULLETS+bx+1],30
 jae .collide
 mov byte [BULLETS+bx],255       ; oben raus (unter HUD-Balken)
 jmp .next
.collide:
 push bx
 call bullet_hit                 ; AL=1 Treffer
 pop bx
 cmp al,0
 je .next
 mov byte [BULLETS+bx],255
.next:
 add bx,2
 jmp .loop
.done:
 ret

; Schuss BX trifft Fass oder Gegner? Rueckgabe AL=1/0.
; Fass zuerst: Zahl = noch noetige Treffer, jeder Schuss zaehlt 1.
bullet_hit:
 push bx
 push si
 mov si,BARRELS
 mov cx,3
.barrel_loop:
 cmp byte [si+2],0
 je .barrel_next
 mov al,[BULLETS+bx]
 push bx
 mov bl,[si]
 call absdiff
 pop bx
 cmp al,13
 ja .barrel_next
 mov al,[BULLETS+bx+1]
 cmp al,[si+1]
 jb .barrel_next
 mov ah,[si+1]
 add ah,18
 cmp al,ah
 ja .barrel_next
 dec byte [si+2]
 jnz .hit
 ; Fass zerstoert: Belohnung
 mov ax,25
 call add_score
 cmp byte [si+3],1
 je .weapon_reward
 mov al,2
 call add_soldiers
 mov al,[si]
 mov ah,[si+1]
 mov bl,2
 call spawn_floater
 jmp .reward_done
.weapon_reward:
 cmp byte [ST_WEAPON],3
 jae .soldiers_instead
 inc byte [ST_WEAPON]
 jmp .reward_done
.soldiers_instead:
 mov al,2
 call add_soldiers
.reward_done:
 call beep_good
.hit:
 mov al,1
 pop si
 pop bx
 ret
.barrel_next:
 add si,4
 loop .barrel_loop
 mov si,ENEMIES
 mov cx,8
.enemy_loop:
 cmp byte [si+2],0
 je .enemy_next
 mov al,[BULLETS+bx]
 push bx
 mov bl,[si]
 call absdiff
 pop bx
 cmp al,9
 ja .enemy_next
 mov al,[BULLETS+bx+1]
 cmp al,[si+1]
 jb .enemy_next
 mov ah,[si+1]
 add ah,16
 cmp al,ah
 ja .enemy_next
 ; Schaden je Waffenstufe, Anzeige als negative Zahl
 push bx
 xor bh,bh
 mov bl,[ST_WEAPON]
 mov al,[cs:weapon_dmg+bx]
 pop bx
 cmp [si+2],al
 ja .wounded
 mov byte [si+2],0               ; Gegner faellt
 push ax
 mov ax,10
 call add_score
 pop ax
 jmp .show_damage
.wounded:
 sub [si+2],al
.show_damage:
 neg al
 push bx
 mov bl,al
 mov al,[si]
 mov ah,[si+1]
 call spawn_floater
 pop bx
 mov al,1
 pop si
 pop bx
 ret
.enemy_next:
 add si,3
 loop .enemy_loop
 xor al,al
 pop si
 pop bx
 ret

update_enemies:
 call enemy_speed
 mov [ST_TMP1],al
 xor bx,bx
.loop:
 cmp bx,24
 jae .done
 cmp byte [ENEMIES+bx+2],0
 je .next
 mov al,[ST_TMP1]
 add [ENEMIES+bx+1],al
 cmp byte [ENEMIES+bx+1],248
 jae .despawn
 ; Erreicht der Gegner die Gruppe?
 cmp byte [ENEMIES+bx+1],SQUAD_Y-6
 jb .next
 cmp byte [ENEMIES+bx+1],SQUAD_Y+14
 ja .next
 mov al,[ENEMIES+bx]
 push bx
 mov bl,[ST_SQUAD_X]
 call absdiff
 pop bx
 cmp al,26
 ja .next
 mov byte [ENEMIES+bx+2],0
 and byte [ST_FX],0x0f
 or byte [ST_FX],0x30            ; Trefferblitz 3 Ticks
 mov al,[ST_SQUAD_X]
 mov ah,SQUAD_Y-14
 push bx
 mov bl,-1
 call spawn_floater
 pop bx
 mov al,-1
 push bx
 call add_soldiers
 pop bx
 call beep_hit
 cmp byte [ST_STATE],GS_PLAY
 jne .done
 jmp .next
.despawn:
 mov byte [ENEMIES+bx+2],0
.next:
 add bx,3
 jmp .loop
.done:
 ret

update_barrels:
 xor bx,bx
.loop:
 cmp bx,12
 jae .done
 cmp byte [BARRELS+bx+2],0
 je .next
 add byte [BARRELS+bx+1],2       ; Scrolltempo
 cmp byte [BARRELS+bx+1],248
 jae .despawn
 ; Nicht zerstoertes Fass faehrt in die Gruppe: 1 Soldat Verlust
 cmp byte [BARRELS+bx+1],SQUAD_Y-4
 jb .next
 cmp byte [BARRELS+bx+1],SQUAD_Y+12
 ja .next
 mov al,[BARRELS+bx]
 push bx
 mov bl,[ST_SQUAD_X]
 call absdiff
 pop bx
 cmp al,20
 ja .next
 mov byte [BARRELS+bx+2],0
 and byte [ST_FX],0x0f
 or byte [ST_FX],0x30            ; Trefferblitz 3 Ticks
 mov al,-1
 push bx
 call add_soldiers
 pop bx
 call beep_hit
 cmp byte [ST_STATE],GS_PLAY
 jne .done
 jmp .next
.despawn:
 mov byte [BARRELS+bx+2],0
.next:
 add bx,4
 jmp .loop
.done:
 ret

update_gate:
 cmp byte [GATE+3],0
 je .done
 add byte [GATE],2
 cmp byte [GATE],248
 jae .despawn
 cmp byte [GATE],SQUAD_Y
 jb .done
 ; Torlinie erreicht: Seite nach Gruppenposition waehlen
 mov byte [GATE+3],0
 mov al,[GATE+2]                 ; rechts
 cmp byte [ST_SQUAD_X],128
 jae .apply
 mov al,[GATE+1]                 ; links
.apply:
 push ax
 call add_soldiers
 pop ax
 mov ah,SQUAD_Y-20
 push bx
 mov bl,al
 mov al,[ST_SQUAD_X]
 call spawn_floater
 pop bx
 mov ax,5
 call add_score
 call beep_good
 ret
.despawn:
 mov byte [GATE+3],0
.done:
 ret

update_floaters:
 xor bx,bx
.loop:
 cmp bx,12
 jae .done
 cmp byte [FLOATERS+bx+3],0
 je .next
 dec byte [FLOATERS+bx+3]
 dec byte [FLOATERS+bx+1]
.next:
 add bx,4
 jmp .loop
.done:
 ret

; ----------------------------------------------------------------- Zeichenbasis
; Alle Zeichenroutinen: DS = DGROUP, BP/SI bleiben erhalten,
; AX/BX/CX/DX duerfen zerstoert werden, DI ist danach das GState-Handle.
; Das GState-Handle wird in jedem Wrapper frisch aus dem Zustand geladen.
set_color:                        ; AL = Palettenindex (Flaeche)
 push ax
 push bx
 push cx
 push dx
 push si
 push bp
 push di
 xor ah,ah
 mov di,[ST_GSTATE]
 KCALL 355                       ; GrSetAreaColor
 pop di
 pop bp
 pop si
 pop dx
 pop cx
 pop bx
 pop ax
 ret

set_line_color:                   ; AL = Palettenindex (Linie)
 push ax
 push bx
 push cx
 push dx
 push si
 push bp
 push di
 xor ah,ah
 mov di,[ST_GSTATE]
 KCALL 346                       ; GrSetLineColor
 pop di
 pop bp
 pop si
 pop dx
 pop cx
 pop bx
 pop ax
 ret

fill_rect:                        ; AX=x BX=y CX=Breite DX=Hoehe (Bildschirm)
 push bp
 push si
 push di
 add cx,ax
 add dx,bx
 mov di,[ST_GSTATE]
 KCALL 336                       ; GrFillRect
 pop di
 pop si
 pop bp
 ret

draw_frame:                       ; AX=x BX=y CX=Breite DX=Hoehe (Bildschirm)
 push bp
 push si
 push di
 add cx,ax
 add dx,bx
 mov di,[ST_GSTATE]
 KCALL 316                       ; GrDrawRect
 pop di
 pop si
 pop bp
 ret

draw_ellipse:                     ; AX=x BX=y CX=Breite DX=Hoehe (Bildschirm)
 push bp
 push si
 push di
 add cx,ax
 add dx,bx
 mov di,[ST_GSTATE]
 KCALL 324                       ; GrDrawEllipse
 pop di
 pop si
 pop bp
 ret

; Logische Koordinate (0..255) auf Fenster skalieren.
map_x:                            ; AX logisch -> AX Bildschirm
 push bx
 push dx
 mul word [ST_W]                 ; DX:AX = AX*W
 mov al,ah
 mov ah,dl                       ; AX = Produkt/256
 pop dx
 pop bx
 ret

map_y:                            ; AX logisch -> AX Bildschirm
 push bx
 push dx
 mul word [ST_H]
 mov al,ah
 mov ah,dl
 pop dx
 pop bx
 ret

; Gefuelltes Rechteck in logischen Koordinaten:
; AX=x BX=y CX=Breite DX=Hoehe, Farbe vorher gesetzt.
fill_lrect:
 push bp
 mov bp,sp
 push ax                         ; [bp-2] x
 push bx                         ; [bp-4] y
 push cx                         ; [bp-6] Breite
 push dx                         ; [bp-8] Hoehe
 mov ax,[bp-6]
 call map_x
 cmp ax,1
 jae .w_ok
 mov ax,1
.w_ok:
 push ax                         ; [bp-10] Bildschirmbreite
 mov ax,[bp-8]
 call map_y
 cmp ax,1
 jae .h_ok
 mov ax,1
.h_ok:
 push ax                         ; [bp-12] Bildschirmhoehe
 mov ax,[bp-2]
 call map_x
 push ax                         ; [bp-14] Bildschirm-x
 mov ax,[bp-4]
 call map_y
 mov bx,ax
 pop ax
 mov cx,[bp-10]
 mov dx,[bp-12]
 call fill_rect
 add sp,12               ; 7 Lokale, x schon per pop entfernt
 pop bp
 ret

; Rahmen in logischen Koordinaten, Linienfarbe vorher gesetzt.
frame_lrect:
 push bp
 mov bp,sp
 push ax
 push bx
 push cx
 push dx
 mov ax,[bp-6]
 call map_x
 cmp ax,2
 jae .w_ok
 mov ax,2
.w_ok:
 push ax
 mov ax,[bp-8]
 call map_y
 cmp ax,2
 jae .h_ok
 mov ax,2
.h_ok:
 push ax
 mov ax,[bp-2]
 call map_x
 push ax
 mov ax,[bp-4]
 call map_y
 mov bx,ax
 pop ax
 mov cx,[bp-10]
 mov dx,[bp-12]
 call draw_frame
 add sp,12               ; 7 Lokale, x schon per pop entfernt
 pop bp
 ret

; Ellipse in logischen Koordinaten, Linienfarbe vorher gesetzt.
ellipse_lrect:
 push bp
 mov bp,sp
 push ax
 push bx
 push cx
 push dx
 mov ax,[bp-6]
 call map_x
 cmp ax,2
 jae .w_ok
 mov ax,2
.w_ok:
 push ax
 mov ax,[bp-8]
 call map_y
 cmp ax,2
 jae .h_ok
 mov ax,2
.h_ok:
 push ax
 mov ax,[bp-2]
 call map_x
 push ax
 mov ax,[bp-4]
 call map_y
 mov bx,ax
 pop ax
 mov cx,[bp-10]
 mov dx,[bp-12]
 call draw_ellipse
 add sp,12               ; 7 Lokale, x schon per pop entfernt
 pop bp
 ret

; ------------------------------------------------------- Systemschrift Berkeley
; Alle Texte: GrSetFont (366) mit Font-ID 0202h, GrSetTextColor (359),
; GrDrawText (330). Schriftgroesse haengt an der Fensterbreite, damit
; kleines Fenster lesbar bleibt und grosses nicht ueberlaeuft.
set_text_color:                   ; AL = Palettenindex
 push ax
 push bx
 push cx
 push dx
 push si
 push bp
 push di
 and al,0x0f
 mov [ST_TFONT],al
 xor ah,ah
 mov di,[ST_GSTATE]
 KCALL 359                       ; GrSetTextColor
 pop di
 pop bp
 pop si
 pop dx
 pop cx
 pop bx
 pop ax
 ret

set_font_pt:                      ; AL = Punktgroesse (8..39)
 push ax
 push bx
 push cx
 push dx
 push si
 push bp
 push di
 mov [ST_FSIZE],al               ; ganzes Byte, kein 4-Bit-Ueberlauf
 mov di,[ST_GSTATE]
 mov cx,0x0202                   ; Berkeley
 xor dh,dh
 mov dl,al                       ; DX = ganze Punktgroesse
 xor ah,ah                       ; AH = Bruchteil
 KCALL 366                       ; GrSetFont
 pop di
 pop bp
 pop si
 pop dx
 pop cx
 pop bx
 pop ax
 ret

; Schriftart waehlen: AL=0 HUD, 1 Titel, 2 Torzahl, 3 klein.
; Punktgroesse = Fensterbreite/Teiler, auf Min/Max begrenzt.
font_kind:
 push bx
 push cx
 push dx
 xor ah,ah
 mov bx,ax
 add bx,bx
 add bx,ax                       ; BX = Art*3
 xor ah,ah
 mov al,[cs:font_params+bx]      ; Teiler
 mov cx,ax
 mov ax,[ST_W]
 xor dx,dx
 div cx                          ; AX = Breite/Teiler
 cmp al,[cs:font_params+bx+1]
 jae .min_ok
 mov al,[cs:font_params+bx+1]
.min_ok:
 cmp al,[cs:font_params+bx+2]
 jbe .max_ok
 mov al,[cs:font_params+bx+2]
.max_ok:
 call set_font_pt
 pop dx
 pop cx
 pop bx
 ret

get_pt:                           ; AL = aktuelle Punktgroesse
 mov al,[ST_FSIZE]
 ret

get_tcol:                         ; AL = aktuelle Textfarbe
 mov al,[ST_TFONT]
 and al,0x0f
 ret

; Textcursor auf logische Oberkante setzen: AX=x BX=y (logisch).
; GrDrawText-y ist die Glyphen-Oberkante (DOSBox-Test 1.2.8).
text_pos:
 push bx
 call map_x
 mov [ST_TX],ax
 pop ax
 call map_y
 mov [ST_TY],ax
 ret

; Geschaetzte Zeichenbreite in Zwanzigstel-Em (Berkeley, proportional).
; Nur fuer Zentrierung und Cursor-Vorschub; grosszuegig, damit nichts
; ueberlappt. AL=Zeichen -> AL=Einheiten, zerstoert nur AX.
char_units:
 cmp al,' '
 je .u5
 cmp al,'i'
 je .u5
 cmp al,'l'
 je .u5
 cmp al,'j'
 je .u5
 cmp al,'.'
 je .u5
 cmp al,':'
 je .u5
 cmp al,'!'
 je .u5
 cmp al,'('
 je .u5
 cmp al,')'
 je .u5
 cmp al,'m'
 je .u15
 cmp al,'w'
 je .u15
 cmp al,'M'
 je .u15
 cmp al,'W'
 je .u15
 cmp al,'/'
 je .u7
 cmp al,'A'
 jb .digit
 cmp al,'Z'
 ja .lower
 mov al,16
 ret
.digit:
 cmp al,'0'
 jb .sign
 cmp al,'9'
 ja .lower
 mov al,13
 ret
.sign:
 cmp al,'+'
 je .u13
 cmp al,'-'
 je .u13
 mov al,12
 ret
.lower:
 mov al,12                        ; Kleinbuchstaben, Umlaute, ß
 ret
.u5:
 mov al,7
 ret
.u7:
 mov al,9
 ret
.u13:
 mov al,13
 ret
.u15:
 mov al,20
 ret

; SI = ASCIIZ-Text, DS zeigt auf sein Segment. AX = Breite in Einheiten.
est_units:
 push bx
 push cx
 push si
 xor bx,bx
.loop:
 mov al,[si]
 test al,al
 jz .done
 inc si
 call char_units
 xor ah,ah
 add bx,ax
 jmp .loop
.done:
 mov ax,bx
 pop si
 pop cx
 pop bx
 ret

units_to_px:                      ; AX Einheiten -> AX Bildschirmpunkte
 push bx
 push cx
 push dx
 mov bx,ax
 call get_pt
 xor ah,ah
 mul bx                          ; DX:AX = pt*Einheiten
 mov bx,20
 div bx
 pop dx
 pop cx
 pop bx
 ret

est_width_cs:                     ; SI = Text im Codesegment -> AX Punkte
 push ds
 push cs
 pop ds
 call est_units
 pop ds
 call units_to_px
 ret

est_width_buf:                    ; SI = Text im DGROUP -> AX Punkte
 call est_units
 call units_to_px
 ret

; Rohaufruf: AX=x BX=y SI=Text, DS und DI=GState vom Aufrufer gesetzt.
draw_text_raw:
 push bx
 push cx
 push dx
 push si
 push bp
 push di
 xor cx,cx                       ; Laenge 0 = NUL-terminiert
 KCALL 330                       ; GrDrawText
 pop di
 pop bp
 pop si
 pop dx
 pop cx
 pop bx
 ret

; Text im Codesegment an ST_TX/ST_TY zeichnen, Cursor vorschieben.
text_str:                         ; SI = ASCIIZ-Text im Codesegment
 push si
 call est_width_cs
 push ax
 mov ax,[ST_TX]
 mov bx,[ST_TY]
 mov di,[ST_GSTATE]
 push ds
 push cs
 pop ds
 call draw_text_raw
 pop ds
 pop ax
 add [ST_TX],ax
 pop si
 ret

; Text im DGROUP (NUMBUF) an ST_TX/ST_TY zeichnen, Cursor vorschieben.
text_buf:                         ; SI = ASCIIZ-Text im DGROUP
 push si
 call est_width_buf
 push ax
 mov ax,[ST_TX]
 mov bx,[ST_TY]
 mov di,[ST_GSTATE]
 call draw_text_raw
 pop ax
 add [ST_TX],ax
 pop si
 ret

; Zahl ohne fuehrende Nullen: AX = 0..65535, ueber NUMBUF gezeichnet.
text_num:
 push bx
 push cx
 push dx
 push si
 mov si,NUMBUF+5
 mov byte [si],0
 mov bx,10
.loop:
 xor dx,dx
 div bx                          ; AX = Quotient, DX = Rest
 add dl,'0'
 dec si
 mov [si],dl
 test ax,ax
 jnz .loop
 call text_buf
 pop si
 pop dx
 pop cx
 pop bx
 ret

; Geschaetzte Breite einer Zahl: AX = Wert -> AX Punkte
num_width:
 push bx
 push cx
 push dx
 mov cx,1
.loop:
 cmp ax,10
 jb .done
 xor dx,dx
 mov bx,10
 div bx
 inc cx
 jmp .loop
.done:
 mov ax,cx
 mov bx,13
 mul bx                          ; Einheiten = Ziffern*13
 call units_to_px
 pop dx
 pop cx
 pop bx
 ret

; Geschaetzte Breite einer vorzeichenbehafteten Zahl: AL -> AX Punkte
signed_width:
 cmp al,GATE_X2
 je .x2
 push bx
 cmp al,0
 jge .pos
 neg al
.pos:
 xor ah,ah
 call num_width
 mov bx,ax
 call get_pt
 xor ah,ah
 mov cx,ax
 shr cx,1
 shr cx,1
 sub ax,cx                       ; Vorzeichen ca. 13/20 Em
 add ax,bx
 pop bx
 ret
.x2:
 mov si,str_x2
 call est_width_cs
 ret

; Vorzeichenbehaftetes Byte: AL = -128..127, GATE_X2 zeigt X2
text_signed:
 cmp al,GATE_X2
 je .x2
 cmp al,0
 jge .plus
 push ax
 mov si,str_minus
 call text_str
 pop ax
 neg al
 xor ah,ah
 call text_num
 ret
.plus:
 push ax
 mov si,str_plus
 call text_str
 pop ax
 xor ah,ah
 call text_num
 ret
.x2:
 mov si,str_x2
 call text_str
 ret

; Text zentriert: AX=Mitte x, BX=oben y (logisch), SI=Text im Codesegment
text_center_str:
 push ax
 push bx
 call est_width_cs
 mov cx,ax
 pop bx
 pop ax
 push cx
 call text_pos
 pop cx
 shr cx,1
 sub [ST_TX],cx
 call text_str
 ret

; Zahl zentriert: AX=Mitte x, BX=oben y (logisch), DX=Wert
text_center_num:
 push bp
 mov bp,sp
 push dx                         ; [bp-2] Wert
 push ax                         ; [bp-4] Mitte
 push bx                         ; [bp-6] y
 mov ax,dx
 call num_width
 mov cx,ax
 mov ax,[bp-4]
 mov bx,[bp-6]
 push cx
 call text_pos
 pop cx
 shr cx,1
 sub [ST_TX],cx
 mov ax,[bp-2]
 call text_num
 add sp,6
 pop bp
 ret

; Vorzeichenzahl zentriert: AX=Mitte x, BX=oben y (logisch), DL=Wert
text_center_signed:
 push bp
 mov bp,sp
 push dx                         ; [bp-2] Wert
 push ax                         ; [bp-4] Mitte
 push bx                         ; [bp-6] y
 mov al,dl
 call signed_width
 mov cx,ax
 mov ax,[bp-4]
 mov bx,[bp-6]
 push cx
 call text_pos
 pop cx
 shr cx,1
 sub [ST_TX],cx
 mov al,[bp-2]
 call text_signed
 add sp,6
 pop bp
 ret

; Wie text_center_signed, aber mit schwarzem Schatten (Tor-/Schadenszahlen).
; Textfarbe und Schrift vorher setzen.
text_center_signed_shadow:
 push bp
 mov bp,sp
 push dx                         ; [bp-2] Wert
 push ax                         ; [bp-4] Mitte
 push bx                         ; [bp-6] y
 xor ax,ax
 push ax                         ; [bp-8] Farbe
 push ax                         ; [bp-10] Cursor x
 push ax                         ; [bp-12] Cursor y
 mov al,[bp-2]
 call signed_width
 mov cx,ax
 mov ax,[bp-4]
 mov bx,[bp-6]
 push cx
 call text_pos
 pop cx
 shr cx,1
 sub [ST_TX],cx
 call get_tcol
 mov [bp-8],al
 mov ax,[ST_TX]
 mov [bp-10],ax
 mov ax,[ST_TY]
 mov [bp-12],ax
 mov al,COL_BLACK
 call set_text_color
 inc word [ST_TX]
 inc word [ST_TY]
 mov al,[bp-2]
 call text_signed
 mov ax,[bp-10]
 mov [ST_TX],ax
 mov ax,[bp-12]
 mov [ST_TY],ax
 mov al,[bp-8]
 call set_text_color
 mov al,[bp-2]
 call text_signed
 add sp,12
 pop bp
 ret

; Zahl zentriert mit Schatten: AX=Mitte x, BX=oben y, DX=Wert
text_center_num_shadow:
 push bp
 mov bp,sp
 push dx                         ; [bp-2] Wert
 push ax                         ; [bp-4] Mitte
 push bx                         ; [bp-6] y
 xor ax,ax
 push ax                         ; [bp-8] Farbe
 push ax                         ; [bp-10] Cursor x
 push ax                         ; [bp-12] Cursor y
 mov ax,[bp-2]
 call num_width
 mov cx,ax
 mov ax,[bp-4]
 mov bx,[bp-6]
 push cx
 call text_pos
 pop cx
 shr cx,1
 sub [ST_TX],cx
 call get_tcol
 mov [bp-8],al
 mov ax,[ST_TX]
 mov [bp-10],ax
 mov ax,[ST_TY]
 mov [bp-12],ax
 mov al,COL_BLACK
 call set_text_color
 inc word [ST_TX]
 inc word [ST_TY]
 mov ax,[bp-2]
 call text_num
 mov ax,[bp-10]
 mov [ST_TX],ax
 mov ax,[bp-12]
 mov [ST_TY],ax
 mov al,[bp-8]
 call set_text_color
 mov ax,[bp-2]
 call text_num
 add sp,12
 pop bp
 ret

; ------------------------------------------------------------- Hintergrund
; paint_bg stellt den Hintergrund in einem logischen Rechteck exakt
; wieder her (Wasser, Gehwege, Strasse, Plankenfugen, Mittelstreifen,
; Gelaender mit Pfosten, Wasser-Glitzer) - Grundlage der Dirty Rects.
; AX=x BX=y CX=Breite DX=Hoehe; wird auf y>=28 und das Spielfeld
; begrenzt (HUD-Balken bleibt unangetastet).
paint_bg:
 push bp
 mov bp,sp
 push ax                         ; [bp-2] x
 push bx                         ; [bp-4] y
 push cx                         ; [bp-6] Breite
 push dx                         ; [bp-8] Hoehe
 xor ax,ax
 push ax                         ; [bp-10] Zaehler
 push ax                         ; [bp-12] y-Laufvariable
 push ax                         ; [bp-14] Clip-Rechteck x
 push ax                         ; [bp-16] Clip-Rechteck y
 push ax                         ; [bp-18] Clip-Rechteck Breite
 push ax                         ; [bp-20] Clip-Rechteck Hoehe
 push ax                         ; [bp-22] Glitzer-x
 push ax                         ; [bp-24] Glitzer-y
 ; Begrenzen
 mov ax,[bp-2]
 cmp ax,0
 jge .x_ok
 add [bp-6],ax
 mov word [bp-2],0
.x_ok:
 mov ax,[bp-4]
 cmp ax,28
 jge .y_ok
 sub ax,28
 add [bp-8],ax
 mov word [bp-4],28
.y_ok:
 mov ax,[bp-2]
 add ax,[bp-6]
 cmp ax,256
 jbe .r_ok
 mov ax,256
 sub ax,[bp-2]
 mov [bp-6],ax
.r_ok:
 mov ax,[bp-4]
 add ax,[bp-8]
 cmp ax,256
 jbe .b_ok
 mov ax,256
 sub ax,[bp-4]
 mov [bp-8],ax
.b_ok:
 cmp word [bp-6],0
 jle .finish
 cmp word [bp-8],0
 jle .finish
 ; Grundbaender: Wasser / Gehweg / Strasse / Gehweg / Wasser
 mov si,bg_bands
.band_loop:
 mov al,[cs:si]
 cmp al,255
 je .seams
 mov al,[cs:si+2]
 call set_color
 xor ah,ah
 mov al,[cs:si]
 mov bx,[bp-4]
 xor ch,ch
 mov cl,[cs:si+1]
 mov dx,[bp-8]
 push si
 call .fill_clip
 pop si
 add si,3
 jmp .band_loop
.seams:
 mov ax,[bp-2]
 add ax,[bp-6]
 cmp ax,32
 jle .dashes                     ; Patch nur im Wasser links
 cmp word [bp-2],224
 jge .dashes                     ; Patch nur im Wasser rechts
 ; Plankenfugen alle 32, scrollen mit
 mov al,[ST_SCROLL]
 and al,31
 xor ah,ah
 sub ax,[bp-4]
 and ax,31
 add ax,[bp-4]
 mov [bp-12],ax
.seam_loop:
 mov ax,[bp-4]
 add ax,[bp-8]
 cmp [bp-12],ax
 jae .dashes
 mov al,COL_DGRAY
 call set_color
 mov ax,32
 mov bx,[bp-12]
 mov cx,192
 mov dx,2
 call .fill_clip
 add word [bp-12],32
 jmp .seam_loop
.dashes:
 mov ax,[bp-2]
 add ax,[bp-6]
 cmp ax,124
 jle .rails                      ; Patch links vom Mittelstreifen
 cmp word [bp-2],132
 jge .rails                      ; Patch rechts vom Mittelstreifen
 ; Mittelstreifen: Strich 24, Luecke 24, Phase aus der Strecke
 mov ax,[ST_DIST]
 xor dx,dx
 mov bx,48
 div bx                          ; DX = Phase 0..47
 mov ax,[bp-4]
 sub ax,dx
 add ax,480
 xor dx,dx
 mov bx,48
 div bx                          ; DX = Rest
 mov ax,[bp-4]
 sub ax,dx
 mov [bp-12],ax
.dash_loop:
 mov ax,[bp-4]
 add ax,[bp-8]
 cmp [bp-12],ax
 jae .rails
 mov al,COL_WHITE
 call set_color
 mov ax,126
 mov bx,[bp-12]
 mov cx,4
 mov dx,24
 call .fill_clip
 add word [bp-12],48
 jmp .dash_loop
.rails:
 cmp word [bp-2],32
 jl .rails_do
 mov ax,[bp-2]
 add ax,[bp-6]
 cmp ax,224
 jg .rails_do
 jmp .glitter                    ; Patch ganz auf der Strasse
.rails_do:
 mov al,COL_RED
 call set_color
 mov ax,25
 mov bx,[bp-4]
 mov cx,3
 mov dx,[bp-8]
 call .fill_clip
 mov ax,228
 mov bx,[bp-4]
 mov cx,3
 mov dx,[bp-8]
 call .fill_clip
 mov al,COL_LRED
 call set_color
 mov ax,25
 mov bx,[bp-4]
 mov cx,1
 mov dx,[bp-8]
 call .fill_clip
 mov ax,228
 mov bx,[bp-4]
 mov cx,1
 mov dx,[bp-8]
 call .fill_clip
 mov al,COL_GRAY
 call set_color
 mov ax,31
 mov bx,[bp-4]
 mov cx,1
 mov dx,[bp-8]
 call .fill_clip
 mov ax,224
 mov bx,[bp-4]
 mov cx,1
 mov dx,[bp-8]
 call .fill_clip
 ; Gelaenderpfosten alle 32, scrollen mit
 mov al,[ST_SCROLL]
 and al,31
 xor ah,ah
 sub ax,[bp-4]
 and ax,31
 add ax,[bp-4]
 mov [bp-12],ax
.post_loop:
 mov ax,[bp-4]
 add ax,[bp-8]
 cmp [bp-12],ax
 jae .glitter
 mov al,COL_RED
 call set_color
 mov ax,23
 mov bx,[bp-12]
 mov cx,6
 mov dx,4
 call .fill_clip
 mov ax,227
 mov bx,[bp-12]
 mov cx,6
 mov dx,4
 call .fill_clip
 mov al,COL_BROWN
 call set_color
 mov ax,23
 mov bx,[bp-12]
 mov cx,6
 mov dx,1
 call .fill_clip
 mov ax,227
 mov bx,[bp-12]
 mov cx,6
 mov dx,1
 call .fill_clip
 add word [bp-12],32
 jmp .post_loop
.glitter:
 cmp word [bp-2],28
 jl .glitter_do
 mov ax,[bp-2]
 add ax,[bp-6]
 cmp ax,228
 jg .glitter_do
 jmp .finish                     ; Patch erreicht kein Wasser
.glitter_do:
 mov word [bp-10],0
.glitter_loop:
 cmp word [bp-10],8
 jae .finish
 mov ax,[bp-10]
 mov bx,53
 mul bx
 xor bh,bh
 mov bl,[ST_SCROLL]
 add ax,bx
 and ax,255
 mov [bp-24],ax                  ; Glitzer-y
 mov ax,[bp-24]
 add ax,2
 cmp ax,[bp-4]
 jl .glitter_wave_check
 mov ax,[bp-4]
 add ax,[bp-8]
 cmp [bp-24],ax
 jle .glitter_draw
.glitter_wave_check:
 mov ax,[bp-24]
 add ax,11
 and ax,255
 cmp ax,[bp-4]
 jl .glitter_next
 mov bx,[bp-4]
 add bx,[bp-8]
 cmp ax,bx
 jg .glitter_next
.glitter_draw:
 mov ax,[bp-10]
 mov bx,37
 mul bx
 xor dx,dx
 mov bx,13
 div bx
 mov ax,dx
 add ax,2
 mov [bp-22],ax                  ; links x=2..14
 mov al,COL_CYAN
 call set_color
 mov ax,[bp-22]
 mov bx,[bp-24]
 mov cx,5
 mov dx,2
 call .fill_clip
 mov al,COL_LCYAN
 call set_color
 mov ax,[bp-22]
 add ax,6
 mov bx,[bp-24]
 add bx,11
 and bx,255
 mov cx,4
 mov dx,1
 call .fill_clip
 mov ax,[bp-10]
 mov bx,29
 mul bx
 xor dx,dx
 mov bx,14
 div bx
 mov ax,dx
 add ax,238
 mov [bp-22],ax                  ; rechts x=238..251
 mov al,COL_CYAN
 call set_color
 mov ax,[bp-22]
 mov bx,[bp-24]
 mov cx,4
 mov dx,2
 call .fill_clip
 mov al,COL_LCYAN
 call set_color
 mov ax,[bp-22]
 sub ax,7
 mov bx,[bp-24]
 add bx,11
 and bx,255
 mov cx,4
 mov dx,1
 call .fill_clip
.glitter_next:
 inc word [bp-10]
 jmp .glitter_loop
.finish:
 add sp,24
 pop bp
 ret

; Rechteck AX/BX/CX/DX auf das paint_bg-Rechteck begrenzt fuellen.
; Nur innerhalb von paint_bg aufrufen (nutzt dessen BP-Rahmen).
.fill_clip:
 mov [bp-14],ax
 mov [bp-16],bx
 mov [bp-18],cx
 mov [bp-20],dx
 mov ax,[bp-14]
 cmp ax,[bp-2]
 jge .clip_l
 mov ax,[bp-2]
 sub ax,[bp-14]
 sub [bp-18],ax
 mov ax,[bp-2]
 mov [bp-14],ax
.clip_l:
 mov ax,[bp-16]
 cmp ax,[bp-4]
 jge .clip_t
 mov ax,[bp-4]
 sub ax,[bp-16]
 sub [bp-20],ax
 mov ax,[bp-4]
 mov [bp-16],ax
.clip_t:
 mov ax,[bp-14]
 add ax,[bp-18]
 mov bx,[bp-2]
 add bx,[bp-6]
 cmp ax,bx
 jbe .clip_r
 sub bx,[bp-14]
 mov [bp-18],bx
.clip_r:
 mov ax,[bp-16]
 add ax,[bp-20]
 mov bx,[bp-4]
 add bx,[bp-8]
 cmp ax,bx
 jbe .clip_b
 sub bx,[bp-16]
 mov [bp-20],bx
.clip_b:
 cmp word [bp-18],0
 jle .clip_done
 cmp word [bp-20],0
 jle .clip_done
 mov ax,[bp-14]
 mov bx,[bp-16]
 mov cx,[bp-18]
 mov dx,[bp-20]
 call fill_lrect
.clip_done:
 ret

; Scroll-Markierungen korrigieren: nur die verschobenen Streifen
; (Plankenfugen, Mittelstreifen-Stuecke, Pfosten, Glitzer). Aufruf
; nach dem Scroll-Inkrement in tick_play, vor dem Loeschen der Objekte;
; alter Scroll = aktueller - 2.
scroll_markings:
 push bp
 mov bp,sp
 xor ax,ax
 push ax                         ; [bp-2] alter Scroll
 push ax                         ; [bp-4] y-Laufvariable
 push ax                         ; [bp-6] Zaehler
 push ax                         ; [bp-8] Glitzer-x
 push ax                         ; [bp-10] Glitzer-y alt
 push ax                         ; [bp-12] Glitzer-y neu
 push ax                         ; [bp-14] Wellen-x-Versatz
 push ax                         ; [bp-16] Punktbreite
 mov al,[ST_SCROLL]
 sub al,2
 mov [bp-2],al
 ; Plankenfugen: alte Linien loeschen, neue ziehen
 mov al,[bp-2]
 and al,31
 xor ah,ah
 mov [bp-4],ax
.seam_erase:
 cmp word [bp-4],256
 jae .seam_draw
 cmp word [bp-4],27
 jb .seam_erase_next
 mov al,COL_GRAY
 call set_color
 mov ax,32
 mov bx,[bp-4]
 cmp bx,28
 jae .seam_erase_y
 mov bx,28
.seam_erase_y:
 mov cx,192
 mov dx,2
 call fill_lrect
.seam_erase_next:
 add word [bp-4],32
 jmp .seam_erase
.seam_draw:
 mov al,[ST_SCROLL]
 and al,31
 xor ah,ah
 mov [bp-4],ax
.seam_draw_loop:
 cmp word [bp-4],256
 jae .dash_patches
 cmp word [bp-4],27
 jb .seam_draw_next
 mov al,COL_DGRAY
 call set_color
 mov ax,32
 mov bx,[bp-4]
 cmp bx,28
 jae .seam_draw_y
 mov bx,28
.seam_draw_y:
 mov cx,192
 mov dx,2
 call fill_lrect
.seam_draw_next:
 add word [bp-4],32
 jmp .seam_draw_loop
.dash_patches:
 ; Mittelstreifen: jedes alte Strichstueck als schmaler Streifen neu
 mov ax,[ST_DIST]
 sub ax,2
 xor dx,dx
 mov bx,48
 div bx                          ; DX = alte Phase
 mov ax,28
 sub ax,dx
 add ax,480
 xor dx,dx
 mov bx,48
 div bx
 mov ax,28
 sub ax,dx
 mov [bp-4],ax
.dash_loop:
 cmp word [bp-4],256
 jae .post_patches
 mov ax,124
 mov bx,[bp-4]
 mov cx,8
 mov dx,26
 call paint_bg
 add word [bp-4],48
 jmp .dash_loop
.post_patches:
 ; Pfosten: kleine Rechtecke an den alten Positionen neu malen
 mov al,[bp-2]
 and al,31
 xor ah,ah
 mov [bp-4],ax
.post_loop:
 cmp word [bp-4],256
 jae .glitter
 mov ax,22
 mov bx,[bp-4]
 mov cx,8
 mov dx,7
 call paint_bg
 mov ax,226
 mov bx,[bp-4]
 mov cx,8
 mov dx,7
 call paint_bg
 add word [bp-4],32
 jmp .post_loop
.glitter:
 mov word [bp-6],0
.glitter_loop:
 cmp word [bp-6],8
 jae .finish
 mov ax,[bp-6]
 mov bx,53
 mul bx
 push ax
 xor bh,bh
 mov bl,[bp-2]
 add ax,bx
 and ax,255
 mov [bp-10],ax
 pop ax
 xor bh,bh
 mov bl,[ST_SCROLL]
 add ax,bx
 and ax,255
 mov [bp-12],ax
 mov ax,[bp-6]
 mov bx,37
 mul bx
 xor dx,dx
 mov bx,13
 div bx
 mov ax,dx
 add ax,2
 mov [bp-8],ax
 mov word [bp-14],6
 mov word [bp-16],5
 call .glitter_side              ; links
 mov ax,[bp-6]
 mov bx,29
 mul bx
 xor dx,dx
 mov bx,14
 div bx
 mov ax,dx
 add ax,238
 mov [bp-8],ax
 mov word [bp-14],-7
 mov word [bp-16],4
 call .glitter_side              ; rechts
 inc word [bp-6]
 jmp .glitter_loop
.finish:
 add sp,16
 pop bp
 ret

; Ein Glitzerpaar loeschen/zeichnen. [bp-8]=x, [bp-10]=y alt,
; [bp-12]=y neu, [bp-14]=Wellen-x-Versatz, [bp-16]=Punktbreite. Intern.
.glitter_side:
 cmp word [bp-10],28
 jb .draw_new
 mov al,COL_BLUE
 call set_color
 mov ax,[bp-8]
 mov bx,[bp-10]
 mov cx,[bp-16]
 mov dx,2
 call fill_lrect
 mov ax,[bp-8]
 add ax,[bp-14]
 mov bx,[bp-10]
 add bx,11
 and bx,255
 cmp bx,28
 jb .draw_new
 mov cx,4
 mov dx,1
 call fill_lrect
.draw_new:
 cmp word [bp-12],28
 jb .side_done
 mov al,COL_CYAN
 call set_color
 mov ax,[bp-8]
 mov bx,[bp-12]
 mov cx,[bp-16]
 mov dx,2
 call fill_lrect
 mov al,COL_LCYAN
 call set_color
 mov ax,[bp-8]
 add ax,[bp-14]
 mov bx,[bp-12]
 add bx,11
 and bx,255
 cmp bx,28
 jb .side_done
 mov cx,4
 mov dx,1
 call fill_lrect
.side_done:
 ret

; ---------------------------------------------------------- Dirty Rects loeschen
; Alle bewegten Objekte an ihrer (noch alten) Position mit Hintergrund
; uebermalen. Aufruf vor update_game.
erase_dynamic:
 cmp byte [GATE+3],0
 je .barrels
 xor bh,bh
 mov bl,[GATE]
 ; Tor bleibt bestehen? Dann nur den freigegebenen Streifen oben
 ; loeschen, der Rest wird beim Neuzeichnen uebermalt. Verschwindet
 ; das Tor in diesem Tick (Linie erreicht / unten raus), ganz loeschen.
 cmp bl,SQUAD_Y-2
 jae .gate_full
 cmp bl,246
 jae .gate_full
 mov ax,29
 sub bx,4
 mov cx,198
 mov dx,6
 call paint_bg
 jmp .barrels
.gate_full:
 mov ax,29
 sub bx,5
 mov cx,198
 mov dx,28
 call paint_bg
.barrels:
 push si
 mov si,BARRELS
.barrel_loop:
 cmp si,BARRELS+12
 jae .enemies
 cmp byte [si+2],0
 je .barrel_next
 xor ah,ah
 mov al,[si]
 sub ax,14
 xor bh,bh
 mov bl,[si+1]
 sub bx,9
 mov cx,28
 mov dx,28
 push si
 call paint_bg
 pop si
.barrel_next:
 add si,4
 jmp .barrel_loop
.enemies:
 mov si,ENEMIES
.enemy_loop:
 cmp si,ENEMIES+24
 jae .bullets
 cmp byte [si+2],0
 je .enemy_next
 xor ah,ah
 mov al,[si]
 sub ax,10
 xor bh,bh
 mov bl,[si+1]
 sub bx,3
 mov cx,21
 mov dx,24
 push si
 call paint_bg
 pop si
.enemy_next:
 add si,3
 jmp .enemy_loop
.bullets:
 mov si,BULLETS
.bullet_loop:
 cmp si,BULLETS+20
 jae .floaters
 cmp byte [si],255
 je .bullet_next
 xor ah,ah
 mov al,[si]
 sub ax,3
 xor bh,bh
 mov bl,[si+1]
 sub bx,2
 mov cx,6
 mov dx,10
 push si
 call paint_bg
 pop si
.bullet_next:
 add si,2
 jmp .bullet_loop
.floaters:
 mov si,FLOATERS
.floater_loop:
 cmp si,FLOATERS+12
 jae .squad
 cmp byte [si+3],0
 je .floater_next
 xor ah,ah
 mov al,[si]
 sub ax,11
 xor bh,bh
 mov bl,[si+1]
 cmp bx,30
 jae .floater_y
 mov bx,30
.floater_y:
 sub bx,2
 mov cx,22
 mov dx,13
 push si
 call paint_bg
 pop si
.floater_next:
 add si,4
 jmp .floater_loop
.squad:
 pop si
 call erase_squad_patch
 ret

; Gruppen-Rechteck loeschen (alte Position bei Eingabe-Bewegung,
; sonst aktuelle). Enthält Formation, Zahl, Muendungsfeuer, Blitzrahmen.
erase_squad_patch:
 xor ah,ah
 mov al,[ST_SQUAD_X]
 test byte [ST_DIRTY],DIRTY_SQUAD
 jz .current
 mov al,[ST_PREV_SQUAD_X]
.current:
 sub ax,30
 mov bx,186
 mov cx,60
 mov dx,64
 call paint_bg
 ret

; -------------------------------------------------------------------- Sprites
; Soldat: AX=Mitte x, BX=oben y (logisch), ST_TMP1=Helmfarbe,
; ST_TMP2=Uniformfarbe, ST_TMP3=0 eigene Gruppe (Gewehr nach oben),
; 1 Gegner (Gewehr nach unten, Helmspitze, boese Brauen).
; Eigene Zeichnung aus Rechtecken/Ellipsen mit Konturen und Schattierung.
draw_soldier:
 push bp
 mov bp,sp
 push ax                         ; [bp-2] Mitte x
 push bx                         ; [bp-4] oben y
 mov al,COL_DGRAY
 call set_color
 mov ax,-6
 mov bx,17
 mov cx,13
 mov dx,2
 call .rect                      ; Schatten
 mov al,[ST_TMP2]
 call set_color
 mov ax,-4
 mov bx,11
 mov cx,3
 mov dx,5
 call .rect                      ; Bein links
 mov ax,1
 mov bx,11
 mov cx,3
 mov dx,5
 call .rect                      ; Bein rechts
 mov al,COL_BLACK
 call set_color
 mov al,[ST_SCROLL]
 shr al,1
 shr al,1
 and al,1
 cmp al,0
 je .boots_a
 mov ax,-5
 mov bx,15
 mov cx,4
 mov dx,2
 call .rect                      ; Stiefel links gehoben
 mov ax,1
 mov bx,16
 mov cx,4
 mov dx,2
 call .rect
 jmp .arms
.boots_a:
 mov ax,-5
 mov bx,16
 mov cx,4
 mov dx,2
 call .rect
 mov ax,1
 mov bx,15
 mov cx,4
 mov dx,2
 call .rect                      ; Stiefel rechts gehoben
.arms:
 mov al,[ST_TMP2]
 call set_color
 mov ax,-7
 mov bx,7
 mov cx,2
 mov dx,5
 call .rect                      ; Arm links
 mov ax,5
 mov bx,7
 mov cx,2
 mov dx,5
 call .rect                      ; Arm rechts
 mov al,COL_BROWN
 call set_color
 mov ax,-7
 mov bx,12
 mov cx,2
 mov dx,2
 call .rect                      ; Hand links
 mov ax,5
 mov bx,11
 mov cx,2
 mov dx,2
 call .rect                      ; Hand am Gewehr
 mov al,[ST_TMP2]
 call set_color
 mov ax,-5
 mov bx,6
 mov cx,11
 mov dx,6
 call .rect                      ; Oberkoerper
 mov al,COL_DGRAY
 call set_color
 mov ax,-3
 mov bx,7
 mov cx,7
 mov dx,4
 call .rect                      ; Weste
 mov al,[ST_TMP1]
 call set_color
 mov ax,-3
 mov bx,7
 mov cx,7
 mov dx,1
 call .rect                      ; Bruststreifen
 mov al,COL_BLACK
 call set_color
 mov ax,-5
 mov bx,11
 mov cx,11
 mov dx,1
 call .rect                      ; Guertel
 mov al,COL_BLACK
 call set_line_color
 mov ax,-5
 mov bx,6
 mov cx,11
 mov dx,6
 call .frame                     ; Kontur Oberkoerper
 mov al,COL_BROWN
 call set_color
 mov ax,-3
 mov bx,3
 mov cx,7
 mov dx,4
 call .rect                      ; Kopf
 mov al,COL_BLACK
 call set_color
 mov ax,-2
 mov bx,5
 mov cx,1
 mov dx,1
 call .rect                      ; Auge links
 mov ax,1
 mov bx,5
 mov cx,1
 mov dx,1
 call .rect                      ; Auge rechts
 cmp byte [ST_TMP3],0
 je .helmet
 mov ax,-2
 mov bx,4
 mov cx,2
 mov dx,1
 call .rect                      ; Braue links (Gegner)
 mov ax,1
 mov bx,4
 mov cx,2
 mov dx,1
 call .rect                      ; Braue rechts
.helmet:
 mov al,[ST_TMP1]
 call set_color
 mov ax,-5
 mov bx,0
 mov cx,11
 mov dx,4
 call .rect                      ; Helm
 mov ax,-6
 mov bx,3
 mov cx,13
 mov dx,2
 call .rect                      ; Helmkrempe
 mov al,COL_WHITE
 call set_color
 mov ax,-4
 mov bx,1
 mov cx,4
 mov dx,1
 call .rect                      ; Helmglanz
 cmp byte [ST_TMP3],0
 jne .spike
 mov al,COL_YELLOW
 call set_color
 mov ax,-1
 mov bx,1
 mov cx,2
 mov dx,2
 call .rect                      ; Helmstern (eigene Gruppe)
 jmp .helmet_outline
.spike:
 mov al,COL_DGRAY
 call set_color
 mov ax,-1
 mov bx,-2
 mov cx,2
 mov dx,2
 call .rect                      ; Helmspitze (Gegner)
.helmet_outline:
 mov al,COL_BLACK
 call set_line_color
 mov ax,-6
 mov bx,-1
 mov cx,13
 mov dx,6
 call .ellipse                   ; Helmkontur
 cmp byte [ST_TMP3],0
 jne .rifle_down
 ; Gewehr nach oben (eigene Gruppe)
 mov al,COL_BROWN
 call set_color
 mov ax,6
 mov bx,6
 mov cx,3
 mov dx,5
 call .rect                      ; Schaft
 mov al,COL_DGRAY
 call set_color
 mov ax,7
 mov bx,-2
 mov cx,2
 mov dx,9
 call .rect                      ; Lauf
 mov al,COL_BLACK
 call set_color
 mov ax,7
 mov bx,-3
 mov cx,2
 mov dx,1
 call .rect                      ; Muendung
 mov ax,8
 mov bx,8
 mov cx,2
 mov dx,3
 call .rect                      ; Magazin
 jmp .done
.rifle_down:
 ; Gewehr nach unten (Gegner)
 mov al,COL_BROWN
 call set_color
 mov ax,6
 mov bx,4
 mov cx,3
 mov dx,5
 call .rect                      ; Schaft
 mov al,COL_DGRAY
 call set_color
 mov ax,7
 mov bx,8
 mov cx,2
 mov dx,9
 call .rect                      ; Lauf
 mov al,COL_BLACK
 call set_color
 mov ax,7
 mov bx,17
 mov cx,2
 mov dx,1
 call .rect                      ; Muendung
 mov ax,8
 mov bx,6
 mov cx,2
 mov dx,3
 call .rect                      ; Magazin
.done:
 add sp,4
 pop bp
 ret

; Rechteck relativ zu Mitte/oben: AX=Versatz x, BX=Versatz y, CX/DX Groesse
.rect:
 add ax,[bp-2]
 add bx,[bp-4]
 call fill_lrect
 ret
.frame:
 add ax,[bp-2]
 add bx,[bp-4]
 call frame_lrect
 ret
.ellipse:
 add ax,[bp-2]
 add bx,[bp-4]
 call ellipse_lrect
 ret

; Fass: AX=Mitte x, BX=oben y, ST_TMP1=Trefferpunkte, ST_TMP2=Belohnung
draw_barrel:
 push bp
 mov bp,sp
 push ax                         ; [bp-2] Mitte x
 push bx                         ; [bp-4] oben y
 mov al,COL_DGRAY
 call set_color
 mov ax,-11
 mov bx,17
 mov cx,22
 mov dx,2
 call .rect                      ; Schatten
 mov al,COL_BROWN
 call set_color
 mov ax,-12
 mov bx,0
 mov cx,24
 mov dx,17
 call .rect                      ; Koerper
 mov ax,-10
 mov bx,-1
 mov cx,20
 mov dx,3
 call .rect                      ; Deckel
 mov al,COL_DGRAY
 call set_color
 mov ax,-8
 mov bx,0
 mov cx,1
 mov dx,17
 call .rect                      ; Daubenlinien
 mov ax,-4
 mov bx,0
 mov cx,1
 mov dx,17
 call .rect
 mov ax,3
 mov bx,0
 mov cx,1
 mov dx,17
 call .rect
 mov ax,7
 mov bx,0
 mov cx,1
 mov dx,17
 call .rect
 mov al,COL_WHITE
 call set_color
 mov ax,-10
 mov bx,1
 mov cx,1
 mov dx,15
 call .rect                      ; Glanzstreifen
 mov al,COL_DGRAY
 call set_color
 mov ax,-12
 mov bx,2
 mov cx,24
 mov dx,2
 call .rect                      ; Metallring oben
 mov ax,-12
 mov bx,13
 mov cx,24
 mov dx,2
 call .rect                      ; Metallring unten
 mov al,COL_GRAY
 call set_color
 mov ax,-12
 mov bx,2
 mov cx,24
 mov dx,1
 call .rect                      ; Ringglanz
 mov ax,-12
 mov bx,13
 mov cx,24
 mov dx,1
 call .rect
 mov al,COL_BLACK
 call set_line_color
 mov ax,-12
 mov bx,-2
 mov cx,24
 mov dx,5
 call .ellipse                   ; Deckelrand
 mov ax,-12
 mov bx,0
 mov cx,24
 mov dx,17
 call .frame                     ; Kontur
 ; Belohnungssymbol ueber dem Fass
 cmp byte [ST_TMP2],1
 je .weapon_icon
 ; zwei blaue Helme = Soldaten
 mov al,COL_LBLUE
 call set_color
 mov ax,-8
 mov bx,-8
 mov cx,7
 mov dx,4
 call .rect
 mov ax,-9
 mov bx,-5
 mov cx,9
 mov dx,2
 call .rect
 mov ax,1
 mov bx,-8
 mov cx,7
 mov dx,4
 call .rect
 mov ax,0
 mov bx,-5
 mov cx,9
 mov dx,2
 call .rect
 mov al,COL_WHITE
 call set_color
 mov ax,-7
 mov bx,-7
 mov cx,3
 mov dx,1
 call .rect
 mov ax,2
 mov bx,-7
 mov cx,3
 mov dx,1
 call .rect
 mov al,COL_BLACK
 call set_line_color
 mov ax,-9
 mov bx,-9
 mov cx,9
 mov dx,6
 call .ellipse
 mov ax,0
 mov bx,-9
 mov cx,9
 mov dx,6
 call .ellipse
 jmp .number
.weapon_icon:
 mov al,COL_BROWN
 call set_color
 mov ax,-11
 mov bx,-5
 mov cx,5
 mov dx,3
 call .rect                      ; Schaft
 mov al,COL_DGRAY
 call set_color
 mov ax,-8
 mov bx,-6
 mov cx,15
 mov dx,2
 call .rect                      ; Lauf
 mov al,COL_BLACK
 call set_color
 mov ax,7
 mov bx,-6
 mov cx,2
 mov dx,2
 call .rect                      ; Muendung
 mov ax,0
 mov bx,-4
 mov cx,2
 mov dx,3
 call .rect                      ; Magazin
 mov al,COL_YELLOW
 call set_color
 mov ax,8
 mov bx,-9
 mov cx,3
 mov dx,3
 call .rect                      ; Stern
 mov al,COL_WHITE
 call set_color
 mov ax,9
 mov bx,-8
 mov cx,1
 mov dx,1
 call .rect
.number:
 xor al,al                       ; HUD-Schriftgroesse
 call font_kind
 mov al,COL_WHITE
 call set_text_color
 mov ax,[bp-2]
 mov bx,[bp-4]
 add bx,4
 xor dh,dh
 mov dl,[ST_TMP1]
 call text_center_num_shadow
 add sp,4
 pop bp
 ret

.rect:
 add ax,[bp-2]
 add bx,[bp-4]
 call fill_lrect
 ret
.frame:
 add ax,[bp-2]
 add bx,[bp-4]
 call frame_lrect
 ret
.ellipse:
 add ax,[bp-2]
 add bx,[bp-4]
 call ellipse_lrect
 ret

; Torhaelfte: AX=links, BX=oben, CX=Breite, ST_TMP1=Wert
draw_gate_half:
 push bp
 mov bp,sp
 push ax                         ; [bp-2] links
 push bx                         ; [bp-4] oben
 push cx                         ; [bp-6] Breite
 cmp byte [ST_TMP1],0
 jge .positive
 mov al,COL_LRED
 jmp .fill
.positive:
 mov al,COL_LBLUE
.fill:
 call set_color
 mov ax,0
 mov bx,0
 mov cx,[bp-6]
 mov dx,18
 call .rect                      ; Torflaeche
 cmp byte [ST_TMP1],0
 jge .shade_pos
 mov al,COL_RED
 jmp .shade
.shade_pos:
 mov al,COL_BLUE
.shade:
 call set_color
 mov ax,0
 mov bx,15
 mov cx,[bp-6]
 mov dx,3
 call .rect                      ; Schattierung unten
 mov ax,0
 mov bx,0
 mov cx,2
 mov dx,18
 call .rect                      ; Schattierung links
 mov al,COL_WHITE
 call set_color
 mov ax,0
 mov bx,0
 mov cx,[bp-6]
 mov dx,1
 call .rect                      ; Glanz oben
 ; Pfeile nach unten (links und rechts)
 mov ax,16
 mov bx,3
 mov cx,10
 mov dx,2
 call .rect
 mov ax,18
 mov bx,5
 mov cx,6
 mov dx,2
 call .rect
 mov ax,20
 mov bx,7
 mov cx,2
 mov dx,2
 call .rect
 mov ax,[bp-6]
 sub ax,26
 mov bx,3
 mov cx,10
 mov dx,2
 call .rect
 mov ax,[bp-6]
 sub ax,24
 mov bx,5
 mov cx,6
 mov dx,2
 call .rect
 mov ax,[bp-6]
 sub ax,22
 mov bx,7
 mov cx,2
 mov dx,2
 call .rect
 ; Rahmen doppelt
 mov al,COL_WHITE
 call set_line_color
 mov ax,0
 mov bx,0
 mov cx,[bp-6]
 mov dx,18
 call .frame
 cmp byte [ST_TMP1],0
 jge .inner_pos
 mov al,COL_RED
 jmp .inner
.inner_pos:
 mov al,COL_BLUE
.inner:
 call set_line_color
 mov ax,2
 mov bx,2
 mov cx,[bp-6]
 sub cx,4
 mov dx,14
 call .frame
 ; Pfosten mit Kappen
 cmp byte [ST_TMP1],0
 jge .post_pos
 mov al,COL_RED
 jmp .posts
.post_pos:
 mov al,COL_BLUE
.posts:
 call set_color
 mov ax,0
 mov bx,-3
 mov cx,3
 mov dx,24
 call .rect
 mov ax,[bp-6]
 sub ax,3
 mov bx,-3
 mov cx,3
 mov dx,24
 call .rect
 mov al,COL_WHITE
 call set_color
 mov ax,0
 mov bx,-3
 mov cx,1
 mov dx,24
 call .rect                      ; Pfostenglanz
 mov ax,[bp-6]
 sub ax,3
 mov bx,-3
 mov cx,1
 mov dx,24
 call .rect
 mov al,COL_YELLOW
 call set_color
 mov ax,-1
 mov bx,-4
 mov cx,5
 mov dx,2
 call .rect                      ; Kappe links
 mov ax,[bp-6]
 sub ax,4
 mov bx,-4
 mov cx,5
 mov dx,2
 call .rect                      ; Kappe rechts
 ; Wert mittig, Systemschrift mit Schatten
 mov al,2                        ; Torzahl-Schriftgroesse
 call font_kind
 mov al,COL_WHITE
 call set_text_color
 mov ax,[bp-6]
 shr ax,1
 add ax,[bp-2]
 mov bx,[bp-4]
 add bx,3
 mov dl,[ST_TMP1]
 call text_center_signed_shadow
 add sp,6
 pop bp
 ret

.rect:
 add ax,[bp-2]
 add bx,[bp-4]
 call fill_lrect
 ret
.frame:
 add ax,[bp-2]
 add bx,[bp-4]
 call frame_lrect
 ret

; ------------------------------------------------------------------ Gesamtbild
; Layout skaliert mit der Fenstergröße: logische Koordinaten 0..255 werden
; auf Breite/Hoehe abgebildet. Kleines Fenster = kompakt, maximiert = groß.
; Echtes Vollbild ohne Rahmen gibt der SDK-Adapter nicht her; maximiertes
; Fenster ist der Vollbild-Modus (siehe README).
; draw_all ist das Vollbild und laeuft nur bei Expose, Groessenaenderung
; und Zustandswechsel - nicht pro Tick (siehe tick_play/Dirty Rects).
draw_all:
 xor ax,ax
 mov bx,28
 mov cx,256
 mov dx,228
 call paint_bg                   ; Wasser, Bruecke, Markierungen
 call draw_hud_bar
 call draw_dynamic
 cmp byte [ST_STATE],GS_PLAY
 je .done
 call draw_overlay
.done:
 and byte [ST_DIRTY],DIRTY_BEEP_HIT|DIRTY_BEEP_GOOD
 ret

; Alle bewegten Objekte an ihrer aktuellen Position zeichnen.
draw_dynamic:
 call draw_gate
 call draw_barrels
 call draw_enemies
 call draw_bullets
 call draw_squad
 call draw_floaters
 ret

draw_gate:
 cmp byte [GATE+3],0
 je .done
 mov al,[GATE+1]
 mov [ST_TMP1],al
 mov ax,ROAD_L
 xor bh,bh
 mov bl,[GATE]
 mov cx,96
 call draw_gate_half
 mov al,[GATE+2]
 mov [ST_TMP1],al
 mov ax,128
 xor bh,bh
 mov bl,[GATE]
 mov cx,96
 call draw_gate_half
.done:
 ret

draw_barrels:
 push si
 mov si,BARRELS
.loop:
 cmp si,BARRELS+12
 jae .done
 cmp byte [si+2],0
 je .next
 mov al,[si+2]
 mov [ST_TMP1],al
 mov al,[si+3]
 mov [ST_TMP2],al
 xor ah,ah
 mov al,[si]
 xor bh,bh
 mov bl,[si+1]
 push si
 call draw_barrel
 pop si
.next:
 add si,4
 jmp .loop
.done:
 pop si
 ret

draw_enemies:
 push si
 mov si,ENEMIES
.loop:
 cmp si,ENEMIES+24
 jae .done
 cmp byte [si+2],0
 je .next
 mov byte [ST_TMP1],COL_RED
 mov byte [ST_TMP2],COL_RED
 mov byte [ST_TMP3],1
 xor ah,ah
 mov al,[si]
 xor bh,bh
 mov bl,[si+1]
 push si
 call draw_soldier
 pop si
.next:
 add si,3
 jmp .loop
.done:
 pop si
 ret

draw_bullets:
 push si
 mov si,BULLETS
.loop:
 cmp si,BULLETS+20
 jae .done
 cmp byte [si],255
 je .next
 mov al,COL_LRED
 call set_color
 xor ah,ah
 mov al,[si]
 dec ax
 xor bh,bh
 mov bl,[si+1]
 add bx,3
 mov cx,2
 mov dx,4
 push si
 call fill_lrect                 ; Leuchtspur
 pop si
 mov al,COL_YELLOW
 call set_color
 xor ah,ah
 mov al,[si]
 dec ax
 xor bh,bh
 mov bl,[si+1]
 mov cx,2
 mov dx,5
 push si
 call fill_lrect                 ; Geschoss
 pop si
 mov al,COL_WHITE
 call set_color
 xor ah,ah
 mov al,[si]
 dec ax
 xor bh,bh
 mov bl,[si+1]
 dec bx
 mov cx,2
 mov dx,2
 push si
 call fill_lrect                 ; Spitze
 pop si
.next:
 add si,2
 jmp .loop
.done:
 pop si
 ret

draw_squad:
 push bp
 mov bp,sp
 xor ax,ax
 push ax                     ; [bp-2] Zaehler
 mov word [bp-2],0
.loop:
 mov ax,[bp-2]
 cmp al,[ST_SOLDIERS]
 jae .effects
 cmp ax,12
 jae .effects
 mov bx,ax
 shl bx,1
 mov al,[cs:formation+bx]
 cbw
 xor bh,bh
 mov bl,[ST_SQUAD_X]
 add ax,bx
 push ax                         ; x
 mov bx,[bp-2]
 shl bx,1
 mov al,[cs:formation+bx+1]
 cbw
 add ax,SQUAD_Y
 mov bx,ax
 pop ax
 mov byte [ST_TMP1],COL_LBLUE
 mov byte [ST_TMP2],COL_BLUE
 mov byte [ST_TMP3],0
 call draw_soldier
 inc word [bp-2]
 jmp .loop
.effects:
 ; Trefferblitz: roter Rahmen um die Gruppe
 test byte [ST_FX],0xf0
 jz .muzzle
 mov al,COL_RED
 call set_line_color
 xor ah,ah
 mov al,[ST_SQUAD_X]
 sub ax,28
 mov bx,196
 mov cx,56
 mov dx,54
 call frame_lrect
 mov al,COL_LRED
 call set_line_color
 xor ah,ah
 mov al,[ST_SQUAD_X]
 sub ax,27
 mov bx,197
 mov cx,54
 mov dx,52
 call frame_lrect
.muzzle:
 test byte [ST_FX],0x0f
 jz .count
 mov al,COL_LRED
 call set_color
 xor ah,ah
 mov al,[ST_SQUAD_X]
 sub ax,5
 mov bx,SQUAD_Y-14
 mov cx,3
 mov dx,2
 call fill_lrect                 ; Muendungsfeuer Seite links
 xor ah,ah
 mov al,[ST_SQUAD_X]
 add ax,2
 mov bx,SQUAD_Y-14
 mov cx,3
 mov dx,2
 call fill_lrect                 ; Seite rechts
 mov al,COL_YELLOW
 call set_color
 xor ah,ah
 mov al,[ST_SQUAD_X]
 sub ax,2
 mov bx,SQUAD_Y-16
 mov cx,4
 mov dx,7
 call fill_lrect
 mov al,COL_WHITE
 call set_color
 xor ah,ah
 mov al,[ST_SQUAD_X]
 dec ax
 mov bx,SQUAD_Y-15
 mov cx,2
 mov dx,4
 call fill_lrect                 ; Kern
.count:
 ; Soldatenzahl ueber der Gruppe, Systemschrift mit Schatten
 mov al,3
 call font_kind
 mov al,COL_WHITE
 call set_text_color
 xor ah,ah
 mov al,[ST_SQUAD_X]
 mov bx,SQUAD_Y-27
 xor dh,dh
 mov dl,[ST_SOLDIERS]
 call text_center_num_shadow
 add sp,2
 pop bp
 ret

draw_floaters:
 push si
 mov si,FLOATERS
.loop:
 cmp si,FLOATERS+12
 jae .done
 cmp byte [si+3],0
 je .next
 mov al,3
 call font_kind
 mov al,COL_WHITE
 cmp byte [si+2],0
 jge .color
 mov al,COL_LRED
.color:
 call set_text_color
 xor ah,ah
 mov al,[si]
 xor bh,bh
 mov bl,[si+1]
 cmp bx,30
 jae .y_ok
 mov bx,30
.y_ok:
 mov dl,[si+2]
 push si
 call text_center_signed_shadow
 pop si
.next:
 add si,4
 jmp .loop
.done:
 pop si
 ret

; ------------------------------------------------------------------------ HUD
; Schwarzer Balken mit Goldlinie, Hinweiszeile und Fortschrittsbalken.
; Die Wertfelder zeichnet hud_update (nur geaenderte Werte).
draw_hud_bar:
 mov al,COL_BLACK
 call set_color
 xor ax,ax
 xor bx,bx
 mov cx,256
 mov dx,24
 call fill_lrect
 mov al,COL_YELLOW
 call set_color
 xor ax,ax
 mov bx,23
 mov cx,256
 mov dx,1
 call fill_lrect                 ; Goldlinie
 mov al,COL_DGRAY
 call set_color
 xor ax,ax
 mov bx,24
 mov cx,256
 mov dx,3
 call fill_lrect                 ; Fortschritts-Spur
 mov al,3
 call font_kind
 mov al,COL_GRAY
 call set_text_color
 mov ax,4
 mov bx,13
 call text_pos
 mov si,str_hint
 call text_str
 or byte [ST_DIRTY],DIRTY_HUD
 call hud_update
 ret

; HUD-Felder nur bei geaendertem Wert neu zeichnen (Feld loeschen +
; Berkeley-Text). DIRTY_HUD erzwingt alle Felder (Vollbild/Start).
hud_update:
 push bp
 mov bp,sp
 xor ax,ax
 push ax                         ; [bp-2] erzwingen?
 push ax                         ; [bp-4] Fortschritt neu
 test byte [ST_DIRTY],DIRTY_HUD
 jz .font
 mov word [bp-2],1
.font:
 xor al,al
 call font_kind
 ; Level
 cmp word [bp-2],0
 jne .level
 mov al,[ST_HUD_LEVEL]
 cmp al,[ST_LEVEL]
 je .score
.level:
 call .erase_field_level
 mov al,COL_WHITE
 call set_text_color
 mov ax,4
 mov bx,2
 call text_pos
 mov si,str_level
 call text_str
 xor ah,ah
 mov al,[ST_LEVEL]
 call text_num
 mov al,[ST_LEVEL]
 mov [ST_HUD_LEVEL],al
.score:
 cmp word [bp-2],0
 jne .score_draw
 mov ax,[ST_HUD_SCORE]
 cmp ax,[ST_SCORE]
 je .soldiers
.score_draw:
 mov al,COL_BLACK
 call set_color
 mov ax,56
 mov bx,1
 mov cx,86
 mov dx,11
 call fill_lrect
 mov al,COL_WHITE
 call set_text_color
 mov ax,58
 mov bx,2
 call text_pos
 mov si,str_punkte
 call text_str
 mov ax,[ST_SCORE]
 call text_num
 mov ax,[ST_SCORE]
 mov [ST_HUD_SCORE],ax
.soldiers:
 cmp word [bp-2],0
 jne .soldiers_draw
 mov al,[ST_HUD_WS]
 and al,31
 cmp al,[ST_SOLDIERS]
 je .weapon
.soldiers_draw:
 mov al,COL_BLACK
 call set_color
 mov ax,142
 mov bx,1
 mov cx,112
 mov dx,11
 call fill_lrect
 mov al,COL_WHITE
 call set_text_color
 mov ax,144
 mov bx,2
 call text_pos
 mov si,str_soldaten
 call text_str
 xor ah,ah
 mov al,[ST_SOLDIERS]
 call text_num
.weapon:
 cmp word [bp-2],0
 jne .weapon_draw
 mov al,[ST_HUD_WS]
 shr al,1
 shr al,1
 shr al,1
 shr al,1
 shr al,1
 and al,3
 cmp al,[ST_WEAPON]
 je .progress
.weapon_draw:
 mov al,COL_BLACK
 call set_color
 mov ax,194
 mov bx,11
 mov cx,62
 mov dx,12
 call fill_lrect
 mov al,COL_YELLOW
 call set_text_color
 mov ax,196
 mov bx,12
 call text_pos
 xor bh,bh
 mov bl,[ST_WEAPON]
 shl bx,1
 mov si,[cs:weapon_names+bx]
 call text_str
.progress:
 mov al,[ST_WEAPON]
 shl al,1
 shl al,1
 shl al,1
 shl al,1
 shl al,1
 or al,[ST_SOLDIERS]
 mov [ST_HUD_WS],al
 call level_target               ; AX = Ziel
 mov bx,ax
 mov ax,[ST_DIST]
 mov cx,256
 mul cx                          ; DX:AX = Strecke*256
 div bx                          ; AX = Fortschritt 0..256
 cmp ax,255
 jbe .prog_ok
 mov ax,255
.prog_ok:
 mov [bp-4],ax
 cmp word [bp-2],0
 jne .prog_full
 xor ah,ah
 mov al,[ST_HUD_PROG]
 cmp ax,[bp-4]
 je .done
 jb .prog_grow
 ; Fortschritt kleiner (neues Level): Rest als Spur loeschen
 mov al,COL_DGRAY
 call set_color
 mov ax,[bp-4]
 xor bh,bh
 mov bl,[ST_HUD_PROG]
 mov cx,bx
 sub cx,ax
 mov bx,24
 mov dx,3
 call fill_lrect
 jmp .prog_cache
.prog_grow:
 mov al,COL_LGREEN
 call set_color
 xor ah,ah
 mov al,[ST_HUD_PROG]
 mov cx,[bp-4]
 sub cx,ax
 mov bx,24
 mov dx,3
 push cx
 push ax
 call fill_lrect
 pop ax
 pop cx
 mov bx,26
 mov dx,1
 push ax
 push cx
 mov al,COL_GREEN
 call set_color
 pop cx
 pop ax
 call fill_lrect
 jmp .prog_cache
.prog_full:
 mov al,COL_DGRAY
 call set_color
 xor ax,ax
 mov bx,24
 mov cx,256
 mov dx,3
 call fill_lrect
 cmp word [bp-4],0
 je .prog_cache
 mov al,COL_LGREEN
 call set_color
 xor ax,ax
 mov bx,24
 mov cx,[bp-4]
 mov dx,3
 call fill_lrect
 mov al,COL_GREEN
 call set_color
 xor ax,ax
 mov bx,26
 mov cx,[bp-4]
 mov dx,1
 call fill_lrect
.prog_cache:
 mov ax,[bp-4]
 mov [ST_HUD_PROG],al
.done:
 and byte [ST_DIRTY],~DIRTY_HUD & 0xff
 add sp,4
 pop bp
 ret

.erase_field_level:
 mov al,COL_BLACK
 call set_color
 mov ax,2
 mov bx,1
 mov cx,54                       ; bis x=56, Punkte-Feld bleibt stehen
 mov dx,11
 call fill_lrect
 ret

; --------------------------------------------------------------- Overlay-Boxen
; Start-/Pause-/Sieg-/Game-Over-Texte in Berkeley, zentriert in einer
; Box mit Doppelrahmen und zwei Soldaten als Dekor.
draw_overlay:
 mov al,COL_BLACK
 call set_color
 mov ax,34
 mov bx,78
 mov cx,188
 mov dx,100
 call fill_lrect
 mov al,COL_WHITE
 call set_line_color
 mov ax,34
 mov bx,78
 mov cx,188
 mov dx,100
 call frame_lrect
 mov al,COL_YELLOW
 call set_line_color
 mov ax,36
 mov bx,80
 mov cx,184
 mov dx,96
 call frame_lrect
 mov byte [ST_TMP1],COL_LBLUE
 mov byte [ST_TMP2],COL_BLUE
 mov byte [ST_TMP3],0
 mov ax,52
 mov bx,148
 call draw_soldier
 mov byte [ST_TMP1],COL_RED
 mov byte [ST_TMP2],COL_RED
 mov byte [ST_TMP3],1
 mov ax,204
 mov bx,148
 call draw_soldier
 cmp byte [ST_STATE],GS_TITLE
 je .title
 cmp byte [ST_STATE],GS_PAUSE
 je .pause
 cmp byte [ST_STATE],GS_WIN
 je .win
 ; Spiel vorbei
 mov al,1
 call font_kind
 mov al,COL_LRED
 call set_text_color
 mov ax,128
 mov bx,88
 mov si,str_gameover
 call text_center_str
 mov bx,118
 call draw_score_line
 mov al,COL_YELLOW
 call set_text_color
 mov ax,128
 mov bx,142
 mov si,str_neustart
 call text_center_str
 ret
.title:
 mov al,1
 call font_kind
 mov al,COL_WHITE
 call set_text_color
 mov ax,128
 mov bx,88
 mov si,str_title
 call text_center_str
 xor al,al
 call font_kind
 mov ax,128
 mov bx,118
 mov si,str_help1
 call text_center_str
 mov ax,128
 mov bx,134
 mov si,str_help2
 call text_center_str
 mov al,COL_YELLOW
 call set_text_color
 mov ax,128
 mov bx,154
 mov si,str_start
 call text_center_str
 ret
.pause:
 mov al,1
 call font_kind
 mov al,COL_WHITE
 call set_text_color
 mov ax,128
 mov bx,92
 mov si,str_pause
 call text_center_str
 xor al,al
 call font_kind
 mov ax,128
 mov bx,126
 mov si,str_weiter_p
 call text_center_str
 mov ax,128
 mov bx,144
 mov si,str_neustart_r
 call text_center_str
 ret
.win:
 mov al,1
 call font_kind
 mov al,COL_LGREEN
 call set_text_color
 mov ax,128
 mov bx,88
 mov si,str_win
 call text_center_str
 mov bx,118
 call draw_score_line
 mov al,COL_YELLOW
 call set_text_color
 mov ax,128
 mov bx,142
 mov si,str_weiter
 call text_center_str
 ret

; "Punkte: N" zentriert, BX=oben y (logisch)
draw_score_line:
 push bx
 xor al,al
 call font_kind
 mov al,COL_WHITE
 call set_text_color
 mov si,str_punkte_col
 call est_width_cs
 push ax
 mov ax,[ST_SCORE]
 call num_width
 pop cx
 add ax,cx
 mov cx,ax
 mov ax,128
 pop bx
 push cx
 call text_pos
 pop cx
 shr cx,1
 sub [ST_TX],cx
 mov si,str_punkte_col
 call text_str
 mov ax,[ST_SCORE]
 call text_num
 ret

; ----------------------------------------------------------------------- Daten
fire_interval: db 6,4,3,2
weapon_dmg:    db 10,15,20,25
barrel_hp_table: db 1,2,4,5,6,10
gate_table:    db 3,1, 5,-1, -1,3, 2,99
shooter_offsets: db -15,-9,-3,3,9,15
formation:
 db 0,-6, -10,0, 10,0, -5,6, 5,6, -15,8
 db 15,8, 0,12, -10,14, 10,14, -20,2, 20,2
; Schriftarten: Teiler der Fensterbreite, Min-, Max-Punktgroesse
; 0=HUD, 1=Titel, 2=Torzahl, 3=klein (Schadenszahlen, Hinweis)
font_params:   db 34,8,24, 17,13,36, 24,11,28, 32,9,22
; Hintergrund-Baender: x, Breite, Farbe; 255 = Ende
bg_bands:      db 0,28,COL_BLUE, 28,4,COL_DGRAY, 32,192,COL_GRAY
               db 224,4,COL_DGRAY, 228,28,COL_BLUE, 255
weapon_names:
 dw str_w_pistole, str_w_gewehr, str_w_mg, str_w_minigun
str_w_pistole: db "Pistole",0
str_w_gewehr:  db "Gewehr",0
str_w_mg:      db "MG",0
str_w_minigun: db "Minigun",0
str_level:     db "Level ",0
str_punkte:    db "Punkte ",0
str_punkte_col: db "Punkte: ",0
str_soldaten:  db "Soldaten ",0
str_hint:      db "A/D / Maus - P Pause",0
str_plus:      db "+",0
str_minus:     db "-",0
str_x2:        db "X2",0
; Umlaute als GEOS-Zeichensatz-Bytes: ue=9Fh, ae=8Ah, oe=9Ah
str_title:     db "Squad Br",0x9f,"cke",0
str_help1:     db "A/D oder Maus steuern",0
str_help2:     db "Tore und F",0x8a,"sser nutzen",0
str_start:     db "Leertaste: Start",0
str_pause:     db "Pause",0
str_weiter_p:  db "Leertaste: weiter",0
str_neustart_r: db "R: Neustart",0
str_win:       db "Level geschafft!",0
str_weiter:    db "Leertaste: n",0x8a,"chstes Level",0
str_gameover:  db "Spiel vorbei",0
str_neustart:  db "Leertaste: Neustart",0
G1_FINISH
