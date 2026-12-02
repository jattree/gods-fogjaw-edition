; Page 15 (WD_PAGE), mapped at $C000 (MMU6) whenever the wave code runs (page 84, or page 95 through its stubs): the
; state of waves A and B, the helpers both code pages use, and the wave A path search. The
; search runs from page 95's movement handlers, so its variables and work areas are page 95's (MMU3 then).

; ---- state ---------------------------------------------------------------------------------------------------------
WA_REC:     ds WA_N * WREC_A            ; wave A records: +0 state, +1 bonus given, +12 descriptor
WA_SLOT:    ds WA_N * 240               ; 10 members x 24 bytes a wave
WB_REC:     ds WB_N * WREC_B            ; wave B records (descriptor at +12; trails in page 1)
WB_SLOT:    ds WB_N * 400               ; 10 members x 40 bytes a wave
wv_frame:    dw 0                        ; the frame worked out for this member
w_foff:     db 0                        ; its offset from the graphic's base (carried-item position)
pf_mode:    db 0                        ; the last path search's target kind (2 = items: pick-ups on)
vis_n:      db 0                        ; the visible-item list this pass
vis_pot:    db 0
vis_list:   ds 20 * 6                   ; screen x, screen y, type, 0
wv_cx:       dw 0                        ; the pass's camera as the monster code sees it (wcam)
wv_cy:       dw 0
WD_END:

; ---- helpers (callable from pages 84 and 95) --------------------------------------------------------------------
; wv_cx, wv_cy = the camera of the pass's start (the weapons' copy, SHOT_CAM): everything after the hero sees that
; camera; the zone weights alone see the new one
wcam:   nextreg $57,SHOT_PAGE
        ld hl,(SHOT_CAM + $2000)
        ld (wv_cx),hl
        ld hl,(SHOT_CAM + $2002)
        ld (wv_cy),hl
        ret

; HL = x, DE = y -> HL = their collision cell at $E000 + row * 128 + column (COLL_PAGE must be in MMU7). DE lost
cptr:
        ld a,e
        and $f0
        ld e,a
        ld a,d
        and 3
        ld d,a
        push bc
        ld b,3
        bsla de,b                       ; DE = row * 128
        ex de,hl
        ld b,5
        bsrl de,b                       ; DE = x >> 5
        pop bc
        ld a,e
        and 127
        add hl,a
        ld a,h
        or $e0
        ld h,a
        ret

; IX = slot: HL = collision cell of its (x, y), COLL_PAGE mapped
slot_cell:
        nextreg $57,COLL_PAGE
        ld l,(ix + 0)
        ld h,(ix + 1)
        ld e,(ix + 2)
        ld d,(ix + 3)
        jr cptr

jp_hl:  jp (hl)

; A vs C as signed bytes: carry if A < C, Z if equal
cpsb:
        xor $80
        ld b,a
        ld a,c
        xor $80
        ld c,a
        ld a,b
        cp c
        ret

; A = rand & 127
rnd127:
        push hl
        call rand16
        ld a,l
        and 127
        pop hl
        ret

; HL += A (signed)
add_sbyte:
        ld e,a
        rla
        sbc a,a
        ld d,a
        add hl,de
        ret

; IX = slot: --t6 (word), Z when it reaches 0
dec_t6:
        ld l,(ix + 6)
        ld h,(ix + 7)
        dec hl
        ld (ix + 6),l
        ld (ix + 7),h
        ld a,h
        or l
        ret

; IX = slot, member index counter in B (when the special member doubles its HP): the -2 / -3 states shared by A and B.
; NZ returned = the slot was not in those states.
; ---- wave A frames: foff[type] + anim + base(descriptor graphic) ------------------------------------------------------
wa_frame:
        ld a,(ix + 10)
        and 7
        ld hl,wa_foff
        add hl,a
        ld a,(hl)
        add a,(ix + 4)
        ld (w_foff),a
        push af
        ld a,(g_level)
        dec a
        and 3
        swapnib                         ; *16 bytes a world
        ld hl,wa_bases
        add hl,a
        ld a,(iy + RD + D_TYPE)
        and 7
        add a,a
        add hl,a
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        pop af
        add hl,a
        ld (wv_frame),hl
        ret

