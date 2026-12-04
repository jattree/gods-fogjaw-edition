; Sprites for everything (hero, items, shots, monsters, effects), numbered as the game's global frame list
; (scripts/sprites.py: frames 0-447 in /gods/data/sprfix.gsp, the level's monsters 448+ and its moving blocks 740+ in
; sprlevN.gsp, the guardian 600-739 in sprgrdN.gsp; each file starts with its frame table, 4 bytes a frame: columns,
; rows, first pattern).
;
; Each game pass: spr_begin, then every system adds what it draws with spr_add (world position, frame), in the game's
; drawing order (later = on top); spr_commit puts each distinct frame's 16x16 4-bit patterns into the pattern half
; not on screen. Each display frame spr_show (after the frame interrupt) switches to that half when a new set is
; ready and writes the attributes at the shown camera, so the sprites move with the scroll every frame.

SPR_FIX_PAGE equ 46                     ; sprfix.gsp: table page, then 15 pattern pages
SPR_LEV_PAGE equ 71                     ; sprlevN.gsp: 1 + 7
SPR_GRD_PAGE equ 86                     ; sprgrdN.gsp: 1 + 9
SPR_LEV_FIRST equ 448
SPR_GRD_FIRST equ 600
SPR_BLK_FIRST equ 740
SPR_KPR_FIRST equ 940                   ; the shopkeeper's walk (keeper.asm): 16 frames, patterns in pages 93-94
KPR_PAGE    equ SPR_GRD_PAGE + 7        ; (its patterns from $1000: 32 + 6 n)
SPR_MAX     equ 48                      ; draw list entries a pass
SPR_HW      equ 112                     ; hardware sprites used at most (the dots may take the rest)
SPR_DOTPAT  equ 127                     ; the dot pattern (never one of a frame's: each half holds 63)
SPR_DOTMAX  equ 40
SPR_ES      equ 16                      ; bytes a draw list entry (see spr_list)
SPR_LINT50  equ 248                      ; the raster line (NR $1E, $1F) of the frame interrupt at 50 / 60 Hz (spr_room)
SPR_LINT60  equ 224

; a new pass: empty the draw list
spr_begin:
        xor a
        ld (spr_n),a
        ld (dot_n),a
        ld hl,spr_list
        ld (spr_wp),hl
        ret

; HL = world x, DE = world y, BC = frame: draw it this pass (ignored when the list is full). BC is lost.
; (For the smooth movement, sm_match: the entry also keeps who added it: the return address and code page, and the
; caller's IX, which most drawing loops hold their object's record in.)
spr_add:
        ld a,(spr_n)
        cp SPR_MAX
        ret nc
        inc a
        ld (spr_n),a
        push ix
        push hl
        ld ix,(spr_wp)
        ld (ix + 0),l
        ld (ix + 1),h
        ld (ix + 2),e
        ld (ix + 3),d
        ld (ix + 4),c
        ld (ix + 5),b
        xor a
        ld (ix + 7),a
        ld (ix + 12),a                  ; no glide unless sm_match finds it last pass
        ld (ix + 13),a
        ld (ix + 14),a
        ld hl,4                         ; the call site: return address, the low byte xor the code page
        add hl,sp
        ld c,(hl)
        inc hl
        ld b,(hl)
        ld a,(cur_p3)
        xor c
        ld (ix + 8),a
        ld (ix + 9),b
        pop hl
        pop bc                          ; the caller's IX
        push bc
        ld (ix + 10),c
        ld (ix + 11),b
        ld bc,SPR_ES
        add ix,bc
        ld (spr_wp),ix
        pop ix
        ret

; HL = world x, DE = world y: a 2x2 dot of colour 7 this pass (the world 1 guardian's sparks), over the sprites. BC lost
dot_add:
        ld a,(dot_n)
        cp SPR_DOTMAX
        ret nc
        inc a
        ld (dot_n),a
        push hl
        dec a
        add a,a
        add a,a
        ld hl,dot_list
        add hl,a
        pop bc
        ld (hl),c
        inc hl
        ld (hl),b
        inc hl
        ld (hl),e
        inc hl
        ld (hl),d
        ret

; end of pass: patterns for the draw list into the hidden half (sprcache.asm, page PG_WAVES2: what the half holds
; already is not sent again), the dot's pattern first (cheap enough to send each pass that has dots)
spr_commit:
        IFDEF FPROF
        call fp_c0
        call spr_commit0
        jp fp_c1
spr_commit0:
        ENDIF
        ld a,(dot_n)
        or a
        jr z,.nodot
        ld a,SPR_DOTPAT / 2 | $80
        ld bc,$303b
        out (c),a
        ld hl,dot_pat
        ld bc,$805b
        otir
.nodot:
        IFDEF SPRTRACE
        call x_sc_commit
        jp x_spt_pass
        ELSE
        jp x_sc_commit
        ENDIF

; each display frame's end (viewer.asm work_lines): the shown set's frames into the hidden half, while the frame
; has time (sprcache.asm sc_idle); nothing while a committed set waits for spr_show
spr_idle:
        ld a,(spr_ready)
        or a
        ret nz
        ld a,(hud_pend)                 ; (the jars the last pass redraws: hud.asm hud_late)
        or a
        call nz,x_hud_late
        ld a,(spr_pw)
        or a
        ret z
        jp x_sc_idle

; sprite data may have changed (a file loaded, a new screen, a resume): sprcache.asm's records are dropped
spr_flush:
        ld hl,spr_gen
        inc (hl)
        ret

; C = patterns about to be uploaded -> carry if this frame has no time left for them: raster lines since the frame
; interrupt (SPR_LINT50 / 60), + 1 a pattern (DMA) and 2, past three quarters of the frame; none once the next frame
; interrupt has come (the line count has wrapped then). C kept
spr_room:
        ld a,(frame_flag)
        or a
        scf
        ret nz
        push bc
        call spr_line
        ld a,(nr05)
        and 4
        ld de,SPR_LINT50
        ld bc,312
        jr z,.h
        ld de,SPR_LINT60
        ld bc,262
.h:     or a
        sbc hl,de
        jr nc,.p
        add hl,bc
.p:     pop bc
        ld a,c
        add a,2
        add hl,a
        ld a,(nr05)
        and 4
        ld de,312 * 3 / 4
        jr z,.l
        ld de,262 * 3 / 4
.l:     ex de,hl
        or a
        sbc hl,de                       ; carry: past the limit
        ret

; -> HL = the raster line (NR $1E, $1F; read again if the high bit changed in between). A lost
spr_line:
        push bc
        ld bc,$243b
.r:     ld a,$1e
        out (c),a
        inc b
        in h,(c)
        dec b
        ld a,$1f
        out (c),a
        inc b
        in l,(c)
        dec b
        ld a,$1e
        out (c),a
        inc b
        in a,(c)
        dec b
        cp h
        jr nz,.r
        ld a,h
        and 1
        ld h,a
        pop bc
        ret

; BC = frame -> HL -> its 4-byte table entry with the table page in MMU6, D/E free; carry if out of range
spr_frame:
        ld hl,-SPR_KPR_FIRST            ; 940+: the shopkeeper (2 x 3 cells, patterns 32 + 6 n of page 93)
        add hl,bc
        jr c,.kpr
        ld hl,-SPR_BLK_FIRST            ; 740+: the level file again (moving blocks)
        add hl,bc
        jr c,.blk
        ld hl,-SPR_GRD_FIRST
        add hl,bc
        jr c,.grd
        ld hl,-SPR_LEV_FIRST
        add hl,bc
        jr c,.lev
        ld h,b
        ld l,c
        ld a,SPR_FIX_PAGE
        jr .tab
.blk:   ld hl,-SPR_LEV_FIRST
        add hl,bc
.lev:   ld a,SPR_LEV_PAGE
        jr .tab
.grd:   ld a,(spr_shop)                 ; in the shop, 600+ is still the shop group (its font runs to 613)
        or a
        jr nz,.blk
        ld a,SPR_GRD_PAGE
        jr .tab
.kpr:   ld a,l
        cp 16
        ccf
        ret c
        add a,a
        ld h,a
        add a,a
        add a,h
        add a,32
        ld (spr_kent + 2),a
        ld a,KPR_PAGE
        ld (spr_page),a
        ld hl,spr_kent
        or a
        ret
.tab:   ld (spr_page),a
        nextreg $56,a
        ld a,h                          ; index < 512
        cp 2
        ccf
        ret c
        add hl,hl
        add hl,hl
        ld de,$c008                     ; table from offset 8
        add hl,de
        or a
        ret

; each display frame, after the frame interrupt: the new pattern half if ready, then every attribute
spr_show:
        IFDEF FPROF
        call spr_line
        ld (fp_ln),hl
        ENDIF
        ld a,(spr_ready)
        or a
        jr z,.attrs
        xor a
        ld (spr_ready),a
        ld a,(spr_newhalf)
        ld (spr_half),a
        call x_sm_match                 ; (smooth movement: each entry against the list on screen till now; here,
                                        ; in the frame after the pass's, which has the time)
        ld a,(spr_n)                    ; the list this half was built from
        ld (spr_shown),a
        or a
        jr z,.nol
        ld l,a                          ; (copy: the next pass rebuilds spr_list)
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        ld b,h
        ld c,l
        ld hl,spr_list
        ld de,spr_live
        ldir
.nol:
        ld a,(dot_n)
        ld (dot_shown),a
        or a
        jr z,.attrs
        add a,a                         ; (only the dots there are)
        add a,a
        ld c,a
        ld b,0
        ld hl,dot_list
        ld de,dot_live
        ldir
.attrs:
        IFDEF SMTRACE
        call smt_head
        ENDIF
        xor a
        ld bc,$303b
        out (c),a                       ; attributes from sprite 0
        ld (spr_hw),a
        ld a,(spr_shown)
        or a
        jp z,.hide
        ld b,a
        ld ix,spr_live
.e:     push bc
        IFDEF SMTRACE
        call smt_ent
        ENDIF
        ld a,(ix + 7)
        or a
        jp z,.ne
        ld l,(ix + 0)                   ; screen = world - shown camera
        ld h,(ix + 1)
        ld a,(ix + 12)                  ; (smooth movement: part way back to last pass's place)
        or a
        call nz,sm_add
        ld de,(shownx)
        or a
        sbc hl,de
        ld de,16
        add hl,de
        ld (spr_sx),hl                  ; (x + 16)
        ld l,(ix + 2)
        ld h,(ix + 3)
        ld a,(ix + 13)
        or a
        call nz,sm_add
        ld de,(showny)
        or a
        sbc hl,de                       ; HL = y
        ld a,(ix + 7)                   ; its cells, row by row, each the next pattern; a row off the screen (or a
        ld c,a                          ; cell) skips its patterns. What spr_cell does a cell at a time, a row's
        and 15                          ; tests once a row, in registers: E pattern, D Y low, IXH the hardware
        ld (spr_cols),a                 ; sprites used, IXL attribute 4 (Y8, 4-bit)
        ld a,c
        rrca
        rrca
        rrca
        rrca
        and 15
        ld b,a                          ; rows
        ld e,(ix + 6)
        push ix
        ld a,(spr_hw)
        ld ixh,a
.row:   push bc
        push hl
        ld bc,16                        ; the row on screen: -16 <= y < 256
        add hl,bc
        ld a,h
        or a
        jr z,.yv
        dec a
        jr nz,.yn
        ld a,l
        cp 16
        jr c,.yv
.yn:    ld a,(spr_cols)                 ; (off: its patterns skipped)
        add a,e
        ld e,a
        jr .rn
.yv:    pop hl
        push hl
        ld d,l                          ; Y low
        ld a,h
        and 1
        or $80
        ld ixl,a                        ; Y8, 4-bit
        ld a,(spr_cols)
        ld b,a
        ld hl,(spr_sx)                  ; HL = x + 16
        ld c,$57
.col:   ld a,ixh
        cp SPR_HW
        jr nc,.cn                       ; (no hardware sprite left)
        ld a,h                          ; on screen: -16 <= x < 320
        or a
        jr z,.xv
        dec a
        jr nz,.cn
        ld a,l
        cp 64 + 16
        jr nc,.cn
.xv:    ld a,l
        sub 16
        out (c),a                       ; X low (X negative: 9-bit wrap)
        out (c),d                       ; Y low
        ld a,h
        sbc a,0
        and 1
        out (c),a                       ; palette 0, no mirror, X8
        ld a,e
        srl a
        or $c0                          ; visible, 5-byte attributes, 256-byte pattern
        out (c),a
        ld a,e
        rrca
        rrca
        and $40                         ; N6
        or ixl
        out (c),a
        inc ixh
.cn:    inc e
        ld a,l
        add a,16
        ld l,a
        jr nc,.c1
        inc h
.c1:    djnz .col
.rn:    pop hl
        ld bc,16
        add hl,bc
        pop bc
        djnz .row
        ld a,ixh
        ld (spr_hw),a
        pop ix
.ne:    ld bc,SPR_ES
        add ix,bc
        pop bc
        dec b
        jp nz,.e
.hide:  ld a,(dot_shown)                ; the dots, in what hardware sprites are left
        or a
        jr z,.hd0
        ld b,a
        ld ix,dot_live
.d:     push bc
        ld a,(spr_hw)
        cp 128
        jr nc,.dx
        ld l,(ix + 2)
        ld h,(ix + 3)
        ld de,(showny)
        or a
        sbc hl,de
        ld (spr_cy),hl
        ld l,(ix + 0)
        ld h,(ix + 1)
        ld de,(shownx)
        or a
        sbc hl,de
        ld e,SPR_DOTPAT
        call spr_cell.vis
        ld bc,4
        add ix,bc
        pop bc
        djnz .d
        jr .hd0
.dx:    pop bc
.hd0:   ld a,(spr_hw)                   ; hide the rest of the sprites used last frame
        ld b,a
        ld a,(spr_hwlast)
        sub b
        jr c,.hd
        jr z,.hd
        ld b,a
        xor a
.h:     out ($57),a
        out ($57),a
        out ($57),a
        out ($57),a
        out ($57),a
        djnz .h
.hd:    ld a,(spr_hw)
        ld (spr_hwlast),a
        IFDEF FPROF
        jp fp_disp
        ELSE
        ret
        ENDIF

; one 16x16 cell at screen (HL, spr_cy) with pattern spr_pat (then the next pattern)
spr_cell:
        ld a,(spr_pat)
        ld e,a
        inc a
        ld (spr_pat),a
        ld a,(spr_hw)
        cp SPR_HW
        ret nc
.vis:   ld bc,16                        ; visible if -16 < x < 320 and -16 < y < 256
        add hl,bc
        ld a,h
        cp 2
        ret nc
        dec a
        jr nz,.xin
        ld a,l
        cp 64 + 16
        ret nc
.xin:   or a
        sbc hl,bc                       ; HL = x again
        push hl
        ld hl,(spr_cy)
        add hl,bc
        ld a,h
        or a
        jr z,.yok                       ; -16 <= y < 240
        dec a
        jr nz,.yno
        ld a,l
        cp 16
        jr c,.yok                       ; 240 <= y < 256
.yno:   pop hl
        ret
.yok:   pop hl
        ld a,l
        out ($57),a                     ; X low (X negative: 9-bit wrap)
        ld a,(spr_cy)
        out ($57),a                     ; Y low
        ld a,h
        and 1
        out ($57),a                     ; palette 0, no mirror, X8
        ld a,e
        srl a
        or $c0                          ; visible, 5-byte attributes, 256-byte pattern
        out ($57),a
        ld a,e
        and 1
        rrca
        rrca                            ; N6
        or $80                          ; 4-bit
        ld d,a
        ld a,(spr_cy + 1)               ; Y8 for y < 0
        and 1
        or d
        out ($57),a
        ld hl,spr_hw
        inc (hl)
        ret

spr_n:      db 0
spr_wp:     dw spr_list
spr_half:   db 0
spr_newhalf: db 1
spr_next:   db 0
spr_end:    db 0
spr_ready:  db 0
hud_pend:   db 0                        ; jars waiting for hud_late (hud.asm): bit 0 the hero's, 1 the guardian's
spr_pw:     db 0                        ; a shown set for sprcache.asm's sc_idle to copy into the other half
spr_gen:    db 0                        ; sprite data changes (spr_flush): sprcache.asm's records valid for one value
spr_page:   db 0
spr_shop:   db 0                        ; set while shop.asm runs: frames 600+ read from the level bank (spr_frame)
spr_kent:   db 2, 3, 0, 0               ; the shopkeeper's table entry (spr_frame)
spr_cols:   db 0
spr_pat:    db 0
spr_shown:  db 0
spr_hw:     db 0
spr_hwlast: db SPR_HW
spr_sx:     dw 0
spr_sy:     dw 0
spr_cy:     dw 0
            ALIGN 16                    ; (smooth.asm walks entries with inc l)
spr_list:   ds SPR_MAX * SPR_ES         ; x, y (world), frame, first pattern, cells (columns | rows << 4), call site
                                        ; (+8, 2), caller's IX (+10, 2), way back to last pass's place (+12, +13: x, y, signed),
                                        ; matched (+14) (smooth.asm)
spr_live:   ds SPR_MAX * SPR_ES         ; the list the shown half was built from
dot_n:      db 0
dot_shown:  db 0
dot_list:   ds SPR_DOTMAX * 4           ; x, y (world)
dot_live:   ds SPR_DOTMAX * 4
dot_pat:    db $77, 0, 0, 0, 0, 0, 0, 0, $77
            ds 119
