; The pause's demo (page PG_ITEMS, after familiar.asm; far stubs x_pzfx_on, x_pzfx_frame, x_pzfx_off from pause.asm):
; while the game is paused, Amiga copper bars behind the panel. Layer 2 (the frozen playfield) and the sprites are
; hidden, so everything but the panel (on the tilemap) shows NR $4A, the colour where no layer draws, which also
; fills the HDMI frame beyond the picture on a display that shows it. The copper changes NR $4A every two lines: four
; bars, 30 lines each (red, gold, green, blue, a shine in the middle), snaking up and down on a sine, the nearer ones
; drawn over the further (their depth the cosine). The playfield comes back exactly as it was (nothing drew on it).
;
; The list: the running one (skyb.asm's sb_buf, built for the pause just before: the sky's bands on the frozen
; playfield) merged with a block per two lines, WAIT (line - 1, h 44: past the right edge of the frame, before the
; next line's left edge) and MOVE NR $4A; the first block is a MOVE at the list's start (the frame's first lines).
; Copper line c is screen line c + 32 (wrapping at the frame's end). Each frame the colours are worked out by screen
; line and written into the running list's MOVEs (their addresses in pzx_addr), just after the frame interrupt.

PZX_H       equ 15                      ; a bar's height in blocks
PZX_SCR     equ 144                     ; blocks of the screen and its HDMI frame, 2 lines each: screen lines -16 .. 271
PZX_WAITH   equ 44
PZX_K50     equ 132                     ; the first block the display shows: copper line 264 at 50 Hz (16 lines above
PZX_K60     equ 119                     ; the picture), 238 at 60 Hz (8 lines into it: the rest is cropped). The frame
                                        ; interrupt comes at 248 (50 Hz) or 224 (60), and the update reaches each
                                        ; block before the raster does (JNEXT: 255-275, 231-248)

pzfx_on:
        ld a,$69                        ; Layer 2 hidden (the frozen playfield) ...
        call rdreg
        ld (pzx_69),a
        and $7f
        nextreg $69,a
        ld a,$15                        ; ... and the sprites: round the panel only the bars
        call rdreg
        and %11111110
        nextreg $15,a
        ld a,$57
        call rdreg
        push af
        nextreg $57,PG_LOGIC            ; sb_buf in MMU7
        ld hl,310                       ; the last block's line: 310 (50 Hz), 260 (60 Hz)
        ld a,(nr05)
        and 4
        jr z,.hz
        ld hl,260
.hz:    ld (pzx_last),hl
        nextreg $62,0                   ; the copper stopped while its list is written
        nextreg $61,0
        ld bc,$243b
        ld a,$60
        out (c),a
        inc b                           ; BC = $253B: the list's bytes from address 0
        ld hl,0
        ld (pzx_pos),hl
        ld ix,pzx_addr
        ld a,$4a                        ; block 0: a MOVE at the start
        call pzx_out
        call pzx_val
        ld hl,2
        ld (pzx_line),hl
        ld hl,sb_buf + $8000
.loop:  ld a,(hl)                       ; sb_buf's next WAIT line (DE), $FFFF at its end
        ld d,a
        inc hl
        ld e,(hl)
        dec hl
        cp $ff
        jr z,.mine
        ld a,d
        and 1
        ld d,a
        push hl                         ; mine first if its WAIT line (pzx_line - 1) is earlier
        ld hl,(pzx_line)
        dec hl
        or a
        sbc hl,de
        pop hl
        jr c,.mine
.sb:    ld a,(hl)                       ; sb_buf's WAIT and the MOVEs after it
        inc hl
        call pzx_out
        ld a,(hl)
        inc hl
        call pzx_out
.mv:    ld a,(hl)
        bit 7,a
        jr nz,.loop
        inc hl
        call pzx_out
        ld a,(hl)
        inc hl
        call pzx_out
        jr .mv
.mine:  push hl                         ; my next block, if there is one left
        ld hl,(pzx_last)
        ld de,(pzx_line)
        or a
        sbc hl,de
        pop hl
        jr c,.rest
        dec de                          ; WAIT line - 1, h
        ld a,d
        and 1
        or $80 | (PZX_WAITH << 1)
        call pzx_out
        ld a,e
        call pzx_out
        ld a,$4a
        call pzx_out
        call pzx_val
        ex de,hl
        inc hl
        inc hl
        inc hl
        ld (pzx_line),hl
        ex de,hl
        jr .loop
.rest:  ld a,(hl)                       ; mine all out: the rest of sb_buf (its end marker included)
        cp $ff
        jr z,.end
        jr .sb
.end:   ld a,$ff                        ; (also a WAIT that never comes)
        call pzx_out
        ld a,$ff
        call pzx_out
        ld (pzx_ae),ix
        call pzx_order
        ld a,1
        ld (pzx_live),a
        call pzfx_frame                 ; the bars' colours, then the copper on
        nextreg $62,%11000000
        pop af
        nextreg $57,a
        ret

; A out to the list (BC = $253B), its address counted
pzx_out:
        out (c),a
        push hl
        ld hl,(pzx_pos)
        inc hl
        ld (pzx_pos),hl
        pop hl
        ret

; a block's value: its address recorded (IX), a 0 written for now
pzx_val:
        push hl
        ld hl,(pzx_pos)
        ld (ix + 0),l
        ld (ix + 1),h
        inc ix
        inc ix
        pop hl
        xor a
        jr pzx_out

; each paused frame, just after the frame interrupt: the bars moved, their colours into the list
pzfx_frame:
    IFDEF PZXTIME
        call pzx_rline
        ld (pzx_r0),hl
    ENDIF
        ld hl,pzx_t
        inc (hl)
        ld hl,pzx_scr                   ; black, then the bars from the furthest
        ld de,pzx_scr + 1
        ld bc,PZX_SCR - 1
        ld (hl),0
        ldir
        ld b,4                          ; each bar's angle (t x 3 + 26 i) and depth (its cosine)
        ld ix,pzx_bars
        ld c,0
.ang:   ld a,(pzx_t)
        ld e,a
        add a,a
        add a,e
        add a,c
        ld (ix + 0),a
        add a,64
        ld e,a
        ld d,0
        ld hl,pzx_sin
        add hl,de
        ld a,(hl)
        add a,$80                       ; (unsigned for the compare)
        ld (ix + 1),a
        ld (ix + 2),0                   ; not drawn
        inc ix
        inc ix
        inc ix
        ld a,c
        add a,26
        ld c,a
        djnz .ang
        ld b,4
.draw:  push bc                         ; the furthest not yet drawn
        ld ix,pzx_bars
        ld iy,0
        ld c,$ff                        ; (the lowest depth so far + 1)
        ld e,0                          ; its number
        ld b,4
        ld d,0
.find:  ld a,(ix + 2)
        or a
        jr nz,.nx
        ld a,(ix + 1)
        cp c
        jr nc,.nx
        ld c,a
        ld e,d
        push ix
        pop iy
.nx:    inc ix
        inc ix
        inc ix
        inc d
        djnz .find
        ld (iy + 2),1
        ld a,(iy + 0)                   ; its top: 64 + sin
        ld l,a
        ld h,0
        ld bc,pzx_sin
        add hl,bc
        ld a,(hl)
        add a,64
        ld l,a
        ld h,0
        ld bc,pzx_scr
        add hl,bc
        ex de,hl                        ; DE -> the screen's blocks, L = its number
        ld a,l
        add a,a                         ; x 15
        add a,a
        add a,a
        add a,a
        sub l
        ld l,a
        ld h,0
        ld bc,pzx_grad
        add hl,bc
        ld bc,PZX_H
        ldir
        pop bc
        djnz .draw
    IFDEF PZXTIME
        call pzx_rline
        ld (pzx_r1),hl
    ENDIF
        ld hl,pzx_tab                   ; into the list, in the order the raster shows them (pzx_order)
        ld a,(pzx_n)
        ld b,a
        ld d,0
.up:    ld a,(hl)                       ; the MOVE's value address
        inc hl
        nextreg $61,a
        ld a,(hl)
        inc hl
        nextreg $62,a                   ; (with the mode the copper has: it runs on)
        ld e,(hl)                       ; its 2 lines' colour
        inc hl
        push hl
        ld hl,pzx_scr
        add hl,de
        ld a,(hl)
        pop hl
        nextreg $60,a
        djnz .up
    IFDEF PZXTIME
        call pzx_rline
        ld (pzx_r2),hl
    ENDIF
        ret

; pzx_tab from pzx_addr: each block's value address (high byte with the copper's mode) and its 2 lines' place in
; pzx_scr (PZX_SCR, a black byte, if off the screen and its frame), in the order the raster meets them: from the
; frame above the picture (copper lines past the screen's bottom frame) to the end, then from copper line 0
pzx_order:
        ld hl,(pzx_ae)                  ; blocks
        ld de,pzx_addr
        or a
        sbc hl,de
        srl h
        rr l
        ld a,l
        ld (pzx_n),a
        ld de,pzx_tab
        ld b,a
        ld c,0                          ; block k, from the first shown
        ld hl,PZX_K50
        ld a,(nr05)
        and 4
        jr z,.k
        ld l,PZX_K60
.k:     ld a,l                          ; k past the last: from 0
        cp b
        jr c,.in
        ld l,0
.in:    push hl
        push bc
        ld c,l                          ; its address
        ld h,0
        add hl,hl
        ld a,l
        add a,low pzx_addr
        ld l,a
        ld a,h
        adc a,high pzx_addr
        ld h,a
        ld a,(hl)
        ld (de),a
        inc de
        inc hl
        ld a,(hl)
        or %11000000
        ld (de),a
        inc de
        ld l,c                          ; its screen line s = 2k + 32, less the frame's lines past 271
        ld h,0
        add hl,hl
        ld bc,32
        add hl,bc
        push de
        ld de,272
        or a
        sbc hl,de
        add hl,de
        jr c,.s
        ld de,(pzx_last)
        or a
        sbc hl,de
        dec hl
        dec hl
.s:     ld de,16                        ; its place (s + 16) / 2, if 0 <= s + 16 < 288
        add hl,de
        ld a,PZX_SCR
        bit 7,h
        jr nz,.c
        ld de,288
        or a
        sbc hl,de
        add hl,de
        ld a,PZX_SCR
        jr nc,.c
        srl h
        rr l
        ld a,l
.c:     pop de
        ld (de),a
        inc de
        pop bc
        pop hl
        inc l
        inc c
        ld a,c
        cp b
        jr c,.k
        ret

; the pause over: the clip windows whole again, the frame back to the flash's colour (pause.asm then builds the
; game's list again)
pzfx_off:
        xor a
        ld (pzx_live),a
        ld a,(pzx_69)                   ; Layer 2 back (pause.asm sets the sprites' NR $15 again)
        nextreg $69,a
        ld a,(fx_col)
        nextreg $4a,a
        ret

pzx_t:      db 0                        ; frames paused (the bars' time)
pzx_69:     db 0                        ; NR $69 as the game had it (Layer 2 on)
    IFDEF PZXTIME
pzx_rline:                              ; HL = the raster line (as skyb.asm sb_line)
        ld a,$1e
        call rdreg
        ld h,a
        ld a,$1f
        call rdreg
        ld l,a
        ld a,$1e
        call rdreg
        cp h
        jr nz,pzx_rline
        ld a,h
        and 1
        ld h,a
        ret
    ENDIF
pzx_pos:    dw 0                        ; the list's next address while it is written
pzx_line:   dw 0                        ; the next block's line
pzx_last:   dw 0                        ; the last block's line (the frame's lines - 2)
pzx_ae:     dw 0                        ; pzx_addr's end
pzx_n:      db 0                        ; blocks
pzx_bars:   ds 4 * 3                    ; per bar: angle, depth + $80, drawn
pzx_addr:   ds 2 * 160                  ; the blocks' value addresses in the copper's list
pzx_scr:    ds PZX_SCR + 1              ; the colour of each 2 lines, screen lines -16 .. 271; then a black one
pzx_tab:    ds 3 * 160                  ; per block, in the raster's order: value address (low, high + mode), place
pzx_sin:    ; 56 x sin(2 pi i / 256), signed: a bar's top = 64 + this, in 2-line blocks
            db $00, $01, $03, $04, $05, $07, $08, $0A, $0B, $0C, $0E, $0F, $10, $12, $13, $14
            db $15, $17, $18, $19, $1A, $1C, $1D, $1E, $1F, $20, $21, $22, $24, $25, $26, $27
            db $28, $29, $29, $2A, $2B, $2C, $2D, $2E, $2F, $2F, $30, $31, $31, $32, $33, $33
            db $34, $34, $35, $35, $36, $36, $36, $37, $37, $37, $37, $38, $38, $38, $38, $38
            db $38, $38, $38, $38, $38, $38, $37, $37, $37, $37, $36, $36, $36, $35, $35, $34
            db $34, $33, $33, $32, $31, $31, $30, $2F, $2F, $2E, $2D, $2C, $2B, $2A, $29, $29
            db $28, $27, $26, $25, $24, $22, $21, $20, $1F, $1E, $1D, $1C, $1A, $19, $18, $17
            db $15, $14, $13, $12, $10, $0F, $0E, $0C, $0B, $0A, $08, $07, $05, $04, $03, $01
            db $00, $FF, $FD, $FC, $FB, $F9, $F8, $F6, $F5, $F4, $F2, $F1, $F0, $EE, $ED, $EC
            db $EB, $E9, $E8, $E7, $E6, $E4, $E3, $E2, $E1, $E0, $DF, $DE, $DC, $DB, $DA, $D9
            db $D8, $D7, $D7, $D6, $D5, $D4, $D3, $D2, $D1, $D1, $D0, $CF, $CF, $CE, $CD, $CD
            db $CC, $CC, $CB, $CB, $CA, $CA, $CA, $C9, $C9, $C9, $C9, $C8, $C8, $C8, $C8, $C8
            db $C8, $C8, $C8, $C8, $C8, $C8, $C9, $C9, $C9, $C9, $CA, $CA, $CA, $CB, $CB, $CC
            db $CC, $CD, $CD, $CE, $CF, $CF, $D0, $D1, $D1, $D2, $D3, $D4, $D5, $D6, $D7, $D7
            db $D8, $D9, $DA, $DB, $DC, $DE, $DF, $E0, $E1, $E2, $E3, $E4, $E6, $E7, $E8, $E9
            db $EB, $EC, $ED, $EE, $F0, $F1, $F2, $F4, $F5, $F6, $F8, $F9, $FB, $FC, $FD, $FF
pzx_grad:   ; the bars' colours, RRRGGGBB, 15 blocks each: red, gold, green, blue (a white shine in the middle)
            db $20, $40, $80, $A4, $C4, $ED, $F2, $F6, $F2, $ED, $C4, $A4, $80, $40, $20, $24
            db $48, $8C, $B0, $D5, $FD, $FE, $FE, $FE, $FD, $D5, $B0, $8C, $48, $24, $04, $08
            db $10, $35, $39, $7D, $9E, $BE, $9E, $7D, $39, $35, $10, $08, $04, $00, $05, $2A
            db $2A, $4F, $77, $BB, $BF, $BB, $77, $4F, $2A, $2A, $05, $00
