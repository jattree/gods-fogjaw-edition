; Test builds (ASMDEFS=-DSPRTRACE; page 84 after waves.asm, through far.asm x_spt_pass): after each pass's
; spr_commit, the pass to JNEXT's magic port SPT_PORT (--magic-port 0x1237, hex): $5A, the draw list's length, then
; each entry's x, y, frame (words) and cells (+7: 0 if not drawn; not its pattern number, which a build is free to
; choose), then the hero (x, y), the game camera (x, y), rnd_seed, rnd_seed2 (words), the score (4 bytes), energy,
; lives, the dots. scripts/spr_trace.py compares two runs.
        IFDEF SPRTRACE
SPT_PORT    equ $1237
@spt_pass:
        push af
        push bc
        push de
        push hl
        ld bc,SPT_PORT
        ld a,$5a
        out (c),a
        ld a,(spr_n)
        out (c),a
        or a
        jr z,.st
        ld e,a
        ld hl,spr_list
.e:     ld d,6
.b:     ld a,(hl)
        out (c),a
        inc hl
        dec d
        jr nz,.b
        inc hl
        ld a,(hl)
        out (c),a
        ld a,9
        add hl,a
        dec e
        jr nz,.e
.st:    ld hl,spt_vars
        ld e,spt_n
.v:     push hl
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        ld a,(hl)
        out (c),a
        pop hl
        inc hl
        inc hl
        dec e
        jr nz,.v
        pop hl
        pop de
        pop bc
        pop af
        ret
spt_vars:   dw h_x, h_x + 1, h_y, h_y + 1, c_x, c_x + 1, c_y, c_y + 1, rnd_seed, rnd_seed + 1, rnd_seed2
            dw rnd_seed2 + 1, g_score, g_score + 1, g_score + 2, g_score + 3, g_energy, g_lives, dot_n
spt_n       equ ($ - spt_vars) / 2
        ENDIF
