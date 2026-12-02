; Page 95 (PG_WAVES2): the wave A movement handlers (walk, fall, jump) with the
; path search's variables and work areas (its code is in page 15), and the item- and map-spawned monsters
; with their lists. Entry points through far.asm stubs:
;   wa_move        IX = wave A slot, IY = record: its handler (page 84's wa_mon)
;   wv2_init, wv2_pre, wv2_post   level start / before wave A / after wave B (page 84's wav_init, wav_pass)
;   wav_hatch      HL = x, DE = y, A = item type: a class-4 item hatches (items module); carry = taken
;   wav_bomb       HL = x, DE = y: a falling bomb (the world 4 bomber, monsters.asm)
;   wav_bombs      the bombs' pass in guardian fights (game.asm; wv2_post runs them otherwise)
; Page 15 (WD_PAGE) is in MMU6 while this runs from page 84; the families don't use it.

; IX = slot: run its handler (by type), leaving wv_frame / w_foff set
wa_move:
        ld a,(ix + 10)
        and 7
        add a,a
        ld hl,wa_handlers
        add hl,a
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        jp (hl)

wa_handlers: dw wa_walk_l, wa_walk_r, wa_fall_l, wa_fall_r, wa_jump_l, wa_jump_r, wa_walk_l, wa_walk_r
; set the walk type c, +18 = 0, then --t6: when it runs out, t6 = 10 - speed, anim + 1, and the step (Z: move)
walk_tick:
        ld (ix + 10),c
        ld (ix + 11),0
        ld (ix + 18),0
        ld (ix + 19),0
        ld l,(ix + 6)
        ld h,(ix + 7)
        dec hl
        ld (ix + 6),l
        ld (ix + 7),h
        bit 7,h
        jr nz,.go
        or 1                            ; NZ: wait
        ret
.go:    ld a,10
        sub (iy + RD + D_SPD)
        ld (ix + 6),a
        rla
        sbc a,a
        ld (ix + 7),a
        ld a,(ix + 4)
        inc a
        and 7
        ld (ix + 4),a
        xor a                           ; Z: move
        ret

; x += A (signed)
wa_mvx:
        ld l,(ix + 0)
        ld h,(ix + 1)
        call add_sbyte
        ld (ix + 0),l
        ld (ix + 1),h
        ret

; walking off an edge: fall type c, +18 = 1, y + 1, anim 0
wa_edge:
        ld (ix + 10),c
        ld (ix + 11),0
        ld (ix + 18),1
        ld (ix + 19),0
        ld l,(ix + 2)
        ld h,(ix + 3)
        inc hl
        ld (ix + 2),l
        ld (ix + 3),h
        ld (ix + 4),0
        ld (ix + 5),0
        jp wa_frame

; set the move chosen by the path search: 0/1 walk, 2/3 low jump, 4/5 (unused) 9, 6/7 high jump
wa_setdir:
        ld a,(pf_dir)
        cp 2
        jr nc,.j
        ld (ix + 10),a
        ld (ix + 11),0
        ret
.j:     sub 2
        ld c,a
        and 1
        add a,4
        ld (ix + 10),a
        ld (ix + 11),0
        ld a,c
        and $fe
        ld b,7
        jr z,.s
        ld b,9
        cp 2
        jr z,.s
        ld b,13
.s:     ld (ix + 18),b
        ld (ix + 19),0
        ld (ix + 4),0
        ld (ix + 5),0
        ret

; run the path search for this member: pf_dir = first move (-1 none)
wa_path:
        ld l,(ix + 0)
        ld h,(ix + 1)
        ld (pf_x),hl
        ld l,(ix + 2)
        ld h,(ix + 3)
        ld (pf_y),hl
        ld a,(iy + RD + D_MODE)
        ld (pf_d8),a
        ld a,(iy + RD + D_PROB)
        ld (pf_d9),a
        ld a,(iy + RD + D_JMP)
        ld (pf_d12),a
        ld a,(iy + RD + D_BUD)
        ld (pf_bud),a
        push ix
        push iy
        call pathfind
        pop iy
        pop ix
        ret

; type 0: walk left
wa_walk_l:
        ld a,(ix + 0)
        and 28
        jr nz,.walk
        call slot_cell
        inc h
        ld a,(hl)
        cp 1
        ld c,2
        jp nz,wa_edge
        call wa_path
        ld a,(pf_dir + 1)
        or a
        jp m,.patrol
        ld a,(pf_dir)
        or a
        jr z,.walk
        call wa_setdir
        jp wa_frame
.patrol:
        call slot_cell                  ; free ahead (left) with a floor: walk
        dec hl
        ld a,(hl)
        cp 1
        jr z,.back
        ld de,128
        add hl,de
        ld a,(hl)
        cp 1
        jr z,.back
        add hl,de
        ld a,(hl)
        cp 1
        jr z,.walk
.back:  call slot_cell                  ; blocked behind too: walk on the spot; else turn
        inc hl
        ld a,(hl)
        cp 1
        jr z,.spot
        ld de,128
        add hl,de
        ld a,(hl)
        cp 1
        jr z,.spot
        add hl,de
        ld a,(hl)
        cp 1
        jr nz,.spot
        ld (ix + 10),1
        ld (ix + 11),0
        jp wa_frame
.spot:  ld c,0
        call walk_tick
        jp wa_frame                     ; (x + 4 - 4)
.walk:  ld c,0
        call walk_tick
        jp nz,wa_frame
        ld a,-4
        call wa_mvx
        jp wa_frame

; type 1: walk right
wa_walk_r:
        ld a,(ix + 0)
        and 28
        jr nz,.walk
        call slot_cell
        inc h
        ld a,(hl)
        cp 1
        ld c,3
        jp nz,wa_edge
        call wa_path
        ld a,(pf_dir + 1)
        or a
        jp m,.patrol
        ld a,(pf_dir)
        cp 1
        jr z,.walk
        call wa_setdir
        jp wa_frame
.patrol:
        call slot_cell
        inc hl
        ld a,(hl)
        cp 1
        jr z,.back
        ld de,128
        add hl,de
        ld a,(hl)
        cp 1
        jr z,.back
        add hl,de
        ld a,(hl)
        cp 1
        jr z,.walk
.back:  call slot_cell
        dec hl
        ld a,(hl)
        cp 1
        jr z,.spot
        ld de,128
        add hl,de
        ld a,(hl)
        cp 1
        jr z,.spot
        add hl,de
        ld a,(hl)
        cp 1
        jr nz,.spot
        ld (ix + 10),0
        ld (ix + 11),0
        jp wa_frame
.spot:  ld c,1
        call walk_tick
        jp wa_frame
.walk:  ld c,1
        call walk_tick
        jp nz,wa_frame
        ld a,4
        call wa_mvx
        jp wa_frame

; jump table: index -6..15

; A = index (-6..15) -> A = dy
jstep:
        cp 16
        jr c,.ok
        bit 7,a
        jr z,.big
        cp -6
        jr nc,.ok
        ld a,8
        ret
.big:   ld a,-8
        ret
.ok:    ld hl,jtab0
        call add_sbyte
        ld a,(hl)
        ret

; types 4/5: jump. C = -4 (left) / 4 (right)
wa_jump_l:
        ld c,-4
        jr wa_jump
wa_jump_r:
        ld c,4
wa_jump:
        ld a,c
        ld (wj_dx),a
        call dec_t6
        bit 7,(ix + 7)
        jp z,wa_frame
        ld a,(iy + RD + D_SPD)          ; t6 = 2 - speed / 4
        srl a
        srl a
        neg
        add a,2
        ld (ix + 6),a
        rla
        sbc a,a
        ld (ix + 7),a
        call slot_cell                  ; the cell before the move: also used for the floor test
        ld (wj_p),hl
        ld a,(ix + 0)
        and 31
        jr nz,.mv
        ld a,(wj_dx)
        or a
        jp p,.r
        dec hl
        ld a,(hl)
        cp 1
        jr z,.nm
        ld de,128
        add hl,de
        ld a,(hl)
        cp 1
        jr z,.nm
        jr .mv
.r:     inc hl
        ld a,(hl)
        cp 1
        jr z,.nm
        ld de,128
        add hl,de
        ld a,(hl)
        cp 1
        jr z,.nm
.mv:    ld a,(wj_dx)
        call wa_mvx
.nm:    ld a,(ix + 19)                  ; +18 <= 0: landed on a floor?
        or a
        jp m,.gt
        or (ix + 18)
        jr nz,.up
.gt:    ld hl,(wj_p)
        inc h
        ld a,(hl)
        cp 1
        jr z,.land
        ld a,(ix + 0)
        and 31
        cp 8
        jr c,.up
        inc hl
        ld a,(hl)
        cp 1
        jr nz,.up
.land:  ld a,(ix + 2)
        and $f0
        ld (ix + 2),a
        ld a,(wj_dx)                    ; walk type 0 (left) / 1 (right)
        rlca
        and 1
        xor 1
        ld (ix + 10),a
        ld (ix + 11),0
        jp wa_frame
.up:    ld a,(ix + 18)
        call jstep
        ld l,(ix + 2)
        ld h,(ix + 3)
        call add_sbyte
        ld (ix + 2),l
        ld (ix + 3),h
        call slot_cell                  ; ceiling: cell (c, r), or (c+1, r) when x & 31 >= 8
        ld a,(hl)
        cp 1
        jr z,.ceil
        ld a,(ix + 0)
        and 31
        cp 8
        jr c,.nc
        inc hl
        ld a,(hl)
        cp 1
        jr nz,.nc
.ceil:  ld l,(ix + 2)
        ld h,(ix + 3)
        ld a,l
        and $f0
        ld l,a
        ld de,16
        add hl,de
        ld (ix + 2),l
        ld (ix + 3),h
        ld b,2
        jr .fall
.nc:    ld a,(ix + 18)
        dec a
        ld (ix + 18),a
        ld c,a
        rla
        sbc a,a
        ld (ix + 19),a
        ld a,c
        cp -5
        jp p,wa_frame                   ; (>= -5)
        ld b,8
.fall:  ld a,(wj_dx)                    ; fall type 2 (left) / 3 (right), +18 = b
        rlca
        and 1
        xor 3
        ld (ix + 10),a
        ld (ix + 11),0
        ld (ix + 18),b
        ld (ix + 19),0
        jp wa_frame

; types 2/3: fall
wa_fall_l:
        ld c,0
        jr wa_fall
wa_fall_r:
        ld c,1
wa_fall:
        ld a,c
        ld (wj_dx),a
        ld (ix + 4),0
        ld (ix + 5),0
        call wa_frame
        ld a,(ix + 18)
        cp 16
        jr z,.v
        inc (ix + 18)
.v:     ld l,(ix + 2)
        ld h,(ix + 3)
        add hl,a
        ld (ix + 2),l
        ld (ix + 3),h
        call slot_cell
        inc h
        ld a,(hl)
        cp 1
        jr z,.land
        ld a,(ix + 0)
        and 31
        cp 8
        ret c
        inc hl
        ld a,(hl)
        cp 1
        ret nz
.land:  ld a,(ix + 2)
        and $f0
        ld (ix + 2),a
        ld a,(wj_dx)
        ld (ix + 10),a
        ld (ix + 11),0
        ld a,(ix + 0)
        and 31
        ret nz
        call slot_cell                  ; a wall beside it: face the other way
        ld a,(wj_dx)
        or a
        jr nz,.r
        dec hl
        ld a,(hl)
        cp 1
        jr z,.flip
        ld de,128
        add hl,de
        ld a,(hl)
        cp 1
        ret nz
        jr .flip
.r:     inc hl
        ld a,(hl)
        cp 1
        jr z,.flip
        ld de,128
        add hl,de
        ld a,(hl)
        cp 1
        ret nz
.flip:  ld a,(ix + 10)
        xor 1
        ld (ix + 10),a
        ret


; ======== item- and map-spawned monsters ===========================================================================

; ---- level start -------------------------------------------------------------------------------------------------
wv2_init:
        ld hl,BAT_L                     ; every list empty: nest flyers and spores free at 0, the others at $FF
        ld de,BAT_L + 1
        ld bc,FAM_END - BAT_L - 1
        ld (hl),0
        ldir
        ld hl,BAT_L
        ld de,BAT_L + 1
        ld bc,NEST_L - BAT_L - 1
        ld (hl),$ff
        ldir
        ld hl,PLT_L
        ld de,PLT_L + 1
        ld bc,99
        ld (hl),$ff
        ldir
        xor a
        ld (nest_n),a
        ld (nest_i),a
; nests: world 1, b map only: up to 32 map cells holding block 35 or 36
        ld a,(g_level)
        cp 1
        ret nz
        ld a,(g_half)
        or a
        ret z
        nextreg $57,MAP_PAGE
        ld hl,$e000
        ld ix,NEST_L
        ld bc,0                         ; C = column, B = row
.s:     ld a,(hl)
        and $7f
        cp 35
        jr z,.n
        cp 36
        jr nz,.nx
.n:     ld e,a
        ld a,(nest_n)
        cp 32
        jr nc,.nx
        inc a
        ld (nest_n),a
        ld (ix + 0),c                   ; column, row, used, block
        ld (ix + 1),b
        ld (ix + 2),0
        ld (ix + 3),e
        ld de,4
        add ix,de
.nx:    inc hl
        inc c
        bit 7,c
        jr z,.s
        ld c,0
        inc b
        ld a,b
        cp 64
        jr c,.s
        ret

; ---- each pass -----------------------------------------------------------------------------------------------------
wv2_pre:
        call bats
        IF WAV_EXTRA
        call crawlers
        jp turrets
        ELSE
        ret
        ENDIF

wv2_post:
        IF WAV_EXTRA
        call bombs
        ENDIF
        call nest_spawn
        call nest_flyers
        call plants
        jp spores

; ---- helpers -------------------------------------------------------------------------------------------------------

; IX = entry: HL = x, DE = y (words +0, +2)
ent_xy: ld l,(ix + 0)
        ld h,(ix + 1)
        ld e,(ix + 2)
        ld d,(ix + 3)
        ret

; HL = world x -> HL = screen x (game camera); same for DE / y
to_sx:  push de
        ld de,(wv_cx)
        or a
        sbc hl,de
        pop de
        ret
to_sy:  push hl
        ex de,hl
        ld de,(wv_cy)
        or a
        sbc hl,de
        ex de,hl
        pop hl
        ret

; the shared hit test (x_mon_hit) for an entry: HL = x, DE = y, B = w, C = h, IY = hp, A = 2: contact never kills
; (always, for the spore plant), 4: contact only (bombs: the result is ignored), +1: the alternative kill
; sounds (g_ksnd, nest flyers) -> HL = new hp (< 0 killed). WD_PAGE mapped again.
hit:    push af                         ; (A bit 0: g_ksnd = -1, the nest flyers' kill sounds)
        and 1
        ld (g_ksnd),a
        pop af
        and 6
        ld (h_flag),a
        ld a,(g_guardian)
        ld (h_grd),a
        ld a,(h_flag)
        or a
        jr z,.c
        ld a,1
        ld (g_guardian),a
.c:     push ix
        push iy
        pop ix
        call x_mon_hit
        push ix
        pop hl
        pop ix
        ld a,(h_grd)
        ld (g_guardian),a
        xor a
        ld (g_ksnd),a
        nextreg $56,WD_PAGE
        ret

; HL += A (signed)
addsb:  ld e,a
        rla
        sbc a,a
        ld d,a
        add hl,de
        ret

; HL clamped to [-C, C]
clampc: bit 7,h
        jr nz,.n
        ld a,h
        or a
        jr nz,.hi
        ld a,l
        cp c
        ret c
        ret z
.hi:    ld l,c
        ld h,0
        ret
.n:     ld a,h
        inc a
        jr nz,.lo
        ld a,l
        neg
        jr z,.lo
        cp c
        ret c
        ret z
.lo:    ld a,c
        neg
        ld l,a
        ld h,$ff
        ret

; ======== homing bats ===============================================================================================
bats:
        ld ix,BAT_L
        ld b,10
.e:     push bc
        bit 7,(ix + 5)
        call z,bat
        ld de,14
        add ix,de
        pop bc
        djnz .e
        ret

BAT_EXPL    equ $34                     ; state $1234 (high byte $12, low $34)
BAT_DROP    equ $45                     ; state $2345

bat:
        ld a,(ix + 7)
        cp $12
        jp z,.expl
        call ent_xy                     ; hit test, box 24 x 24, hp +4
        ld bc,$1818
        ld a,(ix + 4)
        ld (tmp_w),a
        ld a,(ix + 5)
        ld (tmp_w + 1),a
        ld iy,(tmp_w)
        xor a
        call hit
        ld (ix + 4),l
        ld (ix + 5),h
        bit 7,h
        jr z,.alive
        xor a
        ld (ix + 4),a
        ld (ix + 5),a
        ld (ix + 8),a
        ld (ix + 9),a
        ld a,5                          ; 500 perched, 2500 flying
        bit 7,(ix + 7)
        jr nz,.sc
        ld a,25
.sc:    call score_add_hundreds
        ld (ix + 6),BAT_EXPL
        ld (ix + 7),$12
        jp .expl
.alive: ld a,(ix + 7)
        cp $23
        jp z,.drop
        bit 7,a
        jp nz,.perch
        ; flying (0..3)
        call frozen
        jr nz,.fd
        ld l,(ix + 2)
        ld h,(ix + 3)
        ld e,(ix + 12)
        ld d,(ix + 13)
        add hl,de
        ld (ix + 2),l
        ld (ix + 3),h
        ld l,(ix + 0)
        ld h,(ix + 1)
        ld e,(ix + 10)
        ld d,(ix + 11)
        add hl,de
        ld (ix + 0),l
        ld (ix + 1),h
.fd:    call ent_xy
        call to_sy
        bit 7,d
        ret nz                          ; above the screen: not drawn, no steering, no anim
        call ent_xy
        ld a,(ix + 8)
        add a,(ix + 6)
        ld bc,503
        add a,c
        ld c,a
        call spr_add
        call frozen
        jr nz,.an
        ; steer: v += sign(hero - pos), vx in -3..3, vy in -2..2; facing from vx before the clamp
        ld l,(ix + 10)
        ld h,(ix + 11)
        ld e,(ix + 0)
        ld d,(ix + 1)
        push hl
        ld hl,(h_x)
        ex de,hl
        call cmp_signed                 ; x vs hero x
        pop hl
        jr z,.vy
        jr c,.xp
        dec hl
        jr .vy
.xp:    inc hl
.vy:    ld a,h
        or a
        jr nz,.fneg
        ld a,l
        cp 2
        jr c,.fc
        ld (ix + 8),4
        jr .fc
.fneg:  ld a,l
        cp -1
        jr z,.fc
        ld (ix + 8),0
.fc:    ld c,3
        call clampc
        ld (ix + 10),l
        ld (ix + 11),h
        ld l,(ix + 12)
        ld h,(ix + 13)
        ld e,(ix + 2)
        ld d,(ix + 3)
        push hl
        ld hl,(h_y)
        ex de,hl
        call cmp_signed
        pop hl
        jr z,.cy
        jr c,.yp
        dec hl
        jr .cy
.yp:    inc hl
.cy:    ld c,2
        call clampc
        ld (ix + 12),l
        ld (ix + 13),h
.an:    ld a,(ix + 6)
        inc a
        and 3
        ld (ix + 6),a
        ret
.drop:  call frozen                     ; dropping off its perch
        jr nz,.dd
        ld l,(ix + 2)
        ld h,(ix + 3)
        ld e,(ix + 12)
        ld d,(ix + 13)
        add hl,de
        ld (ix + 2),l
        ld (ix + 3),h
.dd:    ld (ix + 8),0
        ld bc,503
        ld l,(ix + 0)
        ld h,(ix + 1)
        ld de,(h_x)
        call cmp_signed                 ; x > hero x: no +4
        jr z,.d4
        jr nc,.d5
.d4:    ld c,507 & 255
        ld (ix + 8),4
.d5:    call ent_xy
        call spr_add
        ld a,(h_half)
        or a
        ret z
        call frozen
        ret nz
        ld l,(ix + 12)
        ld h,(ix + 13)
        inc hl
        ld (ix + 12),l
        ld (ix + 13),h
        ld a,l
        cp 9
        ret c
        bit 7,h
        ret nz
        xor a
        ld (ix + 6),a
        ld (ix + 7),a
        ret
.perch: ld hl,(h_x)                     ; frame 503 + 10 left of the hero, 8 right of it, 9 near
        ld de,-16
        add hl,de
        ex de,hl
        ld l,(ix + 0)
        ld h,(ix + 1)
        ld bc,503 + 10
        call cmp_signed
        jr c,.pd
        ld hl,(h_x)
        ld de,64
        add hl,de
        ex de,hl
        ld l,(ix + 0)
        ld h,(ix + 1)
        ld bc,503 + 9
        call cmp_signed
        jr c,.pd
        jr z,.pd
        ld bc,503 + 8
.pd:    call ent_xy
        call spr_add
        call ent_xy                     ; on screen (0..288, 0..119): may drop
        call to_sx
        call to_sy
        bit 7,h
        jr nz,.off
        bit 7,d
        jr nz,.off
        push de
        ld de,289
        call cmp_signed
        pop de
        jr nc,.off
        ex de,hl
        ld de,120
        call cmp_signed
        jr nc,.off                      ; (sy >= 120: the far-off test too)
        call rand16
        ld de,2501
        or a
        sbc hl,de
        ret nc
        call frozen
        ret nz
        ld (ix + 6),BAT_DROP
        ld (ix + 7),$23
        ret
.off:   call ent_xy                     ; far off screen: back to an item (code 108 = type 97)
        call to_sx
        call to_sy
        push de
        ld de,344
        call cmp_signed
        pop de
        jr nc,.gone
        push de
        ld de,-47
        call cmp_signed
        pop de
        jr c,.gone
        ex de,hl
        ld de,216
        call cmp_signed
        jr nc,.gone
        ld de,-47
        call cmp_signed
        ret nc
.gone:  call ent_xy
        ld a,97
        call x_item_spawn_off           ; (then the flag cleared: inactive until a window refresh)
        nextreg $56,WD_PAGE
        ld (ix + 4),$ff
        ld (ix + 5),$ff
        ret
.expl:  ld l,(ix + 0)                   ; drifting explosion, frames 91..107 at (x - 8, y - 8)
        ld h,(ix + 1)
        ld e,(ix + 10)
        ld d,(ix + 11)
        add hl,de
        ld (ix + 0),l
        ld (ix + 1),h
        ld l,(ix + 2)
        ld h,(ix + 3)
        ld e,(ix + 12)
        ld d,(ix + 13)
        add hl,de
        ld (ix + 2),l
        ld (ix + 3),h
        call ent_xy
        ld bc,-8
        add hl,bc
        ex de,hl
        add hl,bc
        ex de,hl
        ld a,(ix + 8)
        add a,91
        ld c,a
        ld b,0
        call spr_add
        ld a,(ix + 8)
        inc a
        ld (ix + 8),a
        cp 17
        ret c
        ld (ix + 4),$ff
        ld (ix + 5),$ff
        ret

; NZ while monsters are frozen
frozen: ld a,(g_freeze)
        push hl
        ld hl,g_freeze + 1
        or (hl)
        pop hl
        ret

        IF WAV_EXTRA
; ======== pot turrets (world 2) =====================================================================================
turrets:
        ld ix,TUR_L
        ld b,10
.e:     push bc
        bit 7,(ix + 1)
        call z,turret
        ld de,10
        add ix,de
        pop bc
        djnz .e
        ret

turret:
        bit 7,(ix + 7)                  ; hp < 0: exploding
        jp nz,.dying
        bit 7,(ix + 5)
        jp nz,.under                    ; state < 0: hidden / rising
.act:   call frozen
        jr nz,.hit
        ld a,(ix + 8)                   ; cooling down
        cp 41
        jr c,.aim
        dec (ix + 8)
        jr .hit
.aim:   ld hl,(h_x)                     ; hero right of x + ... : face and shoot
        ld de,32
        add hl,de
        ld e,(ix + 0)
        ld d,(ix + 1)
        call cmp_signed
        jr c,.left                      ; hero x + 32 < x
        ld bc,-56
        add hl,bc
        call cmp_signed
        jr c,.mid                       ; hero x - 24 < x
        ld (ix + 4),3
        dec (ix + 8)
        jp p,.hit
        ld (ix + 8),42
        call ent_xy
        ld bc,24
        add hl,bc
        ld a,6
        add de,a
        ld a,5
        call x_mon_shot_straight
        nextreg $56,WD_PAGE
        ld (ix + 4),4
        jr .hit
.left:  ld (ix + 4),0
        dec (ix + 8)
        jp p,.hit
        ld (ix + 8),42
        call ent_xy
        ld bc,-6
        add hl,bc
        ld a,6
        add de,a
        ld a,-5
        call x_mon_shot_straight
        nextreg $56,WD_PAGE
        ld (ix + 4),1
        jr .hit
.mid:   ld (ix + 4),2
.hit:   call ent_xy                     ; box 24 x 24, hp +6
        ld bc,$1818
        call .test
        ld a,(ix + 4)
        ld c,a
        ld b,0
        ld hl,514
        add hl,bc
        ld b,h
        ld c,l
        call ent_xy
        call spr_add
.base:  call ent_xy                     ; its pot: frame 285 at (x - 3, y + 24)
        ld bc,-3
        add hl,bc
        ld a,24
        add de,a
        ld bc,285
        call spr_add
        bit 7,(ix + 7)
        ret z
        xor a                           ; killed: score 2500, drop code 45 at (x + 4, y + 24)
        ld (ix + 4),a
        ld (ix + 5),a
        ld a,25
        call score_add_hundreds
        call ent_xy
        ld bc,4
        add hl,bc
        ld a,24
        add de,a
        ld a,45
        call x_item_drop
        nextreg $56,WD_PAGE
        ret
.test:  ld a,(ix + 6)
        ld (tmp_w),a
        ld a,(ix + 7)
        ld (tmp_w + 1),a
        ld iy,(tmp_w)
        xor a
        call hit
        ld (ix + 6),l
        ld (ix + 7),h
        ret
.under: ld a,(ix + 4)
        cp -4
        jr z,.hid
        ld a,(h_half)                   ; rising: a step every other pass
        or a
        jr z,.uhit
        inc (ix + 4)
        jr nz,.uhit
        ld (ix + 5),0
        jp .act
.hid:   call ent_xy                     ; hidden: counts down while on screen (-24..320, 8..176)
        call to_sx
        call to_sy
        push de
        ld de,321
        call cmp_signed
        pop de
        jr nc,.far
        push de
        ld de,-24
        call cmp_signed
        pop de
        jr c,.far
        ex de,hl
        ld de,8
        call cmp_signed
        jr c,.far
        ld de,177
        call cmp_signed
        jr nc,.far
        dec (ix + 8)
        jp p,.uhit
        ld (ix + 8),39
        inc (ix + 4)
        jr .uhit
.far:   ld (ix + 8),39
.uhit:  call ent_xy                     ; box 8 x 8 at (x + 8, y + 15)
        ld bc,8
        add hl,bc
        ld a,15
        add de,a
        ld bc,$0808
        call .test
        ld a,(ix + 4)                   ; frame 514 + state (small)
        ld hl,514
        call addsb
        ld b,h
        ld c,l
        call ent_xy
        call spr_add
        jp .base
.dying: call ent_xy                     ; explosion: 108 + n at (x - 4, y - 8) and (x - 4, y + 16)
        ld bc,-4
        add hl,bc
        ex de,hl
        ld bc,-8
        add hl,bc
        ex de,hl
        ld a,(ix + 4)
        add a,108
        ld c,a
        ld b,0
        push hl
        push de
        push bc
        call spr_add
        pop bc
        pop de
        pop hl
        ld a,24
        add de,a
        call spr_add
        ld a,(ix + 4)
        inc a
        ld (ix + 4),a
        cp 4
        call z,crawl_spawn
        ld a,(ix + 4)
        cp 7
        ret c
        ld (ix + 1),$ff                 ; free
        ret

; 3 or 4 crawlers from the turret at IX
crawl_spawn:
        call rand16
        ld a,l
        and 1
        add a,3
        ld b,a
.n:     push bc
        push ix
        ld iy,CRW_L
        ld b,16
.f:     bit 7,(iy + 5)
        jr nz,.got
        ld de,16
        add iy,de
        djnz .f
        pop ix
        pop bc
        ret
.got:   pop ix
        push ix
        ld a,(ix + 0)
        ld (iy + 0),a
        ld a,(ix + 1)
        ld (iy + 1),a
        ld l,(ix + 2)
        ld h,(ix + 3)
        ld de,24
        add hl,de
        ld (iy + 2),l
        ld (iy + 3),h
        call rand16                     ; vy = -2 - (rand & 3)
        ld a,l
        and 3
        neg
        sub 2
        ld (iy + 10),a
        ld (iy + 11),$ff
        call rand16                     ; vx = (rand & 3), negative when rand is
        ld a,l
        and 3
        bit 7,h
        jr z,.p
        neg
.p:     ld (iy + 8),a
        rla
        sbc a,a
        ld (iy + 9),a
        ld (iy + 6),43
        ld (iy + 7),0
        ld (iy + 4),0
        ld (iy + 5),0
        ld (iy + 12),1
        ld (iy + 13),0
        pop ix
        pop bc
        djnz .n
        ret

; ======== crawlers ==================================================================================================
crawlers:
        ld ix,CRW_L
        ld b,16
.e:     push bc
        bit 7,(ix + 5)
        call z,crawler
        ld de,16
        add ix,de
        pop bc
        djnz .e
        ret

crawler:
        bit 7,(ix + 7)
        jp nz,.dying
        ld a,(ix + 12)
        or a
        jr nz,.air
        call frozen
        call z,.walk
        jp .hit
.air:   ld l,(ix + 0)                   ; airborne: x += vx, y += vy, vy = min(vy + 1, 8)
        ld h,(ix + 1)
        ld e,(ix + 8)
        ld d,(ix + 9)
        add hl,de
        ld (ix + 0),l
        ld (ix + 1),h
        ld l,(ix + 2)
        ld h,(ix + 3)
        ld e,(ix + 10)
        ld d,(ix + 11)
        add hl,de
        ld (ix + 2),l
        ld (ix + 3),h
        ld a,(ix + 10)
        inc a
        bit 7,(ix + 11)
        jr nz,.vs
        cp 9
        jr c,.vs
        ld a,8
.vs:    ld (ix + 10),a
        or a
        jr nz,.vh
        ld (ix + 11),0
.vh:    nextreg $57,COLL_PAGE           ; land on a solid w2cell under (x + 12, y + 15) with no solid w2cell above it
        call ent_xy
        ld bc,12
        add hl,bc
        ld a,15
        add de,a
        call w2cell
        ld a,(hl)
        cp 1
        jr nz,.hit
        ld de,-128
        add hl,de
        ld a,(hl)
        cp 1
        jr z,.hit
        ld a,(ix + 2)
        and $f0
        inc a
        ld (ix + 2),a
        xor a
        ld (ix + 12),a
        ld (ix + 10),a
        ld (ix + 11),a
        ld a,2
        bit 7,(ix + 9)
        jr z,.r
        ld a,-2
.r:     ld (ix + 8),a
        rla
        sbc a,a
        ld (ix + 9),a
.hit:   call ent_xy                     ; box 24 x 16
        ld bc,$1810
        ld a,(ix + 6)
        ld (tmp_w),a
        ld a,(ix + 7)
        ld (tmp_w + 1),a
        ld iy,(tmp_w)
        xor a
        call hit
        ld (ix + 6),l
        ld (ix + 7),h
        ld a,(ix + 4)                   ; frames 533, 534, 535, 534 (+3 facing right)
        and 3
        ld hl,crw_frames
        add hl,a
        ld c,(hl)
        bit 7,(ix + 9)
        jr nz,.f
        inc c
        inc c
        inc c
.f:     ld b,2                          ; (533..538 = $215..$21A)
        ld l,(ix + 2)                   ; gone below the level or far off screen
        ld h,(ix + 3)
        ld de,1024
        call cmp_signed
        jr nc,.free
        push bc
        call ent_xy
        call to_sx
        call to_sy
        push de
        ld de,-250
        call cmp_signed
        pop de
        jr c,.fr2
        push de
        ld de,571
        call cmp_signed
        pop de
        jr nc,.fr2
        ex de,hl
        ld de,-120
        call cmp_signed
        jr c,.fr2
        ld de,313
        call cmp_signed
        jr nc,.fr2
        pop bc
        call ent_xy
        call spr_add
        bit 7,(ix + 7)
        jr z,.an
        ld a,10                         ; killed: 1000
        call score_add_hundreds
        ld (ix + 4),0
.an:    ld a,(ix + 4)
        inc a
        and 3
        ld (ix + 4),a
        ret
.fr2:   pop bc
.free:  ld (ix + 5),$ff
        ret
.dying: call ent_xy                     ; explosion 108.. at (x - 4, y - 17)
        ld bc,-4
        add hl,bc
        ex de,hl
        ld bc,-17
        add hl,bc
        ex de,hl
        ld a,(ix + 4)
        add a,108
        ld c,a
        ld b,0
        call spr_add
        ld a,(ix + 4)
        inc a
        ld (ix + 4),a
        cp 7
        ret c
        ld (ix + 5),$ff
        ret
.walk:  ld l,(ix + 0)                   ; x += vx; turn at a wall ahead or a floor end
        ld h,(ix + 1)
        ld e,(ix + 8)
        ld d,(ix + 9)
        add hl,de
        ld (ix + 0),l
        ld (ix + 1),h
        bit 7,(ix + 9)
        jr nz,.wl
        ld de,24
        add hl,de
.wl:    ld e,(ix + 2)
        ld d,(ix + 3)
        ld a,4
        add de,a
        nextreg $57,COLL_PAGE
        call w2cell
        ld a,(hl)
        cp 1
        jr z,.turn
        ld de,128
        add hl,de
        ld a,(hl)
        cp 1
        ret z
.turn:  ld a,(ix + 8)
        neg
        ld (ix + 8),a
        rla
        sbc a,a
        ld (ix + 9),a
        ret

crw_frames: db 533 & 255, 534 & 255, 535 & 255, 534 & 255

; HL = x, DE = y -> HL = collision w2cell at $E000 + row * 128 + column (COLL_PAGE in MMU7). DE lost
w2cell:   ld a,e
        and $f0
        ld e,a
        ld a,d
        and 3
        ld d,a
        push bc
        ld b,3
        bsla de,b
        ex de,hl
        ld b,5
        bsrl de,b
        pop bc
        ld a,e
        and 127
        add hl,a
        ld a,h
        or $e0
        ld h,a
        ret

; ======== falling bombs =============================================================================================
wav_bomb:
        call mmu6_save
        push ix
        ld ix,BOMB_L
        ld b,10
.f:     bit 7,(ix + 1)
        jr nz,.got
        push de
        ld de,10
        add ix,de
        pop de
        djnz .f
        pop ix
        jp mmu6_back
.got:   ld bc,11
        add hl,bc
        ld (ix + 0),l
        ld (ix + 1),h
        ld (ix + 2),e
        ld (ix + 3),d
        xor a
        ld (ix + 4),a
        ld (ix + 5),a
        ld (ix + 6),4
        ld (ix + 7),a
        pop ix
        jp mmu6_back

wav_bombs:                              ; (from the guardian module: its MMU6 is kept)
        call mmu6_save
        call wcam
        call bombs
        jp mmu6_back
bombs:
        ld ix,BOMB_L
        ld b,10
.e:     push bc
        bit 7,(ix + 1)
        call z,bomb
        ld de,10
        add ix,de
        pop bc
        djnz .e
        ret

; (a breakable wall, map block 21 two rows below, takes 250: walls.asm's wall_bomb)
bomb:
        ld l,(ix + 2)
        ld h,(ix + 3)
        ld e,(ix + 6)
        ld d,(ix + 7)
        add hl,de
        ld (ix + 2),l
        ld (ix + 3),h
        call ent_xy                     ; walls.asm: map block 21 two rows below takes 250 (tested
        call x_wall_bomb                ; after the vy step, which doesn't change x, y)
        nextreg $56,WD_PAGE
        ld a,(h_alt)
        or a
        jr nz,.c
        ld a,(ix + 6)
        inc a
        cp 17
        jr c,.v
        ld a,16
.v:     ld (ix + 6),a
.c:     ld a,(g_dying)                  ; hero contact (box 5 x 16 at (x, y + 8)): centre (x + 2, y + 16) in
        or a                            ; [hx + 8, hx + 24] x [hy (crouching hy + 20), hy + 46]: 5 energy, and
        jr nz,.nc                       ; the bomb is gone unless in a guardian fight
        ld l,(ix + 0)
        ld h,(ix + 1)
        inc hl
        inc hl
        ld de,(h_x)
        or a
        sbc hl,de
        ld de,8
        call cmp_signed
        jr c,.nc
        ld de,25
        call cmp_signed
        jr nc,.nc
        ld l,(ix + 2)
        ld h,(ix + 3)
        ld de,16
        add hl,de
        ld de,(h_y)
        or a
        sbc hl,de
        ld de,0
        ld a,(h_st)
        cp 18
        jr z,.cr
        cp 19
        jr nz,.ct
.cr:    ld de,20
.ct:    call cmp_signed
        jr c,.nc
        ld de,47
        call cmp_signed
        jr nc,.nc
        ld a,5
        call hurt_hero
        ld a,4
        ld c,120
        call sfx
        ld a,(g_guardian)
        or a
        jr z,.free
.nc:
        call ent_xy
        call to_sy
        push hl
        ex de,hl
        ld de,192
        call cmp_signed
        pop hl
        jr nc,.free
        call ent_xy
        ld a,(ix + 4)
        add a,541 & 255
        ld c,a
        ld b,541 >> 8
        jp spr_add
.free:  ld (ix + 1),$ff
        ret

        ENDIF
        IF !WAV_EXTRA
wav_bomb:                               ; (falling bombs need WAV_EXTRA)
wav_bombs:
        ret
        ENDIF

; ======== world 1 nests and nest flyers ===========================================================
nest_spawn:
        ld a,(g_level)
        cp 1
        ret nz
        ld a,(nest_n)
        or a
        ret z
        ld b,a
        ld a,(nest_i)                   ; one slot a pass: nest_i steps through all 32 slots, whatever the
        ld c,a                          ; count (slots past the nests are skipped), so each nest gets a turn every
        inc a                           ; 32 passes (lev1b has 8 nests)
        and 31
        ld (nest_i),a
        ld a,c
        cp b
        ret nc
        add a,a
        add a,a
        ld e,a
        ld d,0
        ld ix,NEST_L
        add ix,de
        ld a,(ix + 2)
        or a
        ret nz                          ; used
        ld hl,(wv_cx)                     ; cam x / 32 < column < cam x / 32 + 9
        ld b,5
        ex de,hl
        bsra de,b
        ld a,(ix + 0)
        sub e
        ret z
        ret c
        cp 9
        ret nc
        ld hl,(wv_cy)                     ; cam y / 16 < row < cam y / 16 + 11
        ex de,hl
        ld b,4
        bsra de,b
        ld a,(ix + 1)
        sub e
        ret z
        ret c
        cp 11
        ret nc
        ; the hero overlapping its 48 x 48 box: not now
        ld l,(ix + 0)
        ld h,0
        ld b,5
        ex de,hl
        bsla de,b
        ld hl,16
        add hl,de                       ; centre x = col * 32 - 8 + 24
        ld de,(h_x)
        or a
        sbc hl,de
        ld de,-14
        call cmp_signed                 ; cx - hx in [10 - 24, 22 + 24]
        jr c,.ok
        ld de,47
        call cmp_signed
        jr nc,.ok
        ld l,(ix + 1)
        ld h,0
        ld b,4
        ex de,hl
        bsla de,b
        ld hl,16
        add hl,de
        ld de,(h_y)
        or a
        sbc hl,de
        ld de,8 - 24
        ld a,(h_st)
        cp 18
        jr z,.cr
        cp 19
        jr nz,.nc
.cr:    ld de,28 - 24
.nc:    call cmp_signed
        jr c,.ok
        ld de,38 + 24 + 1
        call cmp_signed
        ret c
.ok:    call rand16
        ld de,16001
        or a
        sbc hl,de
        ret nc
        ld iy,NFL_L
        ld b,10
.f:     ld a,(iy + 4)
        or (iy + 5)
        jr z,.got
        ld de,12
        add iy,de
        djnz .f
        ret
.got:   ld (ix + 2),$ff                 ; used
        ld e,(ix + 1)                   ; the nest's cell and the one below become sky (block 13): map_set, so both
        ld d,0                          ; Layer 2 buffers redraw them
        ld b,4
        bsla de,b
        ld l,(ix + 0)
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        ld a,13
        call map_set
        ld a,(ix + 1)
        cp 63
        jr nc,.sk                       ; (row 63: would land in the collision layer; skipped)
        ex de,hl
        ld bc,16
        add hl,bc
        ex de,hl
        ld a,13
        call map_set
.sk:
        ld l,(ix + 0)
        ld h,0
        ld b,5
        ex de,hl
        bsla de,b
        ld c,-4
        ld b,0
        ld a,(ix + 3)
        cp 36
        jr nz,.b35
        inc de
        ld c,4
        ld b,2
.b35:   ld (iy + 0),e
        ld (iy + 1),d
        ld l,(ix + 1)
        ld h,0
        ld a,4
.sh:    add hl,hl
        dec a
        jr nz,.sh
        ld (iy + 2),l
        ld (iy + 3),h
        ld (iy + 4),32
        ld (iy + 5),0
        ld (iy + 6),b
        ld (iy + 7),0
        ld (iy + 8),c
        ld a,c
        rla
        sbc a,a
        ld (iy + 9),a
        xor a
        ld (iy + 10),a
        ld (iy + 11),a
        ret

nest_flyers:
        ld ix,NFL_L
        ld b,10
.e:     push bc
        ld a,(ix + 4)
        or (ix + 5)
        call nz,nflyer
        ld de,12
        add ix,de
        pop bc
        djnz .e
        ret

nflyer:
        bit 7,(ix + 5)
        jp nz,.dying
        ld a,(ix + 5)                   ; hp > 16 or frozen: hangs at the nest
        or a
        jr nz,.tm
        ld a,(ix + 4)
        cp 17
        jr nc,.tm
        call frozen
        jr nz,.tm
        ld l,(ix + 8)                   ; vx += x <= hero x ? 1 : -1 (-3..3), vy likewise (-4..4)
        ld h,(ix + 9)
        push hl
        ld l,(ix + 0)
        ld h,(ix + 1)
        ld de,(h_x)
        call cmp_signed
        pop hl
        jr z,.xi
        jr c,.xi
        dec hl
        jr .xc
.xi:    inc hl
.xc:    ld c,3
        call clampc
        ld (ix + 8),l
        ld (ix + 9),h
        ld l,(ix + 10)
        ld h,(ix + 11)
        push hl
        ld l,(ix + 2)
        ld h,(ix + 3)
        ld de,(h_y)
        call cmp_signed
        pop hl
        jr z,.yi
        jr c,.yi
        dec hl
        jr .yc
.yi:    inc hl
.yc:    ld c,4
        call clampc
        ld (ix + 10),l
        ld (ix + 11),h
        call .mv
.tm:    ld a,(h_half)                   ; the countdown, then the wing beat
        or a
        jr z,.hit
        ld a,(ix + 4)
        cp 5
        jr c,.fl
        dec (ix + 4)
        jr .hit
.fl:    ld a,(ix + 6)
        inc a
        and 3
        ld (ix + 6),a
.hit:   ld a,(ix + 6)
        ld hl,nfl_frames
        add hl,a
        ld c,(hl)
        bit 7,(ix + 9)
        jr nz,.fr
        inc c
        inc c
        inc c
.fr:    ld b,1
        push bc
        call ent_xy
        ld bc,$2020
        ld a,(ix + 4)
        ld (tmp_w),a
        ld a,(ix + 5)
        ld (tmp_w + 1),a
        ld iy,(tmp_w)
        ld a,1
        call hit
        ld (ix + 4),l
        ld (ix + 5),h
        pop bc
        call ent_xy
        call spr_add
        bit 7,(ix + 5)
        ret z
        ld (ix + 6),0                   ; killed: score 500, drop code 16, then the explosion
        ld a,5
        call score_add_hundreds
        call ent_xy
        ld a,16
        call x_item_drop
        nextreg $56,WD_PAGE
        ret
.dying: call .mv                        ; explosion 91..107 drifting
        ld a,(ix + 6)
        add a,91
        ld c,a
        ld b,0
        call ent_xy
        call spr_add
        ld a,(ix + 6)
        inc a
        ld (ix + 6),a
        cp 17
        ret c
        xor a                           ; free, frame 0
        ld (ix + 4),a
        ld (ix + 5),a
        ld (ix + 6),a
        ret
.mv:    ld l,(ix + 0)
        ld h,(ix + 1)
        ld e,(ix + 8)
        ld d,(ix + 9)
        add hl,de
        ld (ix + 0),l
        ld (ix + 1),h
        ld l,(ix + 2)
        ld h,(ix + 3)
        ld e,(ix + 10)
        ld d,(ix + 11)
        add hl,de
        ld (ix + 2),l
        ld (ix + 3),h
        ret

nfl_frames: db 448 & 255, 449 & 255, 450 & 255, 449 & 255     ; (+3 facing right: 451..453); 448 = $1C0

; ======== spore plants and spores ===================================================================================
plants:
        ld ix,PLT_L
        ld b,10
.e:     push bc
        bit 7,(ix + 1)
        call z,plant
        ld de,10
        add ix,de
        pop bc
        djnz .e
        ret

plant:
        bit 7,(ix + 5)
        jp nz,.dying
        call frozen                     ; (frozen: no change)
        jr nz,.hit
        ld a,(ix + 6)
        or a
        jr nz,.open
        dec (ix + 8)                    ; closed: wait 40..71 passes
        jp p,.hit
        call rand16
        ld a,l
        and 31
        add a,40
        ld (ix + 8),a
        ld (ix + 6),1
        jr .hit
.open:  inc a                           ; 1, 2, 3 (a spore if on screen; frame 3 drawn), then 0
        ld (ix + 6),a
        cp 3
        jr c,.hit
        jr z,.spore
        ld (ix + 6),0
        jr .hit
.spore: call ent_xy                     ; on screen (-32..320, -8..200): a spore at (x, y - 10)
        call to_sx
        call to_sy
        push de
        ld de,-32
        call cmp_signed
        pop de
        jr c,.hit
        push de
        ld de,321
        call cmp_signed
        pop de
        jr nc,.hit
        ex de,hl
        ld de,-8
        call cmp_signed
        jr c,.hit
        ld de,201
        call cmp_signed
        jr nc,.hit
        call spore_spawn
.hit:   call ent_xy                     ; box 32 x 40 at (x - 8, y - 8); contact hurts every pass, never kills it
        ld bc,-8
        add hl,bc
        ex de,hl
        add hl,bc
        ex de,hl
        ld bc,$2028
        ld a,(ix + 4)
        ld (tmp_w),a
        ld a,(ix + 5)
        ld (tmp_w + 1),a
        ld iy,(tmp_w)
        ld a,2
        call hit
        ld (ix + 4),l
        ld (ix + 5),h
        bit 7,(ix + 5)
        jr z,.draw
        ld (ix + 6),0                   ; killed: 1000, drawn closed this pass, then frames 108..114
        ld a,10
        call score_add_hundreds
.draw:  ld a,(ix + 6)
        and 3
        add a,a
        ld hl,plt_frames
        add hl,a
        ld c,(hl)
        inc hl
        ld b,(hl)
        call ent_xy
        jp spr_add
.dying: call ent_xy                     ; at (x - 4, y - 8)
        ld bc,-4
        add hl,bc
        ex de,hl
        ld bc,-8
        add hl,bc
        ex de,hl
        ld a,(ix + 6)
        add a,108
        ld c,a
        ld b,0
        call spr_add
        ld a,(ix + 6)
        inc a
        ld (ix + 6),a
        cp 7
        ret c
        ld (ix + 1),$ff
        ret

plt_frames: dw 266, 445, 446, 447

; a spore from the plant at IX: (x, y - 10), rising (hp -10, vy -10)
spore_spawn:
        ld a,(spo_n)                    ; (none while 10 are counted)
        cp 10
        ret nc
        push ix
        ld l,(ix + 0)
        ld h,(ix + 1)
        ld e,(ix + 2)
        ld d,(ix + 3)
        ld ix,SPO_L
        ld b,10
.f:     ld a,(ix + 9)
        or a
        jr z,.got
        push de
        ld de,12
        add ix,de
        pop de
        djnz .f
        pop ix
        ret
.got:   ld (ix + 0),l
        ld (ix + 1),h
        ex de,hl
        ld de,-10
        add hl,de
        ld (ix + 2),l
        ld (ix + 3),h
        xor a
        ld (ix + 4),a
        ld (ix + 5),a
        ld (ix + 8),a
        ld (ix + 6),-10
        ld (ix + 7),$ff
        ld (ix + 9),-10
        ld (ix + 10),a
        ld (ix + 11),a
        ld hl,spo_n
        inc (hl)
        pop ix
        ret

spores:
        ld ix,SPO_L
        ld b,10
.e:     push bc
        ld a,(ix + 9)
        or a
        call nz,spore
        ld de,12
        add ix,de
        pop bc
        djnz .e
        ret

spore:
        bit 7,a
        jp nz,.rise
        bit 7,(ix + 8)
        jp nz,.dying
        ld a,(ix + 8)
        inc a
        and 3
        ld (ix + 8),a
        call frozen
        jp nz,.draw
        ld a,(ix + 10)
        or (ix + 11)
        jr nz,.move
.pick:  call .rv                        ; dart at the hero: 2..9 px a pass each axis, for 3..10 passes
        ld hl,(h_x)
        ld e,(ix + 0)
        ld d,(ix + 1)
        ld a,4
        add de,a
        ex de,hl
        call cmp_signed                 ; x + 4 >= hero x: left
        ld a,c
        jr c,.px
        neg
.px:    ld (ix + 4),a
        rla
        sbc a,a
        ld (ix + 5),a
        call .rv
        ld hl,(h_y)
        ld e,(ix + 2)
        ld d,(ix + 3)
        ld a,12
        add de,a
        ex de,hl
        call cmp_signed
        ld a,c
        jr c,.py
        neg
.py:    ld (ix + 6),a
        rla
        sbc a,a
        ld (ix + 7),a
        call rand16
        ld a,l
        and 7
        add a,3
        ld (ix + 10),a
        ld (ix + 11),0
        jr .draw
.move:  call .step
        dec (ix + 10)
        jr nz,.draw
        ld a,(ix + 4)
        or (ix + 5)
        or (ix + 6)
        or (ix + 7)
        jr z,.pick
        call rand16                     ; a pause
        ld a,l
        and 15
        ld (ix + 10),a
        xor a
        ld (ix + 4),a
        ld (ix + 5),a
        ld (ix + 6),a
        ld (ix + 7),a
.draw:  ld c,491 & 255                  ; 491 + (vx == 0 ? 0 : vx < 0 ? 4 : 8) + anim
        ld a,(ix + 4)
        or (ix + 5)
        jr z,.fa
        ld c,(491 + 4) & 255
        bit 7,(ix + 5)
        jr nz,.fa
        ld c,(491 + 8) & 255
.fa:    ld a,c
        add a,(ix + 8)
        ld c,a
        ld b,491 >> 8
        push bc
        call ent_xy                     ; hit test, box 24 x 24, hp byte
        ld bc,$1818
        ld a,(ix + 9)
        ld (tmp_w),a
        rla
        sbc a,a
        ld (tmp_w + 1),a
        ld iy,(tmp_w)
        xor a
        call ent_xy                     ; (where it is drawn this pass, killed or not)
        ld (spo_kx),hl
        ld (spo_ky),de
        call hit
        bit 7,h
        jr z,.alive
        ld (ix + 8),-1                  ; killed: explosion, drifting, from (x - 4, y - 4); 500
        ld (ix + 9),1
        ld bc,-4
        ld hl,(spo_kx)
        add hl,bc
        ld (ix + 0),l
        ld (ix + 1),h
        ld hl,(spo_ky)
        add hl,bc
        ld (ix + 2),l
        ld (ix + 3),h
        ld a,5
        call score_add_hundreds
        jr .scr
.alive: ld (ix + 9),l
.scr:   ld hl,(spo_kx)                  ; off screen (-32..352, -32..224): gone, no score (and still counted)
        ld de,(spo_ky)
        call to_sx
        call to_sy
        push de
        ld de,-32
        call cmp_signed
        pop de
        jr c,.off
        push de
        ld de,352
        call cmp_signed
        pop de
        jr nc,.off
        ex de,hl
        ld de,-32
        call cmp_signed
        jr c,.off
        ld de,224
        call cmp_signed
        jr nc,.off
        pop bc
        ld hl,(spo_kx)
        ld de,(spo_ky)
        jp spr_add
.off:   pop bc
        ld (ix + 9),0
        ret
.dying: call .step
        ld a,(ix + 8)
        cpl                             ; -anim - 1
        add a,91
        ld c,a
        ld b,0
        call ent_xy
        call spr_add
        ld a,(ix + 8)
        dec a
        ld (ix + 8),a
        cp -17
        ret p
        ret z
        ld (ix + 9),0
        ret
.rise:  ld l,(ix + 2)                   ; rising out of the plant: y += vy, vy + 1, hp + 1
        ld h,(ix + 3)
        ld e,(ix + 6)
        ld d,(ix + 7)
        add hl,de
        ld (ix + 2),l
        ld (ix + 3),h
        inc de
        ld (ix + 6),e
        ld (ix + 7),d
        inc (ix + 9)
        jr nz,.rd
        ld (ix + 9),20
        xor a
        ld (ix + 4),a
        ld (ix + 5),a
        ld (ix + 6),a
        ld (ix + 7),a
        ld (ix + 10),15
        ld (ix + 11),a
.rd:    call ent_xy
        ld bc,490
        jp spr_add
.rv:    call rand16                     ; C = 2 + rand & 7
        ld a,l
        and 7
        add a,2
        ld c,a
        ret
.step:  ld l,(ix + 0)
        ld h,(ix + 1)
        ld e,(ix + 4)
        ld d,(ix + 5)
        add hl,de
        ld (ix + 0),l
        ld (ix + 1),h
        ld l,(ix + 2)
        ld h,(ix + 3)
        ld e,(ix + 6)
        ld d,(ix + 7)
        add hl,de
        ld (ix + 2),l
        ld (ix + 3),h
        ret

; ======== hatching: a class-4 item becomes a monster ===================================================================
; HL = item x, DE = item y (world), A = item type. Carry: taken (remove the item). Types 50, 117, 130 (spikes, the
; flame thing) are not monsters; 96 (sprite 266) a spore plant; 115 (sprite 285) a pot turret in world 2 only; any
; other class-4 type a homing bat. The items module calls this for each active class-4 item every pass it processes
; it (so a hatch happens the first pass the item is in the activity window).
wav_hatch:
        call mmu6_save
        push ix
        cp 50
        jp z,.no
        cp 117
        jp z,.no
        cp 130
        jp z,.no
        cp 96
        jr z,.plant
        cp 115
        jp z,.tur
        ld ix,BAT_L                     ; bat: hp 25, perched
        ld b,10
.bf:    bit 7,(ix + 5)
        jr nz,.bat
        push de
        ld de,14
        add ix,de
        pop de
        djnz .bf
        jp .no
.bat:   ld (ix + 0),l
        ld (ix + 1),h
        ld (ix + 2),e
        ld (ix + 3),d
        ld (ix + 4),25
        ld (ix + 5),0
        ld a,$ff
        ld (ix + 6),a
        ld (ix + 7),a
        xor a
        ld (ix + 8),a
        ld (ix + 9),a
        ld (ix + 10),a
        ld (ix + 11),a
        ld (ix + 12),a
        ld (ix + 13),a
        jp .yes
.plant: ld ix,PLT_L                     ; plant: hp 200, closed, timer 10
        ld b,10
.pf:    bit 7,(ix + 1)
        jr nz,.pl
        push de
        ld de,10
        add ix,de
        pop de
        djnz .pf
        jr .no
.pl:    ld (ix + 0),l
        ld (ix + 1),h
        ld (ix + 2),e
        ld (ix + 3),d
        ld (ix + 4),200
        ld (ix + 5),0
        ld (ix + 6),0
        ld (ix + 7),0
        ld (ix + 8),10
        ld (ix + 9),0
        jr .yes
.tur:
        IF WAV_EXTRA
        ld a,(g_level)
        cp 2
        jr nz,.no
        ld ix,TUR_L                     ; turret at (x + 3, y - 24): hidden, hp 60, timer 40 + rand & 15
        ld b,10
.tf:    bit 7,(ix + 1)
        jr nz,.tu
        push de
        ld de,10
        add ix,de
        pop de
        djnz .tf
        jr .no
.tu:    ld bc,3
        add hl,bc
        ld (ix + 0),l
        ld (ix + 1),h
        ex de,hl
        ld bc,-24
        add hl,bc
        ld (ix + 2),l
        ld (ix + 3),h
        ld (ix + 4),-4
        ld (ix + 5),$ff
        ld (ix + 6),60
        ld (ix + 7),0
        call rand16
        ld a,l
        and 15
        add a,40
        ld (ix + 8),a
        ld (ix + 9),0
        ELSE
        jr .no                          ; (pot turrets need WAV_EXTRA)
        ENDIF
.yes:   pop ix
        call mmu6_back
        scf
        ret
.no:    pop ix
        call mmu6_back
        or a
        ret

; keep the caller's MMU6 (other modules call wav_hatch / wav_bomb / wav_bombs with their data in MMU6)
mmu6_save:
        push af
        push bc
        ld bc,$243b
        ld a,$56
        out (c),a
        inc b
        in a,(c)
        ld (mmu6_was),a
        nextreg $56,WD_PAGE
        pop bc
        pop af
        ret
mmu6_back:
        push af
        ld a,(mmu6_was)
        nextreg $56,a
        pop af
        ret



; ---- variables (page 95 RAM) -------------------------------------------------------------------------------------
tmp_w:      dw 0
h_flag:     db 0
h_grd:      db 0
mmu6_was:   db 0
nest_n:     db 0
nest_i:     db 0
wj_dx:      db 0
wj_p:       dw 0
pf_x:       dw 0
pf_y:       dw 0
pf_d8:      db 0
pf_d9:      db 0
pf_d12:     db 0
pf_bud:     db 0
pf_dir:     dw 0
pf_cost:    dw 0
pf_sc:      db 0
pf_sd:      db 0
pf_qn:      db 0
pf_wn:      db 0
pf_wp:      dw 0
pf_jd:      db 0
pf_P:       db 0
pf_Q:       db 0
pf_bounce:  db 0
pf_mk:      db 0
pf_fr:      ds 6                        ; fall start right (x, y, cost, dir)
pf_fl:      ds 6                        ; left
ps_x:       dw 0
ps_y:       dw 0
pp_x:       dw 0
pp_y:       dw 0
wk_x:       dw 0
wk_y:       dw 0
wk_p:       dw 0
wk_g:       dw 0
wk_sx:      dw 0
wk_c:       db 0
wk_d:       db 0
je_x:       dw 0
je_y:       dw 0
je_c:       db 0
je_d:       db 0
js_x:       dw 0
js_y:       dw 0
js_i:       db 0
js_dx:      db 0
js_steps:      dw 0
js_c:       db 0
js_t:       db 0
pf_grid:    ds 400
pf_q:       ds 32 * 8                   ; x, y, cost, 0, dir, 0
pf_walk:    ds 32 * 8

; the families' lists
BAT_L:      ds 10 * 14                  ; bats: x, y, hp (< 0 free), state, frame offset, vx, vy
        IF WAV_EXTRA
TUR_L:      ds 10 * 10                  ; pot turrets: x (< 0 free), y, state, hp, timer
CRW_L:      ds 16 * 16                  ; crawlers: x, y, anim (< 0 free), hp, vx, vy, airborne
BOMB_L:     ds 10 * 10                  ; bombs: x (< 0 free), y, frame, vy
        ENDIF
NEST_L:     ds 32 * 4                   ; nests: column, row, used, block (bytes)
NFL_L:      ds 10 * 12                  ; nest flyers: x, y, hp (0 free, < 0 exploding), frame, vx, vy
PLT_L:      ds 10 * 10                  ; spore plants: x (< 0 free), y, hp, frame, timer
SPO_L:      ds 10 * 12                  ; spores: x, y, vx, vy, anim (b), hp (b, 0 free), timer
spo_n:      db 0                        ; spores counted alive
spo_kx:     dw 0
spo_ky:     dw 0
FAM_END:
