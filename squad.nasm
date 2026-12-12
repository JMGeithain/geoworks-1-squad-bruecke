; SPDX-License-Identifier: MIT
; Squad Bruecke - Squad-Runner fuer GeoWorks Ensemble 1.2 (pcgeos-1-sdk-v2)
; Spielprinzip wie TopWar (automatisch laufende Soldatengruppe auf einer
; Bruecke, Auto-Feuer, Tore, Faesser), aber komplett eigene 2D-Grafik und
; eigener Code - keine Original-Assets.
;
; Zielprofil des SDK: Ensemble 1.2, Kernel 622.3, UI 693.0, CPU 8086.
; Nur im SDK dokumentierte Kernel-Ordinale per KCALL:
;   149 GeodeGetProcessHandle, 169 ObjMessage, 184 TimerSleep,
;   211/212 GrCreateState/GrDestroyState, 316 GrDrawRect,
;   324 GrDrawEllipse, 336 GrFillRect, 346 GrSetLineColor,
;   355 GrSetAreaColor, 440 GrGetWinBounds, 446/447 GrBegin/EndUpdate,
;   489 ObjCallSuperNoLock.
; Nicht im SDK belegt, als Annahme markiert (siehe README):
;   - periodische Selbstnachricht MSG_GAME_TICK per ObjMessage an den
;     eigenen Prozess (Handle:0) mit MF_FORCE_QUEUE=4000h (USE_POLL_LOOP)
;   - Tastatur-/Mausnachrichten 007Bh/00C3h mit den Parametern spaeterer
;     PC/GEOS-Versionen (CX=Zeichen bzw. CX/DX=Position)
;   - PC-Lautsprecher-Piepton ueber PIT/Port 61h (USE_SPEAKER_BEEP)
; Alle Annahmen sind einzeln abschaltbar.
;
; DGROUP-Belegung: Prozessklasse bei 40h, 18 Byte Kopf plus 6 Byte je
; Methode (siehe SDK-Builder). Bei 8 Methoden endet die Tabelle bei 82h,
; der Spielzustand liegt daher ab 88h bis 0FFh (120 Byte). Alle
; Spielfiguren stehen in festen Arrays in diesem Bereich.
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
%define ROAD_L 32
%define ROAD_R 224
%define SQUAD_Y 216
%define MAX_SOLDIERS 24
%define GATE_X2 99              ; Torwert-Sentinel: Soldaten verdoppeln

; Zustand im DGROUP ab 88h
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
%define ST_SCROLL   0xa1        ; db Scrollphase fuer Strassenmarkierung
%define ST_MUZZLE   0xa2        ; db Muendungsfeuer-Phase
%define ST_FLASH    0xa3        ; db Trefferblitz-Phase
%define ST_TX       0xa4        ; dw Textcursor x (Bildschirm)
%define ST_TY       0xa6        ; dw Textcursor y (Bildschirm)
%define ST_TCOL     0xa8        ; db Textfarbe
%define ST_TSCALE   0xa9        ; db Textskalierung
%define ST_TMP1     0xaa        ; db Arbeitsbyte
%define ST_TMP2     0xab        ; db Arbeitsbyte
%define ST_TMPW     0xac        ; dw Arbeitswort
%define ST_TMPW2    0xae        ; dw Arbeitswort
; Figuren-Arrays, hp=0 bzw. Sentinel = inaktiv
%define ENEMIES     0xb0        ; 8 Gegner a 3 Byte: x, y, hp
%define BULLETS     0xc8        ; 10 Schuesse a 2 Byte: x, y (x=255 frei)
%define BARRELS     0xdc        ; 3 Faesser a 4 Byte: x, y, hp, Belohnung
%define GATE        0xe8        ; 1 Torpaar: y, links, rechts, aktiv
%define FLOATERS    0xec        ; 3 Schadenszahlen a 4 Byte: x, y, wert, ttl
; 0f8h..0ffh frei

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
 cmp byte [ST_MAGIC],0xa5
 je .ready
 mov byte [ST_MAGIC],0xa5
 mov word [ST_WIN],0
 mov byte [ST_POLL],0
 mov word [ST_W],400
 mov word [ST_H],480
 mov word [ST_RNG],0x2a6d
 call reset_game
.ready:
 mov di,PROCESS_CLASS
 KCALL 489                       ; ObjCallSuperNoLock
 retf

app_close:
 mov byte [ST_POLL],0
 mov word [ST_WIN],0
 xor cx,cx                       ; kein eigener Zustandsblock zu sichern
 retf