wa_foff:    db 0, 9, 8, 17, 8, 17, 8, 17
wa_bases:   dw 460, 478, 496, 496, 522, 530, 530, 530   ; frame bases, world 1
            dw 448, 466, 519, 523, 484, 519, 519, 519   ; world 2
            dw 448, 448, 466, 514, 448, 448, 448, 448   ; world 3 (type 7: none, 448)
            dw 448, 484, 466, 545, 484, 484, 484, 484   ; world 4

; jump table: index -6..15
jtab:       db 8, 8, 4, 2, 1, 1
jtab0:      db 0, -1, -1, -2, -4, -8, -8, -8, -8, -8, -8, -8, -8, -8, -8, -8

; ======== the wave A path search ===========================================================================
; A screen-relative grid of 20 x 20 cells (32 x 16 px; 5 columns left of the screen, 4 rows above), cleared each
; search; targets are -1, visited cells hold their best cost. From the monster's cell: walk both ways along the floor
; (+1 a cell), fall off floor ends (+1 a row), and from every walked cell try the low (and high) jump both ways (cost
; steps/4). The first move of the cheapest path to a target goes in pf_dir (0 walk L, 1 walk R, 2/3 low jump L/R,
; 6/7 high jump L/R, -1 none) and its cost in pf_cost. Landing points are queued (32) and expanded while the best
; cost is above 16.

pathfind:
        ld hl,-1
        ld (pf_dir),hl
        ld (pf_cost),hl
        ld hl,(pf_x)
        ld de,(pf_y)
        call in_window
        ret c
        nextreg $57,COLL_PAGE
        ld hl,pf_q                      ; empty queue
        ld de,pf_q + 1
        ld bc,32 * 8 - 1
        ld (hl),0
        ldir
        xor a
        ld (pf_qn),a
        call pf_targets
        xor a
        ld (pf_sc),a
        ld hl,(pf_x)
        ld de,(pf_y)
        call pf_search
        call .done
        ret c
.again: ld ix,pf_q
        ld b,0                          ; index 0..31
.scan:  ld a,(pf_qn)
        or a
        ret z
        ld a,(ix + 0)
        or (ix + 1)
        or (ix + 2)
        or (ix + 3)
        jr nz,.take
        ld de,8
        add ix,de
        inc b
        ld a,b
        cp 32
        jr c,.scan
        jr .again
.take:  ld l,(ix + 0)
        ld h,(ix + 1)
        ld e,(ix + 2)
        ld d,(ix + 3)
        ld a,(ix + 4)
        ld (pf_sc),a
        ld a,(ix + 6)
        ld (pf_sd),a
        xor a
        ld (ix + 0),a
        ld (ix + 1),a
        ld (ix + 2),a
        ld (ix + 3),a
        ld a,(pf_qn)
        dec a
        ld (pf_qn),a
        inc b
        push bc
        ld bc,8
        add ix,bc
        push ix
        call pf_search
        pop ix
        pop bc
        call .done
        ret c
        ld a,b
        cp 32
        jr c,.scan
        jr .again
.done:  ld hl,(pf_cost)                 ; carry when the best cost is 16 or less
        ld de,17
        or a
        sbc hl,de
        ret

; HL = x, DE = y (world): carry if outside the window -64 < sx < 352, -64 < sy < 224
in_window:
        push de
        ld de,(wv_cx)
        or a
        sbc hl,de
        ld de,63
        add hl,de
        ld de,415
        or a
        sbc hl,de
        pop de
        ccf
        ret c
        ex de,hl
        ld de,(wv_cy)
        or a
        sbc hl,de
        ld de,63
        add hl,de
        ld de,287
        or a
        sbc hl,de
        ccf
        ret

; HL = x, DE = y (inside the window) -> HL = pf_grid + the cell of the monster's lower half: ((sx asr 5) + 5) +
; ((sy asr 4) + 5) * 20. BC kept.
gcell:
        push bc
        push hl
        ex de,hl
        ld de,(wv_cy)
        or a
        sbc hl,de
        ld de,80
        add hl,de                       ; sy + 80 >= 17
        ld a,l
        srl h
        rra
        srl h
        rra
        srl h
        rra
        srl h
        rra                             ; (sy asr 4) + 5
        ld d,a
        ld e,20
        mul d,e
        pop hl
        push de
        ld de,(wv_cx)
        or a
        sbc hl,de
        ld de,160
        add hl,de                       ; sx + 160 >= 97
        ld a,l
        srl h
        rra
        srl h
        rra
        srl h
        rra
        srl h
        rra
        srl h
        rra                             ; (sx asr 5) + 5
        pop hl
        add hl,a
        ld de,pf_grid
        add hl,de
        pop bc
        ret

