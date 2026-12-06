; The guardians (trigger kind 11, collision value 254): the four end-of-world fights.
; Entry points (called through far.asm stubs x_<name>; engine.md has the conventions):
;   grd_init: level start
;   grd_start: trigger kind 11: the fight begins (the caller marks the trigger used)
;   grd_pass: each pass while g_guardian != 0 (in place of the wave monsters)
;   grd_post: every pass, after grd_pass / the waves: the death effects, the falling world 3 corpse, the score
;     count-up and the camera lock, which outlive the fight
;   grd_respawn: the hero lost a life during the fight: the guardian back to its start
;     (position, script; not its hit points)
; When a guardian dies: g_guardian = 0, g_grd_dead = 1 (the lead's logic acts on it: world 4 = the ending), the
; level music returns.
;
; Projectiles are this module's own list (15 slots of 10 bytes); the monsters module's
; shot lists are not used. Weapon hits: shot_scan reads the shot map (page SHOT_PAGE).
; Sound: sfx with the game's effect numbers.

        MODULE gd

NSLOT       equ 15                      ; 15 x 10 bytes
NSPARK      equ 12                      ; hit sparks
NSHARD      equ 32                      ; starburst shards
NSPRAY      equ 10
FR          equ SPR_GRD_FIRST - 448     ; the disk's guardian frame 448+n -> our 600+n

; ---- entry points ----------------------------------------------------------------------------------------------

@grd_init:
        xor a
        ld (g_guardian),a
        ld (g_grd_dead),a
        ld (gw),a
        ld (gload),a
        ld (lock),a
        ld (bonus),a
        ld (corpse),a
        ld (w4intro),a
        ld (sb_on),a
        call clr_slots
        ld hl,sparks                    ; sparks, shards, spray: all free
        ld de,sparks + 1
        ld bc,FX_END - sparks - 1
        ld (hl),0
        ldir
    IFDEF GRDTEST
        call x_g2_init                  ; (world 1's pixel sparks, world 3's shake: guardian2.asm)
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
        jp x_g2_init                    ; (world 1's pixel sparks, world 3's shake: guardian2.asm)
    ENDIF

@grd_start:
        ld a,(g_guardian)
        or a
        ret nz
        inc a
        ld (g_guardian),a
        xor a
        ld (g_grd_dead),a
        ld (corpse),a
        ld (gload),a
        ld (bonus),a
        call clr_slots
        ld a,(g_level)
        ld (gw),a
        dec a
        jp z,w1_start
        dec a
        jp z,w2_start
        dec a
        jp z,w3_start
        jp w4_start

@grd_respawn:
        xor a                           ; (the respawn ends any camera lock; a live W2/W4 fight locks again)
        ld (lock),a
        ld a,(g_guardian)
        or a
        ret z
        ld a,(gw)
        dec a
        jp z,w1_respawn
        dec a
        jp z,w2_respawn
        dec a
        jp z,w3_respawn
        jp w4_respawn

@grd_pass:
        call lock_apply                 ; (camera_follow ran this pass: the lock wins)
        ld a,(gw)
        dec a
        jp z,w1_pass
        dec a
        jp z,w2_pass
        dec a
        jp z,w3_pass
        jp w4_pass

@grd_post:
        ld a,(corpse)
        or a
        call nz,w3_corpse
        call sparks_pass
        call shards_pass
        call spray_pass
        ld a,(bonus)                    ; +1000 points a pass for world*10 passes (W1: 10,000 in all)
        or a
        jr z,.lk
        dec a
        ld (bonus),a
        ld hl,1000
        call score_add
.lk:    ld a,(g_guardian)               ; the HUD's guardian jar: the world while its sprites are in
        or a
        jr z,.j
        ld a,(gload)
        or a
        jr z,.j
        ld a,(gw)
.j:     ld (g_grd_jar),a
        ld hl,(ghp)
        ld (g_grd_hp),hl
        call x_g2_shake_step            ; (runs at the start of the next pass, as the original)
    IFDEF GRDTRACE
        call trace                      ; (test builds: this pass's state to JNEXT's magic port $0123)
    ENDIF
    IFDEF GRDLOW
        call lowhp                      ; (test builds: few hit points, to reach the death quickly)
    ENDIF
        jp lock_step

    IFDEF GRDLOW
lowhp:  ld a,(g_guardian)
        or a
        ret z
        ld a,(gw)
        cp 4
        jr z,.w4
        ld a,(lowdone)
        or a
        ret nz
        inc a
        ld (lowdone),a
        ld hl,300
        ld (ghp),hl
        ld hl,100
        ld (hhead),hl
        ld hl,200
        ld (hbody),hl
        ret
.w4:    ld hl,(sphp)                    ; (each serpent 60)
        ld de,61
        call cmp_signed
        ret c
        ld hl,60
        ld (sphp),hl
        ret
lowdone:    db 0
    ENDIF
    IFDEF GRDTRACE
trace:  ld hl,tr_list
        ld bc,$0123
.w:     ld e,(hl)
        inc hl
        ld d,(hl)
        inc hl
        ld a,d
        or e
        ret z
        ld a,(de)
        out (c),a
        inc de
        ld a,(de)
        out (c),a
        jr .w
tr_list:    dw frames, g_guardian, gpose, gx, gy, ghp, h_x, h_y, g_energy, lock, hhead, hbody, c_x, c_y, g_shake_dx
            dw g_grd_dead, gload, g_level, sky, mouth, sphp, hdpx, hdpy, 0
    ENDIF

; ---- loading and music -----------------------------------------------------------------------------------------

; the guardian's sprites into pages 86-95 (all sound off meanwhile), then the boss music
grd_load:
        xor a
        ld c,150
        call sfx
        call sd_stop
        ld a,(gw)
        call x_load_grd
        ld a,1
        ld (gload),a
        ld hl,role_boss
        jr mus_role_hl

; the level's music again (world 1-4)
mus_level:
        ld a,(g_level)
        dec a
        and 3
        add a,a
        ld e,a
        ld d,0
        ld hl,role_worlds
        add hl,de
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
mus_role_hl:
        ld (mus_role),hl
        ld a,(mus_set)
        jp music_set

; ---- world 1: the swordsman ------------------------------------------------------------------------------

w1_start:
        call grd_load
        ld hl,1500
        ld (ghp),hl
w1_respawn:
        ld hl,3872
        ld (gx),hl
        ld hl,560
        ld (gy),hl
        xor a
        ld (gpose),a
        ld hl,w1_script
        ld (gscr),hl
        jp clr_slots

w1_pass:
        call w1_update
        call x_g2_sparks
        jp balls_pass

w1_update:
        ld hl,(ghp)
        bit 7,h
        ret nz
        ld a,(gpose)
        ld b,a
        ld a,(h_half)                   ; every 2nd pass: the next (pose, dx)
        or a
        jr nz,.odd
        ld hl,(gscr)
        ld b,(hl)
        inc hl
        ld a,(hl)
        inc hl
        push hl
        call sext
        ld hl,(gx)
        add hl,de
        ld (gx),hl
        pop hl
        bit 7,(hl)
        jr z,.nl
        ld hl,w1_script
.nl:    ld (gscr),hl
        ld a,b                          ; pose 16: 10 pixel sparks from the sword
        cp 16
        jr nz,.snd
        push bc
        ld hl,(gx)
        ld de,(gy)
        call x_g2_spark_emit
        pop bc
        jr .snd
.odd:   ld a,b                          ; the pass after a pose 16 step: the ball
        cp 16
        call z,throw_ball
.snd:   ld a,b
        cp 3
        jr z,.foot
        cp 9
        jr z,.foot
        cp 10
        jr nz,.wu
.foot:  ld a,46                         ; footfall
        ld c,30
        call g_sfx
.wu:    ld a,b
        cp 14
        jr nz,.dr
        ld a,48                         ; sword wind-up
        ld c,41
        call g_sfx
.dr:    ld a,b
        ld (gpose),a
        call draw_pair_2p               ; frames 448+2p, 449+2p at (x, y), (x+32, y)
        ld hl,(gx)
        ld de,16
        add hl,de
        ld de,(gy)
        ld bc,48 << 8 | 96
        call set_box
        ld bc,(ghp)
        call grd_hit
        ld (ghp),bc
        bit 7,b
        ret z
        jp grd_death

; frames FR+448+2*pose and +1 at (gx, gy) and (gx+32, gy)
draw_pair_2p:
        ld a,(gpose)
        ld l,a
        ld h,0
        add hl,hl
        jr draw_pair
; frames FR+448+pose and +1
draw_pair_p:
        ld a,(gpose)
        ld l,a
        ld h,0
draw_pair:
        ld bc,SPR_GRD_FIRST
        add hl,bc
        push hl
        ld b,h
        ld c,l
        ld hl,(gx)
        ld de,(gy)
        call spr_add
        pop bc
        inc bc
        ld hl,(gx)
        ld de,32
        add hl,de
        ld de,(gy)
        jp spr_add

; sfx panned at the guardian's middle (gx + 24; worlds 1-3). Registers kept but AF
g_sfx:  push hl
        push de
        ld hl,(gx)
        ld de,24
        add hl,de
        call sfx_at
        pop de
        pop hl
        ret

; a ball from (x, y+22), vy 8, vx -6 (B kept)
throw_ball:
        push bc
        ld a,35                         ; the throw
        ld c,75
        call g_sfx
        ld b,NSLOT
        call slot_free
        jr c,.no
        ld hl,(gx)
        ld de,(gy)
        ld bc,22
        ex de,hl
        add hl,bc
        ex de,hl
        ld bc,8
        call slot_set                   ; x, y, +4 = vy
        ld (ix + 8),-6
        ld (ix + 9),$ff
.no:    pop bc
        ret

; IX = slot: +0 x = HL, +2 y = DE, +4 = BC, +6 anim = 0
slot_set:
        ld (ix + 0),l
        ld (ix + 1),h
        ld (ix + 2),e
        ld (ix + 3),d
        ld (ix + 4),c
        ld (ix + 5),b
        ld (ix + 6),0
        ld (ix + 7),0
        ret

; the bouncing balls (+4 vy, +6 anim, +8 vx)
balls_pass:
        ld ix,slots
        ld b,NSLOT
.s:     push bc
        bit 7,(ix + 7)
        call z,ball_one
        ld bc,10
        add ix,bc
        pop bc
        djnz .s
        ret

ball_one:
        ld l,(ix + 0)
        ld h,(ix + 1)
        ld e,(ix + 8)
        ld d,(ix + 9)
        add hl,de
        ld (bx),hl
        ld l,(ix + 2)
        ld h,(ix + 3)
        ld e,(ix + 4)
        ld d,(ix + 5)
        add hl,de
        ld (by),hl
        inc de                          ; vy += 1
        ld (ix + 4),e
        ld (ix + 5),d
        bit 7,d
        jr nz,.store                    ; rising: no wall tests
        ld hl,(bx)
        ld de,(by)
        call coll_at
        cp 1
        jr nz,.floor
        ld b,(ix + 8)                   ; into a wall: a spark, gone
        ld c,(ix + 4)
        call spark_add
        jp slot_kill
.floor: ld hl,16
        add hl,de
        ex de,hl
        ld hl,(bx)
        call coll_at
        cp 1
        jr nz,.store
        ld a,31                         ; bounces and splits
        ld c,3
        push hl
        ld hl,(bx)                      ; (panned at the ball)
        call sfx_at
        pop hl
        ld (ix + 4),-11
        ld (ix + 5),$ff
        ld e,(ix + 8)
        ld d,(ix + 9)
        push ix
        push de
        ld b,NSLOT
        call slot_free
        pop de
        jr c,.nos
        push de
        ld hl,(bx)
        ld de,(by)
        ld bc,-11
        call slot_set
        call rand16                     ; vx = vx - 1 or vx
        pop de
        dec de
        bit 0,l
        jr z,.v
        inc de
.v:     ld (ix + 8),e
        ld (ix + 9),d
.nos:   pop ix
.store: ld hl,(bx)
        ld (ix + 0),l
        ld (ix + 1),h
        ld hl,(by)
        ld (ix + 2),l
        ld (ix + 3),h
        ld a,(h_half)
        or a
        jr nz,.an
        ld a,(ix + 6)
        inc a
        and 3
        ld (ix + 6),a
.an:    ld a,(ix + 6)
        add a,347 - 256                 ; object frame 347+anim (obj2)
        ld (bfr),a
        ld hl,(bx)                      ; gone off the side: sx <= -16 or > 360
        ld de,(c_x)
        or a
        sbc hl,de
        ld de,-15
        call cmp_signed
        jp c,slot_kill
        ld de,361
        call cmp_signed
        jp nc,slot_kill
        ld hl,(bx)                      ; the hero: point (x+10, y+8)
        ld de,10
        add hl,de
        push hl
        ld hl,(by)
        ld de,8
        add hl,de
        ex de,hl
        pop hl
        call hero_point
        call c,slot_kill_keep
        ld a,(bfr)
        ld c,a
        ld b,1
        ld hl,(bx)
        ld de,(by)
        jp spr_add

; ---- world 2: the winged beast ---------------------------------------------------------------------------------
; The leg chain (ten balls on a bezier curve from three swinging angles) and its claw, which fires
; aimed shots, are in guardian2.asm; they are hit against the head's hit points, the head, neck balls, wing
; and body against the body's.

w2_start:                               ; (no load yet: when the camera lock reaches state 4)
        ld hl,2000
        ld (hhead),hl
        ld hl,2400
        ld (hbody),hl
        ld hl,4400
        ld (ghp),hl
w2_respawn:
        ld a,1
        ld (g_halfdmg),a                ; half damage
        ld hl,640
        ld (gx),hl
        ld (btx),hl
        ld hl,880
        ld (gy),hl
        ld (bty),hl
        ld hl,-28
        ld (hdx),hl
        ld hl,-30
        ld (hdy),hl
        xor a
        ld (hidx),a
        ld (fbph),a
        ld (wingc),a
        dec a
        ld (hfire),a
        call x_g2_w2_reset              ; the leg angles
        jp clr_slots

w2_pass:
        ld hl,160                       ; the arena camera
        ld de,832
        call lock_on
        ld a,(gload)
        or a
        jr nz,.go
        ld a,(lock)
        cp 4
        ret c
        jp grd_load
.go:    call w2_body
        call w2_head                    ; draws, sets the hit boxes
        call w2_hits
        jp fireballs_pass

; the body drifts to a point near the hero, a quarter of the way a pass
w2_body:
        ld a,(hfire)
        bit 7,a
        jr nz,.move
.pick:  ld a,(lock)                     ; target = hero + (112, -60), shifted by (hero x - 128) / 4, random +-16
        cp 3
        ret c
        call x_g2_w2_target             ; HL, DE = the hero, or a magical gem on screen 48 higher
        ld (btx),hl
        ld bc,-60
        ex de,hl
        add hl,bc
        ld (bty),hl
        ld hl,(btx)
        ld de,-128
        add hl,de
        ex de,hl
        ld hl,(btx)
        ld bc,112
        add hl,bc
        ld (btx),hl
        bit 7,d
        jr nz,.rnd
        sra d
        rr e
        sra d
        rr e
        ld hl,(bty)
        add hl,de
        ld (bty),hl
        sra d
        rr e
        ld hl,(btx)
        or a
        sbc hl,de
        ld (btx),hl
.rnd:   call rnd_pm16
        ld hl,(btx)
        add hl,de
        ld (btx),hl
        call rnd_pm16
        ld hl,(bty)
        add hl,de
        ld (bty),hl
        ld a,(hfire)
        bit 7,a
        ret z
.move:  ld hl,(gx)                      ; there: a new target
        ld de,(btx)
        or a
        sbc hl,de
        ld b,h
        ld c,l
        ld hl,(gy)
        ld de,(bty)
        or a
        sbc hl,de
        ld a,h
        or l
        or b
        or c
        jr z,.pick
        sra h                           ; (x - tx) >> 2, at most 12; (y - ty) >> 2
        rr l
        sra h
        rr l
        ex de,hl
        ld hl,(gy)
        or a
        sbc hl,de
        ld (gy),hl
        sra b
        rr c
        sra b
        rr c
        ld h,b
        ld l,c
        ld de,13
        call cmp_signed
        jr c,.cx
        ld hl,12
.cx:    ex de,hl
        ld hl,(gx)
        or a
        sbc hl,de
        ld (gx),hl
        ret

; DE = random -16..15
rnd_pm16:
        call rand16
        ld a,l
        and 31
        sub 16
        jp sext

; head script, neck, wing, body; fire on head frame 2
w2_head:
        ld a,(h_alt)
        or a
        jr nz,.f
        ld a,(hidx)                     ; next step (dx, dy, frame); loop when the frame byte is negative
        add a,3
        ld e,a
        ld d,0
        ld hl,w2_script + 2
        add hl,de
        bit 7,(hl)
        jr z,.k
        xor a
.k:     ld (hidx),a
        ld e,a
        ld hl,w2_script
        add hl,de
        ld a,(hl)
        inc hl
        push hl
        call sext
        ld hl,(hdx)
        add hl,de
        ld (hdx),hl
        pop hl
        ld a,(hl)
        call sext
        ld hl,(hdy)
        add hl,de
        ld (hdy),hl
.f:     ld a,(hidx)
        ld e,a
        ld d,0
        ld hl,w2_script + 2
        add hl,de
        ld a,(hl)
        ld (hfr),a
        cp 2
        jr nz,.nf
        call w2_spit
        jr .pos
.nf:    ld a,-1
        ld (hfire),a
.pos:   ld hl,(gx)                      ; head = body + (hdx, hdy)
        ld de,(hdx)
        add hl,de
        ld (box0),hl
        ld hl,(gy)
        ld de,(hdy)
        add hl,de
        ld (box0 + 2),hl
        ld hl,(box0)                    ; P1 = head + (30, 5) (next to the head)
        ld de,30
        add hl,de
        ld (box3),hl
        ld hl,(box0 + 2)
        ld de,5
        add hl,de
        ld (box3 + 2),hl
        ld hl,(gx)                      ; P2 = body + (16, -11) (the neck's root)
        ld de,16
        add hl,de
        ld (box1),hl
        ld hl,(gy)
        ld de,-11
        add hl,de
        ld (box1 + 2),hl
        ld hl,(box1)                    ; P3 = P2 - (P2 - P1) / 2 + (1, 0)
        ld de,(box3)
        or a
        sbc hl,de
        sra h
        rr l
        ex de,hl
        ld hl,(box1)
        or a
        sbc hl,de
        inc hl
        ld (box2),hl
        ld hl,(box1 + 2)
        ld de,(box3 + 2)
        or a
        sbc hl,de
        sra h
        rr l
        ex de,hl
        ld hl,(box1 + 2)
        or a
        sbc hl,de
        ld (box2 + 2),hl
        ld ix,box1                      ; neck balls P2, P3, P1 (guard21 frame 8: the ball, 0 shift)
        call .ball
        ld ix,box2
        call .ball
        ld ix,box3
        call .ball
        ld a,(hfr)                      ; head: guard22 pose, 0 shift (448 + 64 + 8f)
        add a,a
        add a,a
        add a,a
        ld l,a
        ld h,0
        ld bc,SPR_GRD_FIRST + 64
        add hl,bc
        ld b,h
        ld c,l
        ld hl,(box0)
        ld de,(box0 + 2)
        call spr_add
        ld a,(h_alt)                   ; wings: 4 phases, one step every 2nd pass; the beat sound on phase 0
        or a
        jr nz,.wg
        ld a,(wingc)
        inc a
        and 3
        ld (wingc),a
        jr nz,.wg
        ld a,38                         ; wing beat
        ld c,11
        call g_sfx
.wg:    ld a,(wingc)
        add a,a
        ld e,a
        ld d,0
        ld hl,wing_tab
        add hl,de
        ld c,(hl)                       ; frame base
        inc hl
        ld e,(hl)                       ; dy
        ld hl,(gy)
        ld a,-26
        add a,e
        push bc
        call sext
        pop bc
        add hl,de
        ld (box4 + 2),hl
        ld hl,(gx)
        ld de,36
        add hl,de
        ld (box4),hl
        ld b,0
        ld hl,SPR_GRD_FIRST
        add hl,bc
        ld b,h
        ld c,l
        ld hl,(box4)
        ld de,(box4 + 2)
        call spr_add
        ld hl,(gx)                      ; the leg chain and its claw (guardian2.asm)
        ld de,(gy)
        ld bc,(hhead)
        call x_g2_chain
        ld (hhead),bc
        ld hl,(gx)                      ; the body last (on top)
        ld (box5),hl
        ld de,(gy)
        ld (box5 + 2),de
        ld bc,SPR_GRD_FIRST
        jp spr_add
.ball:  ld l,(ix + 0)
        ld h,(ix + 1)
        ld e,(ix + 2)
        ld d,(ix + 3)
        ld bc,SPR_GRD_FIRST + 8
        jp spr_add

; wing phase -> frame base (guard22 0 / guard21 40 / guard21 48), dy
wing_tab:   db 56, 0, 40, 14, 48, 27, 40, 14

; a fireball from the mouth, up to 7 a breath (the sound on the second)
w2_spit:
        ld a,(hfire)
        cp 7
        ret z
        or a
        jr nz,.ns
        ld a,36                         ; fire breath
        ld c,60
        call g_sfx
.ns:    ld b,8
        call slot_free
        ret c
        ld hl,(gx)
        ld de,(hdx)
        add hl,de
        ld de,6
        add hl,de
        push hl
        ld hl,(gy)
        ld de,(hdy)
        add hl,de
        ld de,16
        add hl,de
        ex de,hl
        pop hl
        ld bc,7
        call slot_set
        ld hl,hfire
        inc (hl)
        ret

; the boxes against the body's hit points, then the balance between head and body
w2_hits:
        ld ix,box0
        ld iy,w2_sizes
        ld b,6
.b:     push bc
        ld l,(ix + 0)
        ld h,(ix + 1)
        ld e,(ix + 2)
        ld d,(ix + 3)
        ld b,(iy + 0)
        ld c,b
        call set_box
        ld bc,(hbody)
        push ix
        push iy
        call grd_hit
        pop iy
        pop ix
        ld (hbody),bc
        ld bc,4
        add ix,bc
        inc iy
        pop bc
        djnz .b
        ld bc,(hhead)                   ; the claw and the chain's ten balls against the head (head >= 0)
        call x_g2_chain_hits
        ld (hhead),bc
        ld hl,(hhead)                   ; total = max(head, 0) + body
        bit 7,h
        jr z,.t
        ld hl,0
.t:     ld de,(hbody)
        add hl,de
        ld (ghp),hl
        bit 7,h
        jr nz,.dead
        ld hl,(hhead)                   ; head >= body (and >= 0): half the head moves to the body
        bit 7,h
        ret nz
        ld de,(hbody)
        call cmp_signed
        ret c
        sra h
        rr l
        ex de,hl
        ld hl,(hhead)
        or a
        sbc hl,de
        ld (hhead),hl
        ld hl,(hbody)
        add hl,de
        ld (hbody),hl
        ret
.dead:  ld hl,352                       ; object 31 rises at (352, 896) (drop code 31)
        ld de,896
        ld a,31
        call x_item_drop
        jp grd_death

w2_sizes:   db 32, 16, 16, 16, 16, 64     ; head, neck balls P2 P3 P1, wing, body

; fireballs (+4 size countdown 7..0, +6 = 0 live): 7 left and 5 down a pass
fireballs_pass:
        ld ix,slots
        ld a,(fbph)
        ld c,a
        ld b,8
.s:     push bc
        bit 7,(ix + 7)
        call z,fireball_one
        pop bc
        inc c                           ; the flicker phase steps per slot
        ld a,c
        cp 3
        jr c,.p
        ld c,0
.p:     ld de,10
        add ix,de
        djnz .s
        ld a,(fbph)
        inc a
        cp 3
        jr c,.q
        xor a
.q:     ld (fbph),a
        ret

; IX = fireball, C = phase
fireball_one:
        ld l,(ix + 0)
        ld h,(ix + 1)
        ld de,-7
        add hl,de
        ld (ix + 0),l
        ld (ix + 1),h
        ld (bx),hl
        ld l,(ix + 2)
        ld h,(ix + 3)
        ld de,5
        add hl,de
        ld (ix + 2),l
        ld (ix + 3),h
        ld (by),hl
        ld de,(c_y)                     ; at screen y 176: sparks, gone
        or a
        sbc hl,de
        ld de,176
        call cmp_signed
        jr c,.fly
        call rand16
        ld a,l
        and 3
        neg
        sub 6
        ld b,a
        ld a,h
        and 3
        ld c,a
        ld hl,(bx)
        ld de,(by)
        call spark_add
        jp slot_kill
.fly:   ld a,(ix + 4)                   ; frame 544 + 3 * size + phase: small (565-567) at the mouth, growing as
        ld l,a                          ; the size counts down to 0 (544-546)
        add a,a
        add a,l
        add a,c
        ld l,a
        ld h,0
        ld bc,SPR_GRD_FIRST + 96
        add hl,bc
        ld b,h
        ld c,l
        ld hl,(bx)
        ld de,(by)
        call spr_add
        ld hl,(bx)
        ld de,10
        add hl,de
        push hl
        ld hl,(by)
        ld de,8
        add hl,de
        ex de,hl
        pop hl
        call hero_point
        jp c,slot_kill
        ld a,(h_alt)
        or a
        ret nz
        ld a,(ix + 4)
        or a
        ret z
        dec (ix + 4)
        ret

; ---- world 3: the horned giant ---------------------------------------------------------------------------

w3_start:
        call grd_load
        ld hl,2250
        ld (ghp),hl
w3_respawn:
        ld hl,704
        ld (gx),hl
        ld hl,112
        ld (gy),hl
        xor a
        ld (gpose),a
        ld hl,w3_script
        ld (gscr),hl
        ret

w3_pass:
        call w3_step
        call w3_shots
        call w3_fire
        call draw_pair_p
        ld hl,(gx)                      ; box (x+12, y) 40x88
        ld de,12
        add hl,de
        ld de,(gy)
        ld bc,40 << 8 | 88
        call set_box
        ld bc,(ghp)
        call grd_hit
        ld (ghp),bc
        bit 7,b
        ret z
        call grd_death
        ld a,1                          ; the corpse falls
        ld (corpse),a
        ld hl,0
        ld (cdy),hl
        ld hl,544                       ; object 31 at (544, 128) (drop code 31)
        ld de,128
        ld a,31
        call x_item_drop
        ld hl,g_difficulty              ; difficulty + 1
        inc (hl)
        ret

; (pose, dx, dy) a pass; pose -3 = stomp, other negatives = chase test
w3_step:
        ld hl,(ghp)
        bit 7,h
        ret nz
        ld a,(gpose)                    ; a shot only on the first pass of poses 29 / 39
        cp 29
        jr z,.c
        cp 39
.c:     ld a,0
        jr z,.f
        inc a
.f:     ld (shot85a),a
        ld hl,(gscr)
.rd:    ld b,(hl)                       ; pose
        inc hl
        ld a,(hl)                       ; dx code, dy + 8
        inc hl
        push hl
        ld c,a
        and 31
        sub 8
        ld (w3dy),a
        ld a,c
        rlca
        rlca
        rlca
        and 7
        ld e,a
        ld d,0
        ld hl,w3_dx
        add hl,de
        ld c,(hl)                       ; dx
        pop hl
        ld a,(gpose)
        cp b
        jr z,.ns
        ld a,b
        or a
        jr z,.st
        cp 25
        jr z,.st
        cp 8
        jr nz,.ns
.st:    push hl
        push bc
        ld a,37                         ; heavy step
        ld c,40
        call g_sfx
        pop bc
        pop hl
.ns:    bit 7,b
        jr z,.move
        ld a,b
        cp -3
        jr nz,.chase
        push hl                         ; stomp: the hero jolts up 16, the camera up 8, the screen shakes
        ld hl,(h_y)
        ld de,-16
        add hl,de
        ld (h_y),hl
        ld hl,(c_y)                     ; (even above the map's top: the original's camera is at y -16 after two
        ld de,-8                        ; stomps; the view stops at 0, hero_view)
        add hl,de
        ld (c_y),hl
        call x_g2_shake_go
        ld a,37                         ; the landing (the Amiga plays its stomp effect here)
        ld c,40
        call g_sfx
        pop hl
        jr .rd
.chase: push hl                         ; hero left of it: go on; else back 31 steps
        ld hl,(gx)
        ld de,(h_x)
        inc de
        call cmp_signed                 ; x < hero x + 1, i.e. x <= hero x
        pop hl
        jr nc,.rd
        ld de,-62                       ; (93 bytes = 31 entries)
        add hl,de
        jr .rd
.move:  ld (gscr),hl
        ld a,b
        ld (gpose),a
        ld a,c
        call sext
        ld hl,(gx)
        add hl,de
        ld de,97                        ; clamp 96..704
        call cmp_signed
        jr nc,.x1
        ld hl,96
.x1:    ld de,705
        call cmp_signed
        jr c,.x2
        ld hl,704
.x2:    ld (gx),hl
        ld a,(w3dy)
        call sext
        ld hl,(gy)
        add hl,de
        ld (gy),hl
        ld hl,(gscr)
        ld a,(hl)
        inc a
        ret nz
        ld hl,w3_script
        ld (gscr),hl
        ret

; pose 29 throws left, 39 right: {x+3 / x+29, y+19, vx -8 / +8, anim 2, vy -1 or +1}
w3_fire:
        ld a,(shot85a)
        or a
        ret z
        ld a,(gpose)
        ld bc,3
        ld de,-8
        cp 29
        jr z,.go
        cp 39
        ret nz
        ld bc,29
        ld de,8
.go:    push de
        push bc
        ld b,NSLOT
        call slot_free
        pop bc
        pop de
        ret c
        ld hl,(gx)
        add hl,bc
        ld (ix + 0),l
        ld (ix + 1),h
        ld hl,(gy)
        ld bc,19
        add hl,bc
        ld (ix + 2),l
        ld (ix + 3),h
        ld (ix + 4),e
        ld (ix + 5),d
        ld (ix + 6),2
        ld (ix + 7),0
        call rand16
        ld a,l
        and 2
        dec a
        ld (ix + 8),a
        rla
        sbc a,a
        ld (ix + 9),a
        ret

; the giant's fireballs (+4 vx, +6 anim, +8 vy): fall, 4 damage on the hero
w3_shots:
        ld ix,slots
        ld b,NSLOT
.s:     push bc
        bit 7,(ix + 7)
        call z,w3_shot
        ld bc,10
        add ix,bc
        pop bc
        djnz .s
        ret

w3_shot:
        ld l,(ix + 0)
        ld h,(ix + 1)
        ld e,(ix + 4)
        ld d,(ix + 5)
        add hl,de
        ld (ix + 0),l
        ld (ix + 1),h
        ld (bx),hl
        ld l,(ix + 2)
        ld h,(ix + 3)
        ld e,(ix + 8)
        ld d,(ix + 9)
        add hl,de
        ld (ix + 2),l
        ld (ix + 3),h
        ld (by),hl
        inc de
        ld (ix + 8),e
        ld (ix + 9),d
        ld a,(ix + 6)
        ld (bfr),a
        ld a,(h_half)
        or a
        jr nz,.a
        ld a,(ix + 6)
        inc a
        and 3
        ld (ix + 6),a
.a:     ld de,(c_y)                     ; below the view: gone
        or a
        sbc hl,de
        ld de,192
        call cmp_signed
        jp nc,slot_kill
        ld a,(bfr)                      ; frame 469+anim (guard31's fireballs)
        add a,21
        ld c,a
        ld b,0
        ld hl,SPR_GRD_FIRST
        add hl,bc
        ld b,h
        ld c,l
        ld hl,(bx)
        ld de,(by)
        call spr_add
        ld hl,(bx)                      ; the hero: point (x+18, y+16); 2 more and two spark bursts
        ld de,18
        add hl,de
        push hl
        ld hl,(by)
        ld de,16
        add hl,de
        ex de,hl
        pop hl
        call hero_point
        ret nc
        call slot_kill
        ld a,2
        call hurt_hero
        call .burst
.burst: call rand16
        ld a,l
        and 15
        sub 8
        call sext
        ld hl,(by)
        add hl,de
        push hl
        call rand16
        ld a,l
        and 15
        sub 8
        call sext
        ld hl,(bx)
        add hl,de
        push hl
        call rand16
        ld a,l
        and 7
        sub 4
        ld b,a
        ld a,h
        and 7
        sub 4
        ld c,a
        pop hl
        pop de
        jp spark_add

; after the death the corpse (pose 41 / 43) falls to y 112 and stays
w3_corpse:
        ld a,(gpose)
        cp 32
        ld a,41
        jr c,.p
        ld a,43
.p:     ld (cpose),a
        ld hl,(gy)
        ld de,(cdy)
        add hl,de
        ld de,112
        call cmp_signed
        jr c,.f
        ld hl,0
        ld (cdy),hl
        ld hl,112
        jr .s
.f:     push hl
        ld hl,(cdy)
        inc hl
        ld a,l
        cp 17
        jr c,.d
        ld l,16
.d:     ld (cdy),hl
        pop hl
.s:     ld (gy),hl
        ld a,(cpose)
        ld l,a
        ld h,0
        jp draw_pair

; ---- world 4: the skull and its serpent ------------------------------------------------------------------

w4_start:
        ld hl,384
        ld (sky),hl
        call grd_load
        ld hl,6000
        ld (ghp),hl
        ld a,2                          ; (2: the trigger pass, where the intro hook has already run)
        ld (w4intro),a
        xor a
        ld (w4sfx),a
        ld (spdie),a
        ld (blit),a
        ld (blitw),a
        call path_find
w4_respawn:
        ld a,-1
        ld (pja),a
        ld hl,120
        ld (mouth),hl
        ld hl,750
        ld (sphp),hl
        call clr_slots
        ld b,170                        ; the first serpent comes out after 170 passes
        jp serp_new_b

; the serpent's path: god04.pat's last path (page LT_PAT at $E000: 50 x (ptr, len) big-endian, ptr < 0 ends;
; path i at 400 + the lengths before it): x, y at +2, the step bytes (dx, dy nibbles) from +10 to its end
path_find:
        nextreg $57,LT_PAT
        ld ix,$e000
        ld hl,400                       ; offset of the current path
        ld de,0                         ; its length
.e:     bit 7,(ix + 0)
        jr nz,.last
        add hl,de
        ld d,(ix + 6)
        ld e,(ix + 7)
        ld bc,8
        add ix,bc
        jr .e
.last:  ld a,h
        or $e0
        ld h,a
        push hl
        add hl,de
        ld (pathend),hl
        pop hl
        inc hl
        inc hl
        ld d,(hl)
        inc hl
        ld e,(hl)
        inc hl
        ld (pathx),de
        ld d,(hl)
        inc hl
        ld e,(hl)
        ld (pathy),de
        ld de,5                         ; (HL is at +5: the steps from +10)
        add hl,de
        ld (pathdat),hl
        ret

; a new serpent (unless the skull is dead); delays 70, 72 ..
serp_new:
        ld hl,(ghp)
        bit 7,h
        ret nz
        ld b,70
serp_new_b:
        ld hl,w4_dir
        ld (dirp),hl
        ld ix,segs
        ld c,8
.s:     ld hl,(pathx)
        ld (ix + 0),l
        ld (ix + 1),h
        ld hl,(pathy)
        ld (ix + 2),l
        ld (ix + 3),h
        ld (ix + 4),b                   ; delay
        ld (ix + 5),0
        ld hl,(pathdat)
        ld (ix + 6),l
        ld (ix + 7),h
        ld hl,(pathend)
        ld (ix + 8),l
        ld (ix + 9),h
        inc b
        inc b
        ld de,SEG
        add ix,de
        dec c
        jr nz,.s
        ret

w4_pass:
        ld a,(w4sfx)                    ; the rumble once (fx 44; a loop on the Amiga, stopped at the top)
        or a
        jr nz,.s
        inc a
        ld (w4sfx),a
        ld a,44
        ld c,5
        call sfx
.s:     ld a,(w4intro)
        cp 2
        jr nz,.i
        dec a
        ld (w4intro),a
        jr .m
.i:     or a
        jr z,.st
        call w4_intro                   ; the intro hook
        jr .m
.st:    call skull_static
.m:     ld hl,(mouth)                   ; counts down; below 0 the mouth works
        dec hl
        ld (mouth),hl
        bit 7,h
        call nz,mouth_pass
        call proj_pass
        call serp_pass
        call w4shots_pass               ; the projectile's two shots (aimed shots in the original)
        ld hl,(ghp)                     ; the skull is tested but cannot be hurt (contact still hurts the hero)
        bit 7,h
        ret nz
        ld hl,2960
        ld de,(sky)
        ld bc,64 << 8 | 96
        call set_box
        ld bc,(ghp)
        jp grd_hit

; the camera locks on the arena, the skull rises 2 a pass from 384 to 176
w4_intro:
        ld hl,(sky)
        ld (skshown),hl
        ld hl,2912
        ld de,96
        call lock_on
        call skull_sprites
        ld hl,(sky)
        ld de,-2
        add hl,de
        ld (sky),hl
        ld de,176
        call cmp_signed
        ret nc
        ld hl,176
        ld (sky),hl
        ld a,3
        ld (lock),a
        xor a
        ld (w4intro),a
        ret

; after the rise the skull is a static background: once the camera is still, copy the skull
; into both Layer 2 buffers; until then draw it as sprites
skull_static:
        ld a,(blit)
        or a
        ret nz
        ld a,(lock)
        cp 4
        jr c,skull_sprites
        ld hl,blitw
        inc (hl)
        ld a,(hl)
        cp 4                            ; the camera has been still for a few passes: both buffers are there
        jr c,skull_sprites
        ld a,1
        ld (blit),a
        ld iy,l2_frame
        jr skull_each
skull_sprites:
        ld iy,spr_add
; IY = what to do with (HL = x, DE = y, BC = frame) for the jaw pieces and the 9 skull pieces
skull_each:
        ld hl,2950
        ld de,103
        call .jaw
        ld hl,2957
        ld de,75
        call .jaw
        ld ix,skull_tab
        ld b,9
        ld c,0
.p:     push bc
        ld l,(ix + 0)
        ld h,0
        ld de,2960
        add hl,de
        push hl
        ld l,(ix + 1)
        ld h,0
        ld de,(sky)
        add hl,de
        ex de,hl
        pop hl
        ld b,0
        push ix
        ld ix,SPR_GRD_FIRST
        add ix,bc
        ld b,ixh
        ld c,ixl
        pop ix
        call .go
        inc ix
        inc ix
        pop bc
        inc c
        djnz .p
        ret
.jaw:   push hl
        ld hl,(sky)
        add hl,de
        ex de,hl
        pop hl
        ld bc,SPR_GRD_FIRST + 13
.go:    jp (iy)

; (dx, dy) of guard41 frames 0-8
skull_tab:  db 0, 0, 16, 0, 48, 0, 16, 10, 64, 10, 64, 39, 64, 59, 16, 78, 32, 78

; the mouth opens (frames 457/458, 459/460) and spits on the widest step
mouth_pass:
        ld hl,(mouth)                   ; n = (-mouth + 4) >> 2
        ex de,hl
        ld hl,4
        or a
        sbc hl,de
        srl h
        rr l
        srl h
        rr l
        ld a,l
        cp 1
        jr nz,.n1
        ld a,45                         ; the mouth opens
        ld c,20
        call sfx
        ld a,1
.n1:    cp 3
        jr z,.spit
        jr c,.draw
        cp 4
        jr nz,.rst
        ld a,1
.draw:  and 2                           ; frames 457 + (n & 2) and +1 at screen (64, sky+58), (96, ..)
        add a,9
        ld (bfr),a
        ld hl,(sky)
        ld de,58
        add hl,de
        ld (by),hl
        ld hl,(c_x)
        ld de,64
        add hl,de
        ld (bx),hl
        ld a,(bfr)
        ld c,a
        ld b,0
        ld hl,SPR_GRD_FIRST
        add hl,bc
        push hl
        ld b,h
        ld c,l
        ld hl,(bx)
        ld de,(by)
        call spr_add
        pop bc
        inc bc
        ld hl,(bx)
        ld de,32
        add hl,de
        ld de,(by)
        jp spr_add
.rst:   ld hl,40
        ld (mouth),hl
        ret
.spit:  ld a,2
        call .draw
        ld a,(pja)                      ; one skull ball at a time: from (2986, sky+58), 40 hit points
        bit 7,a
        ret z
        ld hl,2986
        ld (pjx),hl
        ld hl,(sky)
        ld de,58
        add hl,de
        ld (pjy),hl
        xor a
        ld (pja),a
        ld hl,40
        ld (pjhp),hl
        ret

; the skull ball rolls right 6 a pass; shot down or past screen x 272 it bursts with two shots
proj_pass:
        ld a,(pja)
        bit 7,a
        ret nz
        ld (bfr),a
        ld hl,(pjx)
        ld (bx),hl
        ld de,6
        add hl,de
        ld (pjx),hl
        ld hl,(pjy)
        ld (by),hl
        inc a
        cp 5
        jr nz,.a
        xor a
.a:     ld (pja),a
        cp 7
        jr nz,.b
        ld a,-1
        ld (pja),a
        ret
.b:     ld hl,(sky)                     ; falls 1 a pass to sky+73
        ld de,73
        add hl,de
        ex de,hl
        ld hl,(pjy)
        inc hl
        call cmp_signed
        jr c,.c
        ex de,hl
.c:     ld (pjy),hl
        ld a,(bfr)                      ; frame 472 + anim at the old position
        add a,24
        ld c,a
        ld b,0
        ld hl,SPR_GRD_FIRST
        add hl,bc
        ld b,h
        ld c,l
        ld hl,(bx)
        ld de,(by)
        call spr_add
        ld hl,(bx)                      ; still in the mouth: the lips over it (462, 463, 464)
        ld de,3005
        call cmp_signed
        jr nc,.hit
        ld hl,(sky)
        ld de,56
        add hl,de
        ex de,hl
        push de
        ld hl,2992
        ld bc,SPR_GRD_FIRST + 14
        call spr_add
        pop de
        ld hl,3024
        ld bc,SPR_GRD_FIRST + 15
        call spr_add
        ld hl,(sky)
        ld de,75
        add hl,de
        ex de,hl
        ld hl,2992
        ld bc,SPR_GRD_FIRST + 16
        call spr_add
.hit:   ld hl,(pjhp)
        bit 7,h
        ret nz
        ld hl,(bx)                      ; 24x24; touching the hero kills it (contact damage off around the call)
        ld de,(by)
        ld bc,24 << 8 | 24
        call set_box
        xor a
        ld (g_guardian),a
        ld bc,(pjhp)
        call grd_hit
        ld a,1
        ld (g_guardian),a
        ld hl,(bx)
        ld de,(c_x)
        or a
        sbc hl,de
        ld de,272
        call cmp_signed
        jr nc,.burst
        ld (pjhp),bc
        bit 7,b
        ret z
.burst: ld a,5
        ld (pja),a
        ld hl,-1
        ld (pjhp),hl
        ld hl,(c_x)                     ; two shots from screen (69, 111) and (98, 110), 6 a pass toward the
        ld de,69                        ; right edge (aimed at screen (328, 103) in the original: near level)
        add hl,de
        push hl
        ld hl,(c_y)
        ld de,111
        add hl,de
        ex de,hl
        pop hl
        call .shot
        ld hl,(c_x)
        ld de,98
        add hl,de
        push hl
        ld hl,(c_y)
        ld de,110
        add hl,de
        ex de,hl
        pop hl
.shot:  push hl
        push de
        ld b,NSLOT
        call slot_free
        pop de
        pop hl
        ret c
        ld bc,6
        jp slot_set

; the burst's shots (+4 vx): frame 75/76, 2 damage, gone at a wall or off screen
w4shots_pass:
        ld ix,slots
        ld b,NSLOT
.s:     push bc
        bit 7,(ix + 7)
        call z,w4shot
        ld bc,10
        add ix,bc
        pop bc
        djnz .s
        ret

w4shot:
        ld l,(ix + 0)
        ld h,(ix + 1)
        ld e,(ix + 4)
        ld d,(ix + 5)
        add hl,de
        ld (ix + 0),l
        ld (ix + 1),h
        ld (bx),hl
        ld e,(ix + 2)
        ld d,(ix + 3)
        ld (by),de
        ld de,(c_x)
        or a
        sbc hl,de
        ld de,316
        call cmp_signed
        jp nc,slot_kill
        ld hl,(bx)
        ld de,3
        add hl,de
        ld de,(by)
        inc de
        inc de
        inc de
        call coll_at
        cp 1
        jr nz,.h
        ld hl,(bx)
        ld de,(by)
        ld bc,0
        call spark_add
        jp slot_kill
.h:     ld hl,(bx)
        ld de,6
        add hl,de
        push hl
        ld hl,(by)
        ld de,4
        add hl,de
        ex de,hl
        pop hl
        call hero_point
        jp c,slot_kill
        ld a,(h_half)
        and 1
        add a,75
        ld c,a
        ld b,0
        ld hl,(bx)
        ld de,(by)
        jp spr_add

; the serpent: 8 segments along the path, 2 steps a pass; segment 1 carries the head. All 8 dead: the skull
; loses 1000 and a new serpent (1000 hit points) comes; all 8 at the path's end: a new serpent.
serp_pass:
        xor a
        ld (segcnt),a
        ld ix,segs
        ld b,8
.s:     push bc
        ld a,b
        ld (segk),a
        call seg_one
        ld bc,SEG
        add ix,bc
        pop bc
        djnz .s
        ld a,(segcnt)
        cp -8
        jr nz,.n8
        ld hl,(ghp)                     ; all dead
        ld de,-1000
        add hl,de
        ld (ghp),hl
        bit 7,h
        jp nz,w4_death
        xor a
        ld (spdie),a
        ld hl,1000
        ld (sphp),hl
        call serp_new
        jr .eyes
.n8:    cp 8
        call z,serp_new
.eyes:  ld hl,(skshown)                 ; the eyes over the background once the skull is up
        ld de,177
        call cmp_signed
        ret nc
        ld hl,(sky)
        ld de,3
        add hl,de
        ex de,hl
        ld hl,2976
        ld bc,SPR_GRD_FIRST + 17
        call spr_add
        ld hl,(sky)
        ld de,8
        add hl,de
        ex de,hl
        ld hl,3008
        ld bc,SPR_GRD_FIRST + 18
        jp spr_add

; IX = segment: +0 x, +2 y, +4 delay (word) / dying vx, vy (bytes +4, +5), +6 path pointer, +8 end ($FFFF: dying),
; +10 dying frame (bit 7: gone)
seg_one:
        ld a,(ix + 8)
        and (ix + 9)
        inc a
        jp z,.dying
        bit 7,(ix + 5)
        jr nz,.go
        ld l,(ix + 4)                   ; waiting
        ld h,(ix + 5)
        dec hl
        ld (ix + 4),l
        ld (ix + 5),h
        ret
.go:    ld a,(spdie)
        or a
        jr nz,.boom
        ld hl,(sphp)
        ld a,h
        or l
        jr z,.boom
        call seg_step
        ret c
        call seg_step
        ret c
        ld a,(segk)                     ; segment 1: the head
        cp 7
        call z,seg_head
        ld hl,(sphp)
        bit 7,h
        jr nz,.boom
        ld l,(ix + 0)
        ld h,(ix + 1)
        ld e,(ix + 2)
        ld d,(ix + 3)
        ld (hdpx),hl
        ld (hdpy),de
        ld bc,24 << 8 | 24
        call set_box
        ld bc,(sphp)
        push ix
        call grd_hit
        pop ix
        ld (sphp),bc
        bit 7,b
        jr z,.dr
        ld a,1
        ld (spdie),a
.dr:    ld hl,(hdpx)                    ; hidden inside the skull: screen x <= 129 and y >= 89
        ld de,(c_x)
        or a
        sbc hl,de
        ld de,130
        call cmp_signed
        jr nc,.vis
        ld hl,(hdpy)
        ld de,(c_y)
        or a
        sbc hl,de
        ld de,89
        call cmp_signed
        ret nc
.vis:   ld hl,(hdpx)
        ld de,(hdpy)
        ld bc,SPR_GRD_FIRST + 47        ; frame 495: the body ball (guard42 16)
        jp spr_add
.boom:  call rand16                     ; bits fly apart
        ld a,l
        and 15
        sub 8
        ld (ix + 4),a
        ld a,h
        and 15
        sub 8
        ld (ix + 5),a
        ld (ix + 10),0
        ld (ix + 8),$ff
        ld (ix + 9),$ff
.dying: bit 7,(ix + 10)
        jr z,.anim
        ld hl,segcnt
        dec (hl)
        ret
.anim:  ld a,(ix + 4)
        call sext
        ld l,(ix + 0)
        ld h,(ix + 1)
        add hl,de
        ld (ix + 0),l
        ld (ix + 1),h
        ld de,-8
        add hl,de
        push hl
        ld a,(ix + 5)
        call sext
        ld l,(ix + 2)
        ld h,(ix + 3)
        add hl,de
        ld (ix + 2),l
        ld (ix + 3),h
        ld de,-8
        add hl,de
        ex de,hl
        pop hl
        ld a,(ix + 10)                  ; the flyer death frames 91-107
        add a,91
        ld c,a
        ld b,0
        call spr_add
        inc (ix + 10)
        ld a,(ix + 10)
        cp 17
        ret c
        ld (ix + 10),$ff
        ret

; one path step (nibbles dx, dy); carry and counted when the path has ended
seg_step:
        ld l,(ix + 6)
        ld h,(ix + 7)
        ld e,(ix + 8)
        ld d,(ix + 9)
        or a
        sbc hl,de
        jr nz,.go
        ld hl,segcnt
        inc (hl)
        scf
        ret
.go:    add hl,de
        nextreg $57,LT_PAT
        ld a,(hl)
        inc hl
        ld (ix + 6),l
        ld (ix + 7),h
        ld c,a
        sra a                           ; dx = high nibble, signed
        sra a
        sra a
        sra a
        call sext
        ld l,(ix + 0)
        ld h,(ix + 1)
        add hl,de
        ld (ix + 0),l
        ld (ix + 1),h
        ld a,c                          ; dy = low nibble, signed
        add a,a
        add a,a
        add a,a
        add a,a
        sra a
        sra a
        sra a
        sra a
        call sext
        ld l,(ix + 2)
        ld h,(ix + 3)
        add hl,de
        ld (ix + 2),l
        ld (ix + 3),h
        or a
        ret

; the head, facing the direction script's byte (0-7; $08/$10: the mouth open), at the leading segment
seg_head:
        ld hl,(dirp)
        ld a,(hl)
        ld de,w4_dir_end - 1
        ex de,hl
        or a
        sbc hl,de
        jr z,.k                         ; (held at the end)
        inc de
        ld (dirp),de
.k:     ld c,a
        and 7
        ld b,a                          ; direction
        ld a,c
        and $f8
        ld a,b
        jr z,.f
        add a,17
        bit 4,c
        jr z,.f
        inc a
.f:     add a,31                        ; frame 479 + n (guard42)
        ld (hfr),a
        ld a,b
        add a,a
        ld e,a
        ld d,0
        ld hl,head_tab
        add hl,de
        ld a,(hl)
        inc hl
        push hl
        call sext
        ld hl,(hdpx)
        add hl,de
        ld (bx),hl
        pop hl
        ld a,(hl)
        call sext
        ld hl,(hdpy)
        add hl,de
        ld (by),hl
        ld hl,(bx)                      ; the original clips it at screen row 89 left of x 129: hidden there
        ld de,(c_x)
        or a
        sbc hl,de
        ld de,129
        call cmp_signed
        jr nc,.dr
        ld hl,(by)
        ld de,(c_y)
        or a
        sbc hl,de
        ld de,89
        call cmp_signed
        ret nc
.dr:    ld a,(hfr)
        ld c,a
        ld b,0
        ld hl,SPR_GRD_FIRST
        add hl,bc
        ld b,h
        ld c,l
        ld hl,(bx)
        ld de,(by)
        jp spr_add

; per direction, the head's offset from the leading segment (dx, dy; the second pair, its hit point, unused)
head_tab:   db 11, -3, 3, 7, -13, 10, -26, 1, -27, -13, -17, -25, -4, -30, 9, -18

; the skull dies: the common death at (2976, sky)
w4_death:
        ld hl,2976
        ld (gx),hl
        ld hl,(sky)
        ld (gy),hl
        call grd_death
        ld hl,0                         ; g_time = 0: the ending's timer (the ending is the lead's)
        ld (g_time),hl
        ret

; ---- the common death ----------------------------------------------------------------------------------

grd_death:
        xor a                           ; 7 starbursts in (x+0..63, y+16..79)
        ld (sb_on),a
        ld b,7
.e:     push bc
        call rand16
        ld a,l
        and 63
        add a,16
        ld e,a
        ld d,0
        ld hl,(gy)
        add hl,de
        push hl
        call rand16
        ld a,l
        and 63
        ld e,a
        ld d,0
        ld hl,(gx)
        add hl,de
        pop de
        call sb_spawn
        pop bc
        djnz .e
        ld a,-4
        ld (sb_chain),a
        xor a
        ld (g_guardian),a
        ld hl,(gx)                      ; 10 treasures thrown from (x+24, y+40)
        ld de,24
        add hl,de
        ld (bx),hl
        ld hl,(gy)
        ld de,40
        add hl,de
        ld (by),hl
        ld ix,spray
        ld iy,spray_ids
        ld b,NSPRAY
.t:     push bc
        ld hl,(bx)
        ld (ix + 0),l
        ld (ix + 1),h
        ld hl,(by)
        ld (ix + 2),l
        ld (ix + 3),h
        call rand16                     ; vx = +-(1..8) (sign: bit 7), vy = -(3..10)
        ld a,l
        and 7
        inc a
        bit 7,l
        jr z,.p
        neg
.p:     ld (ix + 4),a
        call rand16
        ld a,l
        and 7
        add a,3
        neg
        ld (ix + 5),a
        ld a,(iy + 0)
        ld (ix + 6),a
        ld (ix + 7),1
        inc iy
        ld bc,8
        add ix,bc
        pop bc
        djnz .t
        ld a,(gw)                       ; world * 10 passes of +1000 points
        ld b,a
        add a,a
        add a,a
        add a,b
        add a,a
        ld (bonus),a
        ld a,1
        ld (g_grd_dead),a
        jp mus_level

; medallions, gold bags, a mask, a diamond, a crystal
spray_ids:  db 80, 80, 80, 80, 5, 78, 10, 11, 5, 5

; x += vx, y += vy; vy to 4, vx to 0; then the item is placed (and falls as items do)
spray_pass:
        ld ix,spray
        ld b,NSPRAY
.s:     push bc
        ld a,(ix + 7)
        or a
        call nz,spray_one
        ld bc,8
        add ix,bc
        pop bc
        djnz .s
        ret

spray_one:
        ld a,(ix + 4)
        call sext
        ld l,(ix + 0)
        ld h,(ix + 1)
        add hl,de
        ld (ix + 0),l
        ld (ix + 1),h
        ld (bx),hl
        ld a,(ix + 5)
        call sext
        ld l,(ix + 2)
        ld h,(ix + 3)
        add hl,de
        ld (ix + 2),l
        ld (ix + 3),h
        ld (by),hl
        ld a,(ix + 6)                   ; object frame 170 + id
        ld c,a
        ld b,0
        ld hl,170
        add hl,bc
        ld b,h
        ld c,l
        ld hl,(bx)
        ld de,(by)
        call spr_add
        ld a,(ix + 5)
        inc a
        bit 7,a
        jr nz,.y
        cp 4
        jr c,.y
        ld a,4
.y:     ld (ix + 5),a
        ld a,(ix + 4)
        or a
        jr z,.x
        jp m,.xm
        dec a
        jr .x
.xm:    inc a
.x:     ld (ix + 4),a
        or a
        ret nz
        ld a,(ix + 5)
        cp 4
        ret nz
        ld (ix + 7),0
        ld hl,(bx)
        ld de,(by)
        ld a,(ix + 6)
        push ix
        call x_item_spawn
        pop ix
        ret

; ---- starbursts: 8 shards fly out; for a while shards may set off more ------------------------

; HL = x, DE = y
sb_spawn:
        ld a,(sb_on)
        or a
        jr z,.ok
        ld a,(sb_t + 1)
        or a
        ret nz
        ld a,(sb_t)
        cp 190
        ret nc
.ok:    ld a,30                         ; explosion
        ld c,45
        call sfx_at                     ; (panned at x)
        push ix
        push iy
        ld ix,shards
        ld iy,sb_dirs
        ld b,NSHARD
        ld c,8
.f:     ld a,(ix + 6)
        or a
        jr nz,.n
        ld (ix + 0),l
        ld (ix + 1),h
        ld (ix + 2),e
        ld (ix + 3),d
        ld a,(iy + 0)
        ld (ix + 4),a
        ld a,(iy + 1)
        ld (ix + 5),a
        ld (ix + 6),1
        inc iy
        inc iy
        dec c
        jr z,.d
.n:     push de
        ld de,7
        add ix,de
        pop de
        djnz .f
.d:     pop iy
        pop ix
        ld a,(sb_on)
        or a
        ret nz
        inc a
        ld (sb_on),a
        ld hl,0
        ld (sb_t),hl
        ld a,-10
        ld (sb_chain),a
        ret

sb_dirs:    db 8, -1, 8, 5, 0, 5, -8, 5, -8, -1, -8, -6, 0, -6, 8, -6

shards_pass:
        ld a,(sb_on)
        or a
        ret z
        ld hl,(sb_t)
        inc hl
        inc hl
        ld (sb_t),hl
        ld a,(sb_chain)
        inc a
        jp pe,.c                        ; (stays at 127)
        ld (sb_chain),a
.c:     ld a,(sb_anim)
        inc a
        cp 3
        jr c,.a
        xor a
.a:     ld (sb_anim),a
        ld a,(sb_dyc)
        inc a
        and 7
        ld (sb_dyc),a
        xor a
        ld (sb_n),a
        ld ix,shards
        ld b,NSHARD
.s:     push bc
        ld a,(ix + 6)
        or a
        call nz,shard_one
        ld bc,7
        add ix,bc
        pop bc
        djnz .s
        ld a,(sb_n)
        or a
        ret nz
        ld (sb_on),a
        ret

shard_one:
        ld hl,sb_n
        inc (hl)
        ld a,(ix + 4)
        call sext
        ld l,(ix + 0)
        ld h,(ix + 1)
        add hl,de
        ld (ix + 0),l
        ld (ix + 1),h
        ld (bx),hl
        ld a,(ix + 5)
        call sext
        ld l,(ix + 2)
        ld h,(ix + 3)
        add hl,de
        ld (ix + 2),l
        ld (ix + 3),h
        ld (by),hl
        ld a,(sb_dyc)
        or a
        jr nz,.v
        inc (ix + 5)
.v:     ld hl,(bx)                      ; screen -8..319 x -8..191, else gone
        ld de,(c_x)
        or a
        sbc hl,de
        ld de,-8
        call cmp_signed
        jr c,.off
        ld de,320
        call cmp_signed
        jr nc,.off
        ld hl,(by)
        ld de,(c_y)
        or a
        sbc hl,de
        ld de,-8
        call cmp_signed
        jr c,.off
        ld de,192
        call cmp_signed
        jr nc,.off
        ld a,(sb_anim)                  ; frames 77-79 (always2); shards also mark the shot map (shards kill
        add a,77                        ; monsters): the weapons' business, not here
        ld c,a
        ld b,0
        ld hl,(bx)
        ld de,(by)
        call spr_add
        ld a,(sb_chain)                 ; chain: random < (190 - t) * 2 sets off a new starburst here
        bit 7,a
        ret nz
        ld hl,190
        ld de,(sb_t)
        or a
        sbc hl,de
        add hl,hl
        ex de,hl
        call rand16
        or a
        sbc hl,de
        jr z,.ch
        ret nc
.ch:    ld a,-10
        ld (sb_chain),a
        ld hl,(bx)
        ld de,(by)
        jp sb_spawn
.off:   ld (ix + 6),0
        ret

; ---- hit sparks: small frames 58-68, drifting --------------------------------------------------

; HL = x, DE = y, B = vx, C = vy (HL, DE, IX kept)
spark_add:
        push iy
        push de
        ld iy,sparks
        ld de,7
        ld a,NSPARK
.f:     push af
        ld a,(iy + 6)
        or a
        jr z,.ok
        pop af
        add iy,de
        dec a
        jr nz,.f
        pop de
        pop iy
        ret
.ok:    pop af
        pop de
        ld (iy + 0),l
        ld (iy + 1),h
        ld (iy + 2),e
        ld (iy + 3),d
        ld (iy + 4),b
        ld (iy + 5),c
        ld (iy + 6),58
        pop iy
        ret

sparks_pass:
        ld ix,sparks
        ld b,NSPARK
.s:     push bc
        ld a,(ix + 6)
        or a
        call nz,spark_one
        ld bc,7
        add ix,bc
        pop bc
        djnz .s
        ret

spark_one:
        ld a,(ix + 4)
        call sext
        ld l,(ix + 0)
        ld h,(ix + 1)
        add hl,de
        ld (ix + 0),l
        ld (ix + 1),h
        push hl
        ld a,(ix + 5)
        call sext
        ld l,(ix + 2)
        ld h,(ix + 3)
        add hl,de
        ld (ix + 2),l
        ld (ix + 3),h
        ex de,hl
        pop hl
        ld c,(ix + 6)
        ld b,0
        call spr_add
        inc (ix + 6)
        ld a,(ix + 6)
        cp 69
        ret c
        ld (ix + 6),0
        ret

; ---- the camera lock (W2 and W4) --------------------------------------------------------------------------------
; While lock != 0 the game camera steps 4 px a pass toward the target in x and half the way in y instead of following
; the hero; the state counts up to 4 once it is there. It holds until the next level (grd_init).

; HL = target x, DE = target y
lock_on:
        ld (lockx),hl
        ld (locky),de
        ld a,(lock)
        or a
        ret nz
        inc a
        ld (lock),a
        ld hl,(c_x)
        ld (lcx),hl
        ld hl,(c_y)
        ld (lcy),hl
        ret

lock_step:
        ld a,(lock)
        or a
        ret z
        ld hl,(lockx)
        ld de,(lcx)
        or a
        sbc hl,de                       ; HL = target - camera
        jr z,.y
        ld de,4
        bit 7,h
        jr nz,.l
        call cmp_signed
        jr c,.ax
        ex de,hl
        jr .ax
.l:     ld de,-4
        call cmp_signed
        jr nc,.ax
        ex de,hl
.ax:    ld de,(lcx)
        add hl,de
        ld (lcx),hl
.y:     ld hl,(locky)
        ld de,(lcy)
        or a
        sbc hl,de
        jr z,.st
        sra h                           ; half the way (at least 1 down; negative halves stay <= -1)
        rr l
        ld a,h
        or l
        jr nz,.ay
        inc hl
.ay:    ld de,(lcy)
        add hl,de
        ld (lcy),hl
.st:    ld hl,(lcx)
        ld de,(lockx)
        or a
        sbc hl,de
        jr nz,lock_apply
        ld hl,(lcy)
        ld de,(locky)
        or a
        sbc hl,de
        jr nz,lock_apply
        ld a,(lock)
        cp 4
        jr nc,lock_apply
        inc a
        ld (lock),a
lock_apply:
        ld a,(lock)
        or a
        ret z
        ld hl,(lcx)
        ld (c_x),hl
        ld hl,(lcy)
        ld (c_y),hl
        ret

; ---- hits ------------------------------------------------------------------------------------------------------

; B = box width, C = height (with HL = x, DE = y for grd_hit)
set_box:
        ld a,b
        ld (hb_w),a
        ld a,c
        ld (hb_h),a
        ret

; for a box: HL = x, DE = y (top-left), hb_w x hb_h, BC = hit points -> BC = hit
; points after the hero's contact and one weapon hit (-1 = killed). The monsters module's mon_hit when the build
; has it (one place for the damage rules); this module's own copy of it otherwise.
grd_hit:
    IF EXIST x_mon_hit
        push ix
        push bc
        pop ix
        ld a,(hb_w)
        ld b,a
        ld a,(hb_h)
        ld c,a
        call x_mon_hit
        push ix
        pop bc
        pop ix
        ret
    ELSE
        ld (hb_x),hl
        ld (hb_y),de
        ld (hb_hp),bc
        call hit_contact
        ld bc,(hb_hp)
        bit 7,b
        jr z,.alive
        ld a,4                          ; (the Amiga picks effect 44 when g_ksnd is set)
        ld c,15
        call sfx
        ld bc,(hb_hp)
        ret
.alive: call shot_scan
        or a
        jr z,.none
        call cell_damage                ; HL = damage
        ld a,(g_difficulty)             ; harder quests: 3/4, 1/2, 1/4 of it
        or a
        jr z,.sub
        ld b,a
        ld a,3
        sub b
        jr nc,.d
        xor a
.d:     ld d,h                          ; DE = damage
        ld e,l
        or a
        jr z,.q
        ld b,a                          ; reduced = damage - (damage >> (3 - difficulty))
.sh:    srl h
        rr l
        djnz .sh
        ex de,hl
        or a
        sbc hl,de
        jr .sub
.q:     srl h                           ; difficulty >= 3: damage - (damage/2 + (damage - damage/2)/2)
        rr l
        ex de,hl
        push hl
        or a
        sbc hl,de
        srl h
        rr l
        add hl,de
        ex de,hl
        pop hl
        or a
        sbc hl,de
.sub:   ex de,hl                        ; hp -= damage
        ld hl,(hb_hp)
        or a
        sbc hl,de
        jr z,.kill
        jp m,.kill
        ld (hb_hp),hl
        ld a,d
        or e
        jr z,.none
        call hit_spark
.none:  ld bc,(hb_hp)
        ret
.kill:  ld a,4
        ld c,15
        call sfx
        ld bc,-1
        ret

; a spark at the box centre, +- random within the box (to 16 px steps)
hit_spark:
        ld a,(hb_w)
        call .off
        ld hl,(hb_x)
        add hl,de
        push hl
        ld a,(hb_h)
        call .off
        ld hl,(hb_y)
        add hl,de
        ex de,hl
        pop hl
        ld bc,-8
        add hl,bc
        ex de,hl
        add hl,bc
        ex de,hl
        ld bc,0
        jp spark_add
; A = size -> DE = size/2 +- (random & (((size/2) & ~15 or 16) - 1))
.off:   srl a
        ld c,a
        and $f0
        jr nz,.m
        ld a,16
.m:     dec a
        ld b,a
        push bc
        call rand16
        pop bc
        ld a,l
        and b
        bit 7,h
        jr z,.p
        neg
.p:     add a,c
        jp sext

; the hero touches the box: energy -= ((hp + 1) >> 5) + 5 (the guardian does not die of it)
hit_contact:
        ld a,(g_dying)
        or a
        ret nz
        ld hl,(hb_x)                    ; dx = x - hero x in [10 - w, 22]
        ld de,(h_x)
        or a
        sbc hl,de
        ld de,23
        call cmp_signed
        ret nc
        ld a,(hb_w)
        ld e,a
        ld d,0
        add hl,de
        ld de,10
        call cmp_signed
        ret c
        ld hl,(hb_y)                    ; dy = y - hero y in [8 - h (28 - h crouching), 38]
        ld de,(h_y)
        or a
        sbc hl,de
        ld de,39
        call cmp_signed
        ret nc
        ld a,(hb_h)
        ld e,a
        ld d,0
        add hl,de
        ld de,8
        ld a,(h_st)
        cp 18
        jr z,.cr
        cp 19
        jr nz,.cy
.cr:    ld de,28
.cy:    call cmp_signed
        ret c
        ld hl,(hb_hp)
        inc hl
        sra h
        rr l
        sra h
        rr l
        sra h
        rr l
        sra h
        rr l
        sra h
        rr l
        ld de,5
        add hl,de
        ld a,h
        or a
        ld a,l
        jr z,.d
        ld a,120
.d:     bit 7,a
        jr z,.e
        ld a,120
.e:     call hurt_hero
        ld a,(g_guardian)               ; (outside a guardian fight the touched monster dies)
        or a
        jr nz,.s
        ld hl,-1
        ld (hb_hp),hl
.s:     ld a,4                          ; (pri 120)
        ld c,120
        jp sfx

; The shot map (page SHOT_PAGE at $E000): screen in 8x8 cells, 48 a row, +100 = screen (0, 0).
; The box (hb_*) clipped to -16..336 x -16..208, scanned max(1, h/8) rows by max(1, w/8 - 1) columns from its
; rounded top-left -> A = the first non-zero cell (0: none)
shot_scan:
        ld hl,(hb_x)
        ld de,(c_x)
        or a
        sbc hl,de
        ld de,4
        add hl,de
        ld a,l
        and $f8
        ld l,a
        ld (sc_x),hl
        ld hl,(hb_y)
        ld de,(c_y)
        or a
        sbc hl,de
        ld de,4
        add hl,de
        ld a,l
        and $f8
        ld l,a
        ld (sc_y),hl
        ld a,(hb_w)
        ld l,a
        ld h,0
        ld (sc_w),hl
        ld a,(hb_h)
        ld l,a
        ld (sc_h),hl
        ld hl,(sc_y)                    ; top above -16: shorten
        ld de,-15
        call cmp_signed
        jr nc,.yb
        ld de,16
        add hl,de
        ld de,(sc_h)
        add hl,de
        ld (sc_h),hl
        ld a,h
        or a
        jp m,.out
        or l
        jp z,.out
        ld hl,-16
        ld (sc_y),hl
        jr .x
.yb:    ld de,(sc_h)                    ; bottom past 208: shorten
        add hl,de
        ld de,208
        call cmp_signed
        jr c,.x
        or a
        sbc hl,de
        ex de,hl
        ld hl,(sc_h)
        or a
        sbc hl,de
        jp m,.out
        jp z,.out
        ld (sc_h),hl
.x:     ld hl,(sc_x)
        ld de,-15
        call cmp_signed
        jr nc,.xb
        ld de,16
        add hl,de
        ld de,(sc_w)
        add hl,de
        ld (sc_w),hl
        ld a,h
        or a
        jp m,.out
        or l
        jp z,.out
        ld hl,-16
        ld (sc_x),hl
        jr .go
.xb:    ld de,336
        call cmp_signed
        jr nc,.out
        ld de,(sc_w)                    ; (the right edge is clipped here)
        add hl,de
        ld de,337
        call cmp_signed
        jr c,.go
        ld hl,336
        ld de,(sc_x)
        or a
        sbc hl,de
        ld (sc_w),hl
.go:    ld hl,(sc_y)                    ; index = 100 + x/8 + (y/8)*48
        sra h
        rr l
        sra h
        rr l
        sra h
        rr l
        ld d,h
        ld e,l
        add hl,hl
        add hl,de                       ; *3
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl                       ; *48
        ld de,(sc_x)
        sra d
        rr e
        sra d
        rr e
        sra d
        rr e
        add hl,de
        ld de,$e000 + 100
        add hl,de
        ld a,(sc_h)                     ; rows = max(1, h/8)
        rrca
        rrca
        rrca
        and 31
        jr nz,.r
        inc a
.r:     ld b,a
        ld a,(sc_w)                     ; columns = max(1, w/8 - 1)
        rrca
        rrca
        rrca
        and 63
        dec a
        jr z,.c1
        jp p,.c
.c1:    ld a,1
.c:     ld c,a
        nextreg $57,SHOT_PAGE
.row:   push hl
        push bc
        ld b,c
.col:   ld a,(hl)
        or a
        jr nz,.hit
        inc hl
        djnz .col
        pop bc
        pop hl
        ld de,48
        add hl,de
        djnz .row
.out:   xor a
        ret
.hit:   pop bc
        pop hl
        ret

; A = shot map cell -> HL = damage: ids 1-27 = bank (id-1)/9's power (the weapons module uses up a
; non-piercing projectile itself); $FE (shield) and $FD 0 in a guardian fight; $FF the familiar (2); lower:
; starburst shards, 50 against a guardian
cell_damage:
        cp 28
        jr nc,.sp
        dec a
        ld b,0
.b:     sub 9
        jr c,.k
        inc b
        jr .b
.k:     ld e,b
        ld d,0
        ld hl,g_power
        add hl,de
        ld l,(hl)
        ld h,0
        push hl
        ld a,3                          ; (fx 3 pri 4 when contact damage is on)
        ld c,4
        call sfx
        pop hl
        ret
.sp:    ld hl,0
        cp $fd
        ret z
        cp $fe
        ret z
        ld hl,2
        cp $ff
        ret z
        ld hl,50
        ret

    ENDIF

; a projectile point (HL = x, DE = y) in the hero's box (crouching: the lower half): 2 energy, a spark;
; carry if hit (nothing while the hero is invulnerable)
hero_point:
        push de
        push hl
        ld a,(g_invuln)
        or a
        jr nz,.no
        ld de,(h_x)                     ; hero x <= px <= hero x + 32
        or a
        sbc hl,de
        jp m,.no
        ld de,33
        call cmp_signed
        jr nc,.no
        pop hl
        pop de
        push de
        push hl
        ex de,hl
        ld de,(h_y)
        or a
        sbc hl,de
        ld de,0
        ld a,(h_st)
        cp 18
        jr z,.cr
        cp 19
        jr nz,.c
.cr:    ld de,24
.c:     call cmp_signed
        jr c,.no
        ld de,49
        call cmp_signed
        jr nc,.no
        ld a,2
        call hurt_hero
        pop hl
        pop de
        push de
        push hl
        ld bc,-8
        add hl,bc
        ex de,hl
        ld bc,-6
        add hl,bc
        ex de,hl
        ld bc,0
        call spark_add
        pop hl
        pop de
        scf
        ret
.no:    pop hl
        pop de
        or a
        ret

; ---- small helpers ---------------------------------------------------------------------------------------------

; A -> DE sign-extended
sext:
        ld e,a
        rla
        sbc a,a
        ld d,a
        ret

; B = slots to search -> IX = the first free one (+6 < 0), carry if none
slot_free:
        ld ix,slots
        ld de,10
.f:     bit 7,(ix + 7)
        jr nz,.y
        add ix,de
        djnz .f
        scf
        ret
.y:     or a
        ret

slot_kill:
        ld (ix + 6),$ff
        ld (ix + 7),$ff
        ret
slot_kill_keep:                         ; (hit by the hero: +6 and +8 = -1)
        ld (ix + 6),$ff
        ld (ix + 7),$ff
        ld (ix + 8),$ff
        ld (ix + 9),$ff
        ret

clr_slots:
        ld ix,slots
        ld b,NSLOT
        ld de,10
.c:     ld (ix + 6),$ff
        ld (ix + 7),$ff
        add ix,de
        djnz .c
        ret

; ---- Layer 2: a guardian frame into both buffers (the world 4 background) --------------------------------------
; HL = world x, DE = world y, BC = frame (600+): its pixels (colour 0 left out) into both Layer 2 buffers at the
; world's wrap (column x mod 320, row y mod 256), where the drawing code keeps the view. Only while the camera is
; still: a scroll redraws over it.
l2_frame:
        ld (bl_x),hl
        ld (bl_y),de
        ld hl,-SPR_GRD_FIRST
        add hl,bc
        add hl,hl
        add hl,hl
        ld de,$e008
        add hl,de
        nextreg $57,SPR_GRD_PAGE
        ld a,(hl)                       ; columns
        or a
        ret z
        ld (bl_cols),a
        inc hl
        ld a,(hl)
        ld (bl_rows),a
        inc hl
        ld e,(hl)
        inc hl
        ld d,(hl)
        ld (bl_pat),de
        ld hl,(bl_y)
        ld (bl_cy),hl
        ld a,(bl_rows)
        ld b,a
.r:     push bc
        ld hl,(bl_x)
        ld (bl_cx),hl
        ld a,(bl_cols)
        ld b,a
.c:     push bc
        call l2_cell
        ld hl,(bl_cx)
        ld de,16
        add hl,de
        ld (bl_cx),hl
        ld hl,(bl_pat)
        inc hl
        ld (bl_pat),hl
        pop bc
        djnz .c
        ld hl,(bl_cy)
        ld de,16
        add hl,de
        ld (bl_cy),hl
        pop bc
        djnz .r
        ret

; pattern bl_pat at (bl_cx, bl_cy)
l2_cell:
        ld hl,(bl_pat)                  ; page SPR_GRD_PAGE + p / 64, $E000 + (p % 64) * 128 (.gsp version 2)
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
        ld de,$e000
        add hl,de
        ld (bl_src),hl
        ld hl,(bl_cx)
        ld (bl_px),hl
        ld c,0                          ; pixel column 0-15
.px:    push bc
        ld hl,(bl_px)
        call mod320                     ; (viewer.asm: HL mod 320, DE used)
        ld (bl_col),hl
        ld a,L2_BANK0 * 2
        call .buf
        ld a,L2_BANK1 * 2
        call .buf
        ld hl,(bl_px)
        inc hl
        ld (bl_px),hl
        pop bc
        inc c
        ld a,c
        cp 16
        jr c,.px
        ret
; A = buffer's first page, C = pixel column
.buf:   ld hl,(bl_col)                  ; page + col / 32, $C000 + (col % 32) * 256 + (y & 255)
        ld b,a
        ld a,l
        rlca
        rlca
        rlca
        and 7
        ld e,a
        ld a,h
        add a,a
        add a,a
        add a,a
        add a,e
        add a,b
        nextreg $56,a
        ld a,l
        and 31
        add a,$c0
        ld d,a
        ld a,(bl_cy)
        ld e,a
        ld a,c
        srl a
        ld hl,(bl_src)
        add a,l
        ld l,a
        ld b,16
        bit 0,c
        jr nz,.lo
.hi:    ld a,(hl)
        rrca
        rrca
        rrca
        rrca
        and 15
        jr z,.h1
        ld (de),a
.h1:    inc e
        ld a,l
        add a,8
        ld l,a
        djnz .hi
        ret
.lo:    ld a,(hl)
        and 15
        jr z,.l1
        ld (de),a
.l1:    inc e
        ld a,l
        add a,8
        ld l,a
        djnz .lo
        ret

; ---- data ------------------------------------------------------------------------------------------------------

; world 1 (pose, dx), every 2nd pass; a negative pose byte loops
w1_script:
        db 0,0, 1,-4, 2,-4, 3,-4, 4,-4, 5,-4, 6,-4, 7,-4, 8,-4, 9,-4, 0,-4, 1,-4, 2,-4
        db 10,0, 11,0, 12,0, 13,0, 14,0, 15,0, 16,0, 17,0
        db 4,-4, 5,-4, 6,-4, 7,-4, 8,-4, 9,-4, 0,-4, 1,-4, 2,-4
        db 10,0, 11,0, 12,0, 13,0, 14,0, 15,0, 16,0, 17,0
        db 10,0, 11,0, 12,0, 13,0, 14,0, 15,0, 16,0, 17,0
        db 2,4, 1,4, 0,4, 9,4, 8,4, 7,4, 6,4, 5,4, 4,4, 3,4, 2,4
        db 10,0, 11,0, 12,0, 13,0, 14,0, 15,0, 16,0, 17,0
        db 2,4, 1,4, 0,4, 0,0, 0,0
        db $ff

; world 2 head (dx, dy, frame) every 2nd pass; a negative frame byte loops
w2_script:
        db 0,0,0, 0,0,0, 0,0,0, 0,0,0, 1,-1,0, 1,-1,0, 2,-1,0, 3,-1,0
        db -3,2,1, -3,4,1, -3,4,1, -2,4,2, 0,0,2, 0,0,2, 0,0,2, 1,-3,1
        db 1,-3,0, 1,-2,0, 1,-2,0, 0,0,0, 0,0,0, 0,0,0, 0,0,0, 0,0,0
        db 0,0,$ff

; world 3 (pose, dx, dy) every pass, packed in 2 bytes; $FF loops; -3 stomp, -2 chase test
w3_script:                              ; packed: pose, dx code << 5 | (dy + 8)
        db 0,$28, 0,$08, 2,$28, 2,$08, 4,$28, 4,$08, 6,$28, 6,$08, 8,$28, 8,$08, 10,$28, 10,$08
        db 12,$28, 12,$08, 14,$28, 14,$08, 0,$28, 0,$08, 2,$28, 2,$08, 4,$28, 4,$08, 6,$28, 6,$08
        db 25,$08, 25,$08, 27,$08, 27,$08, 29,$08, 29,$08, 29,$08, 25,$08, 8,$28, 8,$08, 10,$28, 10,$08
        db 12,$28, 12,$08, 14,$28, 14,$08, 12,$48, 12,$08, 10,$48, 10,$08, 8,$48, 8,$08, 6,$48, 6,$08
        db 4,$48, 4,$08, 2,$48, 2,$08, 0,$48, 0,$08, 14,$48, 14,$08, 0,$28, 0,$08, 2,$28, 2,$08
        db 4,$28, 4,$08, 6,$28, 6,$08, 25,$08, 25,$08, 27,$08, 27,$08, 29,$08, 29,$08, 29,$08, 25,$08
        db 8,$28, 8,$08, 10,$28, 10,$08, 12,$28, 12,$08, 14,$28, 14,$08, 0,$28, 0,$08, 2,$28, 2,$08
        db 4,$28, 4,$08, 6,$28, 6,$08, 25,$08, 27,$08, 31,$60, 31,$60, 31,$60, 31,$60, 31,$60, 31,$61
        db 31,$62, 31,$63, 31,$64, 31,$65, 31,$66, 31,$67, 31,$68, 31,$69, 31,$6a, 31,$6b, 31,$6c, 31,$6d
        db 31,$6e, 31,$6f, 31,$70, 31,$70, 31,$70, 31,$70, 31,$70, -3,$08, 25,$08, 25,$08, 25,$08, 25,$08
        db 35,$08, 35,$08, 35,$08, 35,$08, 37,$08, 37,$08, 39,$08, 39,$08, 39,$08, 35,$08, 35,$08, 35,$08
        db 35,$08, 35,$08, 35,$08, 37,$08, 37,$08, 33,$80, 33,$80, 33,$80, 33,$80, 33,$80, 33,$81, 33,$82
        db 33,$83, 33,$84, 33,$85, 33,$86, 33,$87, 33,$88, 33,$89, 33,$8a, 33,$8b, 33,$8c, 33,$8d, 33,$8e
        db 33,$8f, 33,$90, 33,$90, 33,$90, 33,$90, 33,$90, -3,$08, 35,$08, 35,$08, 35,$08, 35,$08, -2,$08
        db 25,$08, 25,$08, 8,$28, 8,$08, 10,$28, 10,$08, 12,$28, 12,$08, 14,$28, 14,$08, 0,$28, 0,$08
        db 2,$28, 2,$08, 4,$28, 4,$08, 6,$28, 6,$08, 8,$28, 8,$08, 10,$28, 10,$08, 12,$28, 12,$08
        db 14,$28, 14,$08, 0,$28, 0,$08, 2,$28, 2,$08, 4,$28, 4,$08, 6,$28, 6,$08, 25,$08, 25,$08
        db 27,$08, 27,$08, 29,$08, 29,$08, 29,$08, 25,$08, 8,$28, 8,$08, 10,$28, 10,$08, 12,$28, 12,$08
        db 14,$28, 14,$08, 0,$28, 0,$08, 2,$28, 2,$08, 4,$28, 4,$08, 6,$28, 6,$08, 25,$08, 25,$08
        db 27,$08, 27,$08, 29,$08, 29,$08, 29,$08, 25,$08, 8,$28, 8,$08, 10,$28, 10,$08, 12,$28, 12,$08
        db 14,$28, 14,$08
        db $ff

w3_dx:      db 0, -4, 4, -6, 6

; world 4 head directions, one a pass (the last repeats)
w4_dir:
        db $06,$0e,$16,$0e,$06,$06,$0e,$16,$0e,$06,$06,$07,$07,$07,$00,$00,$08,$10,$08,$00,$01,$01,$01,$01
        db $02,$0a,$12,$0a,$02,$02,$a2,$12,$a2,$02,$02,$02,$02,$02,$01,$01,$01,$01,$01,$00,$00,$08,$10,$08
        db $00,$00,$08,$10,$08,$00,$00,$07,$07,$07,$07,$06,$06,$0e,$16,$0e,$06,$06,$0e,$16,$0e,$06,$06,$06
        db $05,$05,$05,$05,$05,$05,$05,$05,$05,$04,$04,$0c,$14,$0c,$04,$0c,$14,$0c,$04,$03,$03,$03,$03,$02
        db $02,$02,$02,$01,$01,$01,$01,$01,$01,$01,$01,$01,$01,$01,$01,$01,$01,$01,$01,$01,$01,$01,$01,$02
        db $0a,$12,$0a,$02,$03,$03,$03,$04,$0c,$14,$0c,$04,$04,$05,$05,$05,$06,$06,$0e,$16,$0e,$16,$0e,$06
        db $06,$06,$05,$05,$05,$05,$05,$05,$05,$05,$05,$04,$04,$0c,$14,$0c,$04,$04,$03,$03,$03,$02,$0a,$12
        db $0a,$02,$01,$01,$01,$01,$00,$00,$00,$00,$00,$00,$00,$07,$07,$07,$07,$07,$07,$06,$05,$05,$05,$04
        db $04,$03,$03,$02,$02,$02,$02,$02,$01,$01,$01,$01,$01,$01,$02
w4_dir_end:

; ---- state -----------------------------------------------------------------------------------------------------

gw:         db 0                        ; world of this fight (1-4)
gx:         dw 0
gy:         dw 0
gpose:      db 0
gscr:       dw 0
ghp:        dw 0                        ; 16-bit
gload:      db 0                        ; the sprites are in
bonus:      db 0
corpse:     db 0
cpose:      db 0
cdy:        dw 0
shot85a:    db 0
w3dy:       db 0
lock:       db 0
lockx:      dw 0
locky:      dw 0
lcx:        dw 0                        ; the locked camera
lcy:        dw 0
bx:         dw 0
by:         dw 0
bfr:        db 0
hfr:        db 0
; world 2
hhead:      dw 0
hbody:      dw 0
hdx:        dw 0
hdy:        dw 0
hidx:       db 0
hfire:      db 0
wingc:      db 0
btx:        dw 0
bty:        dw 0
fbph:       db 0
box0:       ds 4                        ; head, P2, P3, P1, wing, body (x, y)
box1:       ds 4
box2:       ds 4
box3:       ds 4
box4:       ds 4
box5:       ds 4
; world 4
sky:        dw 0
skshown:    dw 0
w4intro:    db 0                        ; the intro hook
w4sfx:      db 0
blit:       db 0
blitw:      db 0
mouth:      dw 0
sphp:       dw 0
spdie:      db 0
pjx:        dw 0
pjy:        dw 0
pja:        db 0
pjhp:       dw 0
segcnt:     db 0
segk:       db 0
dirp:       dw 0
hdpx:       dw 0
hdpy:       dw 0
pathend:    dw 0                        ; in page LT_PAT at $E000
pathdat:    dw 0
pathx:      dw 0
pathy:      dw 0
SEG         equ 12
segs:       ds SEG * 8
; hit test
hb_x:       dw 0
hb_y:       dw 0
hb_w:       db 0
hb_h:       db 0
hb_hp:      dw 0
sc_x:       dw 0
sc_y:       dw 0
sc_w:       dw 0
sc_h:       dw 0
; starbursts
sb_on:      db 0
sb_t:       dw 0
sb_chain:   db 0
sb_anim:    db 0
sb_dyc:     db 0
sb_n:       db 0
; Layer 2 copy
bl_x:       dw 0
bl_y:       dw 0
bl_cx:      dw 0
bl_cy:      dw 0
bl_px:      dw 0
bl_col:     dw 0
bl_cols:    db 0
bl_rows:    db 0
bl_pat:     dw 0
bl_src:     dw 0
slots:      ds 10 * NSLOT
sparks:     ds 7 * NSPARK               ; x, y, vx, vy, frame (0 free)
shards:     ds 7 * NSHARD               ; x, y, dx, dy, live
spray:      ds 8 * NSPRAY               ; x, y, vx, vy, id, live
FX_END:

        ENDMODULE