meta_attach:
 mov di,PROCESS_CLASS
 KCALL 489
 retf

view_closed:
 mov byte [ST_POLL],0
 mov word [ST_WIN],0
 mov di,PROCESS_CLASS
 KCALL 489
 retf

view_exposed:
 mov [ST_WIN],cx                 ; CX = Fensterhandle
 mov di,cx
 KCALL 211                       ; GrCreateState -> DI
 mov [ST_GSTATE],di
 KCALL 446                       ; GrBeginUpdate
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
game_tick:
 cmp byte [ST_POLL],0
 je .done
 cmp word [ST_WIN],0
 je .done
 cmp byte [ST_STATE],GS_PLAY
 jne .redraw
 call update_game
.redraw:
 call redraw_window
 mov ax,4                        ; ca. 15 Ticks/s bei 60 Ticks/s (Annahme)
 KCALL 184                       ; TimerSleep
 cmp byte [ST_POLL],0
 je .done
 cmp word [ST_WIN],0
 je .done
 call queue_tick
.done:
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

redraw_window:
 cmp word [ST_WIN],0
 je .done
 mov di,[ST_WIN]
 KCALL 211                       ; GrCreateState -> DI
 mov [ST_GSTATE],di
 call draw_all
 mov di,[ST_GSTATE]
 KCALL 212                       ; GrDestroyState
.done:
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
 mov byte [ST_SCROLL],0
 mov byte [ST_FIRE_CD],0
 mov byte [ST_SPAWN_CD],20
 mov byte [ST_BARREL_CD],70
 mov byte [ST_GATE_CD],45
 mov byte [ST_MUZZLE],0
 mov byte [ST_FLASH],0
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
; Annahme spaeterer PC/GEOS-Versionen: CX=Zeichen (CL), DX=Flags
; (DL Bit 7 = Taste losgelassen), BP=Scan/Toggle.
kbd_char:
 test dl,0x80
 jnz .done                       ; Loslassen ignorieren
 mov al,cl
 cmp al,0x1c                     ; Pfeil links (falls so geliefert)
 je .left
 cmp al,0x1d                     ; Pfeil rechts (falls so geliefert)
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
 cmp al,' '
 je .start
 cmp al,13
 je .start
 cmp al,'P'
 je .pause
 cmp al,'R'
 je .restart
 jmp .done
.left:
 cmp byte [ST_STATE],GS_PLAY
 jne .done
 sub byte [ST_SQUAD_X],10
 cmp byte [ST_SQUAD_X],48
 jae .redraw
 mov byte [ST_SQUAD_X],48
 jmp .redraw
.right:
 cmp byte [ST_STATE],GS_PLAY
 jne .done
 add byte [ST_SQUAD_X],10
 cmp byte [ST_SQUAD_X],207
 jbe .redraw
 mov byte [ST_SQUAD_X],207
 jmp .redraw
.start:
 call start_play
 jmp .redraw
.pause:
 cmp byte [ST_STATE],GS_PLAY
 je .pause_on
 cmp byte [ST_STATE],GS_PAUSE
 jne .done
 mov byte [ST_STATE],GS_PLAY
 jmp .redraw
.pause_on:
 mov byte [ST_STATE],GS_PAUSE
 jmp .redraw
.restart:
 call reset_game
 mov byte [ST_STATE],GS_PLAY
.redraw:
 call redraw_window
.done:
 retf

; Annahme: CX=x, DX=y der Auswahl. Klick startet bzw. setzt die Gruppe
; auf die angeklickte x-Position (Maussteuerung links/rechts).
start_select:
 cmp byte [ST_STATE],GS_PLAY
 je .move
 call start_play
 jmp .redraw
.move:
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

beep_hit:
%if USE_SPEAKER_BEEP
 mov ax,2712                     ; ca. 440 Hz
 call speaker_beep
%endif
 ret

beep_good:
%if USE_SPEAKER_BEEP
 mov ax,1356                     ; ca. 880 Hz
 call speaker_beep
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
 mov byte [ENEMIES+bx+1],24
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
 mov byte [BARRELS+bx+1],20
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
 mov byte [GATE],24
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
 mov byte [ST_MUZZLE],2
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

; Ein Spieltick (nur im Zustand GS_PLAY)
update_game:
 add byte [ST_SCROLL],2
 add word [ST_DIST],2
 cmp byte [ST_MUZZLE],0
 je .muzzle_done
 dec byte [ST_MUZZLE]