; ---- targets ----
pf_targets:
        ld hl,pf_grid
        ld de,pf_grid + 1
        ld bc,399
        ld (hl),0
        ldir
        nextreg $57,COLL_PAGE
        ld a,(vis_pot)                  ; a visible potion: items mode
        or a
        jr nz,.items
        ld a,(pf_d8)
        ld d,a
        and 15
        ld (pf_P),a
        ld a,d
        swapnib
        and 15
        ld (pf_Q),a
        call rnd127
        ld c,a
        ld a,(pf_d9)
        cp c
        jr nc,.go                       ; (both 0..127 here)
.swap:  ld a,(pf_P)
        ld c,a
        ld a,(pf_Q)
        ld (pf_P),a
        ld a,c
        ld (pf_Q),a
.go:    ld hl,pf_bounce
        inc (hl)
        ld a,(hl)
        cp 4
        jp nc,.hero                     ; (guard: both modes items with none visible)
        ld a,(pf_P)
        or a
        jp z,.hero
        dec a
        jr z,.ring
        dec a
        jr z,.items
        dec a
        jr z,.points
        jp .hero
.items: ld a,(vis_n)
        or a
        jr z,.swap
        cp 21
        jr c,.i1
        ld a,20
.i1:    ld b,a
        xor a
        ld (pf_mk),a
        ld hl,vis_list
.i2:    push bc
        push hl
        ld e,(hl)
        inc hl
        ld d,(hl)
        inc hl
        ld c,(hl)
        inc hl
        ld b,(hl)
        ex de,hl
        ld d,b
        ld e,c
        call mark2
        pop hl
        ld de,6
        add hl,de
        pop bc
        djnz .i2
        ld a,2
        ld (pf_mode),a
        ld a,(pf_mk)
        or a
        jr z,.swap
        jp .end
.ring:  ld b,8                          ; 64 px around the hero, 16 px steps (corner (64, 64) not included)
        ld hl,-64
.r1:    push bc
        push hl
        ld de,-64
        call mark_h
        pop hl
        push hl
        ld de,64
        call mark_h
        pop hl
        push hl
        ex de,hl
        ld hl,-64
        call mark_h
        pop hl
        push hl
        ex de,hl
        ld hl,64
        call mark_h
        pop hl
        ld de,16
        add hl,de
        pop bc
        djnz .r1
        jr .end
.points:
        ld a,(g_level)
        dec a
        and 3
        add a,a
        ld hl,pf_plist
        add hl,a
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
.p1:    ld a,(hl)
        cp $ff
        jr z,.end                       ; none near the screen: no target
        ld e,a
        ld d,0
        ld b,5
        bsla de,b
        ld (pp_x),de
        inc hl
        ld a,(hl)
        inc hl
        inc a
        ld e,a
        ld d,0
        ld b,4
        bsla de,b                       ; y = (row + 1) * 16
        ld (pp_y),de
        push hl
        ld hl,(pp_x)
        call in_window
        pop hl
        jr c,.p1
        ld a,1
        ld (pf_mode),a
        ld hl,(pp_y)
        ld de,(wv_cy)
        or a
        sbc hl,de
        push hl
        ld hl,(pp_x)
        ld de,(wv_cx)
        or a
        sbc hl,de
        pop de
        call mark3
        jr .end
.hero:  xor a
        ld (pf_mode),a
        ld hl,(h_x)
        ld de,(wv_cx)
        or a
        sbc hl,de
        push hl
        ld hl,(h_y)
        ld de,(wv_cy)
        or a
        sbc hl,de
        ex de,hl
        pop hl
        call mark3
.end:   xor a
        ld (pf_bounce),a
        ret

