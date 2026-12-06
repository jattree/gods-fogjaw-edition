; The HUD on the tilemap layer, over the sprites (layers U, S, L2), not scrolled: lives (helmets, top left), the
; energy jar and the score panel at the bottom, the inventory slots while crouching, the message bar below them.
; Graphics: /gods/data/hud.gfx in page HUD_GFX (scripts/hud.py has the layout), world palette numbers;
; colour 1 is the tilemap's transparent value.
;
; The tilemap is in bank 5's upper page (physical page 11, free while MMU3 maps other pages): map at its start (40 x
; 32 bytes, one tile number per 8x8 cell), tile definitions from +$0A00 (32 bytes each). Tiles: 0 empty, 1-4 helmet,
; 5-13 jar, 14-33 score, 34-81 inventory, 82-161 message. The parts are composed into RAM here, then cut into tiles.
;
; Entry points: hud_init (the game screen is set up: registers, palette, everything redrawn), hud_pass (each pass).

HUD_GFX     equ 9
TM_PAGE     equ 11
TM_MAP      equ $c000                   ; (page 11 in MMU6)
TM_TILES    equ $ca00
G_HELMET    equ $e000                   ; (page HUD_GFX in MMU7)
G_JAR0      equ $e000 + 128
G_JAR1      equ $e000 + 416
G_PANEL     equ $e000 + 1568
G_DIGITS    equ $e000 + 2168
G_SLOT0     equ $e000 + 2448
G_SLOTS     equ $e000 + 2832
G_FONT      equ $e000 + 4368
T_JAR       equ 7                       ; 12 tiles (1-6: the helmet)
T_SCORE     equ 19                      ; 20
T_INV       equ 39                      ; 48
T_MSG       equ 87                      ; 80 (guardian2.asm's jar from 167: all 176)
; the extended view's 32 lines above the game's 192-line playfield (screen lines 32-223) hold the jar, the score and the lives:
; the jar (3 x 4 tiles, the 24-line jar 4 lines down) at the left, the score panel to its right on rows 0-1 (lines
; 0-14), the helmets under it on rows 2-4 (each 2 x 3 tiles, the helmet 4 lines down: lines 20-35); the message bar
; below the playfield
ROW_SCORE   equ 0
COL_SCORE   equ 5
ROW_LIVES   equ 2
COL_LIVES   equ 5
ROW_JAR     equ 0
COL_JAR     equ 1
; At 60 Hz, HDMI and VGA show about 240 of the 256 lines (8 lost top and bottom): there hud_init scrolls the whole
; tilemap down 16 lines (NR $31) and the message bar and the inventory use rows 4 higher, so everything is 16 lines
; inside the edges (hud_rmsg, hud_rinv)
ROW_INV     equ 25                      ; 50 Hz (only while crouching, over the playfield as in the original)
ROW_MSG     equ 28                      ; 50 Hz
ROWS_60     equ 4                       ; 60 Hz: these 4 rows higher, and the map 16 lines down
MSG_PASSES  equ 100                     ; a message shows this long (6 s)

hud_init:
        nextreg $56,TM_PAGE
        nextreg $57,HUD_GFX
        ld hl,TM_TILES                  ; tile 0: transparent
        ld de,TM_TILES + 1
        ld bc,31
        ld (hl),$11
        ldir
        ld hl,TM_MAP                    ; nothing on the map
        ld de,TM_MAP + 1
        ld bc,40 * 32 - 1
        ld (hl),0
        ldir
        ld hl,hud_buf                   ; the helmet: tiles 1-6, 4 transparent lines above it and 4 below
        ld de,hud_buf + 1
        ld bc,24 * 8 - 1
        ld (hl),$11
        ldir
        ld hl,G_HELMET
        ld de,hud_buf + 4 * 8
        ld bc,16 * 8
        ldir
        ld hl,hud_buf
        ld bc,$1808                     ; 24 rows, 8 bytes a row
        ld de,$0201                     ; 2 across, from tile 1
        call hud_blit
        ld hl,TM_MAP + ROW_JAR * 40 + COL_JAR   ; jar: 3 x 4
        ld a,T_JAR
        ld bc,$0403
        call hud_place
        ld hl,TM_MAP + ROW_SCORE * 40 + COL_SCORE       ; score: 10 x 2
        ld a,T_SCORE
        ld bc,$020a
        call hud_place
        nextreg $6e,$60                 ; the map at bank 5 + $2000, tiles at + $2A00
        nextreg $6f,$6a
        nextreg $6c,0                   ; default attribute: palette offset 0
        nextreg $4c,1                   ; colour 1 transparent
        nextreg $2f,0
        nextreg $30,0
        ld a,(opt_hz)                   ; the rows and the offset for this refresh (above)
        or a
        ld a,ROW_MSG
        ld b,ROW_INV
        ld c,256 - 2                    ; (2 lines down at 50 Hz: off the very top edge)
        jr z,.r50
        ld a,ROW_MSG - ROWS_60
        ld b,ROW_INV - ROWS_60
        ld c,256 - 18
.r50:   ld (hud_msgrow),a
        call hud_rowaddr
        ld (hud_rmsg),hl
        ld a,b
        call hud_rowaddr
        ld (hud_rinv),hl
        ld a,c
        ld (hud_yoff),a
        nextreg $31,a
        neg                             ; the bar's top for the copper (sky.asm): row * 8 - offset - 32
        ld c,a
        ld a,(hud_msgrow)
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        ld b,0
        add hl,bc
        ld bc,-32
        add hl,bc
        ld (g_bar_line),hl
        nextreg $1c,%00001000
        nextreg $1b,0
        nextreg $1b,159
        nextreg $1b,0
        nextreg $1b,255
        nextreg $43,%00110000           ; the tilemap palette = the world's
        nextreg $40,0
        ld hl,pal
        ld b,32
.p:     ld a,(hl)
        inc hl
        nextreg $44,a
        djnz .p
        nextreg $40,13                  ; colour 13 (no HUD graphic uses it): the message bar's green, ST colour $021
        nextreg $44,%00001000
        nextreg $44,1
        nextreg $6b,%10100001           ; on, 40 x 32, no attribute bytes, 4-bit, over the ULA
        ld a,(msg_prio)                 ; everything; the message bar too if a message was up (it starts again:
        or a                            ; its priority stays, so the ending's gift still waits for it to end)
        ld a,$ff
        jr nz,.m
        ld a,$ff & ~16
.m:     ld (g_hud),a
        ld (hud_jar_e),a
        xor a
        ld (hud_inv_on),a
        ld (hud_msg_t),a
        ld (hud_scroll),a
        ld (hud_direct),a
        ld (bar_live),a
        ld h,a
        ld l,a
        ld (bar_sx),hl
        ld hl,pzprev                    ; (a pause key held into play is no press, pausefx.asm; a press kept for the
        bit 7,(hl)                      ; next frame, $80, stays through a redraw in play: a teleport's, a new life's)
        ret nz
        ld (hl),1
        ret

; the message bar alone, over a full screen (the payoff): tilemap on, nothing else on it; the bar 4 lines up, where
; the original's rows 192-199 are on a full screen (frlib.asm FL_TOP)
hud_bar:
        nextreg $56,TM_PAGE
        ld hl,TM_MAP
        ld de,TM_MAP + 1
        ld bc,40 * 32 - 1
        ld (hl),0
        ldir
        xor a
        ld (hud_msg_t),a
        ld (hud_scroll),a
        ld h,a
        ld l,a
        ld (bar_sx),hl
        nextreg $2f,0
        nextreg $30,0
        inc a                           ; (no copper here: hud_frame sets the tilemap's X scroll itself)
        ld (hud_direct),a
        ld a,(hud_msgrow)               ; (the bar's top at line 220: offset = row * 8 - 220)
        add a,a
        add a,a
        add a,a
        sub 220
        nextreg $31,a
        nextreg $6b,%10100001
        nextreg $15,%00010000           ; the tilemap over Layer 2 (U S L), no sprites
        nextreg $43,%00110000           ; (no copper on this screen: the bar's middle colours, ST colours $041 / $765)
        nextreg $40,13
        nextreg $44,%00010000
        nextreg $44,1
        nextreg $44,%11111010
        nextreg $44,1
        ret

; the message bar's pass alone (the payoff)
hud_msg_only:
        nextreg $56,TM_PAGE
        nextreg $57,HUD_GFX
        call hud_msg
        ld a,(g_hud)
        and ~16
        ld (g_hud),a
        ret

; each pass: whatever changed
hud_pass:
        ld a,(hud_pend)                 ; (a jar still waiting from the last pass: drawn now)
        or a
        call nz,hud_late
        ld a,1                          ; the jars' pixels in the frame after the pass (hud_late), not in it
        ld (hud_dfr),a
        call hud_parts
        xor a
        ld (hud_dfr),a
        call hud_msg
        call hud_fade
        xor a
        ld (g_hud),a
        ret

; the HUD's pictures as g_hud asks (the pause draws them straight after hud_init: pause.asm), not the message bar
hud_parts:
        nextreg $56,TM_PAGE
        nextreg $57,HUD_GFX
        ld a,(g_hud)
        bit 1,a
        call nz,hud_lives
        call hud_jar
        call g2_hud                     ; the score (in a guardian fight the guardian's jar: guardian2.asm)
        jp hud_inv

; the text's fade (msg_fade 0-10, the copper scales its colours: sky.asm): in over 10 passes from a new message, out
; over the last 10 of a centred one (10 steps)
hud_fade:
        ld a,(g_hud)
        bit 4,a                         ; (a new message starts at 0)
        jr z,.go
        xor a
        ld (msg_fade),a
        ret
.go:    ld a,(hud_scroll)
        or a
        jr nz,.up
        ld a,(hud_msg_t)
        or a
        ret z
        cp 10
        jr nc,.up
        ld (msg_fade),a
        ret
.up:    ld a,(msg_fade)
        cp 10
        ret nc
        inc a
        ld (msg_fade),a
        ret

; helmets: min(lives, 10), 16 px apart on rows ROW_LIVES, +1
hud_lives:
        ld a,(g_lives)
        cp 11
        jr c,.n
        ld a,10
.n:     ld c,a
        ld hl,TM_MAP + ROW_LIVES * 40 + COL_LIVES
        ld b,10
.h:     push bc
        ld a,c                          ; this helmet's tiles 1-6, or 0
        cp 1
        ld a,1
        jr nc,.p
        xor a
.p:     ld bc,$0302                     ; 3 rows, 2 across
        push hl
        call hud_place
        pop hl
        inc hl
        inc hl
        pop bc
        ld a,c
        or a
        jr z,.z
        dec c
.z:     djnz .h
        ret

; the jar: rows above the level from the empty jar, below from the full one's ripple phase
hud_jar:
        ld a,(h_alt)                   ; the liquid ripples every 2nd pass
        or a
        jr nz,.ph
        ld a,(hud_phase)
        inc a
        and 3
        ld (hud_phase),a
        ld (hud_jar_dirty),a
.ph:    ld a,(g_energy_shown)
        bit 7,a
        jr z,.e
        xor a
.e:     cp 25
        jr c,.e2
        ld a,24
.e2:    ld b,a
        ld a,(hud_jar_e)
        cp b
        jr nz,.draw
        ld a,(hud_jar_dirty)
        cp $ff
        ret z
.draw:  ld a,b
        ld (hud_jar_e),a
        ld a,$ff
        ld (hud_jar_dirty),a
        ld a,24                         ; top = ((24 - e) >> 1) + 6
        sub b
        srl a
        add a,6
        ld (hud_top),a
        ld a,(hud_phase)                ; full jar source: G_JAR1 + phase * 288
        ld l,a
        ld h,0
        ld de,288
        call hud_mul
        ld de,G_JAR1
        add hl,de
        ld (hud_src),hl
        ld a,(hud_dfr)                  ; (in a pass: drawn by hud_late at the next frame's end)
        or a
        jr z,hud_jdraw
        ld hl,hud_pend
        set 0,(hl)
        ret

; the jars a pass decided to redraw (hud_pend bits 0 hero, 1 guardian; their variables as the pass left them), drawn
; at the end of the next display frame (sprites.asm spr_idle, through x_hud_late): a redraw pass is 35 kT shorter.
; The tilemap shows them a frame later than the pass's own frame
@hud_late:
        nextreg $56,TM_PAGE
        nextreg $57,HUD_GFX
        ld hl,hud_pend
        bit 0,(hl)
        call nz,hud_jdraw
        ld hl,hud_pend
        bit 1,(hl)
        call nz,g2_jdraw
        xor a
        ld (hud_pend),a
        ret

hud_jdraw:
        ld de,TM_TILES + T_JAR * 32     ; straight into its 12 tiles (jar_tiles): 4 transparent rows above and
        call jt_clear4                  ; below (the jar centred on rows 0-3), the empty jar's rows above the level,
        ld hl,G_JAR0                    ; the full one's below
        ld (jt_e),hl
        ld hl,(hud_src)
        ld (jt_f),hl
        ld a,(hud_top)
        ld (jt_top),a
        ld b,24
        call jar_tiles
jt_clear4:
        ld hl,jt_clear
        ld (jt_e),hl
        ld (jt_f),hl
        xor a
        ld (jt_top),a
        ld b,4
        ; fall through

; a jar's rows straight into its tiles (3 across: what hud_blit would make of a 12-byte-wide picture), from two
; pictures of 12-byte rows: jt_e for the first jt_top rows, jt_f for the rest (both advance a row each row). B = rows,
; DE = the tile row's place (TM_TILES + tile * 32 + 4 * row in the tile) -> DE at the next row
jar_tiles:
.r:     push bc
        ld a,(jt_top)
        or a
        ld hl,(jt_f)
        jr z,.f
        dec a
        ld (jt_top),a
        ld hl,(jt_e)
.f:     push de
        ldi
        ldi
        ldi
        ldi
        ex de,hl
        ld bc,28
        add hl,bc
        ex de,hl
        ldi
        ldi
        ldi
        ldi
        ex de,hl
        ld c,28                         ; (the LDIs took BC down to 24; B is 0)
        add hl,bc
        ex de,hl
        ldi
        ldi
        ldi
        ldi
        pop de
        ld bc,12
        ld hl,(jt_e)
        add hl,bc
        ld (jt_e),hl
        ld hl,(jt_f)
        add hl,bc
        ld (jt_f),hl
        ld a,e                          ; the next row; after a tile's 8th, the next tile row (3 tiles on)
        add a,4
        ld e,a
        jr nc,.c
        inc d
.c:     and 31
        jr nz,.n
        ld hl,64
        add hl,de
        ex de,hl
.n:     pop bc
        djnz .r
        ret

; the score: the panel, eight digits on it at x = 8 + 8k, y = 4
hud_score:
        ld hl,G_PANEL
        ld de,hud_buf
        ld bc,600
        ldir
        ld hl,hud_buf + 600             ; a 16th row: transparent
        ld de,hud_buf + 601
        ld bc,39
        ld (hl),$11
        ldir
        ld hl,(g_score)                 ; 8 decimal digits, least significant first
        ld (hud_num),hl
        ld hl,(g_score + 2)
        ld (hud_num + 2),hl
        ld ix,hud_digits + 7
        ld b,8
.d:     push bc
        call hud_div10
        ld (ix + 0),a
        dec ix
        pop bc
        djnz .d
        ld ix,hud_digits
        ld de,hud_buf + 4 * 40 + 4      ; row 4, x 8
        ld b,8
.k:     push bc
        push de
        ld a,(ix + 0)                   ; digit d: strip bytes 4d .. 4d+3, 7 rows
        add a,a
        add a,a
        ld l,a
        ld h,0
        ld bc,G_DIGITS
        add hl,bc
        ld b,7
.row:   push bc
        push hl
        push de
        ld b,4
.by:    ld a,(hl)                       ; digit pixels over the panel (0 = keep the panel)
        ld c,a
        and $f0
        jr nz,.hi
        ld a,(de)
        and $f0
.hi:    ld (hud_t),a
        ld a,c
        and $0f
        jr nz,.lo
        ld a,(de)
        and $0f
.lo:    ld c,a
        ld a,(hud_t)
        or c
        ld (de),a
        inc hl
        inc de
        djnz .by
        pop de
        ld hl,40
        add hl,de
        ex de,hl
        pop hl
        ld bc,40
        add hl,bc
        pop bc
        djnz .row
        pop de
        inc de
        inc de
        inc de
        inc de
        inc ix
        pop bc
        djnz .k
        ld hl,hud_buf
        ld bc,$1028                     ; 16 rows, 40 bytes
        ld de,(10 << 8) | T_SCORE
        jp hud_blit

; hud_num (32 bits) /= 10 -> A = the remainder
hud_div10:
        ld hl,(hud_num + 2)
        ld de,(hud_num)
        ld b,32
        xor a
.l:     sla e
        rl d
        rl l
        rl h
        rla
        cp 10
        jr c,.n
        sub 10
        inc e
.n:     djnz .l
        ld (hud_num),de
        ld (hud_num + 2),hl
        ret

; the inventory slots, while crouching (states 18/19)
hud_inv:
        ld a,(h_st)
        cp 18
        jr z,.on
        cp 19
        jr z,.on
        ld a,(hud_inv_on)
        or a
        ret z
        xor a
        ld (hud_inv_on),a
        ld hl,(hud_rinv)
        ld de,12
        add hl,de
        xor a
        ld bc,$0310
        jp hud_place
.on:    ld a,(hud_inv_on)
        or a
        jr z,.draw
        ld a,(g_hud)
        bit 3,a
        ret z
.draw:  ld a,1
        ld (hud_inv_on),a
        ld b,0
.s:     push bc
        ld a,b                          ; slot box 115 + i, the item's icon at (8, 4)
        ld l,a
        ld h,0
        ld de,384
        call hud_mul
        ld de,G_SLOTS
        add hl,de
        ld de,hud_buf
        ld bc,384
        ldir
        pop bc
        push bc
        ld e,b
        ld d,0
        ld hl,g_inv
        add hl,de
        ld a,(hl)
        cp $ff
        jr z,.blit
        call hud_icon                   ; into hud_icon_buf (16 x 16)
        ld hl,hud_icon_buf + 127        ; its height h: the last row with a pixel
        ld c,16
.hh:    ld b,8
.hb:    ld a,(hl)
        or a
        jr nz,.hd
        dec hl
        djnz .hb
        dec c
        jr nz,.hh
        jr .blit
.hd:    ld a,17                         ; at x 4 in the 24 px box, rows 4 + (17 - h) / 2
        sub c
        srl a
        add a,4
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        ld de,hud_buf + 2
        add hl,de
        ex de,hl
        ld hl,hud_icon_buf
        ld b,c
.ir:    push bc
        push de
        ld b,8
.ib:    ld a,(hl)                       ; icon over the slot (0 = keep)
        ld c,a
        and $f0
        jr nz,.h
        ld a,(de)
        and $f0
.h:     ld (hud_t),a
        ld a,c
        and $0f
        jr nz,.l
        ld a,(de)
        and $0f
.l:     ld c,a
        ld a,(hud_t)
        or c
        ld (de),a
        inc hl
        inc de
        djnz .ib
        pop de
        ex de,hl
        ld bc,16
        add hl,bc
        ex de,hl
        pop bc
        djnz .ir
.blit:  pop bc
        push bc
        ld a,b                          ; tiles T_INV + 12 i
        add a,a
        add a,a
        ld c,a
        add a,a
        add a,c
        add a,T_INV
        ld e,a
        ld d,4
        ld hl,hud_buf
        ld bc,$1810                     ; 24 rows, 16 bytes
        call hud_blit
        pop bc
        push bc
        ld a,b                          ; map: 4 x 3 at column 12 + 4i
        add a,a
        add a,a
        add a,12
        ld e,a
        ld d,0
        ld hl,(hud_rinv)
        add hl,de
        ld a,b
        add a,a
        add a,a
        ld c,a
        add a,a
        add a,c
        add a,T_INV
        ld bc,$0304
        call hud_place
        nextreg $57,HUD_GFX
        pop bc
        inc b
        ld a,b
        cp 4
        jp nz,.s
        ret

; A = item type -> hud_icon_buf: its 16 x 16 sprite (frame 170 + type) from the fixed sprite bank
hud_icon:
        ld c,a
        ld b,0
        ld hl,170
        add hl,bc
        add hl,hl
        add hl,hl
        ld de,$e008                     ; the table page in MMU7: entry at +8 + 4 frame
        add hl,de
        nextreg $57,SPR_FIX_PAGE
        inc hl
        inc hl
        ld e,(hl)                       ; first pattern
        inc hl
        ld d,(hl)
        ld a,e                          ; page = SPR_FIX_PAGE + p / 64, offset (p % 64) * 128
        and $c0
        ld l,a
        ld h,d
        add hl,hl
        add hl,hl
        ld a,SPR_FIX_PAGE
        add a,h
        nextreg $57,a
        ld a,e
        and $3f
        ld h,a
        ld l,0
        srl h
        rr l
        ld a,h
        or $e0
        ld h,a
        ld de,hud_icon_buf
        ld bc,128
        ldir
        nextreg $57,HUD_GFX
        ret

; the message bar: a new text (g_hud bit 4) for MSG_PASSES, then cleared. Up to 32 characters (the bar's width in
; this 10 px font) it is centred; a longer one comes in at the right edge and scrolls left 3 px a pass (1 px a
; frame, as the original), and ends when it has gone off the left edge
hud_msg:
        ld a,(g_hud)
        bit 4,a
        jr nz,hud_msg_new
        ld a,(hud_scroll)
        or a
        jr z,.t
        ld a,(hud_sc_done)              ; (hud_frame scrolls it, a pixel a frame) gone off the left edge
        or a
        ret z
        jr hud_msg_off
.t:     ld a,(attract)                  ; (the attract demo's DEMO stays: attract.asm)
        or a
        ret nz
        ld a,(hud_msg_t)
        or a
        ret z
        dec a
        ld (hud_msg_t),a
        ret nz
hud_msg_off:
        xor a                           ; time up: off the screen, and any priority may show next
        ld (msg_prio),a
        ld (hud_msg_t),a
        ld (hud_scroll),a
        ld (bar_live),a
        call hud_sx0
        xor a                           ; (the row cleared: tile 0)
        ld hl,(hud_rmsg)
        ld bc,$0128
        jp hud_place
hud_msg_new:
        ld hl,(msg_text)
        ld a,h
        or l
        ret z
        ld a,MSG_PASSES
        ld (hud_msg_t),a
        xor a
        ld (hud_scroll),a
        call hud_sx0
        ld a,1
        ld (bar_live),a
        ld hl,hud_mbuf                  ; 320 x 8, background colour 13 (the copper shades it line by line)
        ld de,hud_mbuf + 1
        ld bc,8 * 160 - 1
        ld (hl),$dd
        ldir
        ld hl,(msg_text)                ; length
        ld b,0
.len:   ld a,(hl)
        or a
        jr z,.got
        inc hl
        inc b
        jr nz,.len
        dec b
.got:   ld a,b
        cp 41
        jp nc,hud_scroll_new
        ld a,40                         ; centred: start byte (40 - n) * 2 (8 px a character)
        sub b
        add a,a
        ld e,a
        ld d,0
        ld hl,hud_mbuf
        add hl,de
        ex de,hl
        ld hl,(msg_text)
.ch:    ld a,b
        or a
        jr z,hud_msg_blit
        push bc
        ld a,(hl)
        inc hl
        ld b,0
.col:   push af
        call hud_gcol
        inc de
        pop af
        inc b
        bit 2,b
        jr z,.col
        pop bc
        dec b
        jr .ch

; the strip into its tiles, and on the map
hud_msg_blit:
        ld hl,hud_mbuf
        ld bc,$08a0                     ; 8 rows, 160 bytes
        ld de,(40 << 8) | T_MSG
        call hud_blit
        ld hl,(hud_rmsg)
        ld a,T_MSG
        ld bc,$0128
        jp hud_place

; A = a character, B = a byte column of its glyph (0-3: 2 pixels), DE -> that column in the strip's top row: its 8
; rows from the game's 8x8 font (G_FONT, characters 0-127, 1 bit a pixel) as text 14 on background 13
hud_gcol:
        push de
        push hl
        push bc
        cp 128
        jr c,.ok
        ld a,32
.ok:    ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        ld a,b                          ; shift: 2 per column
        add a,a
        ld c,a
        push de
        ld de,G_FONT
        add hl,de
        pop de
        ld b,8
.r:     ld a,(hl)
        inc hl
        push bc
        ld b,c
        inc b
        jr .s2
.s1:    add a,a
.s2:    djnz .s1
        ld c,$dd                        ; bit 7 the left pixel (high nibble), bit 6 the right
        bit 7,a
        jr z,.h
        ld c,$ed
.h:     bit 6,a
        jr z,.l
        inc c
.l:     ld a,c
        ld (de),a
        ex de,hl
        ld bc,160
        add hl,bc
        ex de,hl
        pop bc
        djnz .r
        pop bc
        pop hl
        pop de
        ret

; a long text (A = its length): the strip starts empty (the tiles all background), and the text comes in at the
; right edge a pixel a frame (hud_frame), as the original
hud_scroll_new:
        ld l,a                          ; pixel columns to feed in: length * 8, then 320 to clear the strip
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        ld de,320
        add hl,de
        ld (hud_sc_left),hl
        ld hl,(msg_text)
        ld (hud_sc_txt),hl
        xor a
        ld (hud_sc_b),a
        ld (hud_sc_done),a
        inc a
        ld (hud_scroll),a
        jp hud_msg_blit

; the bar's X scroll back to 0
hud_sx0:
        ld hl,0
        ld (bar_sx),hl
        ld a,(hud_direct)
        or a
        ret z
        nextreg $2f,0
        nextreg $30,0
        ret

; each display frame (the main loop's top border, before sky_apply; the payoff's loop), while a long text scrolls:
; the strip is a ring of 320 pixels on the bar's 40 tiles, shown from its column bar_sx (the tilemap's X scroll on
; the bar's lines, by the copper: sky.asm). The column at bar_sx (the left edge) gets the text's next pixel column,
; then bar_sx + 1 puts it at the right edge. A, BC, DE, HL lost; MMU6/7 kept
hud_frame:
        ld a,(hud_scroll)
        or a
        ret z
        ld a,(g_hud)                    ; a new text posted and not yet up (hud_msg, the pass's end; a pickup in
        and 16                          ; the pass's first part posts a frame sooner, game.asm pass_early): msg_big
        ret nz                          ; is the new text already, so this one stands still that frame
        ld a,(hud_sc_done)
        or a
        ret nz
        ld hl,(hud_sc_left)
        ld a,h
        or l
        jr nz,.go
        inc a
        ld (hud_sc_done),a
        ret
.go:    dec hl
        ld (hud_sc_left),hl
        ld a,$56
        call rdreg
        push af
        ld a,$57
        call rdreg
        push af
        nextreg $56,TM_PAGE
        nextreg $57,HUD_GFX
        ld hl,(hud_sc_txt)              ; the character (blank past the end, or not in the font)
        ld a,(hl)
        or a
        jr z,.sp
        cp 128
        jr c,.ch
.sp:    ld a,' '
.ch:    ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        ld de,G_FONT
        add hl,de                       ; HL -> its 8 rows
        ld a,(hud_sc_b)                 ; the column's bit: $80 >> column
        ld b,a
        inc b
        ld a,$01
.m:     rrca
        djnz .m
        ld (hud_t),a
        ld bc,(bar_sx)                  ; DE -> the tile row byte: TM_TILES + (T_MSG + sx / 8) * 32 + (sx & 7) / 2
        ld a,c
        and 7
        push af                         ; (sx & 7: bit 0 = the low nibble)
        srl b
        rr c
        srl b
        rr c
        srl b
        rr c
        ld a,c
        add a,T_MSG
        ld e,a
        ld d,0
        ex de,hl
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        ld bc,TM_TILES
        add hl,bc
        pop af
        push af
        srl a
        ld c,a
        ld b,0
        add hl,bc
        ex de,hl                        ; HL -> font rows, DE -> tile byte
        pop af
        and 1
        ld c,$0f                        ; an even column is the left pixel (the high nibble): the low one kept
        ld b,$e0                        ; text 14
        ld a,$d0                        ; background 13
        jr z,.e
        ld c,$f0
        ld b,$0e
        ld a,$0d
.e:     ld (hud_t + 1),a
        ld a,8
.r:     push af
        ld a,(hud_t)
        and (hl)
        ld a,b
        jr nz,.px
        ld a,(hud_t + 1)
.px:    push hl
        ld l,a
        ld a,(de)
        and c
        or l
        ld (de),a
        pop hl
        inc hl
        inc de
        inc de
        inc de
        inc de
        pop af
        dec a
        jr nz,.r
        pop af
        nextreg $57,a
        pop af
        nextreg $56,a
        ld hl,(hud_sc_txt)              ; on through the character's 8 columns, then the next (not past the end)
        ld a,(hl)
        or a
        jr z,.adv
        ld a,(hud_sc_b)
        inc a
        and 7
        ld (hud_sc_b),a
        jr nz,.adv
        inc hl
        ld (hud_sc_txt),hl
.adv:   ld hl,(bar_sx)                  ; the next column, 0-319
        inc hl
        ld de,-320
        add hl,de
        jr c,.w
        sbc hl,de
.w:     ld (bar_sx),hl
        ld a,(hud_direct)
        or a
        jp z,sky_sx                     ; (into the copper's list)
        ld a,h
        nextreg $2f,a
        ld a,l
        nextreg $30,a
        ret

; A = map row -> HL = TM_MAP + row * 40 (BC, DE kept)
hud_rowaddr:
        push de
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl                       ; 8 r
        ld d,h
        ld e,l
        add hl,hl
        add hl,hl                       ; 32 r
        add hl,de
        ld de,TM_MAP
        add hl,de
        pop de
        ret

; HL = map cell, A = first tile (0: clear), B = rows, C = columns: tiles A, A+1, ... row by row (0 stays 0)
hud_place:
        push hl
        push bc
        ld b,c
.c:     ld (hl),a
        or a
        jr z,.z
        inc a
.z:     inc hl
        djnz .c
        pop bc
        pop hl
        ld de,40
        add hl,de
        djnz hud_place
        ret

; HL = 4-bit bitmap (row-major), B = rows (a multiple of 8), C = bytes a row (4 per tile), D = tiles across,
; E = first tile: cut it into tiles E, E+1, ... (row by row)
hud_blit:
        ld (hud_bw),bc
        ld (hud_bt),de
        ld a,0
.y:     ld (hud_y),a
        push hl
        rrca                            ; tile row = y / 8: first tile of the row = E + (y/8) * D
        rrca
        rrca
        and 31
        ld b,a
        ld a,(hud_bt + 1)
        ld c,a
        xor a
        inc b
        dec b
        jr z,.t0
.tm:    add a,c
        djnz .tm
.t0:    ld b,a
        ld a,(hud_bt)
        add a,b                         ; first tile of this tile row
        ld e,a
        ld d,0
        ex de,hl                        ; HL = tile number
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl                       ; * 32
        ld a,(hud_y)
        and 7
        add a,a
        add a,a                         ; + row in tile * 4
        ld c,a
        ld b,0
        add hl,bc
        ld bc,TM_TILES
        add hl,bc
        ex de,hl                        ; DE -> the tile row, HL -> the source row
        ld a,(hud_bt + 1)
        ld b,a
.tc:    push bc
        ldi                             ; 4 bytes (4 x LDI: 25 T fewer than LD BC + LDIR)
        ldi
        ldi
        ldi
        ex de,hl
        ld bc,28                        ; next tile, same row
        add hl,bc
        ex de,hl
        pop bc
        djnz .tc
        pop hl
        ld a,(hud_bw)                   ; next source row
        ld c,a
        ld b,0
        add hl,bc
        ld a,(hud_y)
        inc a
        ld b,a
        ld a,(hud_bw + 1)
        cp b
        ld a,b
        jr nz,.y
        ret

; HL = HL * DE (16 bits)
hud_mul:
        ld b,h
        ld c,l
        ld hl,0
        ld a,16
.m:     add hl,hl
        sla e
        rl d
        jr nc,.n
        add hl,bc
.n:     dec a
        jr nz,.m
        ret

hud_jar_e:  db $ff
hud_jar_dirty: db $ff
hud_phase:  db 0
hud_top:    db 0
hud_inv_on: db 0
hud_msg_t:  db 0
hud_msgrow: db ROW_MSG
hud_rmsg:   dw TM_MAP + ROW_MSG * 40
hud_rinv:   dw TM_MAP + ROW_INV * 40
hud_yoff:   db 0
hud_scroll: db 0                        ; a long text scrolling
hud_sc_step: db 0
hud_sc_len: db 0
hud_sc_b:   db 0                        ; byte of the current character's glyph (0-4)
hud_sc_txt: dw 0                        ; the current character
hud_sc_left: dw 0                       ; bytes still to feed in
hud_src:    dw 0
hud_dfr:    db 0                        ; hud_pass running: the jars only marked in hud_pend
jt_e:       dw 0                        ; jar_tiles: the two pictures' rows, rows left from the first
jt_f:       dw 0
jt_top:     db 0
jt_clear:   ds 48, $11                  ; (4 transparent rows)
hud_t:      db 0, 0                     ; (hud_frame: the column's bit, the background pixel)
hud_sc_done: db 0                       ; the scrolled text has gone (hud_msg ends it on the next pass)
hud_direct: db 0                        ; 1: no copper (the payoff), hud_frame writes the X scroll
hud_y:      db 0
hud_bw:     dw 0                        ; C = bytes a row, B = rows
hud_bt:     dw 0                        ; E = first tile, D = across
hud_num:    dd 0
hud_digits: ds 8
hud_icon_buf: ds 128
hud_buf:    ds 1280                     ; the helmet, jar, score, slots, guardian jar (640 at most)
hud_mbuf:   ds 1280                     ; the message strip, 320 x 8: its own (a scrolling one is cut into tiles every
                                        ; pass, after the parts above have used hud_buf)