.muzzle_done:
 cmp byte [ST_FLASH],0
 je .flash_done
 dec byte [ST_FLASH]
.flash_done:
 ; Ziel erreicht?
 call level_target
 cmp [ST_DIST],ax
 jb .not_won
 mov byte [ST_STATE],GS_WIN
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
 cmp byte [BULLETS+bx+1],16
 jae .collide
 mov byte [BULLETS+bx],255       ; oben raus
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
 mov byte [ST_FLASH],3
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
 mov byte [ST_FLASH],3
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
; Alle Zeichenroutinen: DI = GState, DS = DGROUP, BP/SI/DI bleiben erhalten,
; AX/BX/CX/DX duerfen zerstoert werden.
set_color:                        ; AL = Palettenindex (Flaeche)
 push ax
 push bx
 push cx
 push dx
 push si
 push bp
 push di
 xor ah,ah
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
 add sp,14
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
 add sp,14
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
 add sp,14
 pop bp
 ret

; Text an logischer Position setzen: AX=x BX=y (logisch)
text_pos:
 push bx
 call map_x
 mov [ST_TX],ax
 pop ax
 call map_y
 mov [ST_TY],ax
 ret

; Ein Zeichen an ST_TX/ST_TY, Farbe ST_TCOL, Skalierung ST_TSCALE.
text_char:                        ; AL = Zeichen (Grossbuchstaben/Ziffern)
 push bp
 mov bp,sp
 push ax                         ; [bp-2] Zeichen / Glyphenindex
 xor ax,ax
 push ax                     ; [bp-4] Zeile
 xor ax,ax
 push ax                     ; [bp-6] Spalte
 push si
 mov al,[bp-2]
 cmp al,'A'
 jb .not_alpha
 cmp al,'Z'
 ja .not_alpha
 sub al,'A'
 jmp .index
.not_alpha:
 cmp al,'0'
 jb .punct
 cmp al,'9'
 ja .punct
 sub al,'0'
 add al,26
 jmp .index
.punct:
 cmp al,':'
 je .i37
 cmp al,'.'
 je .i38
 cmp al,'-'
 je .i39
 cmp al,'/'
 je .i40
 cmp al,'+'
 je .i41
 cmp al,'!'
 je .i42
 cmp al,'('
 je .i43
 cmp al,')'
 je .i44
 cmp al,'<'
 je .i45
 cmp al,'>'
 je .i46
 cmp al,'='
 je .i47
 mov al,36                       ; Leerzeichen / unbekannt
 jmp .index
.i37: mov al,37
 jmp .index
.i38: mov al,38
 jmp .index
.i39: mov al,39
 jmp .index
.i40: mov al,40
 jmp .index
.i41: mov al,41
 jmp .index
.i42: mov al,42
 jmp .index
.i43: mov al,43
 jmp .index
.i44: mov al,44
 jmp .index
.i45: mov al,45
 jmp .index
.i46: mov al,46
 jmp .index
.i47: mov al,47
.index:
 mov [bp-2],al
 mov al,[ST_TCOL]
 call set_color
.row:
 mov word [bp-6],0
.column:
 xor ah,ah
 mov al,[bp-2]
 mov si,ax
 shl si,1
 shl si,1
 shl si,1
 sub si,ax                       ; Index*7
 add si,[bp-4]
 mov al,[cs:glyphs+si]
 mov cx,[bp-6]
 mov ah,16
 shr ah,cl
 test al,ah
 jz .skip
 xor ah,ah
 mov al,[ST_TSCALE]
 mul word [bp-6]
 add ax,[ST_TX]
 push ax
 xor ah,ah
 mov al,[ST_TSCALE]
 mul word [bp-4]
 mov bx,ax
 add bx,[ST_TY]
 pop ax
 xor ch,ch
 mov cl,[ST_TSCALE]
 xor dh,dh
 mov dl,[ST_TSCALE]
 call fill_rect
.skip:
 inc word [bp-6]
 cmp word [bp-6],5
 jb .column
 inc word [bp-4]
 cmp word [bp-4],7
 jb .row
 xor ah,ah
 mov al,[ST_TSCALE]
 mov cx,6
 mul cx
 add [ST_TX],ax
 pop si
 add sp,6
 pop bp
 ret

text_str:                         ; SI = ASCIIZ-Text im Codesegment
 push si
.loop:
 mov al,[cs:si]
 test al,al
 jz .done
 inc si
 push si
 call text_char
 pop si
 jmp .loop
.done:
 pop si
 ret