; HL = dx, DE = dy around the hero (screen): mark2 at hero screen position + (dx, dy)
mark_h:
        push de
        ld de,(h_x)
        add hl,de
        ld de,(wv_cx)
        or a
        sbc hl,de
        ex (sp),hl
        ld de,(h_y)
        add hl,de
        ld de,(wv_cy)
        or a
        sbc hl,de
        ex de,hl
        pop hl
        ; fall through

; HL = sx, DE = sy: G[idx] = G[idx+20] = -1, idx = ((sx-8) asr 5) + 5 + (((sy-8) asr 4) + 4) * 20, if 0 <= idx < 380
mark2:
        push de
        ld de,-8
        add hl,de
        ld b,5
        ex de,hl
        bsra de,b
        ld hl,5
        add hl,de
        ex (sp),hl
        ld de,-8
        add hl,de
        ex de,hl
        ld b,4
        bsra de,b                       ; row
        ld hl,4
        add hl,de                       ; + 4
        ld d,h
        ld e,l
        add hl,hl
        add hl,hl
        add hl,de                       ; *5
        add hl,hl
        add hl,hl                       ; *20
        pop de
        add hl,de
        bit 7,h
        ret nz
        ld de,380
        or a
        sbc hl,de
        ret nc
        add hl,de
        ld de,pf_grid
        add hl,de
        ld (hl),$ff
        ld de,20
        add hl,de
        ld (hl),$ff
        ld a,1
        ld (pf_mk),a
        ret

; HL = sx, DE = sy: three cells down from ((sx asr 5) + 5, (sy asr 4) + 4) (the hero, a point)
mark3:
        push de
        ld b,5
        ex de,hl
        bsra de,b
        ld hl,5
        add hl,de
        ex (sp),hl
        ex de,hl
        ld b,4
        bsra de,b
        ld hl,4
        add hl,de
        ld d,h
        ld e,l
        add hl,hl
        add hl,hl
        add hl,de
        add hl,hl
        add hl,hl
        pop de
        add hl,de
        bit 7,h
        ret nz
        ld de,340
        or a
        sbc hl,de
        ret nc
        add hl,de
        ld de,pf_grid
        add hl,de
        ld de,20
        ld (hl),$ff
        add hl,de
        ld (hl),$ff
        add hl,de
        ld (hl),$ff
        ret

; points mode targets: (column, row) pairs per world, -1 ends
; (the per-world target points, pf_plist: engine.asm, fixed memory)

; ---- one search from (HL, DE) at cost pf_sc, first move pf_sd ----
pf_search:
        ld (ps_x),hl
        ld (ps_y),de
        xor a
        ld (pf_wn),a
        ld hl,0
        ld (pf_fr),hl
        ld (pf_fr + 2),hl
        ld (pf_fl),hl
        ld (pf_fl + 2),hl
        call walk_r
        call walk_l
        call falls
        jp jumps

; the start dir for a walk: pf_sd, or A when the start cost is 0
start_dir:
        ld c,a
        ld a,(pf_sc)
        or a
        ld a,c
        ret z
        ld a,(pf_sd)
        ret

; record a target reached at cost A with first move C: if better (unsigned) than the best so far
best_le:                                ; cost <= best
        push hl
        ld l,a
        ld h,0
        ld de,(pf_cost)
        or a
        sbc hl,de
        jr z,.set
        jr nc,.no
.set:   ld (pf_cost),a
        xor a
        ld (pf_cost + 1),a
        ld a,c
        ld (pf_dir),a
        ld a,c
        rla
        sbc a,a
        ld (pf_dir + 1),a
.no:    pop hl
        ret

; walk right
walk_r:
        ld hl,(ps_x)
        ld de,(ps_y)
        ld (wk_x),hl
        call cptr
        ld (wk_p),hl
        inc h
        ld a,(hl)
        cp 1
        ret nz                          ; not on a floor
        ld hl,pf_walk
        ld (pf_wp),hl
        ld hl,(ps_x)
        ld de,(ps_y)
        call gcell
        ld (wk_g),hl
        ld a,(pf_sc)
        ld c,(hl)
        call cpsb                       ; cost > grid: return
        jr z,.ok
        ret nc
.ok:    ld hl,(ps_x)
        ld de,(wv_cx)
        or a
        sbc hl,de
        ld (wk_sx),hl
        ld a,1
        call start_dir
        ld (wk_d),a
        ld a,(pf_sc)
        ld (wk_c),a
