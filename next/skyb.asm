; The copper's list, built and patched (page 79, PG_LOGIC, after smmatch.asm; sky.asm has the fixed part and the
; story). Reached through far stubs from sky.asm sky_apply: x_sky_build (sb_build), x_sky_patch (sb_patch).
;
; The list: each change is a WAIT in the right border of the line before it (h = 38) and MOVEs; picture line y is copper
; line y (our screen line y + 32). Two streams, each already in line order, are merged as they are emitted (no table,
; no sort): the sky's bands (colour 1: ramp k from line h(k+1), ramp n-1 on line 191, ramp 0 again at 224 for the
; next frame's top) and the bar's events (its 8 lines' colours 13 and 14, its X scroll on its top line, colour 14 and
; scroll 0 back on the line below it). On one line the sky's change comes first, then the bar's in that order (the
; palette before the scroll at the bar's top and bottom), as the old stable sort had them; one WAIT serves them all.
;
; The bar's 8 lines each hold their 4 colour bytes at a recorded copper address (sb_bara): a new fade or glint
; frame writes those 32 bytes (with the $44 register bytes between them written as they are) into the running
; list. The bar's scroll value likewise (cop_sxa, sky.asm sky_sx).

SB_COST     equ 8                       ; raster lines from a build's safety check to the copper's restart (measured 4.5)
SB_PCOST    equ 3                       ; and a colour patch's, from its check to its last write (measured 1.5)
SB_LATE     equ 8                       ; builds put off in a row before one waits for its window
SB_RAMP     equ 24                      ; sky colours at most
SB_BUF      equ SB_RAMP * 10 + 8 * 14 + 4 + 10 + 4 + 2       ; the longest list: bands + 191 + 224, the bar, the end

K_LINE      equ 0                       ; the bar's events: line B's colours (13, 14)
K_SX        equ 1                       ; its X scroll (the value patched by sky_sx)
K_BACK      equ 2                       ; colour 14 back as the palette has it
K_SX0       equ 3                       ; the X scroll 0 again

; the list again for cop_want / g_bar_line, and the bar's colours for msg_fade / cop_key, if that can be done now:
; with the copper stopped, at once; else only if the raster is past the running list's last change and the build
; can restart the copper before the first change of the old list or the new. Otherwise (the main loop came late)
; the old list stays another frame (its colours brought up to date), the build is tried again next frame, and after
; SB_LATE tries it waits for its window. MMU6 kept
sb_build:
        ld a,$56
        call rdreg
        push af
        nextreg $56,LT_ALF + 1
        call sb_vals                    ; the new list, in sb_buf: all before the copper is stopped
        call sb_init
        call sb_emit
        ld a,(cop_shown)
        inc a
        jr z,.go
        call sb_safe
        jr nc,.go
        ld hl,sb_late
        inc (hl)
        ld a,(hl)
        cp SB_LATE
        jr nc,.wait
        ld hl,(sb_defer)                ; (counted, for the tests)
        inc hl
        ld (sb_defer),hl
        pop af
        nextreg $56,a
        jp sb_patch                     ; (the old list's colours, if they changed)
.wait:  call sb_safe
        jr c,.wait
.go:    nextreg $62,0                   ; the copper stopped while its list changes
        ld hl,(pal + 2)                 ; colour 1 = ramp 0 now (no ramp: the level palette's), kept for sky_stop
        ld a,(SKY_RAMP)
        or a
        jr z,.nor
        ld hl,(SKY_RAMP + 2)
.nor:   ld (cop_r0),hl
        nextreg $43,%00010000
        nextreg $40,1
        ld a,l
        nextreg $44,a
        ld a,h
        nextreg $44,a
        nextreg $61,0                   ; the list from copper address 0: NR $60 selected, the bytes out
        ld hl,(sb_len)                  ; (outinb: out (c),(hl), HL + 1, BC kept; len & 7, then 8 at a time)
        ld a,l
        and 7
        push af
        srl h
        rr l
        srl h
        rr l
        srl h
        rr l
        ex de,hl
        ld hl,sb_buf
        ld bc,$243b
        ld a,$60
        out (c),a
        inc b
        pop af
        or a
        jr z,.o8
.o1:    outinb
        dec a
        jr nz,.o1
.o8:    ld a,d
        or e
        jr z,.run
.o:     outinb
        outinb
        outinb
        outinb
        outinb
        outinb
        outinb
        outinb
        dec de
        ld a,d
        or e
        jr nz,.o
.run:   nextreg $62,%11000000           ; run it, from the start of each frame
        xor a
        ld (sb_late),a
        ld (cop_dirty),a
        ld hl,cop_want                  ; what it shows now: its shape, colours, and where its values are
        ld de,cop_shown
        ld bc,3
        ldir
        ld a,(msg_fade)
        ld (cop_vs),a
        ld a,(cop_key)
        ld (cop_vs + 1),a
        ld hl,sb_nbara
        ld de,sb_bara
        ld bc,16
        ldir
        ld hl,(sb_nsxa)
        ld (cop_sxa),hl
        ld hl,(bar_sx)
        ld (cop_sxv),hl
        ld hl,(sb_nlast)
        ld (cop_last),hl
        ld hl,(sb_first)
        ld (cop_first),hl
        pop af
        nextreg $56,a
        ret

; the bar's colours written into the running list (the copper not stopped), unless the raster is on (or just above)
; the bar's lines: then nothing, and sky_apply tries again next frame
sb_patch:
        call sb_vals
        call sb_line                    ; HL = the raster line; on the bar's lines - 1 - SB_PCOST .. + 8: not now
        ld de,(cop_shown + 1)
        or a
        sbc hl,de
        ld de,1 + SB_PCOST
        add hl,de
        ld de,10 + SB_PCOST
        or a
        sbc hl,de
        ret c
.w:     ld hl,sb_bara
        ld de,cop_val
        ld b,8
.l:     ld a,(hl)
        nextreg $61,a
        inc hl
        ld a,(hl)
        or %11000000                    ; (the mode it runs in: not restarted)
        nextreg $62,a
        inc hl
        ld c,4
.c:     ld a,(de)
        nextreg $60,a
        inc de
        dec c
        jr z,.n
        nextreg $60,$44
        jr .c
.n:     djnz .l
.done:  ld a,(msg_fade)
        ld (cop_vs),a
        ld a,(cop_key)
        ld (cop_vs + 1),a
        ret

; -> HL = the raster line (NR $1E/$1F, read until the high byte holds still)
sb_line:
        ld a,$1e
        call rdreg
        ld h,a
        ld a,$1f
        call rdreg
        ld l,a
        ld a,$1e
        call rdreg
        cp h
        jr nz,sb_line
        ld a,h
        and 1
        ld h,a
        ret

; NC if a build may start now: either the raster is above the first change (the earlier of the old list's and the
; new's) by SB_COST lines, or it is past the old list's last change and the frame's end (311 lines at 50 Hz, 262 at
; 60: the fewest the timings have) is more than SB_COST lines before the first change of the next frame
sb_safe:
        ld hl,(sb_first)                ; DE = the first change's WAIT line, the earlier of the two
        ld de,(cop_first)
        or a
        sbc hl,de
        add hl,de
        jr nc,.f
        ex de,hl
.f:     call sb_line
        push hl
        ld bc,(cop_last)
        or a
        sbc hl,bc
        pop hl
        jr z,.head
        jr c,.head
        ld bc,311                       ; past the last change: the next frame's first, F + lines
        ld a,(nr05)
        and 4
        jr z,.n
        ld bc,262
.n:     ex de,hl
        add hl,bc
        ex de,hl
.head:  ld bc,SB_COST
        add hl,bc                       ; NC if line (- lines) + SB_COST <= F
        ex de,hl
        scf
        sbc hl,de                       ; F - (line + cost) - 1: carry if F < line + cost + 1
        ret

; cop_val: the bar's 8 lines' colours, 4 bytes each (13: RRRGGGBB, B; then 14, the text, faded by msg_fade), with
; the glint (cop_key: its band on line key - 1, +2 there and +1 either side, each channel at most 7), from tables
sb_vals:
        ld a,(msg_fade)                 ; the text's row: sb_ttab + fade * 24
        add a,a
        add a,a
        add a,a
        ld l,a
        ld h,0
        ld e,l
        ld d,h
        add hl,hl
        add hl,de
        ld de,sb_ttab
        add hl,de
        ld (sb_ftx),hl
        ld hl,cop_val
        ld b,0
.line:  ld a,(cop_key)                  ; C = the glint on line B
        ld c,0
        cp $ff
        jr z,.g
        dec a                           ; the band's line
        sub b
        jr nz,.g1
        ld c,2
        jr .g
.g1:    inc c
        cp 1
        jr z,.g
        cp -1
        jr z,.g
        dec c
.g:     push hl
        ld hl,sb_shade                  ; DE = (shade * 3 + glint) * 2
        ld e,b
        ld d,0
        add hl,de
        ld a,(hl)
        add a,c
        add a,a
        ld e,a
        pop hl
        push de
        ex de,hl                        ; the tube's
        ld bc,sb_btab
        add hl,bc
        ldi
        ldi
        ex (sp),hl
        ld bc,(sb_ftx)                  ; the text's
        add hl,bc
        ldi
        ldi
        pop hl
        ex de,hl
        ld a,l                          ; the next line: B again from cop_val's place
        sub cop_val & $ff
        rrca
        rrca
        ld b,a
        cp 8
        jr c,.line
        ret

sb_shade:   db 0 * 3, 0 * 3, 1 * 3, 2 * 3, 3 * 3, 2 * 3, 1 * 3, 0 * 3      ; each bar line's shade (x 3)

; the two streams' first events -> sb_first: the new list's first WAIT line
sb_init:
        ld hl,$ffff
        ld (sk_line),hl
        xor a
        ld (sb_bi),a
        ld a,(cop_want)
        or a
        jr z,.fst
        ld a,(SKY_RAMP)
        cp 2
        jr c,.fst
        cp SB_RAMP + 1                  ; (at most SB_RAMP colours: sb_buf's size; the levels have 3 to 21)
        jr c,.n
        ld a,SB_RAMP
.n:     sub 2
        ld (sk_cnt),a                   ; n - 2 bands, then the line 191 one
        ld hl,SKY_RAMP + 4              ; ramp 1
        ld (sk_ptr),hl
        ld hl,191
        ld a,1
        jr z,.st
        ld a,(SKY_RAMP + 1)             ; the first band from line 2h
        add a,a
        ld l,a
        ld h,0
        xor a
.st:    ld (sk_st),a
        ld (sk_line),hl
.fst:   ld hl,(sk_line)
        ld de,(g_bar_line)
        or a
        sbc hl,de
        add hl,de
        jr c,.f
        ex de,hl
.f:     dec hl
        ld (sb_first),hl
        ret

; the sky's next event (sk_line $FFFF: none left)
sk_adv:
        ld a,(sk_st)
        or a
        jr nz,.s1
        ld hl,(sk_ptr)                  ; the bands: the next ramp colour, h lines on
        inc hl
        inc hl
        ld (sk_ptr),hl
        ld hl,sk_cnt
        dec (hl)
        ld hl,191
        ld a,1
        jr z,.st
        ld a,(SKY_RAMP + 1)
        ld hl,(sk_line)
        add a,l
        ld l,a
        jr nc,.nc
        inc h
.nc:    ld (sk_line),hl
        ret
.s1:    dec a
        jr nz,.s2
        ld hl,SKY_RAMP + 2              ; ramp 0 at 224 (below the view) for the next frame's top
        ld (sk_ptr),hl
        ld hl,224
        ld a,2
        jr .st
.s2:    ld hl,$ffff
        ld a,3
.st:    ld (sk_st),a
        ld (sk_line),hl
        ret

;  the list into sb_buf (its copper addresses are offsets in it), the two streams merged by line (the sky's first on
; a line), then the end -> sb_len; sb_nbara, sb_nsxa, sb_nlast for it
sb_emit:
        ld de,sb_buf
        ld hl,$ffff
        ld (sb_prev),hl
.loop:  push de
        ld de,$ffff                     ; DE = the bar's next event's line
        ld a,(sb_bi)
        cp SB_NBEV
        jr nc,.b
        ld c,a
        add a,a
        add a,c
        ld c,a
        ld b,0
        ld hl,sb_bev
        add hl,bc
        ld e,(hl)
        ld d,0
        ld hl,(g_bar_line)
        add hl,de
        ex de,hl
.b:     ld hl,(sk_line)
        ld a,h
        and l
        and d
        and e
        inc a
        jr z,.end
        or a
        sbc hl,de
        add hl,de
        jr z,.sky
        jr c,.sky
        ex de,hl                        ; the bar's
        pop de
        call sb_wait
        call sb_bar
        ld hl,sb_bi
        inc (hl)
        jr .loop
.sky:   pop de
        call sb_wait
        ld hl,sb_msky                   ; MOVE NR $43, the first Layer 2 palette; $40 entry 1; $44 twice
        ld bc,5
        ldir
        ld hl,(sk_ptr)
        ldi
        ld a,$44
        ld (de),a
        inc de
        ldi
        call sk_adv
        jr .loop
.end:   pop de
        ld a,$ff                        ; the end: wait for a line that never comes
        ld (de),a
        inc de
        ld (de),a
        inc de
        ex de,hl
        ld de,sb_buf
        or a
        sbc hl,de
        ld (sb_len),hl
        ld hl,(sb_prev)                 ; the last change's WAIT line
        dec hl
        ld (sb_nlast),hl
        ret

sb_msky:    db $43, %00010000, $40, 1, $44

; HL = an event's line, DE -> the list: a WAIT for the line before it, unless the last event was on the same line
sb_wait:
        push de
        ld de,(sb_prev)
        or a
        sbc hl,de
        add hl,de
        pop de
        ret z
        ld (sb_prev),hl
        dec hl                          ; WAIT: 1, h (6 bits) = 38 (x 304, past the 320 view), line - 1 (9 bits)
        ld a,h
        and 1
        or $80 | (38 << 1)
        ld (de),a
        inc de
        ld a,l
        ld (de),a
        inc de
        ret

; the bar's event sb_bi: its MOVEs at DE (DE past them)
sb_bar:
        ld a,(sb_bi)
        ld c,a
        add a,a
        add a,c
        ld c,a
        ld b,0
        ld hl,sb_bev + 1
        add hl,bc
        ld a,(hl)                       ; the kind
        inc hl
        ld c,(hl)                       ; its argument
        cp K_SX
        jr z,.sx
        cp K_SX0
        jr z,.sx0
        ld hl,sb_mpal                   ; the tilemap's palette, entry 13 or 14
        ldi
        ldi
        ldi
        inc bc
        inc bc
        inc bc
        cp K_BACK
        jr z,.back
        ld a,13                         ; line C: entries 13 (background) and 14 (text, faded); the 4 values recorded
        ld (de),a
        inc de
        ld a,c
        add a,a
        ld l,a
        ld h,0
        push hl
        ld bc,sb_nbara
        add hl,bc
        push de                         ; (the first value's copper address: DE + 1 - sb_buf)
        ex de,hl
        ld bc,1 - sb_buf
        add hl,bc
        ex de,hl
        ld (hl),e
        inc hl
        ld (hl),d
        pop de
        pop hl
        add hl,hl
        ld bc,cop_val
        add hl,bc
        ld b,4
.v:     ld a,$44
        ld (de),a
        inc de
        ld a,(hl)
        ld (de),a
        inc de
        inc hl
        djnz .v
        ret
.back:  ld a,14                         ; colour 14 as the level's palette has it
        ld (de),a
        inc de
        ld hl,pal + 28
        ld a,$44
        ld (de),a
        inc de
        ldi
        ld (de),a
        inc de
        ldi
        ret
.sx:    ld hl,1 - sb_buf                ; MOVE NR $2F (its value at + 1: sky_sx), $30: the bar's scroll
        add hl,de
        ld (sb_nsxa),hl
        ld hl,(bar_sx)
        ld c,l
        ld a,h
        jr .s
.sx0:   xor a                           ; and 0 below the bar
        ld c,a
.s:     ex de,hl
        ld (hl),$2f
        inc hl
        ld (hl),a
        inc hl
        ld (hl),$30
        inc hl
        ld (hl),c
        inc hl
        ex de,hl
        ret

sb_mpal:    db $43, %00110000, $40

SB_NBEV     equ 11
sb_bev:     db 0, K_LINE, 0,  0, K_SX, 0                ; (line from the bar's top, kind, argument)
            db 1, K_LINE, 1,  2, K_LINE, 2,  3, K_LINE, 3,  4, K_LINE, 4
            db 5, K_LINE, 5,  6, K_LINE, 6,  7, K_LINE, 7
            db 8, K_BACK, 0,  8, K_SX0, 0
            ASSERT $ - sb_bev == SB_NBEV * 3

; the bar's colours (ST colours: tube $010 $010 $021 $030 $041 $030 $021 $010, text $320 $320 $532 $754
; $765 $754 $532 $320), each channel + the glint (at most 7), the text's then x fade / 10 rounded as the original
sb_btab:                                ; the tube's colours [shade 0-3][glint 0-2]: RRRGGGBB, B ($010 $021 $030 $041)
            db $04, $00, $28, $01, $4D, $00, $08, $01, $2D, $00, $51, $01, $0C, $00, $30, $01, $55, $00, $10, $01, $35, $00, $59, $01
sb_ttab:                                ; the text's [fade 0-10][shade 0-3][glint 0-2] ($320 $532 $754 $765, x fade / 10)
            db $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00
            db $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $20, $00, $20, $00, $20, $00, $24, $00, $20, $00, $24, $00, $24, $01
            db $20, $00, $24, $00, $24, $00, $24, $00, $24, $01, $24, $01, $24, $01, $24, $01, $24, $01, $24, $01, $24, $01, $24, $01
            db $24, $00, $24, $00, $44, $01, $44, $01, $44, $01, $48, $01, $48, $01, $49, $00, $49, $00, $49, $00, $49, $00, $49, $00
            db $24, $00, $44, $00, $48, $01, $44, $01, $48, $01, $69, $00, $69, $00, $69, $00, $6D, $00, $69, $00, $6D, $00, $6D, $01
            db $44, $00, $48, $01, $68, $01, $68, $01, $69, $00, $8D, $00, $8D, $00, $8D, $01, $91, $01, $8D, $01, $91, $01, $92, $00
            db $44, $00, $48, $01, $68, $01, $68, $01, $89, $00, $8D, $00, $8D, $00, $91, $01, $92, $00, $91, $01, $92, $00, $92, $00
            db $44, $00, $68, $01, $8C, $01, $88, $01, $8D, $00, $B1, $01, $B1, $01, $B2, $00, $B6, $00, $B2, $00, $B6, $00, $B6, $01
            db $48, $00, $68, $01, $8D, $00, $89, $00, $AD, $00, $D1, $01, $D1, $01, $D6, $00, $DA, $01, $D6, $00, $DA, $01, $DB, $00
            db $68, $00, $8C, $01, $B1, $00, $AD, $00, $B1, $01, $D6, $00, $D6, $00, $D6, $01, $DA, $01, $D6, $01, $DA, $01, $DB, $00
            db $68, $00, $8C, $01, $B1, $00, $AD, $00, $D1, $01, $F6, $00, $F6, $00, $FA, $01, $FF, $00, $FA, $01, $FF, $00, $FF, $01
            ASSERT $ - sb_ttab == 11 * 24

sb_bara:    ds 16                       ; the copper addresses of the bar lines' first colour byte (the running list)
sb_nbara:   ds 16                       ; the same in sb_buf's list, its scroll value's, its last WAIT line
sb_nsxa:    dw 0
sb_nlast:   dw 0
sb_len:     dw 0                        ; bytes in sb_buf
sb_buf:     ds SB_BUF                   ; the new list
cop_val:    ds 32                       ; their colours (sb_vals)
sb_ftx:     dw 0                        ; the text's sb_ttab row
sb_prev:    dw 0                        ; the line of the last event emitted
sb_first:   dw 0                        ; the new list's first WAIT line
sb_bi:      db 0                        ; the bar's next event
sk_line:    dw 0                        ; the sky's next event: its line ($FFFF: none), colour, bands left, stage
sk_ptr:     dw 0
sk_cnt:     db 0
sk_st:      db 0
cop_first:  dw 0                        ; the running list's first and last WAIT lines
cop_last:   dw 0
sb_late:    db 0                        ; builds put off in a row
sb_defer:   dw 0                        ; builds put off (tests)
