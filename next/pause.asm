; The pause (page PG_HUD, after guardian2.asm): ENTER or BREAK (pausefx.asm pause_key)
; stops the game and shows a PAUSED panel with the last messages of the bar, newest first (engine.asm msg_hist keeps
; them: the bar shows a long one once, scrolling, and it is easy to miss). The original's pause (SPACE)
; just stops; this one is new.
;
; Everything is on the HUD's tilemap, in the game's 8x8 bar font (G_FONT): its tiles are made again over the HUD's
; (hud_init draws the HUD back), the map holds only the panel, and the tilemap shows its second palette (the panel's
; colours; the copper changes the first one's on the bar's lines). Layer 2 and the sprites are not touched, so the
; frozen playfield shows round the panel and comes back exactly as it was. The music plays on; sound effects stop.
; Any key or a fire button plays on.

PZ_L        equ 3                       ; the panel: columns PZ_L .. PZ_L + PZ_W + 1, rows PZ_R0 .. PZ_R1 (inside
PZ_W        equ 32                      ; the 60 Hz picture too, where the map sits 16 lines lower; columns 0-2 and
                                        ; 37-39 are snake.asm's)
PZ_TW       equ PZ_W - 2                ; the text's width (a column's margin each side)
PZ_R0       equ 3
PZ_R1       equ 26
PZ_T0       equ PZ_R0 + 4               ; the messages' rows
PZ_T1       equ PZ_R1 - 3
T_PZFONT    equ 1                       ; tiles: a space (the panel's background)
T_PZFRAME   equ 2                       ; the frame (3 x 3: corners, edges, middle)
T_PZFREE    equ 11                      ; then one a character for the coloured lines, then the messages' (pz_gt)
T_PZEND     equ 150                     ; (snake.asm's from here)
PZ_YMAX     equ (PZ_T1 - PZ_T0 + 1) * 8 - 7     ; the last top a message line can have (pixels in the messages' rows)
PZ_CA       equ $c500                   ; per character (32-127) its message tile, 0 none yet: whole, top half four
PZ_CT       equ $c560                   ; lines down, bottom half (page 11 in MMU6: between the map and snake.asm's
PZ_CB       equ $c940                   ; ring and tables)
PZ_TEXT     equ 3                       ; colours (the second tilemap palette, pz_pal): 0 background, 1 transparent
PZ_TITLE    equ 4
PZ_DIM      equ 5

pause:
        call sfx_quiet
        call sky_stop                   ; (palette writes: the copper off)
        ld a,1
        ld (pz_on),a
        ld hl,0                         ; (the bar's lines unscrolled: the panel may cross them at 60 Hz)
        ld (bar_sx),hl
        nextreg $43,%01110000           ; the tilemap's second palette
        nextreg $40,0
        ld hl,pz_pal
        ld b,12
.pal:   ld a,(hl)
        inc hl
        nextreg $44,a
        djnz .pal
        nextreg $56,TM_PAGE
        nextreg $57,HUD_GFX
        ld hl,TM_MAP                    ; the map empty but for the panel
        ld de,TM_MAP + 1
        ld bc,40 * 32 - 1
        ld (hl),0
        ldir
        ld de,TM_TILES + T_PZFONT * 32  ; the space
        ld a,' '
        ld c,PZ_TEXT
        call pz_glyph
        call pz_frames                  ; (DE -> tile T_PZFRAME)
        ld hl,PZ_CA                     ; no message tiles yet
        ld de,PZ_CA + 1
        ld bc,2 * 96 - 1
        ld (hl),0
        ldir
        ld hl,PZ_CB
        ld de,PZ_CB + 1
        ld bc,96 - 1
        ld (hl),0
        ldir
        ld a,T_PZFREE
        ld (pz_next),a
        call pz_box
        ld ix,s_pz_title
        ld a,PZ_R0 + 2
        ld c,PZ_TITLE
        call pz_cstr
        ld ix,s_pz_foot
        ld a,PZ_R1 - 1
        ld c,PZ_DIM
        call pz_cstr
        xor a
        ld (pz_y),a
        ld a,(hist_cnt)
        or a
        jr nz,.msgs
        ld ix,s_pz_none
        ld a,PZ_T0
        ld c,PZ_DIM
        call pz_cstr
        jr .shown
.msgs:  ld b,a                          ; newest first, each whole, while they fit
        nextreg $57,HIST_PAGE
        ld a,(hist_top)
        ld (pz_k),a
.m:     push bc
        ld a,(pz_k)
        add a,HIST_BASE
        ld ixh,a
        ld ixl,0
        xor a
        ld (pz_draw),a
        push ix
        call pz_text                    ; C = its lines
        pop ix
        ld a,(pz_y)
        or a
        jr z,.dr                        ; (the newest always)
        ld b,a                          ; its last line's top: y + 12 (lines - 1)
        ld a,c
        dec a
        add a,a
        add a,a
        ld c,a
        add a,a
        add a,c
        add a,b
        cp PZ_YMAX + 1
        jr nc,.full
.dr:    ld a,1
        ld (pz_draw),a
        call pz_text
        ld hl,pz_y                      ; the next one 16 lines below its last line
        ld a,(hl)
        add a,4
        ld (hl),a
        ld a,(pz_k)
        dec a
        and HIST_N - 1
        ld (pz_k),a
        pop bc
        djnz .m
        jr .shown
.full:  pop bc
.shown: nextreg $6b,%10110001           ; the tilemap on, its second palette
        nextreg $15,%00010011           ; U S L: the panel over the sprites
        call pz_frame                   ; the copper's list again (no layer order changes while paused)
        call sky_pass
        call sky_apply
        ld a,(nr05)                     ; then round it: at 50 Hz the word snake (snake.asm), at 60 the copper
        and 4                           ; bars (pzfx.asm)
        jr nz,.bars
        call x_snk_on
        ld a,1
        ld (pz_snk),a
        jr .fx
.bars:  call x_pzfx_on
.fx:
        call pz_joy
        ld (pz_jprev),a
.rel:   call pz_frame                   ; the keys let go first
        call pz_keys
        jr nz,.rel
.wt:    call pz_frame                   ; then any key, or a new press of a joystick button
        call pz_keys
        jr nz,.go
        call pz_joy
        ld hl,pz_jprev
        ld b,(hl)
        ld (hl),a
        ld c,a
        ld a,b
        cpl
        and c
        jr z,.wt
.go:    ld a,(pz_snk)
        or a
        jr z,.boff
        xor a
        ld (pz_snk),a
        call x_snk_off
        jr .off
.boff:  call x_pzfx_off
.off:
        call sky_stop
        xor a
        ld (pz_on),a
        inc a                           ; (a key or START that ended the pause is no press of H / START: viewer.asm)
        ld (pprev),a
        call hud_init                   ; the HUD back now (the message bar, if one was up, on the next pass)
        call hud_parts
        nextreg $15,%00010011
        call sky_pass
        call pz_frame
        jp sky_apply

; NZ while a key is down
pz_keys:
        xor a
        in a,($fe)
        cpl
        and $1f
        ret

; A = the joysticks' buttons (fire, and a Mega Drive pad's C, A, START)
pz_joy:
        in a,($1f)
        call .b
        ld c,a
        in a,($37)
        call .b
        or c
        ret
.b:     cp $ff
        jr nz,.k
        xor a
        ret
.k:     and $f0
        ret

; the next frame, the music kept going
pz_frame:
.h:     ei
        halt
        ld a,(frame_flag)
        or a
        jr z,.h
        xor a
        ld (frame_flag),a
        ld a,(pzx_live)                 ; the bars first, while the raster is in the frame's blank lines
        or a
        call nz,x_pzfx_frame
        call music_frame
        ld a,(pz_snk)                   ; the snake after the music (it waits for the picture's lines)
        or a
        ret z
        jp x_snk_frame

; A = a character, C = its colour, DE -> a tile: the glyph (G_FONT, MMU7) in that colour on colour 0. DE advanced
pz_glyph:
        cp 128
        jr c,.ok
        ld a,32
.ok:    ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        push de
        ld de,G_FONT
        add hl,de
        pop de
        ld b,8
.r:     push bc
        ld a,(hl)
        inc hl
        push hl
        ld l,a
        ld b,4
.p:     xor a                           ; 2 pixels a byte, the left one in the high nibble
        sla l
        jr nc,.a
        ld a,c
.a:     add a,a
        add a,a
        add a,a
        add a,a
        sla l
        jr nc,.b
        or c
.b:     ld (de),a
        inc de
        djnz .p
        pop hl
        pop bc
        djnz .r
        ret

; DE -> tile T_PZFRAME: the 9 frame tiles. A pixel's colour from the smaller of its row's and column's class
; (pz_cls: 0 outside, 1 the line, 2 inside)
pz_frames:
        ld hl,pz_cls                    ; rows: top, middle, bottom
        ld b,3
.v:     push bc
        ld ix,pz_cls                    ; columns: left, middle, right
        ld b,3
.h:     push bc
        push hl
        ld c,8
.r:     push ix
        ld b,4
.p:     ld a,(ix + 0)
        call .col
        add a,a
        add a,a
        add a,a
        add a,a
        ld (de),a
        ld a,(ix + 1)
        call .col
        ex de,hl
        or (hl)
        ld (hl),a
        ex de,hl
        inc de
        inc ix
        inc ix
        djnz .p
        pop ix
        inc hl
        dec c
        jr nz,.r
        pop hl
        ld bc,8
        add ix,bc
        pop bc
        djnz .h
        ld bc,8
        add hl,bc
        pop bc
        djnz .v
        ret
.col:   cp (hl)
        jr c,.m
        ld a,(hl)
.m:     push hl
        ld hl,pz_ccol
        add hl,a
        ld a,(hl)
        pop hl
        ret

; the frame on the map
pz_box:
        ld a,PZ_R0
        call hud_rowaddr
        ld de,PZ_L
        add hl,de
        ld a,T_PZFRAME
        call .line
        ld b,PZ_R1 - PZ_R0 - 1
.m:     push bc
        ld a,T_PZFRAME + 3
        call .line
        pop bc
        djnz .m
        ld a,T_PZFRAME + 6
.line:  ld (hl),a                       ; HL -> a row's first cell: A, then A + 1 PZ_W times, then A + 2; HL -> the
        inc hl                          ; next row's
        inc a
        ld b,PZ_W
.c:     ld (hl),a
        inc hl
        djnz .c
        inc a
        ld (hl),a
        ld de,40 - PZ_W - 1
        add hl,de
        ret

; IX -> a text, A = row, C = colour: centred, each character a new tile of that colour (from pz_next)
pz_cstr:
        push ix
        pop hl
        ld b,0
.len:   inc (hl)
        dec (hl)
        jr z,.got
        inc hl
        inc b
        jr .len
.got:   call hud_rowaddr
        ld a,40
        sub b
        srl a
        add hl,a
.ch:    ld a,(ix + 0)
        inc ix
        or a
        ret z
        cp ' '
        jr nz,.new
        ld (hl),T_PZFONT
        inc hl
        jr .ch
.new:   push hl
        push bc
        push af
        ld a,(pz_next)
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        ld de,TM_TILES
        add hl,de
        ex de,hl
        pop af
        call pz_glyph
        pop bc
        pop hl
        ld a,(pz_next)
        ld (hl),a
        inc hl
        inc a
        ld (pz_next),a
        jr .ch

; IX -> a text: C = its lines (at most PZ_TW characters, broken at spaces), drawn when pz_draw is set, a line every
; 12 pixels from pz_y (pixels below row PZ_T0; pz_y advanced, lines past PZ_YMAX left out): a line on a row's top
; in whole glyph tiles, one 4 lines down in top halves on that row and bottom halves on the next (pz_gt)
pz_text:
        ld c,0
.line:  ld a,(ix + 0)                   ; (spaces and control codes at a line's start left out)
        or a
        ret z
        cp ' ' + 1
        jr nc,.ns
        inc ix
        jr .line
.ns:
        push ix
        pop hl
        ld b,PZ_TW
        ld de,0                         ; E = the line's length, D = its length to the last space (0: none)
.sc:    ld a,(hl)
        or a
        jr z,.cut                       ; the rest fits
        cp ' '
        jr nz,.nsp
        ld d,e
.nsp:   inc hl
        inc e
        djnz .sc
        ld a,(hl)                       ; PZ_TW characters: a break right after them, else at the last space
        or a
        jr z,.cut
        cp ' '
        jr z,.cut
        ld a,d
        or a
        jr z,.cut                       ; (one long word: cut)
        ld e,d
.cut:   inc c
        ld d,0
        ld a,(pz_draw)
        or a
        jr z,.skip
        ld a,(pz_y)
        cp PZ_YMAX + 1
        jr nc,.skip
        push bc
        rrca
        rrca
        rrca
        and $1f
        add a,PZ_T0
        call hud_rowaddr
        ld a,PZ_L + 2
        add hl,a
.put:   ld a,(pz_y)
        and 4
        ld b,0
        jr z,.t
        inc b
.t:     ld a,(ix + 0)
        inc ix
        call pz_gt                      ; the whole glyph, or the top half
        ld (hl),a
        dec b
        jr nz,.nx
        ld a,(ix - 1)
        ld b,2
        call pz_gt                      ; and the bottom half, a row down
        push hl
        ld bc,40
        add hl,bc
        ld (hl),a
        pop hl
.nx:    inc hl
        dec e
        jr nz,.put
        pop bc
        ld hl,pz_y
        ld a,(hl)
        add a,12
        ld (hl),a
        jp .line
.skip:  add ix,de
        jp .line

; A = a character, B = 0 whole, 1 its top 4 rows 4 lines down, 2 its bottom 4 rows -> A = its tile, made the first
; time (in the text colour; the space when there are no tiles left). The message is read through MMU7, so the font
; is mapped there only meanwhile. All registers but A kept
pz_gt:
        cp ' ' + 1
        jp c,.sp
        cp 128
        jp nc,.sp
        push hl
        push de
        push bc
        push ix
        ld (pz_gc),a
        ld e,a
        ld d,0
        ld a,b
        ld (pz_gv),a
        ld hl,PZ_CA - 32
        or a
        jr z,.c
        ld hl,PZ_CT - 32
        dec a
        jr z,.c
        ld hl,PZ_CB - 32
.c:     add hl,de
        ld a,(hl)
        or a
        jr nz,.r                        ; made already
        ld a,(pz_next)
        cp T_PZEND
        jr nc,.full
        ld (hl),a
        ld (pz_gt_t),a
        inc a
        ld (pz_next),a
        dec a
        ld l,a                          ; HL -> the tile
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        ld bc,TM_TILES
        add hl,bc
        push hl
        ex de,hl
        ld a,(pz_gc)
        nextreg $57,HUD_GFX
        ld c,PZ_TEXT
        call pz_glyph
        nextreg $57,HIST_PAGE
        pop hl
        ld a,(pz_gv)
        or a
        jr z,.done
        dec a
        jr z,.top
        ld d,h                          ; bottom half: rows 4-7 to 0-3, then the background
        ld e,l
        ld bc,16
        add hl,bc
        ldir
        jr .clr
.top:   ld de,15                        ; top half: rows 0-3 to 4-7, the background above
        add hl,de
        push hl
        ld de,16
        add hl,de
        ex de,hl
        pop hl
        ld bc,16
        lddr
        ld d,h
        ld e,l
        inc de
.clr:   ld b,16                         ; (4 bytes a row, 2 pixels a byte: colour 0)
        xor a
.z:     ld (de),a
        inc de
        djnz .z
.done:  ld a,(pz_gt_t)
        jr .r
.full:  ld a,T_PZFONT
.r:     pop ix
        pop bc
        pop de
        pop hl
        ret
.sp:    ld a,T_PZFONT
        ret

pz_pal:     db %00000100, 0             ; 0 the background, $010 (the bar's)
            db 0, 0                     ; 1 (transparent)
            db %00010000, 1             ; 2 the frame, $041
            db %11111010, 1             ; 3 the text, $765 (the bar's)
            db %11110100, 0             ; 4 the title, $750
            db %10101101, 0             ; 5 dim, $532
pz_cls:     db 0, 0, 0, 1, 1, 2, 2, 2
            db 2, 2, 2, 2, 2, 2, 2, 2
            db 2, 2, 2, 1, 1, 0, 0, 0
pz_ccol:    db 1, 2, 0
s_pz_title: db "P A U S E D", 0
s_pz_foot:  db "ANY KEY OR FIRE TO PLAY ON", 0
s_pz_none:  db "NO MESSAGES YET", 0
pz_next:    db 0
pz_y:       db 0
pz_gc:      db 0                        ; pz_gt: the character, its variant, the new tile
pz_gv:      db 0
pz_gt_t:    db 0
pz_k:       db 0
pz_draw:    db 0
pz_jprev:   db 0
pz_snk:     db 0                        ; the word snake is running (snake.asm)