.loop:  call walk_add
        ld a,(wk_c)
        inc a
        ld (wk_c),a
        ld c,a
        ld a,(pf_bud)
        ld b,a
        ld a,c
        ld c,b
        call cpsb                       ; cost >= budget: return
        ret nc
        ld hl,(wk_g)
        inc hl
        ld (wk_g),hl
        ld hl,(wk_x)
        ld de,32
        add hl,de
        ld (wk_x),hl
        ld hl,(wk_sx)
        add hl,de
        ld (wk_sx),hl
        ld de,352
        call cmp_signed
        ret nc
        ld hl,(wk_p)
        inc hl
        ld (wk_p),hl
        ld a,(hl)
        cp 1
        ret z
        ld de,128
        add hl,de
        ld a,(hl)
        cp 1
        ret z
        ld hl,(wk_g)
        ld a,(hl)
        or a
        jr z,.free
        jp m,.found
        ld c,a
        ld a,(wk_c)
        call cpsb
        ret nc                          ; cost >= grid
.free:  ld hl,(wk_p)
        inc h
        ld a,(hl)
        cp 1
        jr z,.loop
        ld hl,pf_fr                     ; a floor end: the fall starts here
        ld a,1
        jr walk_fall
.found: xor a
        ld (pf_wn),a
        ld a,1
        call start_dir
        ld c,a
        ld a,(wk_c)                     ; cost < best (unsigned)
        ld l,a
        ld h,0
        ld de,(pf_cost)
        or a
        sbc hl,de
        ret nc
        jr walk_best

; HL = fall record, A = the dir for a start cost of 0
walk_fall:
        push hl
        call start_dir
        pop hl
        ld de,(wk_x)
        ld (hl),e
        inc hl
        ld (hl),d
        inc hl
        ld de,(ps_y)
        ld (hl),e
        inc hl
        ld (hl),d
        inc hl
        ld c,a
        ld a,(wk_c)
        ld (hl),a
        inc hl
        ld (hl),c
        ret

walk_best:
        ld a,(wk_c)
        ld (pf_cost),a
        xor a
        ld (pf_cost + 1),a
        ld a,c
        ld (pf_dir),a
        rla
        sbc a,a
        ld (pf_dir + 1),a
        ret

; append (wk_x, ps_y, wk_c, wk_d) to the walk list; grid = cost
walk_add:
        ld hl,(pf_wp)
        ld de,pf_walk + 32 * 8
        or a
        sbc hl,de
        ret nc                          ; (full: cannot happen within the window)
        add hl,de
        ld de,(wk_x)
        ld (hl),e
        inc hl
        ld (hl),d
        inc hl
        ld de,(ps_y)
        ld (hl),e
        inc hl
        ld (hl),d
        inc hl
        ld a,(wk_c)
        ld (hl),a
        inc hl
        ld a,(wk_d)
        ld (hl),a
        inc hl
        inc hl
        inc hl
        ld (pf_wp),hl
        ld hl,(wk_g)
        ld a,(wk_c)
        ld (hl),a
        ld hl,pf_wn
        inc (hl)
        ret

; walk left: no budget check, the list continues after walk right's entries
walk_l:
        ld hl,(ps_x)
        ld de,(ps_y)
        ld (wk_x),hl
        call cptr
        ld (wk_p),hl
        inc h
        ld a,(hl)
        cp 1
        ret nz
        ld hl,(ps_x)
        ld de,(ps_y)
        call gcell
        ld (wk_g),hl
        ld a,(pf_sc)
        ld c,(hl)
        call cpsb
        jr z,.ok
        ret nc
.ok:    ld hl,(ps_x)
        ld de,(wv_cx)
        or a
        sbc hl,de
        ld (wk_sx),hl
        xor a
        call start_dir
        ld (wk_d),a
        ld a,(pf_sc)
        ld (wk_c),a
        jr .step
