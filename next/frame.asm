; The frame round the picture: NR $4A, the colour the Next shows where no layer draws (on HDMI the band of the
; signal round the 320 x 256 picture, on a display that shows it; black otherwise). In play some sound effects
; light it (fx_flash, from sfx.asm's sfx: FX_TAB): it brightens a level a frame (0-7, each component scaled by
; level / 7: fx_s8, fx_s4) to the effect's colour, then fades a level every few frames, so a flash swells and
; ebbs rather than blinks (fx_frame, each frame from music_frame). While paused the copper owns it (pzfx.asm).
; The options' BORDER FLASH OFF (opt_noflash, gods.cfg byte 3): fx_flash lights none, and fx_frame puts out one
; that is lit (chosen in mid flash, or a saved game's flash on CONTINUE), so the frame stays black in play.

; FX_TAB: effect (as sfx takes it), colour (RRRGGGBB), frames a level on the way down
FX_TAB:     db 101, $e0, 5              ; the hero hurt: red
            db 18, $c0, 12              ; the hero's death cry: deep red, slowly
            db 6, $f8, 5                ; an item or treasure picked up: gold
            db 28, $f8, 6               ; a special item
            db 25, $1c, 6               ; energy potion: green
            db 26, $1c, 8               ; the big one
            db 27, $ff, 8               ; an extra life: white
            db 4, $ec, 3                ; an explosion (a monster killed): orange
            db 30, $fc, 8               ; a guardian's big explosions
            db 5, $1f, 6                ; teleport: cyan
            db 33, $f8, 10              ; the level's tally fanfares: gold
            db 34, $f8, 10
            db $ff

; A = an effect about to play: its flash, if it has one and nothing slower is lit (A, BC, DE, HL kept). It swells
; from the level the frame is at, so flashes in a row run on smoothly
fx_flash:
        push hl
        push bc
        ld b,a
        ld a,(opt_noflash)              ; BORDER FLASH OFF (options.asm): none
        or a
        jr nz,.done
        ld hl,FX_TAB
.f:     ld a,(hl)
        cp $ff
        jr z,.done
        cp b
        jr z,.found
        inc hl
        inc hl
        inc hl
        jr .f
.found: inc hl
        ld c,(hl)                       ; colour
        inc hl
        ld a,(fx_lvl)                   ; a slower flash still lit: it stays
        or a
        jr z,.set
        ld a,(fx_rate)
        cp (hl)
        jr z,.set
        jr nc,.done
.set:   ld a,(hl)
        ld (fx_rate),a
        ld a,c
        ld (fx_tgt),a
        ld a,1
        ld (fx_up),a
.done:  ld a,b
        pop bc
        pop hl
        ret

; each frame: up a level while swelling, then down a level every fx_rate frames; the colour out
fx_frame:
        ld a,(opt_noflash)              ; BORDER FLASH OFF with a flash lit: out at once
        or a
        jr z,.on
        ld hl,(fx_lvl)                  ; (L its level, H fx_up)
        ld a,h
        or l
        ret z
        ld hl,0
        ld (fx_lvl),hl
        jr fx_out
.on:    ld a,(fx_up)
        or a
        jr z,.down
        ld a,(fx_lvl)
        cp 7                            ; (already full: a flash on a lit frame)
        jr nc,.top
        inc a
        ld (fx_lvl),a
        cp 7
        jr c,fx_out
.top:   xor a
        ld (fx_up),a
        ld a,(fx_rate)
        ld (fx_cnt),a
        jr fx_out
.down:  ld a,(fx_lvl)
        or a
        ret z
        ld hl,fx_cnt
        dec (hl)
        ret nz
        ld a,(fx_rate)
        ld (hl),a
        ld hl,fx_lvl
        dec (hl)
        ; fall through

; fx_tgt at fx_lvl to NR $4A (fx_col), unless the pause's copper bars have it
fx_out:
        ld a,(fx_lvl)
        ld c,a
        ld b,0
        ld a,(fx_tgt)                   ; R: fx_s8[RRR x 8 + level]
        and $e0
        rrca
        rrca
        or c
        ld e,a
        ld d,b
        ld hl,fx_s8
        add hl,de
        ld a,(hl)
        rrca
        rrca
        rrca
        ld e,a                          ; (E = R << 5)
        ld a,(fx_tgt)                   ; G
        and $1c
        add a,a
        or c
        push de
        ld e,a
        ld d,b
        ld hl,fx_s8
        add hl,de
        ld a,(hl)
        add a,a
        add a,a
        pop de
        or e
        ld e,a
        ld a,(fx_tgt)                   ; B: fx_s4[BB x 8 + level]
        and 3
        add a,a
        add a,a
        add a,a
        or c
        ld c,a
        ld hl,fx_s4
        add hl,bc
        ld a,(hl)
        or e
        ld (fx_col),a
        ld a,(pz_on)
        or a
        ret nz
        ld a,(fx_col)
        nextreg $4a,a
        ret

fx_s8:      ; round(c x level / 7): [component 0-7][level 0-7]
            db 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1
            db 0, 0, 1, 1, 1, 1, 2, 2, 0, 0, 1, 1, 2, 2, 3, 3
            db 0, 1, 1, 2, 2, 3, 3, 4, 0, 1, 1, 2, 3, 4, 4, 5
            db 0, 1, 2, 3, 3, 4, 5, 6, 0, 1, 2, 3, 4, 5, 6, 7
fx_s4:      ; the same for blue's 2 bits: [0-3][level 0-7]
            db 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1
            db 0, 0, 1, 1, 1, 1, 2, 2, 0, 0, 1, 1, 2, 2, 3, 3

pzx_live:   db 0                        ; the pause's copper bars are running (pzfx.asm)
fx_col:     db 0                        ; the frame's colour now
fx_tgt:     db 0                        ; the flash's colour at full
fx_lvl:     db 0                        ; its level, 0 (black) - 7
fx_up:      db 0                        ; 1 while it swells
            ASSERT fx_up == fx_lvl + 1
fx_rate:    db 1                        ; frames a level on the way down
fx_cnt:     db 1
    IFDEF PZXTIME
pzx_r0:     dw 0                        ; (test builds: the raster line at pzfx_frame's start and end; fixed memory so a
pzx_r1:     dw 0                        ; JNEXT script can read them); r1 after the drawing, r2 at the end
pzx_r2:     dw 0
    ENDIF