; Zahl ohne fuehrende Nullen: AX = 0..9999
text_num:
 push bp
 mov bp,sp
 push ax                     ; [bp-2] Rest
 xor ax,ax
 push ax                     ; [bp-4] schon Ziffer gedruckt
 mov bx,1000
 call .digit
 mov bx,100
 call .digit
 mov bx,10
 call .digit
 mov ax,[bp-2]
 add al,'0'
 call text_char
 add sp,4
 pop bp
 ret
.digit:                           ; BX = Stelle
 mov ax,[bp-2]
 xor dx,dx
 div bx                          ; AX = Ziffer, DX = Rest
 mov [bp-2],dx
 cmp ax,0
 jne .print
 cmp word [bp-4],0
 je .skip                        ; fuehrende Null auslassen
.print:
 mov word [bp-4],1
 add al,'0'
 call text_char
.skip:
 ret

; Vorzeichenbehaftetes Byte: AL = -128..127, GATE_X2 zeigt X2
text_signed:
 cmp al,GATE_X2
 je .x2
 cmp al,0
 jge .plus
 push ax
 mov al,'-'
 call text_char
 pop ax
 neg al
 xor ah,ah
 call text_num
 ret
.plus:
 push ax
 mov al,'+'
 call text_char
 pop ax
 xor ah,ah
 call text_num
 ret
.x2:
 mov si,str_x2
 call text_str
 ret

; -------------------------------------------------------------------- Sprites
; Soldat: AX=Mitte x, BX=oben y (logisch), ST_TMP1=Helmfarbe,
; ST_TMP2=Beinfarbe. Eigene einfache 2D-Zeichnung.
draw_soldier:
 push bp
 mov bp,sp
 push ax                         ; [bp-2] Mitte x
 push bx                         ; [bp-4] oben y
 ; Schatten
 mov al,COL_DGRAY
 call set_color
 mov ax,[bp-2]
 sub ax,6
 mov bx,[bp-4]
 add bx,15
 mov cx,13
 mov dx,3
 call fill_lrect
 ; Beine
 mov al,[ST_TMP2]
 call set_color
 mov ax,[bp-2]
 sub ax,4
 mov bx,[bp-4]
 add bx,12
 mov cx,3
 mov dx,5
 call fill_lrect
 mov ax,[bp-2]
 add ax,1
 mov bx,[bp-4]
 add bx,12
 mov cx,3
 mov dx,5
 call fill_lrect
 ; Koerper
 mov al,COL_WHITE
 call set_color
 mov ax,[bp-2]
 sub ax,5
 mov bx,[bp-4]
 add bx,6
 mov cx,10
 mov dx,7
 call fill_lrect
 ; Gewehr
 mov al,COL_BLACK
 call set_color
 mov ax,[bp-2]
 add ax,5
 mov bx,[bp-4]
 add bx,2
 mov cx,2
 mov dx,8
 call fill_lrect
 ; Helm (Ellipse plus Fuellung)
 mov al,[ST_TMP1]
 call set_color
 mov ax,[bp-2]
 sub ax,5
 mov bx,[bp-4]
 mov cx,10
 mov dx,6
 call fill_lrect
 mov al,[ST_TMP1]
 call set_line_color
 mov ax,[bp-2]
 sub ax,6
 mov bx,[bp-4]
 dec bx
 mov cx,12
 mov dx,8
 call ellipse_lrect
 add sp,4
 pop bp
 ret

; Fass: AX=Mitte x, BX=oben y, ST_TMP1=Trefferpunkte, ST_TMP2=Belohnung
draw_barrel:
 push bp
 mov bp,sp
 push ax
 push bx
 mov al,COL_BROWN
 call set_color
 mov ax,[bp-2]
 sub ax,12
 mov bx,[bp-4]
 mov cx,24
 mov dx,17
 call fill_lrect
 mov al,COL_DGRAY
 call set_color
 mov ax,[bp-2]
 sub ax,7
 mov bx,[bp-4]
 mov cx,2
 mov dx,17
 call fill_lrect
 mov ax,[bp-2]
 add ax,5
 mov bx,[bp-4]
 mov cx,2
 mov dx,17
 call fill_lrect
 mov al,COL_BLACK
 call set_line_color
 mov ax,[bp-2]
 sub ax,12
 mov bx,[bp-4]
 mov cx,24
 mov dx,17
 call frame_lrect
 ; Belohnungssymbol ueber dem Fass
 cmp byte [ST_TMP2],1
 je .weapon_icon
 ; zwei blaue Koepfe = Soldaten
 mov al,COL_LBLUE
 call set_color
 mov ax,[bp-2]
 sub ax,7
 mov bx,[bp-4]
 sub bx,7
 mov cx,6
 mov dx,6
 call fill_lrect
 mov ax,[bp-2]
 add ax,1
 mov bx,[bp-4]
 sub bx,7
 mov cx,6
 mov dx,6
 call fill_lrect
 jmp .number