.loop:  call walk_add
.step:  ld a,(wk_c)
        inc a
        ld (wk_c),a
        ld hl,(wk_g)
        dec hl
        ld (wk_g),hl
        ld hl,(wk_x)
        ld de,-32
        add hl,de
        ld (wk_x),hl
        ld hl,(wk_sx)
        add hl,de
        ld (wk_sx),hl
        ld de,-63
        call cmp_signed                 ; sx <= -64: return
        ret c
        ld hl,(wk_p)
        dec hl
        ld (wk_p),hl
        ld a,(hl)
        cp 1
        ret z
        ld de,128
        add hl,de
        ld a,(hl)
        cp 1
        ret z
        ld hl,(wk_g)
        ld a,(hl)
        or a
        jr z,.free
        jp m,.found
        ld c,a
        ld a,(wk_c)
        call cpsb
        ret nc
.free:  ld hl,(wk_p)
        inc h
        ld a,(hl)
        cp 1
        jr z,.loop
        ld hl,pf_fl
        xor a
        jp walk_fall
.found: xor a
        ld (pf_wn),a
        call start_dir
        ld c,a
        ld a,(pf_dir + 1)               ; no best yet, or cost < best (signed)
        or a
        jp m,walk_best
        ld a,(wk_c)
        ld l,a
        ld h,0
        ld de,(pf_cost)
        call cmp_signed
        ret nc
        jp walk_best

; falls from the floor ends
falls:
        ld ix,pf_fr
        call .one
        ld ix,pf_fl
.one:   ld a,(ix + 0)
        or (ix + 1)
        or (ix + 2)
        or (ix + 3)
        ret z
        ld l,(ix + 0)
        ld h,(ix + 1)
        ld (wk_x),hl
        ld e,(ix + 2)
        ld d,(ix + 3)
        ld (wk_y),de
        call cptr
        ld (wk_p),hl
        ld a,(ix + 4)
        ld (wk_c),a
.f:     ld hl,(wk_y)                    ; screen y + 16 >= 192: give up
        ld de,(wv_cy)
        or a
        sbc hl,de
        ld de,16
        add hl,de
        ld de,192
        call cmp_signed
        ret nc
        ld hl,(wk_y)
        ld de,16
        add hl,de
        ld (wk_y),hl
        ld hl,wk_c
        inc (hl)
        ld hl,(wk_p)
        ld de,128
        add hl,de
        ld (wk_p),hl
        inc h
        ld a,(hl)
        cp 1
        jr nz,.f
        ld a,(pf_bud)
        ld c,a
        ld a,(wk_c)
        call cpsb                       ; cost > budget: no
        jr z,.b
        ret nc
.b:     ld hl,(wk_x)
        ld de,(wk_y)
        call gcell
        ld a,(hl)
        or a
        jr z,.new
        jp m,.tgt
        ld c,a
        ld a,(wk_c)
        call cpsb
        ret nc
.new:   ld a,(wk_c)
        ld (hl),a
        ld c,(ix + 5)
        ld hl,(wk_x)
        ld de,(wk_y)
        jp enqueue
.tgt:   ld c,(ix + 5)
        ld a,(wk_c)
        jp best_le

; HL = x, DE = y, A = cost, C = dir: into the first free queue entry (at most 32 queued)
enqueue:
        ld b,a
        ld a,(pf_qn)
        cp 32
        ret nc
        push hl
        ld hl,pf_q
.f:     ld a,(hl)
        inc hl
        or (hl)
        inc hl
        or (hl)
        inc hl
        or (hl)
        jr z,.got
        ld a,5
        add hl,a
        jr .f
.got:   dec hl
        dec hl
        dec hl
        ex (sp),hl
        ex de,hl
        ex (sp),hl                      ; HL = entry, DE = x, (sp) = y
        ld (hl),e
        inc hl
        ld (hl),d
        inc hl
        pop de
        ld (hl),e
        inc hl
        ld (hl),d
        inc hl
        ld (hl),b
        inc hl
        ld (hl),0
        inc hl
        ld (hl),c
        inc hl
        ld (hl),0
        ld hl,pf_qn
        inc (hl)
        ret

; jumps from every walked cell
jumps:
        ld a,(pf_wn)
        or a
        ret z
        ld b,a
        ld hl,pf_walk
