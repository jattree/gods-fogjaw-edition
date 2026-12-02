; The pause's word snake (page PG_WAVES, after sprtrace.asm; far stubs x_snk_on, x_snk_frame, x_snk_off from
; pause.asm), at 50 Hz (60 Hz keeps pzfx.asm's bars: its HDMI picture has no frame above or below to write in). A text
; ribbon round the screen, the letters' tops to the middle: along the bottom upright (moving left), up the left side,
; along the top upside down (moving right), down the right side. It runs in the HDMI frame round the picture too: the
; top and bottom bands' outer rows are in the frame's 8 lines above and below the picture, where no layer draws, so
; the copper paints them, changing NR $4A (the colour where no layer draws) along each line. Everything inside the
; picture is the tilemap: the bands' other three rows and the sides. The whole background is NR $4A, navy.
;
; A letter is 5 x 5 cells (a column of space after it), the same shape everywhere: a cell is 8 pixels along the
; ribbon and 4 lines (or pixels) across it, so a tile holds two of a letter's rows (top and bottom halves on the
; bands, left and right halves on the sides), each half's colour fixed by its place (tiles SN_T0 on, colours SN_C0
; on in the tilemap's second palette). The ribbon is 128 slots (bordertest/gen3.py has the same layout):
;   bottom cells k 0-31 (x 32 + 8k, tile column 4 + k)   column pos + 96 + k   rows 0-2 tiles 30-31, 3-4 copper
;   left slots j 0-27 (tile row 29 - j, columns 0-2)      column pos + 93 - j
;   top cells k 0-31 (tile column 4 + k)                  column pos + 63 - k   rows 4-3 copper, 2-0 tiles 0-1
;   right slots j 0-27 (tile row 2 + j, columns 37-39)    column pos + 29 - j
; (the rest hidden in the 20 x 20 corners). The columns live in a ring of 128 (SN_RING, column n at n & 127): each
; step, the oldest column's place takes the next one from the text.
;
; The copper: NR $64 makes copper line 0 screen line 248 (the frame's lines F: 311, 312 in 48K timing, 320 Pentagon),
; so a list runs the bottom strip (screen 256-263, copper 8-15) then the next frame's top strip (screen -8..-1, copper
; F - 256 ..). The list (at most 481 instructions with these texts) is written each frame while the picture is drawn,
; straight into the copper (stopped meanwhile: it has nothing to draw there) and restarted in mode %11, so a late
; frame shows the last list again. On a step the list's top strip already has the new position and the tilemap
; changes in the lines below the bottom strip, so each band is whole in every frame.