.weapon_icon:
 mov al,COL_LBLUE
 call set_color
 mov ax,[bp-2]
 sub ax,9
 mov bx,[bp-4]
 sub bx,6
 mov cx,16
 mov dx,3
 call fill_lrect
 mov ax,[bp-2]
 add ax,2
 mov bx,[bp-4]
 sub bx,3
 mov cx,3
 mov dx,3
 call fill_lrect
.number:
 mov ax,[bp-2]
 sub ax,3
 cmp byte [ST_TMP1],10
 jb .num_pos
 sub ax,3
.num_pos:
 mov bx,[bp-4]
 add bx,5
 call text_pos
 mov byte [ST_TCOL],COL_WHITE
 xor ah,ah
 mov al,[ST_TMP1]
 call text_num
 add sp,4
 pop bp
 ret

; Torhaelfte: AX=links, BX=oben, CX=Breite, ST_TMP1=Wert
draw_gate_half:
 push bp
 mov bp,sp
 push ax                         ; [bp-2] links
 push bx                         ; [bp-4] oben
 push cx                         ; [bp-6] Breite
 mov al,COL_LBLUE
 cmp byte [ST_TMP1],0
 jge .color
 mov al,COL_LRED
.color:
 call set_color
 mov ax,[bp-2]
 mov bx,[bp-4]
 mov cx,[bp-6]
 mov dx,18
 call fill_lrect
 mov al,COL_WHITE
 call set_line_color
 mov ax,[bp-2]
 mov bx,[bp-4]
 mov cx,[bp-6]
 mov dx,18
 call frame_lrect
 ; Pfosten
 mov al,COL_BLUE
 cmp byte [ST_TMP1],0
 jge .post_color
 mov al,COL_RED
.post_color:
 call set_color
 mov ax,[bp-2]
 mov bx,[bp-4]
 sub bx,3
 mov cx,3
 mov dx,24
 call fill_lrect
 mov ax,[bp-2]
 add ax,[bp-6]
 sub ax,3
 mov bx,[bp-4]
 sub bx,3
 mov cx,3
 mov dx,24
 call fill_lrect
 ; Wert mittig
 mov ax,[bp-6]
 shr ax,1
 add ax,[bp-2]
 sub ax,7
 mov bx,[bp-4]
 add bx,5
 call text_pos
 mov byte [ST_TCOL],COL_WHITE
 mov al,[ST_TMP1]
 call text_signed
 add sp,6
 pop bp
 ret

; ------------------------------------------------------------------ Gesamtbild
; Layout skaliert mit der Fenstergröße: logische Koordinaten 0..255 werden
; auf Breite/Hoehe abgebildet. Kleines Fenster = kompakt, maximiert = groß.
; Echtes Vollbild ohne Rahmen gibt der SDK-Adapter nicht her; maximiertes
; Fenster ist der Vollbild-Modus (siehe README).
draw_all:
 push bp
 mov bp,sp
 xor ax,ax
 push ax                     ; [bp-2] Zaehler
 xor ax,ax
 push ax                     ; [bp-4] y-Laufvariable
 mov di,[ST_GSTATE]
 KCALL 440                       ; GrGetWinBounds -> AX,BX,CX,DX
 sub cx,ax
 sub dx,bx
 cmp cx,200
 jb .fallback_w
 cmp cx,2048
 ja .fallback_w
 mov [ST_W],cx
 jmp .width_ok
.fallback_w:
 mov word [ST_W],480
.width_ok:
 cmp dx,240
 jb .fallback_h
 cmp dx,2048
 ja .fallback_h
 mov [ST_H],dx
 jmp .height_ok
.fallback_h:
 mov word [ST_H],560
.height_ok:
 mov ax,[ST_W]
 mov cx,300
 xor dx,dx
 div cx
 cmp ax,1
 jae .scale_lo
 mov ax,1
.scale_lo:
 cmp ax,3
 jbe .scale_hi
 mov ax,3