.e:     push bc
        push hl
        ld a,(hl)
        inc hl
        or (hl)
        inc hl
        or (hl)
        inc hl
        or (hl)
        jr z,.n
        pop hl
        push hl
        ld e,(hl)
        inc hl
        ld d,(hl)
        inc hl
        ld (je_x),de
        ld e,(hl)
        inc hl
        ld d,(hl)
        inc hl
        ld (je_y),de
        ld a,(hl)
        ld (je_c),a
        inc hl
        ld a,(hl)
        ld (je_d),a
        ld hl,(je_x)                    ; a ceiling over it: no jumps from here
        ld de,(je_y)
        call cptr
        ld de,-128
        add hl,de
        ld a,(hl)
        cp 1
        jr z,.n
        ld a,3
        ld bc,$0407                     ; right, index 7
        call jump_try
        ld a,(pf_d12)
        cp 5
        jr c,.l
        ld a,7
        ld bc,$040d
        call jump_try
.l:     ld a,2
        ld bc,$fc07
        call jump_try
        ld a,(pf_d12)
        cp 5
        jr c,.n
        ld a,6
        ld bc,$fc0d
        call jump_try
.n:     pop hl
        ld de,8
        add hl,de
        pop bc
        djnz .e
        ret

; A = jump code, B = dx (+-4), C = start index: simulate from the walk entry, then judge the landing
jump_try:
        ld (pf_jd),a
        ld a,b
        ld (js_dx),a
        ld a,c
        ld (js_i),a
        ld hl,(je_x)
        ld (js_x),hl
        ld hl,(je_y)
        ld (js_y),hl
        call jsim
        ret c                           ; (fell out of the level)
        ld hl,(js_steps)                   ; cost = steps / 4 + the entry's cost
        srl h
        rr l
        srl h
        rr l
        ld a,(je_c)
        add hl,a
        ld a,h
        or a
        ret nz
        ld a,(pf_bud)
        ld c,a
        ld a,l
        ld (js_c),a
        call cpsb
        jr z,.b
        ret nc
.b:     ld hl,(js_x)
        ld de,(js_y)
        call in_window
        ret c
        ld hl,(js_x)
        ld de,(js_y)
        call gcell
        ld a,(hl)
        or a
        jr z,.new
        jp m,.tgt
        ld c,a
        ld a,(js_c)
        call cpsb
        ret nc
.new:   push hl
        ld hl,(js_x)                    ; not where the monster stands
        ld de,(pf_x)
        or a
        sbc hl,de
        jr nz,.q
        ld hl,(js_y)
        ld de,(pf_y)
        or a
        sbc hl,de
        jr nz,.q
        pop hl
        ret
.q:     pop hl
        ld a,(js_c)
        ld (hl),a
        call jdir
        ld hl,(js_x)
        ld de,(js_y)
        ld a,(js_c)
        jp enqueue
.tgt:   call jdir
        ld a,(js_c)
        jp best_le

; C = the first move for a path through this walk entry: the jump itself when the entry is the start (cost 0)
jdir:
        ld a,(je_c)
        or a
        ld a,(je_d)
        jr nz,.e
        ld a,(pf_jd)
.e:     ld c,a
        ret

; a target at the apex / the landing point (cost steps/2)
apex_eval:
        ld hl,(js_steps)
        srl h
        rr l
        ld a,(je_c)
        add hl,a
        ld a,h
        or a
        ret nz
        ld a,(pf_bud)
        ld c,a
        ld a,l
        ld (js_c),a
        call cpsb
        jr z,.b
        ret nc
.b:     ld hl,(js_x)
        ld de,(js_y)
        call in_window
        ret c
        ld hl,(js_x)
        ld de,(js_y)
        call gcell
        bit 7,(hl)
        ret z
        call jdir
        ld a,(js_c)
        jp best_le

; the jump simulation (right / left) from js_x, js_y with index js_i, dx js_dx. Ends at the landing
; point (js_x, js_y), steps in js_steps. Carry if it fell out of the level. Registers: HL = collision cell, IX = x,
; IY = y, B = index, C = x & 31, D = y & 15, E = dx, BC' = steps (no interrupt code uses the alternate set).
jsim:
        ld ix,(js_x)
        ld iy,(js_y)
        ld hl,(js_x)
        ld de,(js_y)
        call cptr
        ld a,(js_x)
        and 31
        ld c,a
        ld a,(js_y)
        and 15
        ld d,a
        ld a,(js_dx)
        ld e,a
        ld a,(js_i)
        ld b,a
        exx
        ld bc,0
        exx