SN_RING     equ $c600                   ; page 11 (TM_PAGE) in MMU6, between the map ($C000-$C4FF) and the tiles
SN_TEXT     equ $c700                   ; ($CA00): the ring (128), the text, a row's colour changes (pairs), and
SN_PBUF     equ $c780                   ; per tile group a column's map entry for each of the 32 column values
SN_TABS     equ $c800
SN_T0       equ 150                     ; tiles 150-171 (the panel's own end below 150: pause.asm)
SN_C0       equ 6                       ; colours 6-10 of the tilemap's second palette: rows 0-4
SN_NAVY     equ %00000010
SN_EVERY    equ 3                       ; frames a step

snk_on:
        ld a,$69                        ; Layer 2 (the frozen playfield) and the sprites hidden
        call rdreg
        ld (sn_69),a
        and $7f
        nextreg $69,a
        ld a,$15
        call rdreg
        and %11111110
        nextreg $15,a
        nextreg $4a,SN_NAVY
        nextreg $31,0                   ; the map's rows on 8-line bounds (hud_init sets the offset again)
        ld a,$03                        ; the frame's lines
        call rdreg
        and $70
        ld hl,312
        cp $10
        jr z,.f
        ld hl,320
        cp $40
        jr z,.f
        ld hl,311
.f:     ld (sn_lines),hl
        ld a,l                          ; copper line 0 at screen line 248: offset F - 216 (screen line 32 has it)
        sub 216
        nextreg $64,a
        ld a,l                          ; screen line -8: copper F - 256
        ld (sn_cltop),a
        nextreg $43,%01110000           ; the rows' colours
        nextreg $40,SN_C0
        ld hl,sn_fg
        ld b,5
.pal:   ld a,(hl)
        inc hl
        nextreg $44,a
        nextreg $44,0
        djnz .pal
        nextreg $56,TM_PAGE
        call sn_make
        ld hl,s_sn1                     ; the text: GODS ... WORLD 2B ... PAUSED ...
        ld de,SN_TEXT
        call sn_copy
        ld a,(g_level)
        add a,'0'
        ld (de),a
        inc de
        ld a,(g_half)
        add a,'A'
        ld (de),a
        inc de
        ld hl,s_sn2
        call sn_copy
        xor a
        ld (de),a
        ld hl,SN_TEXT
        ld (sn_tp),hl
        ld (sn_ts),a
        ld (sn_p),a
        ld hl,SN_RING                   ; columns 0-127
.fill:  push hl
        call sn_next
        pop hl
        ld (hl),a
        inc l
        bit 7,l
        jr z,.fill
        ld a,SN_EVERY
        ld (sn_cnt),a
        call sn_tiles
        ld de,0                         ; both strips at position 0
        jp sn_list

; each paused frame, after the music's: the list again while the picture is drawn; a step every SN_EVERY frames
snk_frame:
        nextreg $56,TM_PAGE
        ld hl,(sn_lines)                ; screen lines 0-199: copper F - 248 .. F - 49
        ld de,-248
        add hl,de
        ld b,h
        ld c,l
        ld de,200
        add hl,de
        ex de,hl
        call sn_wait
        ld a,(sn_p)
        ld d,a                          ; the bottom strip: this frame's position
        ld e,a
        ld hl,sn_cnt
        dec (hl)
        jp nz,sn_list
        ld (hl),SN_EVERY
        inc e                           ; the top strip: the next frame's, a column on
        res 7,e
        call sn_list
        call sn_next                    ; the oldest column's place: the text's next
        ld hl,sn_p
        ld l,(hl)
        ld h,high SN_RING
        ld (hl),a
        ld a,l
        inc a
        and $7f
        ld (sn_p),a
        ld bc,16                        ; the map in the lines below the bottom strip (screen 264-287)
        ld de,40
        call sn_wait
        jp sn_tiles

; the pause over: the layers and the frame's colour back, the copper's line offset 0 (pause.asm then builds the game's
; list again; hud_init sets the map's offset)
snk_off:
        nextreg $62,0                   ; (the list's colours no longer written)
        ld a,(sn_69)
        nextreg $69,a
        ld a,(fx_col)
        nextreg $4a,a
        nextreg $64,0
        ret

; the copper's list: D = the bottom strip's position, E = the top strip's
sn_list:
        nextreg $62,0
        nextreg $61,0
        ld bc,$243b
        ld a,$60
        out (c),a
        inc b                           ; BC = $253B: the list from address 0 (no NEXTREG until its end)
        ld a,d                          ; bottom: columns pos + 96 on, rows 3 and 4 at copper lines 8 and 12
        add a,96
        ld (sn_c),a
        ld a,e                          ; top: columns pos + 63 back, rows 4 and 3 from screen line -8
        add a,63
        ld (sn_ct),a
        ld iyl,1
        ld hl,3 << 8 | 8
        ld a,(sn_c)
        call sn_crow
        ld hl,4 << 8 | 12
        ld a,(sn_c)
        call sn_crow
        ld iyl,$ff
        ld a,(sn_cltop)
        ld l,a
        ld h,4
        ld a,(sn_ct)
        call sn_crow
        ld a,(sn_cltop)
        add a,4
        ld l,a
        ld h,3
        ld a,(sn_ct)
        call sn_crow
        ld a,$ff                        ; a WAIT that never comes
        out (c),a
        out (c),a
        nextreg $62,%11000000
        ret

; one font row's 4 copper lines: A = the first column's ring place, IYL its step (1, -1), H = the row, L = the first
; line; BC = $253B. Each change of colour along the 32 cells a WAIT and a MOVE NR $4A (from navy; navy after the last
; cell if it isn't): sn_pairs works them out once, then they go out for each line
sn_crow:
        push bc
        push hl
        call sn_pairs
        pop hl
        pop bc
        ld a,l
        ld ixl,a
        ld d,4
.ln:    ld hl,SN_PBUF
        ld a,(sn_np)
        or a
        jr z,.nx
        ld e,a
.pr:    ld a,(hl)                       ; WAIT: %1hhhhhh0 (the line is below 256), the line
        inc hl
        out (c),a
        ld a,ixl
        out (c),a
        ld a,$4a                        ; MOVE NR $4A, the colour
        out (c),a
        ld a,(hl)
        inc hl
        out (c),a
        dec e
        jr nz,.pr
.nx:    inc ixl
        dec d
        jr nz,.ln
        ret

; A = the first column's ring place, IYL its step, H = the font row: the row's colour changes into SN_PBUF as (WAIT's
; first byte, colour) pairs, sn_np of them
sn_pairs:
        and $7f
        ld ixl,a
        ld ixh,high SN_RING
        ld a,h
        ld hl,sn_fg
        add hl,a
        ld e,(hl)                       ; (the row's colour)
        ld c,1
        or a
        jr z,.m
.ms:    sla c
        dec a
        jr nz,.ms
.m:     ld a,e
        ld (sn_rowc),a
        ld d,SN_NAVY                    ; D = the colour so far, E = the WAIT byte at h 0, C = the row's bit
        ld e,$80
        ld hl,SN_PBUF
        ld b,32
.c:     ld a,(ix + 0)
        and c
        ld a,SN_NAVY
        jr z,.bg
        ld a,(sn_rowc)
.bg:    cp d
        jr z,.same
        ld d,a
        ld (hl),e
        inc hl
        ld (hl),a
        inc hl
.same:  inc e
        inc e
        ld a,ixl
        add a,iyl
        and $7f
        ld ixl,a
        djnz .c
        ld a,d
        cp SN_NAVY
        jr z,.n
        ld (hl),e                       ; (E is at h 32 now)
        inc hl
        ld (hl),SN_NAVY
        inc hl
.n:     ld a,l
        sub low SN_PBUF
        rrca
        ld (sn_np),a
        ret

; the map from position sn_p: the bands' tile rows 0, 1 (top) and 30, 31 (bottom), columns 4-35, then the sides
sn_tiles:
        ld a,(sn_p)
        ld c,a
        add a,63
        and $7f
        ld d,a                          ; D = the top's column ring place (stepping back)
        ld a,c
        add a,96
        and $7f
        ld e,a                          ; E = the bottom's (forward)
        ld ix,TM_MAP + 4
        ld iy,TM_MAP + 30 * 40 + 4
        ld b,32
.band:  ld h,high SN_RING
        ld l,d
        ld l,(hl)                       ; the top's column value: its two rows' map entries
        ld h,high SN_TABS
        ld a,(hl)                       ; (group 0, T0: rows 2 | 1)
        ld (ix + 0),a
        ld a,l
        add a,32                        ; (group 1, T1: row 0)
        ld l,a
        ld a,(hl)
        ld (ix + 40),a
        ld h,high SN_RING
        ld l,e
        ld a,(hl)
        add a,64                        ; (group 2, B0: row 0)
        ld l,a
        ld h,high SN_TABS
        ld a,(hl)
        ld (iy + 0),a
        ld a,l
        add a,32                        ; (group 3, B1: rows 1 | 2)
        ld l,a
        ld a,(hl)
        ld (iy + 40),a
        inc ix
        inc iy
        dec d
        res 7,d
        inc e
        res 7,e
        djnz .band
        ld a,c                          ; the sides: left from pos + 93 back (rows 29 up), right from pos + 29 back
        add a,93                        ; (rows 2 down)
        and $7f
        ld d,a
        ld a,c
        add a,29
        and $7f
        ld e,a
        ld ix,TM_MAP + 29 * 40
        ld iy,TM_MAP + 2 * 40 + 37
        ld b,28
.side:  ld h,high SN_RING
        ld l,d
        ld a,(hl)
        add a,128                       ; (groups 4-6: L0 rows 4 | 3, L1 2 | 1, L2 0 | -)
        ld l,a
        ld h,high SN_TABS
        ld a,(hl)
        ld (ix + 0),a
        ld a,l
        add a,32
        ld l,a
        ld a,(hl)
        ld (ix + 1),a
        ld a,l
        add a,32
        ld l,a
        ld a,(hl)
        ld (ix + 2),a
        ld h,high SN_RING
        ld l,e
        ld a,(hl)
        add a,224                       ; (group 7, R0: - | 0)
        ld l,a
        ld h,high SN_TABS
        ld a,(hl)
        ld (iy + 0),a
        ld a,l
        sub 224                         ; (groups 8, 9 in the next page: R1 1 | 2, R2 3 | 4)
        ld l,a
        inc h
        ld a,(hl)
        ld (iy + 1),a
        ld a,l
        add a,32
        ld l,a
        ld a,(hl)
        ld (iy + 2),a
        push de
        ld de,-40
        add ix,de
        ld de,40
        add iy,de
        pop de
        dec d
        res 7,d
        dec e
        res 7,e
        djnz .side
        ret

; the tile groups' tiles and map-entry tables (sn_grp): a column value c's entry is 0 (no tile) or gb + p, p = 2 if c
; has the first half's row, + 1 if the second's; the tiles are made for the p a group can have
sn_make:
        ld ix,sn_grp
        ld hl,SN_TABS
.g:     ld c,0                          ; the table
.t:     call .pat
        jr z,.z
        add a,(ix + 5)
.z:     ld (hl),a
        inc hl
        inc c
        bit 5,c
        jr z,.t
        push hl
        ld b,1                          ; its tiles
.p:     ld a,b
        and 2
        jr z,.p1
        ld a,(ix + 3)
        or a
        jr z,.nx
.p1:    ld a,b
        and 1
        jr z,.p2
        ld a,(ix + 4)
        or a
        jr z,.nx
.p2:    ld a,(ix + 5)                   ; tile gb + p at TM_TILES + 32 x that
        add a,b
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        ld de,TM_TILES
        add hl,de
        ld a,b                          ; the halves' bytes (2 pixels each): D the first, E the second
        and 2
        ld a,1
        jr z,.h1
        ld a,(ix + 1)
.h1:    call .nib
        ld d,a
        ld a,b
        and 1
        ld a,1
        jr z,.h2
        ld a,(ix + 2)
.h2:    call .nib
        ld e,a
        ld a,(ix + 0)
        or a
        jr nz,.vert
        ld a,16                         ; across: rows 0-3 the first, 4-7 the second
.ha:    ld (hl),d
        inc hl
        dec a
        jr nz,.ha
        ld a,16
.hb:    ld (hl),e
        inc hl
        dec a
        jr nz,.hb
        jr .nx
.vert:  ld a,8                          ; down: each row 4 pixels of the first, 4 of the second
.v:     ld (hl),d
        inc hl
        ld (hl),d
        inc hl
        ld (hl),e
        inc hl
        ld (hl),e
        inc hl
        dec a
        jr nz,.v
.nx:    inc b
        ld a,b
        cp 4
        jr nz,.p
        pop hl
        ld de,6
        add ix,de
        ld a,(ix + 0)
        cp $ff
        jp nz,.g
        ret
.pat:   xor a                           ; C's p for this group (Z: 0)
        ld b,a
        ld a,c
        and (ix + 3)
        jr z,.pa
        set 1,b
.pa:    ld a,c
        and (ix + 4)
        jr z,.pb
        set 0,b
.pb:    ld a,b
        or a
        ret
.nib:   ld e,a                          ; A = a colour -> A = it in both nibbles
        add a,a
        add a,a
        add a,a
        add a,a
        or e
        ret

; HL -> a 0-terminated string, DE -> where to: copied without its 0 (DE after it)
sn_copy:
        ld a,(hl)
        or a
        ret z
        ld (de),a
        inc hl
        inc de
        jr sn_copy

; A = the text's next column (5 font columns and a space a letter; the text again from its start at its end)
sn_next:
        ld hl,(sn_tp)
        ld a,(hl)
        or a
        jr nz,.c
        ld hl,SN_TEXT
        ld (sn_tp),hl
        ld a,(hl)
.c:     ld e,a
        ld a,(sn_ts)
        inc a
        cp 6
        jr c,.s
        inc hl                          ; the space after a letter: the next letter after it
        ld (sn_tp),hl
        xor a
        ld (sn_ts),a
        ret
.s:     ld (sn_ts),a
        dec a
        ld d,a                          ; D = the column in the letter
        ld a,e                          ; the letter's glyph: A-Z 0-25, 0-9 26-35, - . ! 36-38, else none
        sub 'A'
        cp 26
        jr c,.g
        ld a,e
        sub '0'
        cp 10
        jr nc,.pu
        add a,26
        jr .g
.pu:    ld a,e
        ld hl,sn_punct
        ld bc,3
        cpir
        jr nz,.no
        ld a,38
        sub c
.g:     ld l,a                          ; x 5 + the column
        add a,a
        add a,a
        add a,l
        add a,d
        ld hl,sn_font
        add hl,a
        ld a,(hl)
        ret
.no:    xor a
        ret

; wait for the copper's line to be in [BC, DE)
sn_wait:
        push de
        call sn_rline
        pop de
        or a
        sbc hl,bc
        add hl,bc
        jr c,sn_wait
        sbc hl,de
        jr nc,sn_wait
        ret

; HL = the copper's line (NR $1E, $1F; BC kept)
sn_rline:
        push bc
.r:     ld a,$1e
        call rdreg
        ld h,a
        ld a,$1f
        call rdreg
        ld l,a
        ld a,$1e
        call rdreg
        cp h
        jr nz,.r
        ld a,h
        and 1
        ld h,a
        pop bc
        ret

sn_69:      db 0                        ; NR $69 as the game had it (Layer 2 on)
sn_lines:   dw 311                      ; the frame's lines
sn_cltop:   db 55                       ; the copper's line at screen line -8
sn_p:       db 0                        ; the position (mod 128: the ring place of its column 0)
sn_cnt:     db 0                        ; frames to the next step
sn_tp:      dw 0                        ; the text's next letter
sn_ts:      db 0                        ; columns of it taken
sn_np:      db 0                        ; pairs in SN_PBUF
sn_c:       db 0                        ; sn_list: the bottom strip's first column's ring place, the top's
sn_ct:      db 0
sn_rowc:    db 0
sn_fg:      db $fc, $f8, $f4, $ec, $e4  ; rows 0-4, RRRGGGBB: yellow to orange-red (the copper's $4A and the tiles')
            ; per group: across (0) / down (1), the first half's colour, the second's (1: transparent), the first's
            ; row bit, the second's (0: never lit), gb (its tiles gb + 1 .. gb + 3). Tables at SN_TABS + 32 x group
sn_grp:     db 0, SN_C0 + 2, SN_C0 + 1, $04, $02, SN_T0 - 1      ; T0: top band, tile row 0: rows 2 | 1
            db 0, SN_C0 + 0, 1, $01, $00, SN_T0 + 16             ; T1: tile row 1: row 0 | -        (tile 168)
            db 0, 1, SN_C0 + 0, $00, $01, SN_T0 + 18             ; B0: bottom band, row 30: - | 0   (169)
            db 0, SN_C0 + 1, SN_C0 + 2, $02, $04, SN_T0 + 2      ; B1: row 31: rows 1 | 2           (153-155)
            db 1, SN_C0 + 4, SN_C0 + 3, $10, $08, SN_T0 + 5      ; L0: left side, column 0: 4 | 3   (156-158)
            db 1, SN_C0 + 2, SN_C0 + 1, $04, $02, SN_T0 + 8      ; L1: column 1: 2 | 1              (159-161)
            db 1, SN_C0 + 0, 1, $01, $00, SN_T0 + 18             ; L2: column 2: 0 | -              (170)
            db 1, 1, SN_C0 + 0, $00, $01, SN_T0 + 20             ; R0: right side, column 37: - | 0 (171)
            db 1, SN_C0 + 1, SN_C0 + 2, $02, $04, SN_T0 + 11     ; R1: column 38: 1 | 2             (162-164)
            db 1, SN_C0 + 3, SN_C0 + 4, $08, $10, SN_T0 + 14     ; R2: column 39: 3 | 4             (165-167)
            db $ff
sn_punct:   db "-.!"                    ; (glyphs 36, 37, 38: cpir leaves C = 2, 1, 0)
s_sn1:      db "GODS - FOGJAW EDITION ...  WORLD ", 0
s_sn2:      db " ...  PAUSED - ANY KEY OR FIRE TO PLAY ON ...  ", 0
sn_font:    ; 5 x 5 capitals (bordertest/gen2.py FONT), 5 columns each, bit r = row r (0 the top)
            db $1E, $05, $05, $05, $1E, $1F, $15, $15, $15, $0A, $0E, $11, $11, $11, $11, $1F, $11, $11, $11, $0E   ; A B C D
            db $1F, $15, $15, $15, $11, $1F, $05, $05, $05, $01, $0E, $11, $11, $15, $1D, $1F, $04, $04, $04, $1F   ; E F G H
            db $11, $11, $1F, $11, $11, $08, $10, $11, $11, $0F, $1F, $04, $0A, $11, $00, $1F, $10, $10, $10, $10   ; I J K L
            db $1F, $02, $04, $02, $1F, $1F, $02, $04, $08, $1F, $0E, $11, $11, $11, $0E, $1F, $05, $05, $05, $02   ; M N O P
            db $0E, $11, $15, $09, $16, $1F, $05, $05, $0D, $12, $12, $15, $15, $15, $09, $01, $01, $1F, $01, $01   ; Q R S T
            db $0F, $10, $10, $10, $0F, $07, $08, $10, $08, $07, $1F, $08, $04, $08, $1F, $11, $0A, $04, $0A, $11   ; U V W X
            db $01, $02, $1C, $02, $01, $11, $19, $15, $13, $11, $0E, $19, $15, $13, $0E, $00, $12, $1F, $10, $00   ; Y Z 0 1
            db $19, $15, $15, $15, $12, $11, $11, $15, $15, $0A, $07, $04, $04, $1F, $04, $17, $15, $15, $15, $09   ; 2 3 4 5
            db $0E, $15, $15, $15, $08, $01, $01, $19, $05, $03, $0A, $15, $15, $15, $0A, $02, $15, $15, $15, $0E   ; 6 7 8 9
            db $00, $04, $04, $04, $00, $00, $00, $10, $00, $00, $00, $00, $17, $00, $00   ; - . !