.scale_hi:
 mov [ST_TSCALE],al
 ; Wasser
 mov al,COL_BLUE
 call set_color
 xor ax,ax
 xor bx,bx
 mov cx,256
 mov dx,256
 call fill_lrect
 ; Wasser-Glitzer links und rechts, scrollt mit
 mov al,COL_CYAN
 call set_color
 mov word [bp-2],0
.glitter:
 mov ax,[bp-2]
 mov bx,37
 mul bx
 xor dx,dx
 mov bx,24
 div bx                          ; DX = 0..23
 push dx
 mov ax,[bp-2]
 mov bx,53
 mul bx
 xor bh,bh
 mov bl,[ST_SCROLL]
 shl bx,1
 add ax,bx
 xor dx,dx
 mov bx,256
 div bx                          ; DX = y
 mov bx,dx
 pop ax
 add ax,3
 push bx
 mov cx,7
 mov dx,2
 call fill_lrect
 pop bx
 mov ax,246
 push bx
 mov cx,7
 mov dx,2
 call fill_lrect
 pop bx
 inc word [bp-2]
 cmp word [bp-2],8
 jb .glitter
 ; Strasse
 mov al,COL_GRAY
 call set_color
 mov ax,ROAD_L
 xor bx,bx
 mov cx,ROAD_R-ROAD_L
 mov dx,256
 call fill_lrect
 ; Gehwege / Brueckenraender
 mov al,COL_DGRAY
 call set_color
 mov ax,ROAD_L-4
 xor bx,bx
 mov cx,4
 mov dx,256
 call fill_lrect
 mov ax,ROAD_R
 xor bx,bx
 mov cx,4
 mov dx,256
 call fill_lrect
 ; Gelaender rot mit Pfosten
 mov al,COL_RED
 call set_color
 mov ax,ROAD_L-7
 xor bx,bx
 mov cx,2
 mov dx,256
 call fill_lrect
 mov ax,ROAD_R+5
 xor bx,bx
 mov cx,2
 mov dx,256
 call fill_lrect
 mov al,COL_LRED
 call set_color
 xor ah,ah
 mov al,[ST_SCROLL]
 and al,31
 neg al
 cbw
 mov [bp-4],ax                   ; erste Pfosten-y (kann negativ sein)
.post_loop:
 cmp word [bp-4],256
 jae .posts_done
 cmp word [bp-4],0
 jl .post_next
 mov ax,ROAD_L-9
 mov bx,[bp-4]
 mov cx,6
 mov dx,4
 call fill_lrect
 mov ax,ROAD_R+3
 mov bx,[bp-4]
 mov cx,6
 mov dx,4
 call fill_lrect
.post_next:
 add word [bp-4],32
 jmp .post_loop
.posts_done:
 ; Mittelstreifen, scrollt
 mov al,COL_WHITE
 call set_color
 xor ah,ah
 mov al,[ST_SCROLL]
 xor dx,dx
 mov bx,48
 div bx                          ; DX = Scrollphase 0..47
 mov ax,dx
 sub ax,48
 mov [bp-4],ax
.dash_loop:
 cmp word [bp-4],256
 jae .dashes_done
 cmp word [bp-4],-24
 jl .dash_next
 mov ax,126
 mov bx,[bp-4]
 cmp bx,0
 jge .dash_y
 xor bx,bx
.dash_y:
 mov cx,4
 mov dx,24
 call fill_lrect
.dash_next:
 add word [bp-4],48
 jmp .dash_loop
.dashes_done:
 call draw_gate
 call draw_barrels
 call draw_enemies
 call draw_bullets
 call draw_squad
 call draw_floaters
 call draw_hud
 cmp byte [ST_FLASH],0
 je .no_flash
 mov al,COL_LRED
 call set_line_color
 xor ax,ax
 xor bx,bx
 mov cx,255
 mov dx,255
 call frame_lrect
.no_flash:
 cmp byte [ST_STATE],GS_PLAY
 je .done
 call draw_overlay
.done:
 add sp,4
 pop bp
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
 mov al,COL_YELLOW
 call set_color
 xor ah,ah
 mov al,[si]
 dec ax
 xor bh,bh
 mov bl,[si+1]
 mov cx,2
 mov dx,6
 push si
 call fill_lrect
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
 jae .done
 cmp ax,12
 jae .done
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
 call draw_soldier
 inc word [bp-2]
 jmp .loop
.done:
 ; Muendungsfeuer
 cmp byte [ST_MUZZLE],0
 je .count
 mov al,COL_YELLOW
 call set_color
 xor ah,ah
 mov al,[ST_SQUAD_X]
 sub ax,2
 mov bx,SQUAD_Y-16
 mov cx,4
 mov dx,7
 call fill_lrect
.count:
 ; Soldatenzahl ueber der Gruppe
 xor ah,ah
 mov al,[ST_SQUAD_X]
 sub ax,4
 mov bx,SQUAD_Y-26
 call text_pos
 mov byte [ST_TCOL],COL_WHITE
 xor ah,ah
 mov al,[ST_SOLDIERS]
 call text_num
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
 xor ah,ah
 mov al,[si]
 sub ax,7
 xor bh,bh
 mov bl,[si+1]
 push si
 call text_pos
 pop si
 mov byte [ST_TCOL],COL_WHITE
 cmp byte [si+2],0
 jge .color
 mov byte [ST_TCOL],COL_LRED
.color:
 mov al,[si+2]
 push si
 call text_signed
 pop si
.next:
 add si,4
 jmp .loop
.done:
 pop si
 ret

draw_hud:
 ; Schwarzer Balken oben
 mov al,COL_BLACK
 call set_color
 xor ax,ax
 xor bx,bx
 mov cx,256
 mov dx,24
 call fill_lrect
 mov byte [ST_TCOL],COL_WHITE
 mov ax,4
 mov bx,3
 call text_pos
 mov si,str_level
 call text_str
 xor ah,ah
 mov al,[ST_LEVEL]
 call text_num
 mov ax,58
 mov bx,3
 call text_pos
 mov si,str_punkte
 call text_str
 mov ax,[ST_SCORE]
 call text_num
 mov ax,140
 mov bx,3
 call text_pos
 mov si,str_soldaten
 call text_str
 xor ah,ah
 mov al,[ST_SOLDIERS]
 call text_num
 ; Waffenname rechts, kleinere Zeile darunter im Balken
 mov ax,196
 mov bx,13
 call text_pos
 mov byte [ST_TCOL],COL_YELLOW
 xor bh,bh
 mov bl,[ST_WEAPON]
 shl bx,1
 mov si,[cs:weapon_names+bx]
 call text_str
 ; Fortschrittsbalken
 mov al,COL_DGRAY
 call set_color
 xor ax,ax
 mov bx,24
 mov cx,256
 mov dx,3
 call fill_lrect
 call level_target               ; AX = Ziel
 mov bx,ax
 mov ax,[ST_DIST]
 mov cx,256
 mul cx                          ; DX:AX = Strecke*256
 div bx                          ; AX = Fortschritt 0..256
 cmp ax,256
 jbe .progress
 mov ax,256
.progress:
 mov cx,ax
 mov al,COL_LGREEN
 call set_color
 xor ax,ax
 mov bx,24
 mov dx,3
 call fill_lrect
 ret

draw_overlay:
 push bp
 mov bp,sp
 xor ax,ax
 push ax                     ; [bp-2] gespeicherte Skalierung
 mov al,[ST_TSCALE]
 mov [bp-2],al
 mov al,COL_BLACK
 call set_color
 mov ax,38
 mov bx,82
 mov cx,180
 mov dx,92
 call fill_lrect
 mov al,COL_WHITE
 call set_line_color
 mov ax,38
 mov bx,82
 mov cx,180
 mov dx,92
 call frame_lrect
 mov byte [ST_TCOL],COL_WHITE
 cmp byte [ST_STATE],GS_TITLE
 je .title
 cmp byte [ST_STATE],GS_PAUSE
 je .pause
 cmp byte [ST_STATE],GS_WIN
 je .win
 ; Game Over
 mov ax,86
 mov bx,96
 call text_pos
 mov si,str_gameover
 call text_str
 mov ax,82
 mov bx,116
 call text_pos
 mov si,str_punkte
 call text_str
 mov ax,[ST_SCORE]
 call text_num
 mov ax,64
 mov bx,140
 call text_pos
 mov si,str_neustart
 call text_str
 jmp .done
.title:
 mov ax,70
 mov bx,94
 call text_pos
 mov si,str_title
 call text_str
 mov ax,66
 mov bx,116
 call text_pos
 mov si,str_help1
 call text_str
 mov ax,66
 mov bx,132
 call text_pos
 mov si,str_help2
 call text_str
 mov ax,70
 mov bx,152
 call text_pos
 mov si,str_start
 call text_str
 jmp .done
.pause:
 mov ax,104
 mov bx,104
 call text_pos
 mov si,str_pause
 call text_str
 mov ax,88
 mov bx,132
 call text_pos
 mov si,str_weiter_p
 call text_str
 jmp .done