.loop:  exx
        inc bc
        exx
        ld a,b
        add a,5
        jp m,.nohz                      ; index < -5: no step sideways
        bit 7,e
        jr nz,.left
        ld a,c                          ; right: blocked at a cell boundary by a wall
        or a
        jr nz,.mr
        inc hl
        ld a,(hl)
        dec hl
        cp 1
        jr z,.nohz
        push hl
        ld a,129
        add hl,a
        ld a,(hl)
        pop hl
        cp 1
        jr z,.nohz
.mr:    push de
        ld de,4
        add ix,de
        pop de
        ld a,c
        add a,4
        and 31
        ld c,a
        jr nz,.nohz
        inc hl
        jr .nohz
.left:  ld a,c
        or a
        jr nz,.ml
        dec hl
        ld a,(hl)
        inc hl
        cp 1
        jr z,.nohz
        push hl
        ld a,127
        add hl,a
        ld a,(hl)
        pop hl
        cp 1
        jr z,.nohz
.ml:    push de
        ld de,-4
        add ix,de
        pop de
        ld a,c
        sub 4
        jr nc,.ml2
        dec hl
        ld a,28
.ml2:   ld c,a
.nohz:  ld a,b
        or a
        jr z,.apex
        jp p,.vert
        jr .ground
.apex:  call .eval
.ground:
        inc h
        ld a,(hl)
        dec h
        cp 1
        jr z,.land
        ld a,c
        cp 8
        jr c,.vert
        inc h
        inc hl
        ld a,(hl)
        dec hl
        dec h
        cp 1
        jr nz,.vert
.land:  ld a,iyl
        and $f0
        ld iyl,a
        ld a,c
        or a
        jr z,.l2
        ld a,ixl
        and $e0
        ld ixl,a
        bit 7,e
        jr nz,.l2
        ld de,32                        ; right: on to the next cell
        add ix,de
        inc hl
.l2:    call .eval
.l3:    inc h
        ld a,(hl)
        dec h
        cp 1
        jr z,.done
        ld de,128
        add hl,de
        exx
        ld hl,8
        add hl,bc
        ld b,h
        ld c,l
        exx
        ld de,16
        add iy,de
        ld a,iyh
        cp 4
        jr c,.l3
        scf                             ; (fell out of the level)
        jr .out
.done:  or a
.out:   ld (js_x),ix
        ld (js_y),iy
        exx
        ld (js_steps),bc
        exx
        ret
.vert:  ld a,b                          ; y += T[index]
        add a,6
        exx
        ld hl,jtab
        add hl,a
        ld a,(hl)
        exx
        ld (js_t),a
        push de
        ld e,a
        rla
        sbc a,a
        ld d,a
        add iy,de
        pop de
        ld a,iyh
        cp 4
        jr c,.yok
        bit 7,a
        jr nz,.yok
        scf
        jr .out
.yok:   ld a,(js_t)
        add a,d
        jp p,.f1
        add a,16
        ld d,a
        push de
        ld de,-128
        add hl,de
        pop de
        jr .f3
.f1:    cp 16
        jr c,.f2
        sub 16
        ld d,a
        push de
        ld de,128
        add hl,de
        pop de
        jr .f3
.f2:    ld d,a
.f3:    ld a,(hl)                       ; head in a solid cell: pushed down a row, falling
        cp 1
        jr z,.head
        ld a,c
        cp 8
        jr c,.ni
        inc hl
        ld a,(hl)
        dec hl
        cp 1
        jr nz,.ni
.head:  ld a,iyl
        and $f0
        ld iyl,a
        push de
        ld de,16
        add iy,de
        ld de,128
        add hl,de
        pop de
        ld d,0
        ld a,b                          ; steps += index + 6
        add a,6
        exx
        ld l,a
        ld h,0
        add hl,bc
        ld b,h
        ld c,l
        exx
        ld b,-5
.ni:    dec b
        ld a,b
        cp -6
        jp p,.loop
        ld b,-5
        jp .loop
.eval:  ld (js_x),ix                    ; a target at this point? (apex / landing)
        ld (js_y),iy
        exx
        ld (js_steps),bc
        exx
        push hl
        push bc
        push de
        call apex_eval
        pop de
        pop bc
        pop hl
        ret

