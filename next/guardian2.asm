; The guardians' second code file (page PG_HUD, right after hud.asm and its buffer): what guardian.asm (page 85)
; has no room for. Entry points, called from guardian.asm through far.asm's x_g2_* stubs (g2_hud from hud_pass):
;   g2_init: level start (sparks gone, no shake; GRDTEST: the hero next to the guardian's trigger cell)
;   g2_spark_emit (HL = x, DE = y: the swordsman's top-left) / g2_sparks: world 1's pixel sparks
;   g2_shake_go / g2_shake_step: world 3's screen shake (8 at the stomp, a step each pass)
;   g2_w2_reset: world 2's leg angles
;   g2_chain (HL = x, DE = y: the beast's body, BC = head hit points -> BC): the leg chain and its claw, drawn
;   g2_chain_hits (BC = head hit points -> BC): the claw and the chain's balls against the head's hit points

        MODULE g2

NSPK        equ 50                      ; 50 sparks
SPK         equ 8                       ; x, y, vx, vy (words; x = 0: free)

@g2_init:
        ld hl,spk
        ld de,spk + 1
        ld bc,NSPK * SPK - 1
        ld (hl),0
        ldir
        xor a
        ld (shake),a
        ld hl,0
        ld (g_shake_dx),hl
    IFDEF GRDTEST
        ld a,(gt_done)                  ; (test builds: once, the hero a few steps from the guardian's trigger)
        or a
        ret nz
        inc a
        ld (gt_done),a
        ld a,(g_level)
        dec a
        and 3
        add a,a
        add a,a
        ld hl,gt_pos
        add hl,a
        ld e,(hl)
        inc hl
        ld d,(hl)
        inc hl
        ld (h_x),de
        ld e,(hl)
        inc hl
        ld d,(hl)
        ld (h_y),de
        ret
gt_pos:     dw 3424, 608, 288, 960, 96, 96, 3168, 176
gt_done:    db 0
    ELSE
        ret
    ENDIF

; ---- world 1: pixel sparks ---------------------------------------------------------------------------------------

; 10 sparks into the first free slots, at (x + 3 + 0..7, y + 23 + 0..15), vx 4 - 0..15, vy -8..7
@g2_spark_emit:
        ld bc,3
        add hl,bc
        ld (ex),hl
        ld hl,23
        add hl,de
        ld (ey),hl
        ld ix,spk
        ld b,NSPK
        ld c,10
.f:     ld a,(ix + 0)
        or (ix + 1)
        jr nz,.n
        push bc
        call rand16
        ld a,l
        and 7
        ld hl,(ex)
        add hl,a
        ld (ix + 0),l
        ld (ix + 1),h
        call rand16
        ld a,l
        and 15
        ld hl,(ey)
        add hl,a
        ld (ix + 2),l
        ld (ix + 3),h
        call rand16
        ld a,l
        push af
        and 15
        neg
        add a,4
        call sxw
        ld (ix + 4),l
        ld (ix + 5),h
        pop af                          ; (the same random word: bits 4-7)
        rrca
        rrca
        rrca
        rrca
        and 15
        sub 8
        call sxw
        ld (ix + 6),l
        ld (ix + 7),h
        pop bc
        dec c
        ret z
.n:     ld de,SPK
        add ix,de
        djnz .f
        ret

; A -> HL sign-extended
sxw:
        ld l,a
        rla
        sbc a,a
        ld h,a
        ret

; in the fight: x += vx, y += vy, vy += 1 on h_alt = 0 passes; gone once outside the
; original's view (screen x 0..318, y 0..190); else a 2x2 dot of colour 7 at (x & ~1, y) (planes 0-2 set, 3 cleared)
@g2_sparks:
        ld ix,spk
        ld b,NSPK
.s:     push bc
        ld a,(ix + 0)
        or (ix + 1)
        call nz,.one
        ld de,SPK
        add ix,de
        pop bc
        djnz .s
        ret
.one:   ld l,(ix + 0)
        ld h,(ix + 1)
        ld e,(ix + 4)
        ld d,(ix + 5)
        add hl,de
        ld (ix + 0),l
        ld (ix + 1),h
        ld (ex),hl
        ld l,(ix + 2)
        ld h,(ix + 3)
        ld e,(ix + 6)
        ld d,(ix + 7)
        add hl,de
        ld (ix + 2),l
        ld (ix + 3),h
        ld (ey),hl
        ld a,(h_alt)
        or a
        jr nz,.v
        inc de
        ld (ix + 6),e
        ld (ix + 7),d
.v:     ld hl,(ex)
        ld de,(c_x)
        or a
        sbc hl,de
        jp m,.off
        ld de,319
        call cmp_signed
        jr nc,.off
        ld hl,(ey)
        ld de,(c_y)
        or a
        sbc hl,de
        jp m,.off
        ld de,191
        call cmp_signed
        jr nc,.off
        ld hl,(ex)
        res 0,l
        ld de,(ey)
        jp dot_add
.off:   xor a
        ld (ix + 0),a
        ld (ix + 1),a
        ret

; ---- world 3: screen shake (display only: added to the view, not the camera) -----------------------------------

; the stomp (shake = 8); the shake starts the pass after, as it runs before the guardian
@g2_shake_go:
        ld a,9
        ld (shake),a
        ret

; while shake > 0, the camera x +4 on passes where h_half was 0, -4 on the others (so it comes back)
@g2_shake_step:
        ld a,(shake)
        or a
        ret z
        dec a
        ld (shake),a
        cp 8
        ret nc
        or a
        ld hl,0
        jr z,.set                       ; (the last one brings it back to 0 in any case)
        ld de,4                         ; (-4 on the first pass after the stomp)
        ld a,(h_half)
        or a
        jr z,.add
        ld de,-4
.add:   ld hl,(g_shake_dx)
        add hl,de
.set:   ld (g_shake_dx),hl
        ret

; ---- world 2: the leg chain and its claw ------------------------------------------------------------------------

@g2_w2_reset:
        ld hl,256
        ld (ang0),hl
        ld hl,304
        ld (ang1),hl
        ld hl,336
        ld (ang2),hl
        ld hl,24
        ld (stp0),hl
        ld (stp1),hl
        ld (stp2),hl
        ret

; HL = body x, DE = body y, BC = head hit points -> BC (-2 once the chain has burst)
@g2_chain:
        ld (hhp),bc
        ld bc,60                        ; the anchor = body + (60, 31)
        add hl,bc
        ld (cp0),hl
        ld hl,31
        add hl,de
        ld (cp0 + 2),hl
        ld hl,(ang1)                    ; c1 = anchor + v(a1) / 2, c2 = anchor + v(a2), c3 = anchor + 1.5 v(a0)
        call ang_v                      ; (v = (sin a, -cos a) * 32767 >> 10)
        sra d
        sra e
        ld ix,cp1
        call cp_set
        ld hl,(ang2)
        call ang_v
        ld ix,cp2
        call cp_set
        ld hl,(ang0)
        call ang_v
        ld a,d
        sra a
        add a,d
        ld d,a
        ld a,e
        sra a
        add a,e
        ld e,a
        ld ix,cp3
        call cp_set
        ld ix,ang0                      ; each angle steps 24, turning at 256 and 600
        call ang_step
        ld ix,ang1
        call ang_step
        ld ix,ang2
        call ang_step
        ld hl,(hhp)                     ; head below -1: no chain, no claw
        ld de,-1
        call cmp_signed
        jr c,.ret
        ld iy,bez                       ; ten balls at t = 0, 20 .. 180 of the curve's 200 steps
        ld ix,balls
        ld b,10
.b:     push bc
        call bez_pt
        ld hl,(hhp)
        bit 7,h
        jr nz,.burst
        ld hl,(px)                      ; drawn (guard22's small ball, 472) and its 8x8 box kept
        ld (ix + 0),l
        ld (ix + 1),h
        ld de,(py)
        ld (ix + 2),e
        ld (ix + 3),d
        ld bc,SPR_GRD_FIRST + 24
        call spr_add
        jr .nb
.burst: ld hl,(px)                      ; the head has just died: each ball bursts into a spark that flies on
        ld e,(ix + 0)                   ; with the ball's last movement
        ld d,(ix + 1)
        or a
        sbc hl,de
        ld b,l
        ld hl,(py)
        ld e,(ix + 2)
        ld d,(ix + 3)
        or a
        sbc hl,de
        ld c,l
        ld hl,(px)
        dec hl
        dec hl
        ld de,(py)
        dec de
        dec de
        push ix
        push iy
        call x_wpn_spark
        pop iy
        pop ix
.nb:    ld de,8
        add iy,de
        ld de,4
        add ix,de
        pop bc
        djnz .b
        ld hl,(hhp)
        bit 7,h
        jr z,claw
        ld hl,-2
        ld (hhp),hl
.ret:   ld bc,(hhp)
        ret

; the claw at the last ball, its pose from the first angle (after this pass's step) and its direction
claw:
        ld hl,(ang0)                    ; (a0 - 256) / 24, at least 0
        ld de,-256
        add hl,de
        bit 7,h
        jr z,.p
        ld hl,0
.p:     ld c,24
        ld a,l
        ld b,h
        ld d,0                          ; HL / 24 by subtraction (at most 15)
.d:     ld a,l
        sub c
        ld l,a
        ld a,h
        sbc a,0
        ld h,a
        jr c,.q
        inc d
        jr .d
.q:     ld a,d
        ld hl,claw_up
        ld de,(stp0)
        bit 7,d
        jr z,.t
        ld hl,claw_dn
.t:     add hl,a
        ld a,(hl)
        ld (cfr),a
        cp 1                            ; pose 1, on passes where h_half is set: an aimed shot (speed 6) from the
        jr nz,.dr                       ; claw at the hero, the aim jolted by -4..3 in y and -8..7 in x
        ld a,(h_half)
        or a
        jr z,.dr
        ld hl,(h_x)
        push hl
        ld hl,(h_y)
        push hl
        call rand16
        ld a,l
        and 7
        sub 3
        neg
        call sxw
        ld de,(h_y)
        add hl,de
        ld (h_y),hl
        call rand16
        ld a,l
        and 15
        sub 8
        call sxw
        ld de,(h_x)
        add hl,de
        ld (h_x),hl
        ld hl,(px)
        ld de,(py)
        ld a,6
        call x_mon_shot_hero
        pop hl
        ld (h_y),hl
        pop hl
        ld (h_x),hl
.dr:    ld a,(cfr)                      ; frame 536 + pose at the last ball + the pose's offset
        add a,a
        ld hl,claw_off
        add hl,a
        ld a,(hl)
        call sxw
        ld de,(px)
        add hl,de
        ld (clx),hl
        ld a,(cfr)
        add a,a
        ld hl,claw_off + 1
        add hl,a
        ld a,(hl)
        call sxw
        ld de,(py)
        add hl,de
        ld (cly),hl
        ex de,hl
        ld hl,(cfr)
        ld h,0
        ld bc,SPR_GRD_FIRST + 88
        add hl,bc
        ld b,h
        ld c,l
        ld hl,(clx)
        call spr_add
        ld bc,(hhp)
        ret

; the claw (16x16) and the ten balls (8x8) against the head's hit points (head >= 0 only)
@g2_chain_hits:
        bit 7,b
        ret nz
        push ix
        push bc
        pop ix
        ld hl,(clx)
        ld de,(cly)
        ld bc,16 << 8 | 16
        call x_mon_hit
        ld iy,balls
        ld b,10
.b:     push bc
        ld l,(iy + 0)
        ld h,(iy + 1)
        ld e,(iy + 2)
        ld d,(iy + 3)
        ld bc,8 << 8 | 8
        call x_mon_hit
        ld bc,4
        add iy,bc
        pop bc
        djnz .b
        push ix
        pop bc
        pop ix
        ret

; HL = angle (240..616, a multiple of 8) -> D = x, E = y offset (sin and the -cos a quarter on, >> 10)
ang_v:
        ld de,-240
        add hl,de
        srl h
        rr l
        srl h
        rr l                            ; (a - 240) / 4 = 2 * index
        ld de,ang_tab
        add hl,de
        ld d,(hl)
        inc hl
        ld e,(hl)
        ret

; IX = control point: anchor + (D, E) signed
cp_set:
        ld a,d
        call sxw
        ld bc,(cp0)
        add hl,bc
        ld (ix + 0),l
        ld (ix + 1),h
        ld a,e
        call sxw
        ld bc,(cp0 + 2)
        add hl,bc
        ld (ix + 2),l
        ld (ix + 3),h
        ret

; IX = angle (its step 6 bytes on): a += step; step turns when a <= 256 or a >= 600
ang_step:
        ld l,(ix + 0)
        ld h,(ix + 1)
        ld e,(ix + 6)
        ld d,(ix + 7)
        add hl,de
        ld (ix + 0),l
        ld (ix + 1),h
        ld de,257
        call cmp_signed
        jr c,.neg
        ld de,600
        call cmp_signed
        ret c
.neg:   xor a
        sub (ix + 6)
        ld (ix + 6),a
        sbc a,a
        sub (ix + 7)
        ld (ix + 7),a
        ret

; IY -> the ball's four weights: (px, py) = sum of weight * point >> 15 over anchor, c1, c2, c3
bez_pt:
        push ix
        ld hl,0
        ld (px),hl
        ld (py),hl
        ld ix,cp0
        ld b,4
.t:     push bc
        ld l,(iy + 0)
        ld h,(iy + 1)
        ld e,(ix + 0)
        ld d,(ix + 1)
        push hl
        call bmul
        ld de,(px)
        add hl,de
        ld (px),hl
        pop hl
        ld e,(ix + 2)
        ld d,(ix + 3)
        call bmul
        ld de,(py)
        add hl,de
        ld (py),hl
        inc iy
        inc iy
        ld bc,4
        add ix,bc
        pop bc
        djnz .t
        ld bc,-8
        add iy,bc
        pop ix
        ret

; HL = weight (0..32767), DE = coordinate (unsigned) -> HL = (HL * DE) >> 15: the four
; byte products in registers, A, BC, DE lost
bmul:
        ld b,d                          ; B = coordinate high, C = low
        ld c,e
        ld d,h
        ld e,b
        mul d,e                         ; high * high
        push de
        ld d,l
        ld e,c
        mul d,e                         ; low * low: only its high byte counts
        ld a,d
        ld d,h
        ld e,c
        mul d,e                         ; weight high * coordinate low
        push de
        ld d,l
        ld e,b
        mul d,e                         ; weight low * coordinate high
        pop hl
        ld b,0
        add hl,de
        jr nc,.c0
        inc b
.c0:    ld e,a
        ld d,0
        add hl,de
        jr nc,.c1
        inc b
.c1:    pop de                          ; B:H:L = the product >> 8
        ld a,h
        add a,e
        ld h,a
        ld a,b
        adc a,d
        ld b,a
        add hl,hl                       ; >> 7 more
        rl b
        ld l,h
        ld h,b
        ret

; what the beast flies at: the first magical gem (item 109) in the visible-item list (the items
; module's, page ITEM_PAGE at ITEM_VIS: count, then (world x, world y, type)), 48 above it, unless a potion (45) is on
; screen (then the list holds only the potion); else the hero. -> HL = x, DE = y
@g2_w2_target:
        nextreg $57,ITEM_PAGE
        ld a,($e700)
        or a
        jr z,.hero
        cp 21
        jr c,.n
        ld a,20
.n:     ld c,a
        ld b,a
        ld hl,$e700 + 5                 ; (the type of the first)
.p:     ld a,(hl)
        cp 45
        jr z,.hero
        ld de,5
        add hl,de
        djnz .p
        ld b,c
        ld hl,$e700 + 5
.g:     ld a,(hl)
        cp 109
        jr z,.gem
        ld de,5
        add hl,de
        djnz .g
.hero:  ld hl,(h_y)
        ex de,hl
        ld hl,(h_x)
        ret
.gem:   dec hl
        ld d,(hl)
        dec hl
        ld e,(hl)
        dec hl
        ex de,hl
        ld bc,-48
        add hl,bc
        ex de,hl                        ; DE = y - 48
        ld a,(hl)
        dec hl
        ld l,(hl)
        ld h,a
        ret

; ---- the HUD in a guardian fight ------------------------------------------------------------------------------
; In a fight the original leaves out the score panel; once the guardian's sprites are in it draws the
; guardian's jar at (272 + 8, 160): its last frame (empty) for the top rows, one of the four before it (the liquid's
; ripple, the hero jar's phase) below, the level = hit points * 24 / the world's full hit points. Here:
; tiles T_GJAR.. next to the hero's jar's row, from the guardian's sprite bank. Called by hud_pass (MMU6 = TM_PAGE,
; MMU7 = HUD_GFX), in place of its score call.

T_GJAR      equ 167                     ; 9 tiles (the tile page holds 176: 167-175)
GJ_COL      equ 36                      ; x 288 (top right, rows 0-2: the score panel is off in a fight)

@g2_hud:
        ld a,(g_guardian)
        or a
        jr nz,.fight
        ld a,(gj_on)
        or a
        jr z,.score
        xor a                           ; the fight is over: the jar off, the panel back
        ld (gj_on),a
        ld hl,TM_MAP + ROW_JAR * 40 + GJ_COL
        ld bc,$0303
        call hud_place
        ld hl,TM_MAP + ROW_SCORE * 40 + COL_SCORE
        ld a,T_SCORE
        ld bc,$020a
        call hud_place
        jp hud_score
.score: ld a,(g_hud)
        bit 0,a
        ret z
        jp hud_score
.fight: ld a,(TM_MAP + ROW_SCORE * 40 + COL_SCORE)     ; the panel off (also after a hud_init)
        or a
        jr z,.p0
        ld hl,TM_MAP + ROW_SCORE * 40 + COL_SCORE
        xor a
        ld bc,$020a
        call hud_place
.p0:    ld a,1
        ld (gj_on),a
        ld a,(g_grd_jar)
        or a
        ret z                           ; (its sprites not in yet: no jar)
        dec a
        ld e,a
        ld d,0
        ld hl,gj_tab                    ; (first frame, full hit points)
        add hl,de
        add hl,de
        add hl,de
        add hl,de
        ld c,(hl)
        inc hl
        ld b,(hl)
        inc hl
        ld (gj_f),bc
        ld e,(hl)
        inc hl
        ld d,(hl)                       ; DE = full
        ld hl,(g_grd_hp)                ; level = hp * 24 / full, 0..24
        bit 7,h
        ld a,0
        jr nz,.lv
        push de
        ld b,h
        ld c,l
        add hl,hl
        add hl,bc                       ; * 3 (< 18001)
        ld c,0
        add hl,hl
        rl c
        add hl,hl
        rl c
        add hl,hl
        rl c                            ; C:HL = hp * 24
        pop de
        ld b,0
.dv:    or a
        sbc hl,de
        ld a,c
        sbc a,0
        ld c,a
        jr c,.dq
        inc b
        jr .dv
.dq:    ld a,b
        cp 25
        jr c,.lv
        ld a,24
.lv:    ld b,a
        ld a,(TM_MAP + ROW_JAR * 40 + GJ_COL)   ; (redrawn after a hud_init)
        or a
        jr z,.draw
        ld a,(gj_lv)
        cp b
        jr nz,.draw
        ld a,(hud_phase)
        ld c,a
        ld a,(gj_ph)
        cp c
        ret z
.draw:  ld a,b
        ld (gj_lv),a
        ld a,24                         ; rows from the empty frame: ((24 - level) >> 1) + 6
        sub b
        srl a
        add a,6
        ld (gj_top),a
        ld a,(hud_phase)
        ld (gj_ph),a
        ld a,(hud_dfr)                  ; (in a pass: drawn by hud_late at the next frame's end)
        or a
        jr z,g2_jdraw
        ld hl,hud_pend
        set 1,(hl)
        ret
@g2_jdraw:
        ld a,4                          ; the empty jar's rows above the level, the ripple's full one's below, from
        call gj_img                     ; their pictures (decoded once: gj_img), straight into the tiles
        ld (jt_e),hl
        ld a,(hud_phase)
        call gj_img
        ld (jt_f),hl
        ld a,(gj_top)
        ld (jt_top),a
        ld de,TM_TILES + T_GJAR * 32
        ld b,24
        call jar_tiles
        nextreg $57,HUD_GFX
        ld hl,TM_MAP + ROW_JAR * 40 + GJ_COL
        ld a,T_GJAR
        ld bc,$0303
        jp hud_place

; A = jar frame 0-4 (0-3 the ripple's, 4 empty) -> HL = its picture, 24 rows of 12 bytes, in page GJ_PAGE at MMU7
; (mapped). Each is decoded from the guardian's sprite bank the first time it is wanted (gj_row's 24 rows: what each
; redraw did before), and again whenever the sprite data may have changed (sprites.asm spr_gen) or the world is
; another. Page GJ_PAGE's zeros (a level's tables loaded) mean none yet.
GJ_PAGE     equ LT_WPN                  ; (sprcache.asm's page, after its tables)
GJ_V        equ $e000 + $11f0           ; the world, spr_gen and the pictures made (bits 0-4) they are for
GJ_IMG      equ $e000 + $1200           ; 5 x 288
gj_img: ld c,a
        nextreg $57,GJ_PAGE
        ld hl,GJ_V
        ld a,(g_grd_jar)
        cp (hl)
        jr nz,.new
        inc hl
        ld a,(spr_gen)
        cp (hl)
        jr z,.ok
.new:   ld hl,GJ_V
        ld a,(g_grd_jar)
        ld (hl),a
        inc hl
        ld a,(spr_gen)
        ld (hl),a
        inc hl
        ld (hl),0
.ok:    ld b,c                          ; its bit: 1 << frame
        inc b
        xor a
        scf
.bit:   rla
        djnz .bit
        ld (gj_bit),a
        ld hl,GJ_IMG                    ; HL = GJ_IMG + frame * 288
        ld de,288
        ld a,c
        or a
        jr z,.p0
        ld b,a
.m:     add hl,de
        djnz .m
.p0:    ld a,(GJ_V + 2)
        ld b,a
        ld a,(gj_bit)
        and b
        ret nz                          ; (made already)
        push hl                         ; made: 24 rows into hud_buf, then here
        ld a,c
        ld (gj_k),a
        ld de,hud_buf
        ld c,0
.r:     ld a,(gj_k)
        push bc
        call gj_row
        pop bc
        inc c
        ld a,c
        cp 24
        jr c,.r
        nextreg $57,GJ_PAGE
        pop de
        push de
        ld hl,hud_buf
        ld bc,288
        ldir
        ld hl,GJ_V + 2
        ld a,(gj_bit)
        or (hl)
        ld (hl),a
        pop hl
        ret

; A = frame offset from the jar's first, C = row (0-23), DE -> hud_buf row: its pixels 8-31 (12 bytes); DE advanced
gj_row:
        push de
        ld hl,(gj_f)
        add hl,a
        ld de,-SPR_GRD_FIRST
        add hl,de
        add hl,hl
        add hl,hl
        ld de,$e008
        add hl,de
        nextreg $57,SPR_GRD_PAGE
        ld a,(hl)                       ; columns
        inc hl
        inc hl
        ld e,(hl)
        inc hl
        ld d,(hl)                       ; first pattern
        ld b,a
        ld a,c                          ; + (row / 16) * columns
        and $f0
        jr z,.p
        ld a,b
        add a,e
        ld e,a
        jr nc,.p
        inc d
.p:     ld a,c
        and 15
        add a,a
        add a,a
        add a,a
        ld (gj_l),a                     ; row in the pattern * 8
        ex de,hl
        pop de
        push hl
        ld a,4                          ; pattern 1: bytes 4-7
        call gj_pat
        pop hl
        inc hl
        xor a                           ; pattern 2: bytes 0-7
        jr gj_pat

; HL = pattern, A = first byte of the row: copy to DE up to the row's end; MMU7 = its page
gj_pat:
        push hl
        ld b,a
        ld a,l
        and $c0
        rlca
        rlca
        ld c,a
        ld a,h
        add a,a
        add a,a
        add a,c
        add a,SPR_GRD_PAGE
        nextreg $57,a
        ld a,l
        and 63
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        ld a,(gj_l)
        add a,b
        add hl,a
        ld a,h
        add a,$e0
        ld h,a
        ld a,8
        sub b
        ld c,a
        ld b,0
        ldir
        pop hl
        ret

; per world: the jar's first frame (disk frames 484 / 568 / 464 / 467), the full hit points
gj_tab:     dw SPR_GRD_FIRST + 36, 1500, SPR_GRD_FIRST + 120, 4400, SPR_GRD_FIRST + 16, 2250, SPR_GRD_FIRST + 19, 6000

gj_on:      db 0
gj_f:       dw 0
gj_lv:      db 0
gj_ph:      db 0
gj_top:     db 0
gj_l:       db 0
gj_bit:     db 0
gj_k:       db 0

; ---- data ------------------------------------------------------------------------------------------------------

; for angles 240, 248 .. 616: sin a >> 10, -cos a >> 10 (from a table of 512 words a turn, 32767 tall)
ang_tab:
        db 31, -4, 31, -2, 31, 0, 31, 1, 31, 3, 31, 4, 31, 6, 31, 7, 30, 9, 30, 10, 29, 12, 28, 13, 28, 15, 27, 16
        db 26, 17, 25, 19, 24, 20, 23, 21, 22, 22, 21, 23, 20, 24, 19, 25, 17, 26, 16, 27, 15, 28, 13, 28, 12, 29
        db 10, 30, 9, 30, 7, 31, 6, 31, 4, 31, 3, 31, 1, 31, 0, 31, -2, 31, -4, 31, -5, 31, -7, 31, -8, 31, -10, 30
        db -11, 30, -13, 29, -14, 28, -16, 28, -17, 27, -18, 26, -20, 25

; bezier.dat halved at t = 0, 20 .. 180: the cubic's four weights (anchor, c1, c2, c3)
bez:
        dw 32767, 0, 0, 0
        dw 23887, 7962, 884, 33
        dw 16777, 12582, 3145, 262
        dw 11239, 14450, 6193, 884
        dw 7078, 14155, 9437, 2097
        dw 4096, 12288, 12288, 4096
        dw 2097, 9437, 14155, 7078
        dw 884, 6193, 14450, 11239
        dw 262, 3145, 12582, 16777
        dw 33, 884, 7962, 23887

; claw pose by (a0 - 256) / 24 while a0 rises / falls (pose 1 shoots)
claw_up:    db 6, 5, 4, 4, 4, 4, 4, 4, 4, 5, 5, 5, 5, 5, 5, 0
claw_dn:    db 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 0, 7, 6
; per pose the claw's offset from the last ball
claw_off:   db -8, 0, -11, -4, -7, -7, -4, -10, -1, -7, 2, -4, -1, -2, -4, 2

; ---- state -----------------------------------------------------------------------------------------------------

shake:      db 0                        ; (+1 for the stomp's own pass)
ex:         dw 0
ey:         dw 0
hhp:        dw 0
px:         dw 0
py:         dw 0
cfr:        db 0
clx:        dw 0
cly:        dw 0
ang0:       dw 0
ang1:       dw 0
ang2:       dw 0
stp0:       dw 0
stp1:       dw 0
stp2:       dw 0
cp0:        dw 0, 0                     ; anchor
cp1:        dw 0, 0
cp2:        dw 0, 0
cp3:        dw 0, 0
balls:      ds 4 * 10
spk:        ds NSPK * SPK

        ENDMODULE