.win:
 mov ax,58
 mov bx,96
 call text_pos
 mov si,str_win
 call text_str
 mov ax,82
 mov bx,116
 call text_pos
 mov si,str_punkte
 call text_str
 mov ax,[ST_SCORE]
 call text_num
 mov ax,58
 mov bx,140
 call text_pos
 mov si,str_weiter
 call text_str
.done:
 mov ax,[bp-2]
 mov [ST_TSCALE],al
 add sp,2
 pop bp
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
weapon_names:
 dw str_w_pistole, str_w_gewehr, str_w_mg, str_w_minigun
str_w_pistole: db "PISTOLE",0
str_w_gewehr:  db "GEWEHR",0
str_w_mg:      db "MG",0
str_w_minigun: db "MINIGUN",0
str_level:     db "LEVEL ",0
str_punkte:    db "PUNKTE ",0
str_soldaten:  db "SOLDATEN ",0
str_x2:        db "X2",0
str_title:     db "SQUAD BRUECKE",0
str_help1:     db "A/D ODER MAUS",0
str_help2:     db "TORE + FAESSER",0
str_start:     db "LEERTASTE START",0
str_pause:     db "PAUSE",0
str_weiter_p:  db "P WEITER",0
str_win:       db "LEVEL GESCHAFFT!",0
str_weiter:    db "LEERTASTE WEITER",0
str_gameover:  db "GAME OVER",0
str_neustart:  db "LEERTASTE NEUSTART",0

; Eigene 5x7-Zeichen (erzeugt mit tools/gen_font.py, hier eingebettet,
; damit der Build keine zusaetzlichen Include-Pfade braucht)
; Erzeugt von tools/gen_font.py - eigene 5x7-Zeichen, nicht von Hand aendern.
; Reihenfolge: A-Z 0-9 Leerzeichen : . - / + ! ( ) < > =
glyphs:
 db 14,17,17,31,17,17,17 ; A
 db 30,17,17,30,17,17,30 ; B
 db 14,17,16,16,16,17,14 ; C
 db 28,18,17,17,17,18,28 ; D
 db 31,16,16,30,16,16,31 ; E
 db 31,16,16,30,16,16,16 ; F
 db 14,17,16,23,17,17,15 ; G
 db 17,17,17,31,17,17,17 ; H
 db 14,4,4,4,4,4,14 ; I
 db 7,2,2,2,2,18,12 ; J
 db 17,18,20,24,20,18,17 ; K
 db 16,16,16,16,16,16,31 ; L
 db 17,27,21,21,17,17,17 ; M
 db 17,25,21,19,17,17,17 ; N
 db 14,17,17,17,17,17,14 ; O
 db 30,17,17,30,16,16,16 ; P
 db 14,17,17,17,21,18,13 ; Q
 db 30,17,17,30,20,18,17 ; R
 db 15,16,16,14,1,1,30 ; S
 db 31,4,4,4,4,4,4 ; T
 db 17,17,17,17,17,17,14 ; U
 db 17,17,17,17,17,10,4 ; V
 db 17,17,17,21,21,21,10 ; W
 db 17,10,4,4,4,10,17 ; X
 db 17,10,4,4,4,4,4 ; Y
 db 31,1,2,4,8,16,31 ; Z
 db 14,17,19,21,25,17,14 ; 0
 db 4,12,4,4,4,4,14 ; 1
 db 14,17,1,6,8,16,31 ; 2
 db 31,2,4,2,1,17,14 ; 3
 db 2,6,10,18,31,2,2 ; 4
 db 31,16,30,1,1,17,14 ; 5
 db 6,8,16,30,17,17,14 ; 6
 db 31,1,2,4,8,8,8 ; 7
 db 14,17,17,14,17,17,14 ; 8
 db 14,17,17,15,1,2,12 ; 9
 db 0,0,0,0,0,0,0 ; space
 db 0,4,4,0,4,4,0 ; :
 db 0,0,0,0,0,6,6 ; .
 db 0,0,0,14,0,0,0 ; -
 db 1,2,2,4,8,8,16 ; /
 db 0,4,4,14,4,4,0 ; +
 db 4,4,4,4,4,0,4 ; !
 db 2,4,8,8,8,4,2 ; (
 db 8,4,2,2,2,4,8 ; )
 db 2,4,8,16,8,4,2 ; <
 db 8,4,2,1,2,4,8 ; >
 db 0,0,31,0,31,0,0 ; =
G1_FINISH
