; Flyers (trigger kind 1), patrol waves (kind 2) with their trap projectiles, and the monster shots every family
; fires. One pass is one game pass (16.7 Hz).
;
; Entry points (called through far.asm stubs x_<name>; engine.md has the conventions):
;   mon_init: level start
;   mon_pass_pre: each pass before the hero: patrol waves, flame drops, rocks, shards
;   mon_pass_post: each pass after the waves: appear sparkles, flyers, hit sparks, straight and aimed shots
;   mon_start_flyer: A = param: trigger kind 1 (the caller disarms the trigger)
;   mon_start_patrol: A = param: trigger kind 2 (the caller disarms the trigger)
; APIs for the other monster families and the guardians (stubs x_<name>; IX and IY are kept unless they are outputs):
;   mon_shot_straight: HL = x, DE = y (level), A = vx (signed, < 0 left): a straight shot
;   mon_shot_hero: HL = x, DE = y, A = speed: an aimed shot at the hero's (x+8, y+6)
;   mon_shot_aimed: HL = x, DE = y, BC = target x, IX = target y, A = speed: an aimed shot
;   mon_sparkle: HL = x, DE = y: the appear sound and sparkle; carry if the list was full
;   mon_spark: HL = x, DE = y, B = vx, C = vy (signed): a hit spark
;   mon_hit: HL = x, DE = y, B = box w, C = box h, IX = hp: hero contact and weapon hits; IX = the new hp,
;            carry if killed (IX = -1). The caller scores the kill.
;   mon_on_trigger: call before dispatching any armed trigger cell: ends the patrol waves with off-screen rule 1
;
; Not here: the hunter-weapon target list (the weapons' business), the world 4 bomber's bomb drop (the falling-bomb
; list is the waves module's).

MN_OWNHITS  equ 0                       ; 1: the placeholder shot map test (mn_wpn_hit); 0: the weapons module's x_shot_hit
MN_SELFTRIG equ 0                       ; 1: scan the hero's trigger cells here for kinds 1 and 2 (until logic does)
MN_TEST     equ 0                       ; testing: 1 patrol waves 0, 1, flyer wave 0 and a shot script; 2 hero at x 96;
                                        ; 3 hero near the w1 turrets; 4 load level MN_TLEVEL, start its w2-4 patrol kinds and flyers 0-4

    IFNDEF MN_TLEVEL
MN_TLEVEL   equ 2                       ; (test mode 4: the level loaded, 0-7)
    ENDIF
MN_DPAGE    equ 14                      ; this module's state (slots, records, lists): MMU7 while it runs (bank 7, low half)
MN_NFW      equ 5                       ; flyer wave slots
MN_NFR      equ 10                      ; flyers per wave
MN_NPW      equ 10                      ; patrol wave slots
MN_NPR      equ 10                      ; members per patrol wave
MN_NSS      equ 20                      ; straight shots
MN_NAS      equ 20                      ; aimed shots
MN_NSP      equ 20                      ; hit sparks
MN_NAP      equ 10                      ; appear sparkles
MN_NFL      equ 10                      ; flame drops
MN_NRK      equ 12                      ; rocks
MN_NSH      equ 30                      ; shards

; patrol wave slot
PW_STATE    equ 0                       ; 0 free, 2 start, 3 running
PW_COUNT    equ 1
PW_X        equ 2                       ; spawn point (word)
PW_Y        equ 4
PW_DIR      equ 6                       ; 0 left, 1 right
PW_RULE     equ 7                       ; off-screen rule 0-5
PW_SPACE    equ 8                       ; launch spacing (word)
PW_N        equ 10
PW_HP       equ 11
PW_AIM      equ 12
PW_RATE     equ 13
PW_MOVE     equ 14                      ; movement kind (routine A)
PW_BASE     equ 15                      ; frame base (word)
PW_BOXW     equ 17
PW_BOXH     equ 18
PW_FIRE     equ 19                      ; fire kind (routine B)
PW_DROP     equ 20
PW_SIZE     equ 21
; patrol record (14 bytes)
PR_X        equ 0
PR_Y        equ 2
PR_ANIM     equ 4                       ; word; -1.. death frame while dying
PR_LAUNCH   equ 6                       ; word; < 0 appearing
PR_HP       equ 8                       ; word; > 0 alive, 0 gone, < 0 dying
PR_DIR      equ 10                      ; byte
PR_FIRE     equ 12                      ; word
PR_SIZE     equ 14

; flyer wave slot
FW_STATE    equ 0
FW_N        equ 1
FW_PATH     equ 2
FW_SPACE    equ 3                       ; word
FW_HP       equ 5
FW_AIM      equ 6
FW_RATE     equ 7
FW_ANIM     equ 8                       ; animation kind (routine A)
FW_BASE     equ 9                       ; word
FW_MOD      equ 11                      ; cycle length for AN_CYC
FW_BOXW     equ 12
FW_BOXH     equ 13
FW_FIRE     equ 14                      ; fire kind (routine B)
FW_DROP     equ 15
FW_END      equ 16                      ; path end (word, address with LT_PAT in MMU6)
FW_GIVEN    equ 18                      ; wave drop given
FW_SIZE     equ 19
; flyer record
FR_X        equ 0
FR_Y        equ 2
FR_LAUNCH   equ 4                       ; word
FR_PTR      equ 6                       ; word: path read address (LT_PAT in MMU6)
FR_HP       equ 8                       ; word
FR_ANIM     equ 10                      ; word: bits 0-1 step, bit 3 facing right; dying: -1, 0..16
FR_FIRE     equ 12                      ; word
FR_DRIFT    equ 14                      ; byte: the last path step, for the death drift
FR_SIZE     equ 15

; kinds
MV_PATROL   equ 0                       ; frame base from the type
MV_HOPPER   equ 1
MV_TURRET   equ 2
MV_TURRET4  equ 3
MV_STATIC   equ 4
MV_DROPPER  equ 5
MV_SPITTER  equ 6
FI_NONE     equ 0
FI_WALKER   equ 1
FI_TURRET   equ 2
FI_ANIM     equ 3
AN_DEMON    equ 0
AN_W23      equ 1
AN_CYC      equ 2
AN_BIG      equ 3
AN_BOMBER   equ 4
FF_NONE     equ 0
FF_STD      equ 1
FF_BIG      equ 2
FF_BOMBER   equ 3

; ==== entry points ==============================================================================================

mon_init:
    IF MN_TEST = 4
        ld a,MN_TLEVEL                  ; (test: load another level first)
        call x_load_sprites
        ld a,MN_TLEVEL
        call x_load_level
        ld a,MN_TLEVEL
        call x_load_tables
    ENDIF
        nextreg $57,MN_DPAGE
        ld a,(cur_level)                ; the world of the loaded data (0-3)
        srl a
        ld (mn_world),a
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        push hl
        ld d,h
        ld e,l
        add hl,hl
        add hl,de                       ; world * 24
        add hl,hl                       ; * 48: 8 walker types of 6 bytes
        ld de,mn_wtypes
        add hl,de
        ld (mn_wtab),hl
        pop hl                          ; world * 8
        srl h
        rr l                            ; * 4
        ld d,h
        ld e,l
        add hl,hl
        add hl,hl
        add hl,hl                       ; * 32
        or a
        sbc hl,de                       ; * 28: 4 flyer types of 7 bytes
        ld de,mn_ftypes
        add hl,de
        ld (mn_ftab),hl
        ld hl,mn_zero                   ; all slots and lists empty
        ld de,mn_zero + 1
        ld bc,mn_zero_end - mn_zero - 1
        ld (hl),0
        ldir
        ld hl,mn_ff
        ld de,mn_ff + 1
        ld bc,mn_ff_end - mn_ff - 1
        ld (hl),$ff
        ldir
        nextreg $56,SHOT_PAGE           ; an empty shot map until the weapons paint it (it is per-pass data)
        ld hl,$c000
        ld de,$c001
        ld bc,1599
        ld (hl),0
        ldir
    IF MN_TEST = 2
        ld hl,96                        ; (test: the hero on trigger cell (3, 59): patrol param 0)
        ld (h_x),hl
    ENDIF
    IF MN_TEST = 4
        ld c,0                          ; (test: every patrol wave with a world 2-4 routine, the first 5 flyer waves)
.t4:    push bc
        nextreg $56,LT_ALF
        ld l,c
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        ld de,$c000 + 1816 + 11
        add hl,de
        ld a,(hl)
        and 7
        ld b,a
        add a,a
        add a,b
        add a,a
        ld e,a
        ld d,0
        ld hl,(mn_wtab)
        add hl,de
        ld a,(hl)
        cp MV_HOPPER
        jr z,.t4s
        cp MV_TURRET4
        jr c,.t4n
.t4s:   ld a,c
        call mon_start_patrol
.t4n:   pop bc
        inc c
        ld a,c
        cp 100
        jr c,.t4
        ld b,5
        ld c,0
.t4f:   push bc
        ld a,c
        call mon_start_flyer
        pop bc
        inc c
        djnz .t4f
    ENDIF
    IF MN_TEST = 3
        ld hl,760                       ; (test: the hero near world 1's turrets, patrol params 34, 36, 47)
        ld (h_x),hl
        ld a,34
        call mon_start_patrol
        ld a,36
        call mon_start_patrol
        ld a,47
        call mon_start_patrol
    ENDIF
    IF MN_TEST = 1
        ld hl,0
        ld (mn_tcount),hl
        xor a
        call mon_start_patrol
        ld a,1
        call mon_start_patrol
        xor a
        call mon_start_flyer
    ENDIF
        ret

mon_pass_pre:
        nextreg $57,MN_DPAGE
        ld a,(h_half)                   ; the hero's pass flips h_half/h_alt later in this pass: use their new values
        cpl
        ld (mn_half),a
        ld a,(h_alt)
        xor 1
        ld (mn_alt),a
    IF MN_SELFTRIG
        call mn_selftrig
    ENDIF
        ld a,(g_guardian)               ; a guardian fight turns these off
        or a
        ret nz
        call mn_patrols
        call mn_flames
        call mn_rocks
        jp mn_shards

mon_pass_post:
        nextreg $57,MN_DPAGE
        ld a,(h_half)
        ld (mn_half),a
        ld a,(h_alt)
        ld (mn_alt),a
        ld a,(g_guardian)
        or a
        jr nz,.g
        call mn_sparkles
        call mn_flyers
.g:
    IF MN_TEST = 1
        call mn_test
    ENDIF
        call mn_sparks
        call mn_sshots
        jp mn_ashots

; A = param: flyer wave entry + 8p into the first free of the 5 slots
mon_start_flyer:
        nextreg $57,MN_DPAGE
        ld c,a
        ld iy,mn_fw
        ld b,MN_NFW
        ld de,FW_SIZE
.f:     ld a,(iy + FW_STATE)
        or a
        jr z,.got
        add iy,de
        djnz .f
        ret                             ; all busy: the trigger is used up, nothing spawns
.got:   nextreg $56,LT_ALF
        ld l,c
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        ld de,$c000                     ; flyer table at calfils + 0
        add hl,de
        ld a,(hl)                       ; 0 count
        or a
        ret z                           ; (an empty entry would loop 256 times: a guess)
        cp MN_NFR + 1
        jr c,.n
        ld a,MN_NFR
.n:     ld (iy + FW_N),a
        inc hl
        ld a,(hl)                       ; 1 path
        ld (iy + FW_PATH),a
        inc hl
        ld a,(hl)                       ; 2-3 spacing (big-endian)
        ld (iy + FW_SPACE + 1),a
        inc hl
        ld a,(hl)
        ld (iy + FW_SPACE),a
        inc hl
        ld a,(hl)                       ; 4 hp
        ld (iy + FW_HP),a
        inc hl
        ld a,(hl)                       ; 5 type
        and 3
        ld c,a
        inc hl
        ld a,(hl)                       ; 6 aim (high nibble), rate (low)
        ld b,a
        and 15
        ld (iy + FW_RATE),a
        ld a,b
        rrca
        rrca
        rrca
        rrca
        and 15
        ld (iy + FW_AIM),a
        inc hl
        ld a,(hl)                       ; 7 drop
        ld (iy + FW_DROP),a
        ld a,c                          ; the type's routines from this world's table
        ld b,a
        add a,a
        add a,a
        add a,a
        sub b                           ; * 7
        ld e,a
        ld d,0
        ld hl,(mn_ftab)
        add hl,de
        ld a,(hl)
        ld (iy + FW_ANIM),a
        inc hl
        ld a,(hl)
        ld (iy + FW_BASE),a
        inc hl
        ld a,(hl)
        ld (iy + FW_BASE + 1),a
        inc hl
        ld a,(hl)
        ld (iy + FW_MOD),a
        inc hl
        ld a,(hl)
        ld (iy + FW_BOXW),a
        inc hl
        ld a,(hl)
        ld (iy + FW_BOXH),a
        inc hl
        ld a,(hl)
        ld (iy + FW_FIRE),a
        ld (iy + FW_STATE),2            ; set up on the next flyer pass
        ret

; A = param: patrol wave entry + 16p into the first free of the 10 slots
mon_start_patrol:
        nextreg $57,MN_DPAGE
        ld c,a
        ld iy,mn_pw
        ld b,MN_NPW
        ld de,PW_SIZE
.f:     ld a,(iy + PW_STATE)
        or a
        jr z,.got
        add iy,de
        djnz .f
        ret
.got:   nextreg $56,LT_ALF
        ld l,c
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        ld de,$c000 + 1816              ; patrol table at calfils + 1816
        add hl,de
        push hl
        pop ix
        ld a,(ix + 8)                   ; count
        or a
        ret z
        cp MN_NPR + 1
        jr c,.n
        ld a,MN_NPR
.n:     ld (iy + PW_N),a
        ld a,(ix + 0)                   ; x, y (big-endian)
        ld (iy + PW_X + 1),a
        ld a,(ix + 1)
        ld (iy + PW_X),a
        ld a,(ix + 2)
        ld (iy + PW_Y + 1),a
        ld a,(ix + 3)
        ld (iy + PW_Y),a
        ld a,(ix + 4)
        ld (iy + PW_DIR),a
        ld a,(ix + 5)
        ld (iy + PW_RULE),a
        ld a,(ix + 6)
        ld (iy + PW_SPACE + 1),a
        ld a,(ix + 7)
        ld (iy + PW_SPACE),a
        ld a,(ix + 9)
        ld (iy + PW_HP),a
        ld a,(ix + 12)
        ld (iy + PW_AIM),a
        ld a,(ix + 13)
        ld (iy + PW_RATE),a
        ld a,(ix + 14)
        ld (iy + PW_DROP),a
        ld a,(ix + 11)                  ; type (low byte of the word)
        and 7
        ld b,a
        add a,a
        add a,b
        add a,a                         ; * 6
        ld e,a
        ld d,0
        ld hl,(mn_wtab)
        add hl,de
        ld a,(hl)
        ld (iy + PW_MOVE),a
        inc hl
        ld a,(hl)
        ld (iy + PW_BASE),a
        inc hl
        ld a,(hl)
        ld (iy + PW_BASE + 1),a
        inc hl
        ld a,(hl)
        ld (iy + PW_BOXW),a
        inc hl
        ld a,(hl)
        ld (iy + PW_BOXH),a
        inc hl
        ld a,(hl)
        ld (iy + PW_FIRE),a
        ld (iy + PW_STATE),2
        ret

; before any armed trigger's handler: patrol waves with off-screen rule 1 end (they end when the hero touches a
; trigger)
mon_on_trigger:
        nextreg $57,MN_DPAGE
        push iy
        push bc
        push de
        ld iy,mn_pw
        ld b,MN_NPW
        ld de,PW_SIZE
.w:     ld a,(iy + PW_RULE)
        dec a
        jr nz,.n
        ld (iy + PW_STATE),a
.n:     add iy,de
        djnz .w
        pop de
        pop bc
        pop iy
        ret

; ==== patrol waves ===============================================================================================

mn_patrols:
        ld a,(mn_half)                  ; frozen: the pass runs with h_half = 0
        push af
        ld hl,(g_freeze)
        ld a,h
        or l
        jr z,.nf
        xor a
        ld (mn_half),a
.nf:    ld iy,mn_pw
        ld hl,mn_pr
        ld b,MN_NPW
.s:     push bc
        push hl
        ld (mn_rec0),hl
        ld a,(iy + PW_STATE)
        cp 2
        jr nz,.n2
        call mn_pw_launch
        jr .nx
.n2:    cp 3
        call z,mn_pw_update
.nx:    pop hl
        ld de,MN_NPR * PR_SIZE
        add hl,de
        ld de,PW_SIZE
        add iy,de
        pop bc
        djnz .s
        pop af
        ld (mn_half),a
        ret

; state 2: every member at the spawn point, launches i * spacing apart; member 0 appears at once
mn_pw_launch:
        ld ix,(mn_rec0)
        ld hl,0
        ld (mn_acc),hl
        ld a,(iy + PW_N)
        ld (iy + PW_COUNT),a
        ld b,a
.r:     push bc
        ld a,(iy + PW_X)
        ld (ix + PR_X),a
        ld a,(iy + PW_X + 1)
        ld (ix + PR_X + 1),a
        ld a,(iy + PW_Y)
        ld (ix + PR_Y),a
        ld a,(iy + PW_Y + 1)
        ld (ix + PR_Y + 1),a
        xor a
        ld (ix + PR_ANIM),a
        ld (ix + PR_ANIM + 1),a
        ld (ix + PR_HP + 1),a
        ld a,(iy + PW_HP)
        ld (ix + PR_HP),a
        ld a,(iy + PW_DIR)
        ld (ix + PR_DIR),a
        ld a,(iy + PW_RATE)             ; fire countdown (16 - r) * 4
        call mn_reload4
        ld hl,(mn_acc)
        ld (ix + PR_LAUNCH),l
        ld (ix + PR_LAUNCH + 1),h
        ld a,h
        or l
        call z,mn_pw_appear
        ld hl,(mn_acc)
        ld e,(iy + PW_SPACE)
        ld d,(iy + PW_SPACE + 1)
        add hl,de
        ld (mn_acc),hl
        ld de,PR_SIZE
        add ix,de
        pop bc
        djnz .r
        ld (iy + PW_STATE),3
        ret

; A = rate: fire countdown = (16 - rate) * 4
mn_reload4:
        neg
        add a,16
        ld l,a
        add a,a
        sbc a,a
        ld h,a
        add hl,hl
        add hl,hl
        ld (ix + PR_FIRE),l
        ld (ix + PR_FIRE + 1),h
        ret

; IX = member: the appear sound and sparkle; the member then waits 5 passes, unless the list was full
mn_pw_appear:
        ld l,(ix + PR_X)
        ld h,(ix + PR_X + 1)
        ld e,(ix + PR_Y)
        ld d,(ix + PR_Y + 1)
        call mon_sparkle
        ret c
        ld (ix + PR_LAUNCH),-5
        ld (ix + PR_LAUNCH + 1),$ff
        ret

mn_pw_update:
        xor a
        ld (mn_inact),a
        ld (mn_dying),a
        ld ix,(mn_rec0)
        ld b,(iy + PW_COUNT)
.r:     push bc
        call mn_pw_member
        ld de,PR_SIZE
        add ix,de
        pop bc
        djnz .r
        ld a,(mn_dying)                 ; all gone or dying: the wave drop at the last kill + (8, 8)
        ld b,a
        ld a,(mn_inact)
        add a,b
        cp (iy + PW_COUNT)
        jr nz,.end
        ld a,(iy + PW_DROP)
        cp $ff
        jr z,.nd
        call mn_wave_drop
.nd:    ld (iy + PW_DROP),$ff
.end:   ld a,(mn_inact)
        cp (iy + PW_COUNT)
        ret c
        ld (iy + PW_STATE),0            ; the wave ends (members still alive off screen vanish)
        ret

; A = drop code: the item at the last kill position + (8, 8)
mn_wave_drop:
        ld hl,(mn_lasty)
        ld de,8
        add hl,de
        ex de,hl
        ld hl,(mn_lastx)
        ld bc,8
        add hl,bc
mn_drop:
        push ix
        push iy
        call x_item_drop
        pop iy
        pop ix
        nextreg $57,MN_DPAGE
        ret

mn_pw_member:
        ld l,(ix + PR_HP)
        ld h,(ix + PR_HP + 1)
        ld a,h
        or l
        jr nz,.live
        ld hl,mn_inact
        inc (hl)
        ret
.live:  bit 7,h
        jr z,.alive
        ld hl,mn_dying                  ; dying: 7 explosion frames 108-114
        inc (hl)
        bit 7,(ix + PR_ANIM + 1)
        jr z,.d1
        ld l,(ix + PR_X)                ; first time: the last kill position
        ld h,(ix + PR_X + 1)
        ld (mn_lastx),hl
        ld l,(ix + PR_Y)
        ld h,(ix + PR_Y + 1)
        ld (mn_lasty),hl
.d1:    ld l,(ix + PR_ANIM)
        ld h,(ix + PR_ANIM + 1)
        inc hl
        ld (ix + PR_ANIM),l
        ld (ix + PR_ANIM + 1),h
        ld a,l
        cp 7
        jr c,.ddraw
        xor a
        ld (ix + PR_HP),a
        ld (ix + PR_HP + 1),a
        ld (ix + PR_LAUNCH),a
        ld (ix + PR_LAUNCH + 1),a
        ld (ix + PR_DIR),a
        ret
.ddraw: add a,108
        ld c,a
        ld b,0
        jp mn_draw_ix
.alive: ld l,(ix + PR_LAUNCH)
        ld h,(ix + PR_LAUNCH + 1)
        ld a,h
        or l
        jr z,.act
        bit 7,h
        jr nz,.neg
        dec hl                          ; waiting to launch
        ld (ix + PR_LAUNCH),l
        ld (ix + PR_LAUNCH + 1),h
        ld a,h
        or l
        ret nz
        jp mn_pw_appear
.neg:   inc hl                          ; appearing (5 passes, not drawn or hittable)
        ld (ix + PR_LAUNCH),l
        ld (ix + PR_LAUNCH + 1),h
        ret
.act:   ld l,(ix + PR_X)
        ld h,(ix + PR_X + 1)
        ld (mn_oldx),hl
        ld hl,(g_freeze)
        ld a,h
        or l
        call z,mn_pw_fire
        call mn_pw_move                 ; BC = frame
        ld (mn_frame),bc
        ld a,(iy + PW_RULE)             ; off-screen rule (screen position after the move)
        cp 2
        jr c,.hit
        cp 6
        jr nc,.hit
        cp 4
        jr nc,.ry
        ld l,(ix + PR_X)
        ld h,(ix + PR_X + 1)
        call mn_scrx
        cp 3
        jr z,.r3
        ld de,112                       ; 2: sx < -112
        add hl,de
        bit 7,h
        jr nz,.out
        jr .hit
.r3:    ex de,hl                        ; 3: sx > 400
        ld hl,400
        or a
        sbc hl,de
        jp m,.out
        jr .hit
.ry:    ld l,(ix + PR_Y)
        ld h,(ix + PR_Y + 1)
        call mn_scry
        cp 5
        jr z,.r5
        ld de,72                        ; 4: sy < -72
        add hl,de
        bit 7,h
        jr nz,.out
        jr .hit
.r5:    ex de,hl                        ; 5: sy > 232
        ld hl,232
        or a
        sbc hl,de
        jp p,.hit
.out:   xor a                           ; outside: never fires again, the wave loses its drop, counts as gone
        ld (ix + PR_FIRE),a
        ld (ix + PR_FIRE + 1),a
        ld (iy + PW_DROP),$ff
        ld hl,mn_inact
        inc (hl)
        ret
.hit:   ld l,(ix + PR_HP)
        ld h,(ix + PR_HP + 1)
        ld (mn_hp),hl
        ld l,(ix + PR_X)
        ld h,(ix + PR_X + 1)
        ld e,(ix + PR_Y)
        ld d,(ix + PR_Y + 1)
        ld b,(iy + PW_BOXW)
        ld c,(iy + PW_BOXH)
        call mn_hit_test
        ld hl,(mn_hp)
        ld (ix + PR_HP),l
        ld (ix + PR_HP + 1),h
        jr nc,.draw
        ld (ix + PR_ANIM),$ff           ; killed: explosion next pass, score now (drawn this pass)
        ld (ix + PR_ANIM + 1),$ff
        ld a,(iy + PW_HP)
        call mn_score
.draw:  ld bc,(mn_frame)
        ; fall through

; IX = record (x, y at +0, +2): draw frame BC there
mn_draw_ix:
        ld l,(ix + 0)
        ld h,(ix + 1)
        ld e,(ix + 2)
        ld d,(ix + 3)
        jp spr_add

; A = descriptor hp: score ((hp >> 1) + 1) * 100
mn_score:
        srl a
        inc a
        jp score_add_hundreds

; ---- routine B: fire --------------------------------------------------------------------------------------

mn_pw_fire:
        ld a,(iy + PW_FIRE)
        ld hl,.t
        jp mn_jump
.t:     dw mn_ret, mn_fi_walker, mn_fi_turret, mn_fi_anim

; Z if the countdown reached 0 (then reloaded with (16 - r) * 4); NZ: not yet (or rate 0)
mn_pw_count:
        ld a,(iy + PW_RATE)
        or a
        jr z,.no
        ld l,(ix + PR_FIRE)
        ld h,(ix + PR_FIRE + 1)
        dec hl
        ld (ix + PR_FIRE),l
        ld (ix + PR_FIRE + 1),h
        ld a,h
        or l
        ret nz
        ld a,(iy + PW_RATE)
        call mn_reload4
        xor a
        ret
.no:    or 1
        ret

; walker shot: aimed from (x+16, y) at speed r/2+2, or straight from (x-8, y) / (x+32, y) at r/4+4
mn_fi_walker:
        call mn_pw_count
        ret nz
        ld a,(iy + PW_AIM)
        or a
        jr z,.st
        ld l,(ix + PR_X)
        ld h,(ix + PR_X + 1)
        ld de,16
        add hl,de
        ld e,(ix + PR_Y)
        ld d,(ix + PR_Y + 1)
        ld a,(iy + PW_RATE)
        sra a
        add a,2
        jp mon_shot_hero
.st:    ld a,(iy + PW_RATE)
        sra a
        sra a
        add a,4
        ld c,a
        ld e,(ix + PR_Y)
        ld d,(ix + PR_Y + 1)
        ld l,(ix + PR_X)
        ld h,(ix + PR_X + 1)
        ld a,(ix + PR_DIR)
        or a
        jr nz,.r
        push de
        ld de,-8
        add hl,de
        pop de
        ld a,c
        neg
        jp mon_shot_straight
.r:     push de
        ld de,32
        add hl,de
        pop de
        ld a,c
        jp mon_shot_straight

; turret shot: aimed from (x+22 / x-6, y+13); straight from (x+10, y+15) left, (x+14, y+15) right;
; world 4: y+8 (and x+18 right), and the shot advances the head animation
mn_fi_turret:
        call mn_pw_count
        ret nz
        ld a,(mn_world)
        cp 3
        jr nz,.w
        inc (ix + PR_ANIM)
.w:     ld a,(iy + PW_AIM)
        or a
        jr z,.st
        ld l,(ix + PR_X)
        ld h,(ix + PR_X + 1)
        ld de,22
        ld a,(ix + PR_DIR)
        cp 1
        jr z,.ar
        ld de,-6
.ar:    add hl,de
        ld e,(ix + PR_Y)
        ld d,(ix + PR_Y + 1)
        push hl
        ld hl,13
        add hl,de
        ex de,hl
        pop hl
        ld a,(iy + PW_RATE)
        sra a
        add a,2
        jp mon_shot_hero
.st:    ld a,(iy + PW_RATE)
        sra a
        sra a
        add a,4
        ld c,a
        ld a,(mn_world)
        cp 3
        ld a,15
        jr nz,.y
        ld a,8
.y:     ld e,a
        ld d,0
        ld l,(ix + PR_Y)
        ld h,(ix + PR_Y + 1)
        add hl,de
        ex de,hl                        ; DE = y + 15 (8)
        ld l,(ix + PR_X)
        ld h,(ix + PR_X + 1)
        ld a,(ix + PR_DIR)
        or a
        jr nz,.r
        ld a,10
        call mn_addhl
        ld a,c
        neg
        jp mon_shot_straight
.r:     ld a,(mn_world)
        cp 3
        ld a,14
        jr nz,.r4
        ld a,18
.r4:    call mn_addhl
        ld a,c
        jp mon_shot_straight

; no shot; the countdown starts the dropper's / spitter's release animation
mn_fi_anim:
        call mn_pw_count
        ret nz
        ld (ix + PR_ANIM),1
        ret

; ---- routine A: move and animate -> BC = frame ------------------------------------------------------------

mn_pw_move:
        ld a,(iy + PW_MOVE)
        ld hl,.t
        jp mn_jump
.t:     dw mn_mv_patrol, mn_mv_hopper, mn_mv_turret, mn_mv_turret4, mn_mv_static, mn_mv_dropper, mn_mv_spitter

; patrol walker: on h_half passes 4 px and the next of 8 frames; at each 32 px boundary turn at walls and floor
; ends; with the aim flag, turn to face the hero when he stands behind on the same clear stretch of floor
mn_mv_patrol:
        ld a,(ix + PR_ANIM)
        cp 8
        jr c,.norm
        dec (ix + PR_ANIM)              ; (> 7: a held frame counting down; nothing here sets it)
        ld a,8
        jr .frame
.norm:  ld c,a
        ld a,(mn_half)
        or a
        ld a,c
        jr z,.frame
        inc a
        and 7
        ld (ix + PR_ANIM),a
        push af
        ld a,(ix + PR_DIR)
        or a
        jr nz,.right
        ld a,-4
        call mn_addx
        and 31
        jr nz,.done
        call mn_rec_cell
        ld de,-1                        ; wall at (c-1, r) or (c-1, r+1): turn
        call mn_cell_rd
        dec a
        jr z,.turn
        ld de,127
        call mn_cell_rd
        dec a
        jr z,.turn
        ld de,255                       ; no floor at (c-1, r+2): turn
        call mn_cell_rd
        dec a
        jr nz,.turn
        ld de,1                         ; the hero behind (to the right)?
        call mn_chase
        jr .done
.right: ld a,4
        call mn_addx
        and 31
        jr nz,.done
        call mn_rec_cell
        ld de,1
        call mn_cell_rd
        dec a
        jr z,.turn
        ld de,129
        call mn_cell_rd
        dec a
        jr z,.turn
        ld de,257
        call mn_cell_rd
        dec a
        jr nz,.turn
        ld de,-1
        call mn_chase
        jr .done
.turn:  ld a,(ix + PR_DIR)
        xor 1
        ld (ix + PR_DIR),a
.done:  pop af
.frame: ld c,a                          ; base + anim + dir * 9
        ld a,(ix + PR_DIR)
        ld b,a
        add a,a
        add a,a
        add a,a
        add a,b
        add a,c
mn_base_a:                              ; BC = (IY + PW_BASE) + A
        ld l,(iy + PW_BASE)
        ld h,(iy + PW_BASE + 1)
        call mn_addhl
        ld b,h
        ld c,l
        ret

; HL = walker's cell offset, DE = step (+1: look right, -1: look left): walk the cells behind the walker while
; there is no wall and there is floor; reaching the hero's cell (x >> 5, (y + 16) >> 4) turns the walker
mn_chase:
        ld a,(iy + PW_AIM)
        or a
        ret z
        ld (mn_step),de
        push hl
        ld hl,(h_y)
        ld de,16
        add hl,de
        ex de,hl
        ld hl,(h_x)
        call mn_cell_off
        ld (mn_hcell),hl
        pop hl
        ld de,(mn_step)                 ; the first cell behind: only compared
        add hl,de
        call .eq
        jr z,.turn
        ld b,128                        ; (bound, a guess: the original walks until a wall or a gap)
.l:     ld de,(mn_step)
        add hl,de
        call .eq
        jr z,.turn
        ld de,0
        call mn_cell_rd
        dec a
        ret z
        ld de,128
        call mn_cell_rd
        dec a
        ret z
        ld de,256
        call mn_cell_rd
        dec a
        ret nz
        djnz .l
        ret
.turn:  ld a,(ix + PR_DIR)
        xor 1
        ld (ix + PR_DIR),a
        ret
.eq:    push hl
        ld de,(mn_hcell)
        or a
        sbc hl,de
        pop hl
        ret

; hopper (world 4): anim counts 9..0 (left) / 0..9 (right); at the wrap it moves 16 px, or at a 32 px
; boundary checks walls and floor (left: turns without moving; right: turns and moves, as the original)
mn_mv_hopper:
        ld a,(ix + PR_ANIM)
        ld hl,(g_freeze)
        ld c,a
        ld a,h
        or l
        ld a,c
        jp nz,.frame
        ld a,(ix + PR_DIR)
        or a
        jr nz,.r
        ld a,c
        dec a
        jp p,.store
        ld a,(ix + PR_X)
        and 31
        jr z,.lc
.l16:   ld a,-16
        call mn_addx
        ld a,9
        jr .store
.lc:    call mn_rec_cell
        ld de,-1
        call mn_cell_rd
        dec a
        jr z,.lt
        ld de,127
        call mn_cell_rd
        dec a
        jr z,.lt
        ld de,255
        call mn_cell_rd
        dec a
        jr z,.l16
.lt:    ld a,(ix + PR_DIR)
        xor 1
        ld (ix + PR_DIR),a
        ld a,1
        jr .store
.r:     ld a,c
        inc a
        cp 10
        jr c,.store
        ld a,(ix + PR_X)
        and 31
        jr z,.rc
.r16:   ld a,16
        call mn_addx
        xor a
        jr .store
.rc:    call mn_rec_cell
        ld de,1
        call mn_cell_rd
        dec a
        jr z,.rt
        ld de,129
        call mn_cell_rd
        dec a
        jr z,.rt
        ld de,257
        call mn_cell_rd
        dec a
        jr z,.r16
.rt:    ld a,(ix + PR_DIR)
        xor 1
        ld (ix + PR_DIR),a
        jr .r16
.store: ld (ix + PR_ANIM),a
.frame: ld hl,484
mn_hl_a:                                ; BC = HL + A
        call mn_addhl
        ld b,h
        ld c,l
        ret

; turret: frames 530 531 532 531 (+3 facing left); the head moves while anim != 0 or just before a shot
mn_mv_turret:
        ld a,(ix + PR_ANIM)
        and 3
        ld e,a
        ld d,0
        ld hl,mn_turret_f
        add hl,de
        ld a,(hl)
        ld c,a
        ld a,(iy + PW_DIR)
        or a
        jr nz,.f
        ld a,c
        add a,3
        ld c,a
.f:     push bc
        ld a,(ix + PR_ANIM)
        or a
        jr nz,.adv
        ld a,(iy + PW_RATE)
        or a
        jr z,.no
        ld a,(ix + PR_FIRE + 1)
        or a
        jr nz,.no
        ld a,(ix + PR_FIRE)
        dec a
        jr nz,.no
.adv:   ld a,(ix + PR_ANIM)
        inc a
        and 3
        ld (ix + PR_ANIM),a
.no:    pop bc
        ld a,c
        ld hl,530
        jr mn_hl_a

; world 4 turret: 545 + anim (+4 facing left); moves on h_alt = 0 passes while anim != 0
mn_mv_turret4:
        ld a,(ix + PR_ANIM)
        ld c,a
        ld a,(iy + PW_DIR)
        or a
        ld a,c
        jr nz,.f
        add a,4
.f:     push af
        ld a,c
        or a
        jr z,.no
        ld a,(mn_alt)
        or a
        jr nz,.no
        ld a,c
        inc a
        and 3
        ld (ix + PR_ANIM),a
.no:    pop af
        ld hl,545
        jr mn_hl_a

; no movement (world 1 type 4; the type's base frame)
mn_mv_static:
        xor a
        jp mn_base_a

; dropper (world 2): 519 + anim; once started, on h_half passes the anim runs 1, 2, 3 (drops a flame), 0
mn_mv_dropper:
        ld a,(ix + PR_ANIM)
        push af
        call mn_mv_release
        call z,mn_flame_add
        pop af
        ld hl,519
        jr mn_hl_a

; spitter (world 3): frames 514 515 516 515; at anim 3 throws two rocks
mn_mv_spitter:
        ld a,(ix + PR_ANIM)
        and 3
        ld e,a
        ld d,0
        ld hl,mn_spit_f
        add hl,de
        ld a,(hl)
        push af
        call mn_mv_release
        call z,mn_rocks_throw
        pop af
        ld hl,514
        jp mn_hl_a

; the release animation step: Z when the anim has just reached 3
mn_mv_release:
        ld a,(mn_half)
        or a
        jr z,.no
        ld a,(ix + PR_ANIM)
        or a
        jr z,.no
        inc a
        ld (ix + PR_ANIM),a
        cp 3
        ret z
        jr c,.no
        ld (ix + PR_ANIM),0
.no:    or 1
        ret


; ---- trap projectiles ---------------------------------------------------------------------------------------
; flame drop: +0 active, +1 x, +3 y, +5 anim, +6 life (7 bytes); rock / shard: +0 active, +1 x, +3 y, +5 anim,
; +6 vx, +7 vy (8 bytes)

; IX = dropper: a flame at (x+10, y+18), anim 1, 55 passes; the sound when the dropper is on screen
mn_flame_add:
        ld hl,mn_fl
        ld b,MN_NFL
        ld de,7
.f:     ld a,(hl)
        or a
        jr z,.got
        add hl,de
        djnz .f
        ret
.got:   push hl
        call mn_rec_onscr
        ld a,17                         ; fx 17, priority 3
        ld c,3
        call nc,sfx
        pop hl
        ld (hl),1
        inc hl
        ld e,(ix + PR_X)
        ld d,(ix + PR_X + 1)
        ld a,10
        call mn_adde
        ld (hl),e
        inc hl
        ld (hl),d
        inc hl
        ld e,(ix + PR_Y)
        ld d,(ix + PR_Y + 1)
        ld a,18
        call mn_adde
        ld (hl),e
        inc hl
        ld (hl),d
        inc hl
        ld (hl),1
        inc hl
        ld (hl),55
        ret

; IX = record: NC if on screen (-24 < sx < 320, -24 < sy < 192)
mn_rec_onscr:
        ld l,(ix + PR_X)
        ld h,(ix + PR_X + 1)
        call mn_scrx
        ld de,-23
        ld bc,319
        call mn_rng
        ret c
        ld l,(ix + PR_Y)
        ld h,(ix + PR_Y + 1)
        call mn_scry
        ld de,-23
        ld bc,191
        jp mn_rng

; IX = spitter: two rocks from (x+3, y+11) with (4, 4) and (-4, 4)
mn_rocks_throw:
        call mn_rec_onscr
        ld a,42                         ; fx 42, priority 3
        ld c,3
        call nc,sfx
        ld l,(ix + PR_X)
        ld h,(ix + PR_X + 1)
        ld a,3
        call mn_addhl
        ld (mn_tx),hl
        ld l,(ix + PR_Y)
        ld h,(ix + PR_Y + 1)
        ld a,11
        call mn_addhl
        ld (mn_ty),hl
        push ix
        ld de,mn_rock_v
        ld ix,mn_rk
        ld bc,2 << 8 | MN_NRK
        call mn_frag_add
        pop ix
        ret

; DE = velocities, B = how many, IX = list, C = its length, (mn_tx, mn_ty) = where: fragments into free entries
mn_frag_add:
.n:     ld a,(ix + 0)
        or a
        jr z,.got
        push de
        ld de,8
        add ix,de
        pop de
        dec c
        jr nz,.n
        ret
.got:   ld (ix + 0),1
        ld hl,(mn_tx)
        ld (ix + 1),l
        ld (ix + 2),h
        ld hl,(mn_ty)
        ld (ix + 3),l
        ld (ix + 4),h
        ld (ix + 5),0
        ld a,(de)
        ld (ix + 6),a
        inc de
        ld a,(de)
        ld (ix + 7),a
        inc de
        djnz .n
        ret

; flame drops: fall 2 px a pass until the cell at (x, y+8) is solid; frames 529 530 531 530; 2 energy on
; touching the hero (point (x, y+6)); 55 passes
mn_flames:
        ld ix,mn_fl
        ld b,MN_NFL
.e:     push bc
        ld a,(ix + 0)
        or a
        call nz,.one
        ld de,7
        add ix,de
        pop bc
        djnz .e
        ret
.one:   ld l,(ix + 3)
        ld h,(ix + 4)
        inc hl
        inc hl
        ld (ix + 3),l
        ld (ix + 4),h
        ld de,8
        add hl,de
        ex de,hl
        ld l,(ix + 1)
        ld h,(ix + 2)
        call mn_cell_off
        ld de,0
        call mn_cell_rd
        dec a
        jr nz,.nf
        ld l,(ix + 3)
        ld h,(ix + 4)
        dec hl
        dec hl
        ld (ix + 3),l
        ld (ix + 4),h
.nf:    ld a,(ix + 5)
        and 3
        ld e,a
        ld d,0
        ld hl,mn_pp
        add hl,de
        ld a,(hl)
        ld (mn_t8),a
        ld a,(mn_half)
        or a
        jr z,.na
        ld a,(ix + 5)
        inc a
        and 3
        ld (ix + 5),a
.na:    ld l,(ix + 1)
        ld h,(ix + 2)
        ld e,(ix + 3)
        ld d,(ix + 4)
        ld a,6
        call mn_adde
        call mn_hero_pt
        jr nc,.nh
        ld (ix + 0),0
        ld l,(ix + 1)
        ld h,(ix + 2)
        ld de,-8
        add hl,de
        ld e,(ix + 3)
        ld d,(ix + 4)
        ld bc,0
        call mon_spark
.nh:    ld a,(mn_t8)
        ld hl,529
        call mn_hl_a
        call mn_draw_s
        dec (ix + 6)
        ret p
        ld (ix + 0),0
        ret

; rocks: fly (vx, vy); vy + 1 and vx toward 0 on h_alt = 0 passes; burst into 3 shards on a solid cell
; under them; hurt the hero by contact (box 5x5, 5 energy)
mn_rocks:
        ld ix,mn_rk
        ld b,MN_NRK
.e:     push bc
        ld a,(ix + 0)
        or a
        call nz,.one
        ld de,8
        add ix,de
        pop bc
        djnz .e
        ret
.one:   call mn_frag_move
        jp c,.free
        ld a,(ix + 5)
        ld hl,529
        call mn_hl_a
        call mn_draw_s
        ld a,(mn_alt)
        or a
        jr nz,.c
        ld a,(ix + 5)
        inc a
        and 3
        ld (ix + 5),a
        inc (ix + 7)
        ld a,(ix + 6)
        or a
        jr z,.c
        jp p,.dp
        inc (ix + 6)
        jr .c
.dp:    dec (ix + 6)
.c:     ld l,(ix + 3)
        ld h,(ix + 4)
        ld a,20
        call mn_addhl
        ex de,hl
        ld l,(ix + 1)
        ld h,(ix + 2)
        ld a,8
        call mn_addhl
        call mn_cell_off
        ld de,0
        call mn_cell_rd
        dec a
        jr z,.burst
        ld hl,0
        ld (mn_hp),hl
        ld l,(ix + 1)
        ld h,(ix + 2)
        ld e,(ix + 3)
        ld d,(ix + 4)
        ld bc,5 << 8 | 5
        call mn_contact_at
        ld a,(mn_hp + 1)
        or a
        ret p
        ld (ix + 0),0
        jp mn_frag_spark0
.burst: ld a,43                         ; fx 43, priority 3
        ld c,3
        ld l,(ix + 1)                   ; (panned at x)
        ld h,(ix + 2)
        call sfx_at
        ld l,(ix + 1)
        ld h,(ix + 2)
        ld a,2
        call mn_addhl
        ld (mn_tx),hl
        ld l,(ix + 3)
        ld h,(ix + 4)
        ld a,2
        call mn_addhl
        ld (mn_ty),hl
        push ix
        ld de,mn_shard_v
        ld ix,mn_sh
        ld bc,3 << 8 | MN_NSH
        call mn_frag_add
        pop ix
.free:  ld (ix + 0),0
        ret

; shards: fly, vy + 1 on h_alt = 0 passes; frames 533+; end on a solid cell at (x+5, y-2) or off screen
; (with a spark); 2 energy on touching the hero (point (x+8, y+6))
mn_shards:
        ld ix,mn_sh
        ld b,MN_NSH
.e:     push bc
        ld a,(ix + 0)
        or a
        call nz,.one
        ld de,8
        add ix,de
        pop bc
        djnz .e
        ret
.one:   call mn_frag_move
        jr c,.end
        ld a,(ix + 5)
        ld hl,533
        call mn_hl_a
        call mn_draw_s
        ld a,(mn_alt)
        or a
        jr nz,.c
        ld a,(ix + 5)
        inc a
        and 3
        ld (ix + 5),a
        inc (ix + 7)
.c:     ld l,(ix + 3)
        ld h,(ix + 4)
        dec hl
        dec hl
        ex de,hl
        ld l,(ix + 1)
        ld h,(ix + 2)
        ld a,5
        call mn_addhl
        call mn_cell_off
        ld de,0
        call mn_cell_rd
        dec a
        jr z,.end
        ld l,(ix + 1)
        ld h,(ix + 2)
        ld a,8
        call mn_addhl
        ld e,(ix + 3)
        ld d,(ix + 4)
        ld a,6
        call mn_adde
        call mn_hero_pt
        ret nc
        ld (ix + 0),0
        ld l,(ix + 1)
        ld h,(ix + 2)
        ld e,(ix + 3)
        ld d,(ix + 4)
        ld bc,0
        jp mon_spark
.end:   ld (ix + 0),0
        ld l,(ix + 1)                   ; a spark at (x-2, y-2) with the shard's velocity
        ld h,(ix + 2)
        dec hl
        dec hl
        ld e,(ix + 3)
        ld d,(ix + 4)
        dec de
        dec de
        jr mn_frag_spark

; a spark at the fragment's (x, y) with its velocity
mn_frag_spark0:
        ld l,(ix + 1)
        ld h,(ix + 2)
        ld e,(ix + 3)
        ld d,(ix + 4)
mn_frag_spark:
        ld b,(ix + 6)
        ld c,(ix + 7)
        jp mon_spark

; IX = fragment: x += vx, y += vy; carry if now off screen (sx <= -16, sy <= -16, sx >= 320, sy >= 192)
mn_frag_move:
        ld l,(ix + 1)
        ld h,(ix + 2)
        ld a,(ix + 6)
        call mn_adds
        ld (ix + 1),l
        ld (ix + 2),h
        ld l,(ix + 3)
        ld h,(ix + 4)
        ld a,(ix + 7)
        call mn_adds
        ld (ix + 3),l
        ld (ix + 4),h
        ld l,(ix + 1)
        ld h,(ix + 2)
        call mn_scrx
        ld de,-15
        ld bc,319
        call mn_rng
        ret c
        ld l,(ix + 3)
        ld h,(ix + 4)
        call mn_scry
        ld de,-15
        ld bc,191
        jp mn_rng

; ==== flyers =====================================================================================================

mn_flyers:
        ld iy,mn_fw
        ld hl,mn_fr
        ld b,MN_NFW
.s:     push bc
        push hl
        ld (mn_rec0),hl
        ld a,(iy + FW_STATE)
        cp 2
        jr nz,.n2
        call mn_fw_launch
        jr .nx
.n2:    cp 3
        call z,mn_fw_update
.nx:    pop hl
        ld de,MN_NFR * FR_SIZE
        add hl,de
        ld de,FW_SIZE
        add iy,de
        pop bc
        djnz .s
        ret

; state 2: the path (god0N.pat entry p: start = 400 + the earlier paths' lengths); every flyer starts at the path's
; first point (level coordinates after $2345, else relative to the camera now), launches i * spacing apart
mn_fw_launch:
        nextreg $56,LT_PAT
        ld hl,$c000
        ld de,400
        ld a,(iy + FW_PATH)
        cp 50
        jp nc,.bad
        or a
        jr z,.at
        ld b,a
.sum:   bit 7,(hl)                      ; (an end marker before path p: no wave)
        jp nz,.bad
        push hl
        ld a,6
        call mn_addhl
        ld a,(hl)
        inc hl
        ld l,(hl)
        ld h,a
        add hl,de
        ex de,hl
        pop hl
        ld a,8
        call mn_addhl
        djnz .sum
.at:    bit 7,(hl)
        jp nz,.bad
        ld a,6
        call mn_addhl
        ld a,(hl)
        inc hl
        ld l,(hl)
        ld h,a                          ; HL = length
        ex de,hl
        ld bc,$c000
        add hl,bc                       ; HL = start
        ld (mn_q),hl
        add hl,de
        ld (iy + FW_END),l
        ld (iy + FW_END + 1),h
        ld ix,(mn_rec0)
        ld hl,0
        ld (mn_acc),hl
        ld b,(iy + FW_N)
.r:     push bc
        ld hl,(mn_q)
        ld a,(hl)
        inc hl
        ld c,(hl)
        inc hl
        cp $23
        jr nz,.rel
        ld b,a
        ld a,c
        cp $45
        ld a,b
        jr nz,.rel
        ld a,(hl)                       ; $2345: x, y in level coordinates
        inc hl
        ld (ix + FR_X + 1),a
        ld a,(hl)
        inc hl
        ld (ix + FR_X),a
        ld a,(hl)
        inc hl
        ld (ix + FR_Y + 1),a
        ld a,(hl)
        inc hl
        ld (ix + FR_Y),a
        jr .ptr
.rel:   ld d,a
        ld e,c
        push hl
        ld hl,(c_x)
        add hl,de
        ld (ix + FR_X),l
        ld (ix + FR_X + 1),h
        pop hl
        ld d,(hl)
        inc hl
        ld e,(hl)
        inc hl
        push hl
        ld hl,(c_y)
        add hl,de
        ld (ix + FR_Y),l
        ld (ix + FR_Y + 1),h
        pop hl
.ptr:   ld (ix + FR_PTR),l
        ld (ix + FR_PTR + 1),h
        ld hl,(mn_acc)
        ld (ix + FR_LAUNCH),l
        ld (ix + FR_LAUNCH + 1),h
        ld e,(iy + FW_SPACE)
        ld d,(iy + FW_SPACE + 1)
        add hl,de
        ld (mn_acc),hl
        xor a
        ld (ix + FR_ANIM),a
        ld (ix + FR_ANIM + 1),a
        ld (ix + FR_HP + 1),a
        ld (ix + FR_DRIFT),a
        ld a,(iy + FW_HP)
        ld (ix + FR_HP),a
        call mn_fr_reload2
        ld de,FR_SIZE
        add ix,de
        pop bc
        djnz .r
        ld (iy + FW_GIVEN),0
        ld (iy + FW_STATE),3
        ret
.bad:   ld (iy + FW_STATE),0
        ret

; fire countdown = (16 - rate) * 2 (A = 1) or * 4 (mn_fr_reload4)
mn_fr_reload2:
        ld a,(iy + FW_RATE)
        neg
        add a,16
        ld l,a
        add a,a
        sbc a,a
        ld h,a
        add hl,hl
.st:    ld (ix + FR_FIRE),l
        ld (ix + FR_FIRE + 1),h
        ret
mn_fr_reload4:
        ld a,(iy + FW_RATE)
        neg
        add a,16
        ld l,a
        add a,a
        sbc a,a
        ld h,a
        add hl,hl
        add hl,hl
        jr mn_fr_reload2.st

mn_fw_update:
        xor a
        ld (mn_inact),a
        ld (mn_dying),a
        ld (mn_kills),a
        ld ix,(mn_rec0)
        ld b,(iy + FW_N)
.r:     push bc
        call mn_fw_member
        ld de,FR_SIZE
        add ix,de
        pop bc
        djnz .r
        ld a,(mn_kills)                 ; n - kills - dying == gone, once: the wave drop at the last kill + (8, 8)
        ld b,a
        ld a,(mn_dying)
        add a,b
        ld b,a
        ld a,(iy + FW_N)
        sub b
        ld b,a
        ld a,(mn_inact)
        cp b
        jr nz,.e
        ld a,(iy + FW_GIVEN)
        or a
        jr nz,.e
        ld (iy + FW_GIVEN),1
        ld a,(iy + FW_DROP)
        cp $ff
        call nz,mn_wave_drop
.e:     ld a,(mn_inact)
        cp (iy + FW_N)
        ret c
        ld (iy + FW_STATE),0
        ret

mn_fw_member:
        ld l,(ix + FR_HP)
        ld h,(ix + FR_HP + 1)
        ld a,h
        or l
        jr nz,.live
        ld hl,mn_inact
        inc (hl)
        ret
.live:  bit 7,h
        jr z,.alive
        ld hl,mn_dying                  ; dying: 17 frames 91-107, drifting by the last path step
        inc (hl)
        ld l,(ix + FR_ANIM)
        ld h,(ix + FR_ANIM + 1)
        inc hl
        ld (ix + FR_ANIM),l
        ld (ix + FR_ANIM + 1),h
        ld a,l
        cp 17
        jr c,.dd
        xor a
        ld (ix + FR_HP),a
        ld (ix + FR_HP + 1),a
        ret
.dd:    add a,91
        push af
        ld a,(ix + FR_DRIFT)
        call mn_fr_step
        pop af
        ld c,a
        ld b,0
        jp mn_draw_ix
.alive: ld l,(ix + FR_LAUNCH)
        ld h,(ix + FR_LAUNCH + 1)
        ld a,h
        or l
        jr z,.go
        dec hl                          ; not launched yet: not drawn, not hittable
        ld (ix + FR_LAUNCH),l
        ld (ix + FR_LAUNCH + 1),h
        ret
.go:    ld hl,(g_freeze)
        ld a,h
        or l
        jr nz,.anim
        nextreg $56,LT_PAT
        ld l,(ix + FR_PTR)
        ld h,(ix + FR_PTR + 1)
        ld c,(hl)                       ; the step
        inc hl
        ld e,(iy + FW_END)
        ld d,(iy + FW_END + 1)
        push hl
        or a
        sbc hl,de
        pop hl
        jr c,.ok
        push hl                         ; the path's end: on screen the last step repeats, off screen it is gone
        push bc
        ld l,(ix + FR_X)
        ld h,(ix + FR_X + 1)
        call mn_scrx
        ld de,-35
        ld bc,323
        call mn_rng
        jr c,.esc
        ld l,(ix + FR_Y)
        ld h,(ix + FR_Y + 1)
        call mn_scry
        ld de,-39
        ld bc,195
        call mn_rng
.esc:   pop bc
        pop hl
        jr c,.gone
        dec hl
.ok:    ld (ix + FR_PTR),l
        ld (ix + FR_PTR + 1),h
        ld l,(ix + FR_X)
        ld h,(ix + FR_X + 1)
        ld (mn_oldx),hl
        ld a,c
        call mn_fr_step
.anim:  call mn_fw_anim                 ; BC = frame
        push bc
        call mn_fw_fire
        ld l,(ix + FR_HP)
        ld h,(ix + FR_HP + 1)
        ld (mn_hp),hl
        ld l,(ix + FR_X)
        ld h,(ix + FR_X + 1)
        ld e,(ix + FR_Y)
        ld d,(ix + FR_Y + 1)
        ld b,(iy + FW_BOXW)
        ld c,(iy + FW_BOXH)
        call mn_hit_test
        ld hl,(mn_hp)
        ld (ix + FR_HP),l
        ld (ix + FR_HP + 1),h
        jr nc,.draw
        ld hl,mn_kills
        inc (hl)
        ld l,(ix + FR_X)
        ld h,(ix + FR_X + 1)
        ld (mn_lastx),hl
        ld l,(ix + FR_Y)
        ld h,(ix + FR_Y + 1)
        ld (mn_lasty),hl
        ld a,(iy + FW_HP)
        call mn_score
        ld (ix + FR_ANIM),$ff
        ld (ix + FR_ANIM + 1),$ff
        nextreg $56,LT_PAT
        ld l,(ix + FR_PTR)
        ld h,(ix + FR_PTR + 1)
        dec hl
        ld a,(hl)
        ld (ix + FR_DRIFT),a
.draw:  pop bc
        jp mn_draw_ix
.gone:  xor a
        ld (ix + FR_HP),a
        ld (ix + FR_HP + 1),a
        ld (iy + FW_DROP),$ff           ; escaped: the wave loses its drop
        ld hl,mn_inact
        inc (hl)
        ret

; A = path byte: x += signed high nibble, y += signed low nibble
mn_fr_step:
        ld c,a
        sra a
        sra a
        sra a
        sra a
        ld l,(ix + 0)
        ld h,(ix + 1)
        call mn_adds
        ld (ix + 0),l
        ld (ix + 1),h
        ld a,c
        add a,a
        add a,a
        add a,a
        add a,a
        sra a
        sra a
        sra a
        sra a
        ld l,(ix + 2)
        ld h,(ix + 3)
        call mn_adds
        ld (ix + 2),l
        ld (ix + 3),h
        ret

; ---- routine A: animation -> BC = frame ---------------------------------------------------------------------

mn_fw_anim:
        ld a,(iy + FW_ANIM)
        ld hl,.t
        jp mn_jump
.t:     dw mn_an_demon, mn_an_w23, mn_an_cyc, mn_an_big, mn_an_bomber

; on h_half passes the next of 4 steps; facing right (bit 3) when x moved right by 2+, left when it moved left
mn_fstep:
        ld a,(mn_half)
        or a
        ret z
        ld a,(ix + FR_ANIM)
        ld c,a
        and 8
        ld b,a
        ld a,c
        inc a
        and 3
        or b
        ld (ix + FR_ANIM),a
        ld l,(ix + FR_X)
        ld h,(ix + FR_X + 1)
        ld de,(mn_oldx)
        or a
        sbc hl,de
        ret z
        jp m,.lt
        dec hl
        ld a,h
        or l
        ret z
        set 3,(ix + FR_ANIM)
        ret
.lt:    res 3,(ix + FR_ANIM)
        ret

; base + 0 1 2 1 (+3 facing right)
mn_an_demon:
        call mn_fstep
        ld a,(ix + FR_ANIM)
        ld c,a
        and 3
        ld e,a
        ld d,0
        ld hl,mn_pp
        add hl,de
        ld a,(hl)
        bit 3,c
        jr z,mn_fbase_a
        add a,3
mn_fbase_a:                             ; BC = (IY + FW_BASE) + A
        ld l,(iy + FW_BASE)
        ld h,(iy + FW_BASE + 1)
        jp mn_hl_a

; worlds 2, 3: base + step (+4 facing right)
mn_an_w23:
        call mn_fstep
        ld a,(ix + FR_ANIM)
        ld c,a
        and 7
        bit 3,c
        jr z,mn_fbase_a
        add a,4
        jr mn_fbase_a

; base + a counter mod n, stepped on h_half passes
mn_an_cyc:
        ld a,(mn_half)
        or a
        ld a,(ix + FR_ANIM)
        jr z,mn_fbase_a
        inc a
        cp (iy + FW_MOD)
        jr c,.s
        xor a
.s:     ld (ix + FR_ANIM),a
        jr mn_fbase_a

; world 4, 32x48: flies with frames 502+; once its fire countdown has run out (at step 3) it plays 510+
; for 4 steps and fires a straight shot at the third
mn_an_big:
        ld a,(ix + FR_ANIM)
        bit 2,a
        jr z,.norm
        and 7
        ld c,a
        ld a,(mn_half)
        or a
        jr z,.st
        inc c
        ld a,c
        cp 6
        call z,mn_big_shot
        ld a,c
        cp 8
        jr c,.st
        ld a,(ix + FR_ANIM)
        and 8
        ld (ix + FR_ANIM),a
        jr .nf
.st:    ld a,(ix + FR_ANIM)
        and 8
        or c
        ld (ix + FR_ANIM),a
        ld a,c
        sub 4
        bit 3,(ix + FR_ANIM)
        jr z,.l
        add a,4
.l:     ld hl,510
        jp mn_hl_a
.norm:  call mn_fstep
.nf:    ld a,(ix + FR_ANIM)
        ld c,a
        and 3
        ld b,a
        ld a,c
        and 8
        rrca
        add a,b
        ld hl,502
        jp mn_hl_a

; a straight shot from (x-12, y+9) left / (x+27, y+9) right at r/2+4
mn_big_shot:
        push bc
        ld a,(iy + FW_RATE)
        sra a
        add a,4
        ld c,a
        ld l,(ix + FR_Y)
        ld h,(ix + FR_Y + 1)
        ld a,9
        call mn_addhl
        ex de,hl
        ld l,(ix + FR_X)
        ld h,(ix + FR_X + 1)
        bit 3,(ix + FR_ANIM)
        jr nz,.r
        ld a,-12
        call mn_adds
        ld a,c
        neg
        jr .s
.r:     ld a,27
        call mn_addhl
        ld a,c
.s:     pop bc
        jp mon_shot_straight

; world 4: steps 0-3, then 4-11 once fired; at step 9 it drops a bomb (the waves module's x_wav_bomb)
mn_an_bomber:
        ld a,(mn_alt)
        or a
        jr nz,.f
        ld a,(ix + FR_ANIM)
        cp 4
        jr c,.lo
        inc a
        cp 9
        call z,.bomb
        cp 12
        jr c,.s
        xor a
        jr .s
.lo:    inc a
        and 3
.s:     ld (ix + FR_ANIM),a
.f:     ld a,(ix + FR_ANIM)
        ld hl,529
        jp mn_hl_a
.bomb:  push af                         ; (x + 11, y)
        push bc
        push de
        push hl
        ld l,(ix + FR_X)
        ld h,(ix + FR_X + 1)
        ld e,(ix + FR_Y)
        ld d,(ix + FR_Y + 1)
        call x_wav_bomb
        pop hl
        pop de
        pop bc
        pop af
        ret

; ---- routine B: fire --------------------------------------------------------------------------------------

mn_fw_fire:
        ld a,(iy + FW_FIRE)
        ld hl,.t
        jp mn_jump
.t:     dw mn_ret, mn_ff_std, mn_ff_big, mn_ff_bomber

; flyer shot: every (16 - r) * 2 passes; aimed from (x+16, y+16), else straight from (x+8, y+12) moving
; left / (x+24, y+12); speed r/2+4
mn_ff_std:
        ld a,(iy + FW_RATE)
        or a
        ret z
        ld l,(ix + FR_FIRE)
        ld h,(ix + FR_FIRE + 1)
        dec hl
        ld (ix + FR_FIRE),l
        ld (ix + FR_FIRE + 1),h
        ld a,h
        or l
        ret nz
        call mn_fr_reload2
        ld a,(iy + FW_RATE)
        sra a
        add a,4
        ld c,a
        ld a,(iy + FW_AIM)
        or a
        jr z,.st
        ld l,(ix + FR_Y)
        ld h,(ix + FR_Y + 1)
        ld a,16
        call mn_addhl
        ex de,hl
        ld l,(ix + FR_X)
        ld h,(ix + FR_X + 1)
        ld a,16
        call mn_addhl
        ld a,c
        jp mon_shot_hero
.st:    ld l,(ix + FR_Y)
        ld h,(ix + FR_Y + 1)
        ld a,12
        call mn_addhl
        ex de,hl
        ld l,(ix + FR_X)
        ld h,(ix + FR_X + 1)
        push de
        push hl
        ld de,(mn_oldx)
        or a
        sbc hl,de
        pop hl
        pop de
        jp p,.r
        ld a,8
        call mn_addhl
        ld a,c
        neg
        jp mon_shot_straight
.r:     ld a,24
        call mn_addhl
        ld a,c
        jp mon_shot_straight

; the countdown runs out, then at step 3 on a h_half pass: reload (16 - r) * 2 and start the firing frames
mn_ff_big:
        call mn_ff_down
        ret p
        ld a,(ix + FR_ANIM)
        and 7
        cp 3
        ret nz
        ld a,(mn_half)
        or a
        ret z
        call mn_fr_reload2
        inc (ix + FR_ANIM)
        ret

; the same at step 3 on a h_alt = 0 pass, reload (16 - r) * 4
mn_ff_bomber:
        call mn_ff_down
        ret p
        ld a,(ix + FR_ANIM)
        cp 3
        ret nz
        ld a,(mn_alt)
        or a
        ret nz
        call mn_fr_reload4
        inc (ix + FR_ANIM)
        ret

; rate 0: P (nothing); else the countdown - 1, sign flag from its high byte
mn_ff_down:
        ld a,(iy + FW_RATE)
        or a
        ret z                           ; (P)
        ld l,(ix + FR_FIRE)
        ld h,(ix + FR_FIRE + 1)
        dec hl
        ld (ix + FR_FIRE),l
        ld (ix + FR_FIRE + 1),h
        ld a,h
        or a
        ret

; ==== effects ====================================================================================================

; appear sparkles: frame 100 + timer while the timer counts 7..0
mn_sparkles:
        ld ix,mn_ap
        ld b,MN_NAP
.e:     push bc
        ld a,(ix + 0)
        inc a
        jr z,.n
        dec a
        add a,100
        ld c,a
        ld b,0
        call mn_draw_s
        dec (ix + 0)
.n:     ld de,5
        add ix,de
        pop bc
        djnz .e
        ret

; hit sparks: drift by (vx, vy), frames 58..68
mn_sparks:
        ld ix,mn_sp
        ld b,MN_NSP
.e:     push bc
        ld a,(ix + 0)
        or a
        call nz,.one
        ld de,7
        add ix,de
        pop bc
        djnz .e
        ret
.one:   ld l,(ix + 1)
        ld h,(ix + 2)
        ld a,(ix + 5)
        call mn_adds
        ld (ix + 1),l
        ld (ix + 2),h
        ld l,(ix + 3)
        ld h,(ix + 4)
        ld a,(ix + 6)
        call mn_adds
        ld (ix + 3),l
        ld (ix + 4),h
        ld c,(ix + 0)
        ld b,0
        call mn_draw_s
        inc (ix + 0)
        ld a,(ix + 0)
        cp 69
        ret c
        ld (ix + 0),0
        ret

; HL = x, DE = y, B = vx, C = vy: a hit spark; nothing if all 20 are busy
mon_spark:
        nextreg $57,MN_DPAGE
        push bc
        push de
        push hl
        ld (mn_kx),hl
        ld (mn_ky),de
        ld (mn_kv),bc
        ld hl,mn_sp
        ld b,MN_NSP
        ld de,7
.f:     ld a,(hl)
        or a
        jr z,.got
        add hl,de
        djnz .f
        jr .x
.got:   ld (hl),58
        inc hl
        ld de,(mn_kx)
        ld (hl),e
        inc hl
        ld (hl),d
        inc hl
        ld de,(mn_ky)
        ld (hl),e
        inc hl
        ld (hl),d
        inc hl
        ld de,(mn_kv)
        ld (hl),d
        inc hl
        ld (hl),e
.x:     pop hl
        pop de
        pop bc
        ret

; HL = x, DE = y: the appear sound (fx 15, priority 4) and a sparkle; carry if the list was full
mon_sparkle:
        nextreg $57,MN_DPAGE
        push bc
        push de
        push hl
        ld (mn_kx),hl
        ld (mn_ky),de
        ld a,15
        ld c,4
        call sfx_at                     ; (panned at x)
        ld hl,mn_ap
        ld b,MN_NAP
        ld de,5
.f:     ld a,(hl)
        inc a
        jr z,.got
        add hl,de
        djnz .f
        scf
        jr .x
.got:   ld (hl),7
        inc hl
        ld de,(mn_kx)
        ld (hl),e
        inc hl
        ld (hl),d
        inc hl
        ld de,(mn_ky)
        ld (hl),e
        inc hl
        ld (hl),d
        or a
.x:     pop hl
        pop de
        pop bc
        ret

; ==== monster shots ==============================================================================================
; straight: +0 state ($FF free, 0 flying, 1-2 / 4-5 impact left / right), +1 x, +3 y, +5 vx (6 bytes)
; aimed: +0 $FF free, 0 x-major, 1 y-major; +1 x, +3 y, +5 x step, +6 y step (+-1), +7 major delta, +9 minor
; delta, +11 error, +13 speed (15 bytes)

; HL = x, DE = y, A = vx: a straight shot if the origin is on screen (sy in [-4, 191]; left: sx in [8, 328],
; right: sx in [-8, 312]) and a slot is free
mon_shot_straight:
        nextreg $57,MN_DPAGE
        push bc
        push de
        push hl
        ld (mn_svx),a
        ld (mn_kx),hl
        ld (mn_ky),de
        ex de,hl
        call mn_scry
        ld de,-4
        ld bc,191
        call mn_rng
        jr c,.x
        ld hl,(mn_kx)
        call mn_scrx
        ld de,8
        ld bc,328
        ld a,(mn_svx)
        or a
        jp m,.c
        ld de,-8
        ld bc,312
.c:     call mn_rng
        jr c,.x
        ld hl,mn_ss
        ld b,MN_NSS
        ld de,6
.f:     ld a,(hl)
        inc a
        jr z,.got
        add hl,de
        djnz .f
        jr .x
.got:   ld (hl),0
        inc hl
        ld de,(mn_kx)
        ld (hl),e
        inc hl
        ld (hl),d
        inc hl
        ld de,(mn_ky)
        ld (hl),e
        inc hl
        ld (hl),d
        inc hl
        ld a,(mn_svx)
        ld (hl),a
.x:     pop hl
        pop de
        pop bc
        ret

; HL = x, DE = y, A = speed: an aimed shot at the hero's (x+8, y+6)
mon_shot_hero:
        nextreg $57,MN_DPAGE
        push hl
        push de
        push bc
        push ix
        push iy
        ld (mn_kx),hl
        ld (mn_ky),de
        ld (mn_spd),a
        ld hl,(h_x)
        ld a,8
        call mn_addhl
        ld (mn_tx2),hl
        ld hl,(h_y)
        ld a,6
        call mn_addhl
        ld (mn_ty2),hl
        jr mn_shot_aimed_go

; HL = x, DE = y, BC = target x, IX = target y, A = speed: an aimed shot
mon_shot_aimed:
        nextreg $57,MN_DPAGE
        push hl
        push de
        push bc
        push ix
        push iy
        ld (mn_kx),hl
        ld (mn_ky),de
        ld (mn_spd),a
        ld (mn_tx2),bc
        ld (mn_ty2),ix
mn_shot_aimed_go:
        call mn_as_spawn
        pop iy
        pop ix
        pop bc
        pop de
        pop hl
        ret

; a Bresenham line from (mn_kx, mn_ky) through (mn_tx2, mn_ty2), speed steps a pass; the first steps now
mn_as_spawn:
        ld ix,mn_as
        ld b,MN_NAS
        ld de,15
.f:     ld a,(ix + 0)
        inc a
        jr z,.got
        add ix,de
        djnz .f
        ret
.got:   ld hl,(mn_kx)
        ld (ix + 1),l
        ld (ix + 2),h
        ld hl,(mn_ky)
        ld (ix + 3),l
        ld (ix + 4),h
        ld a,(mn_spd)
        ld (ix + 13),a
        ld hl,(mn_tx2)                  ; dx = |tx - x|
        ld de,(mn_kx)
        ld c,1
        or a
        sbc hl,de
        jp p,.dx
        call mn_neg
        ld c,-1
.dx:    ld (mn_dx),hl
        ld (ix + 5),c
        ld hl,(mn_ty2)
        ld de,(mn_ky)
        ld c,1
        or a
        sbc hl,de
        jp p,.dy
        call mn_neg
        ld c,-1
.dy:    ld (mn_dy),hl
        ld (ix + 6),c
        ld de,(mn_dx)
        or a
        sbc hl,de                       ; dy - dx
        jr c,.xm
        jr z,.xm
        ld (ix + 0),1                   ; y major
        ld hl,(mn_dy)
        ld de,(mn_dx)
        jr .set
.xm:    ld (ix + 0),0
        ld hl,(mn_dx)
        ld de,(mn_dy)
.set:   ld (ix + 7),l
        ld (ix + 8),h
        ld (ix + 9),e
        ld (ix + 10),d
        srl h
        rr l
        ld (ix + 11),l
        ld (ix + 12),h
        ; fall through: the first steps

; IX = aimed shot: speed steps along the line
mn_as_step:
        ld b,(ix + 13)
        ld l,(ix + 11)
        ld h,(ix + 12)
.s:     ld e,(ix + 9)
        ld d,(ix + 10)
        ld a,(ix + 0)
        or a
        jr nz,.ym
        or a                            ; x major: err -= minor; < 0: err += major, y step; x step
        sbc hl,de
        jp p,.xn
        ld e,(ix + 7)
        ld d,(ix + 8)
        add hl,de
        ld a,(ix + 6)
        call mn_as_y
.xn:    ld a,(ix + 5)
        call mn_as_x
        djnz .s
        jr .done
.ym:    ld a,(ix + 6)                   ; y major: y step; err -= minor; < 0: err += major, x step
        call mn_as_y
        or a
        sbc hl,de
        jp p,.yn
        ld e,(ix + 7)
        ld d,(ix + 8)
        add hl,de
        ld a,(ix + 5)
        call mn_as_x
.yn:    djnz .s
.done:  ld (ix + 11),l
        ld (ix + 12),h
        ret

mn_as_x:
        push hl
        ld l,(ix + 1)
        ld h,(ix + 2)
        call mn_adds
        ld (ix + 1),l
        ld (ix + 2),h
        pop hl
        ret
mn_as_y:
        push hl
        ld l,(ix + 3)
        ld h,(ix + 4)
        call mn_adds
        ld (ix + 3),l
        ld (ix + 4),h
        pop hl
        ret

; HL = -HL
mn_neg:
        ex de,hl
        ld hl,0
        or a
        sbc hl,de
        ret

; straight shots: x += vx; off the view's side: gone; a solid cell (x, y+2) (or the next column when
; x & 31 > 24): two impact frames; the hero's box around (x+10, y+4): 2 energy, a spark, gone
mn_sshots:
        ld ix,mn_ss
        ld b,MN_NSS
.e:     push bc
        ld a,(ix + 0)
        inc a
        call nz,.one
        ld de,6
        add ix,de
        pop bc
        djnz .e
        ret
.one:   dec a
        jr z,.fly
        inc a                           ; impact: 70 71 (left) / 73 74 (right)
        ld (ix + 0),a
        cp 3
        jr z,.free
        cp 6
        jr z,.free
.dimp:  add a,69
        jr .draw
.free:  ld (ix + 0),$ff
        ret
.fly:   ld a,(ix + 5)
        or a
        jr nz,.mv
        inc a                           ; vx 0: the impact path
        ld (ix + 0),a
        jr .dimp
.mv:    ld l,(ix + 1)
        ld h,(ix + 2)
        call mn_adds
        ld (ix + 1),l
        ld (ix + 2),h
        call mn_scrx
        ld a,(ix + 5)
        or a
        jp m,.left
        ld de,-320
        add hl,de
        bit 7,h
        jr z,.free
        call .wall
        ret c
        call .hero
        ld a,72
        jr .draw
.left:  ld de,15
        add hl,de
        bit 7,h
        jr nz,.free
        call .wall
        ret c
        call .hero
        ld a,69
.draw:  ld c,a
        ld b,0
        jp mn_draw_s
.wall:  ld l,(ix + 3)
        ld h,(ix + 4)
        inc hl
        inc hl
        ex de,hl
        ld l,(ix + 1)
        ld h,(ix + 2)
        call mn_cell_off
        ld de,0
        call mn_cell_rd
        dec a
        jr z,.imp
        ld a,(ix + 1)
        and 31
        cp 25
        ccf
        ret nc
        ld de,1
        call mn_cell_rd
        dec a
        scf
        ccf
        ret nz
.imp:   ld a,(ix + 5)
        or a
        ld a,4
        jp p,.ir
        ld a,1
.ir:    ld (ix + 0),a
        ld (ix + 5),0
        add a,69
        ld c,a
        ld b,0
        call mn_draw_s
        scf
        ret
.hero:  ld l,(ix + 1)
        ld h,(ix + 2)
        ld a,10
        call mn_addhl
        ld e,(ix + 3)
        ld d,(ix + 4)
        ld a,4
        call mn_adde
        call mn_hero_pt
        ret nc
        ld (ix + 0),$ff
        ld l,(ix + 1)
        ld h,(ix + 2)
        ld e,(ix + 3)
        ld d,(ix + 4)
        ld bc,0
        jp mon_spark

; aimed shots: speed steps a pass; a solid cell at (x+3, y+3): gone with a spark; off the view: gone; the
; hero's box around (x+6, y+4): 2 energy, a spark, gone; frames 75 / 76 on alternate passes
mn_ashots:
        ld ix,mn_as
        ld b,MN_NAS
.e:     push bc
        ld a,(ix + 0)
        inc a
        call nz,.one
        ld de,15
        add ix,de
        pop bc
        djnz .e
        ret
.one:   call mn_as_step
        ld l,(ix + 3)
        ld h,(ix + 4)
        ld a,3
        call mn_addhl
        ex de,hl
        ld l,(ix + 1)
        ld h,(ix + 2)
        ld a,3
        call mn_addhl
        call mn_cell_off
        ld de,0
        call mn_cell_rd
        dec a
        jr nz,.nw
        ld (ix + 0),$ff
        ld l,(ix + 1)
        ld h,(ix + 2)
        ld de,-3
        add hl,de
        push hl
        ld l,(ix + 3)
        ld h,(ix + 4)
        add hl,de
        ex de,hl
        pop hl
        ld bc,0
        jp mon_spark
.nw:    ld l,(ix + 1)
        ld h,(ix + 2)
        call mn_scrx
        ld de,0
        ld bc,315
        call mn_rng
        jr c,.free
        ld l,(ix + 3)
        ld h,(ix + 4)
        call mn_scry
        ld de,0
        ld bc,187
        call mn_rng
        jr c,.free
        ld l,(ix + 1)
        ld h,(ix + 2)
        ld a,6
        call mn_addhl
        ld e,(ix + 3)
        ld d,(ix + 4)
        ld a,4
        call mn_adde
        call mn_hero_pt
        jr nc,.d
        ld (ix + 0),$ff
        ld l,(ix + 1)
        ld h,(ix + 2)
        dec hl
        dec hl
        ld e,(ix + 3)
        ld d,(ix + 4)
        dec de
        dec de
        ld bc,0
        call mon_spark
.d:     ld a,(mn_half)
        and 1
        add a,75
        ld c,a
        ld b,0
        jp mn_draw_s
.free:  ld (ix + 0),$ff
        ret

; HL = px, DE = py: if the point is in the hero's box [x, x+32] x [y (+24 crouching), y+48] and he is not
; invulnerable: 2 energy, carry
mn_hero_pt:
        ld (mn_px),hl
        ex de,hl
        ld de,(h_y)
        push hl
        ld hl,48
        add hl,de
        ld b,h
        ld c,l
        ld a,(h_st + 1)
        or a
        jr nz,.t
        ld a,(h_st)
        sub 18
        cp 2
        jr nc,.t
        ld hl,24
        add hl,de
        ex de,hl
.t:     pop hl
        call mn_rng
        jr c,.no
        ld de,(h_x)
        ld hl,32
        add hl,de
        ld b,h
        ld c,l
        ld hl,(mn_px)
        call mn_rng
        jr c,.no
        ld a,(g_invuln)
        or a
        jr nz,.no
        ld a,2
        call hurt_hero
        scf
        ret
.no:    or a
        ret

; ==== hits: weapons and hero contact ==============================================================================

; HL = x, DE = y, B = w, C = h, IX = hp: the shared hit test for other modules; IX = new hp, carry if killed
mon_hit:
        nextreg $57,MN_DPAGE
        push iy
        push bc
        push de
        push hl
        ld (mn_hp),ix
        call mn_hit_test
        ld ix,(mn_hp)
        pop hl
        pop de
        pop bc
        pop iy
        ret

; HL = x, DE = y, B = w, C = h, (mn_hp) = hp: hero contact, then the hero's shots; (mn_hp) = the new hp,
; carry if killed (then -1, with the explosion sound, fx 4, priority 15)
mn_hit_test:
        call mn_contact_at
        ld hl,(mn_hp)
        bit 7,h
        jr nz,.dead
        ld hl,(mn_htx)
        ld de,(mn_hty)
        ld a,(mn_htw)
        ld b,a
        ld a,(mn_hth)
        ld c,a
    IF MN_OWNHITS
        call mn_wpn_hit                 ; HL = damage
        ld a,h
        or l
        ret z
        ld a,(g_difficulty)             ; harder loops: the monsters take less
        or a
        call nz,mn_armour
        ex de,hl
        ld hl,(mn_hp)
        or a
        sbc hl,de
        jr z,.dead
        jp m,.dead
        ld (mn_hp),hl
        ld a,d
        or e
        ret z
        call mn_hit_spark
        or a
        ret
    ELSE
        push ix                         ; the weapons module's shot map test: damage (difficulty-scaled), spark,
        ld ix,(mn_hp)                   ; death sound, hunter targets and spent shots are all its job
        call x_shot_hit                 ; A = 0 no hit; IX = hp after it (-1 dead)
        nextreg $57,MN_DPAGE            ; (our state page back, whatever it mapped)
        ld (mn_hp),ix
        pop ix
        or a                            ; (NC)
        ret z
        ld a,(mn_hp + 1)
        rla                             ; carry = dead
        ret
    ENDIF
.dead:  ld hl,-1
        ld (mn_hp),hl
        ld a,4
        ld c,15
        ld hl,(mn_htx)                  ; (panned at the box)
        call sfx_at
        scf
        ret

; HL = damage, A = g_difficulty (1-3) -> HL = damage - (damage >> (3 - A)) (3: about a quarter)
mn_armour:
        push de
        push bc
        ld (mn_t16),hl
        ld b,a
        ld a,3
        sub b
        jr nc,.s
        xor a
.s:     or a
        jr z,.ns
        ld b,a
.sh:    srl h
        rr l
        djnz .sh
.ns:    ld de,(mn_t16)
        push hl
        or a
        sbc hl,de
        pop hl
        jr nz,.d
        ld h,d                          ; unchanged: r = d/2 + (d - d/2)/2
        ld l,e
        srl h
        rr l
        push hl
        ex de,hl
        or a
        sbc hl,de
        sra h
        rr l
        pop de
        add hl,de
.d:     ex de,hl
        ld hl,(mn_t16)
        or a
        sbc hl,de
        pop bc
        pop de
        ret

; a hit spark at the box centre +- (rand & 15), - 8
mn_hit_spark:
        ld hl,(mn_hty)
        ld a,(mn_hth)
        call .axis
        push hl
        ld hl,(mn_htx)
        ld a,(mn_htw)
        call .axis
        pop de
        ld bc,0
        jp mon_spark
.axis:  srl a
        push af
        call mn_addhl
        pop af
        and $f0
        jr nz,.m
        ld a,16
.m:     dec a
        ld c,a
        push hl
        call rand16
        ld a,l
        and c
        ld e,a
        ld d,0
        bit 7,h
        pop hl
        jr z,.add
        or a
        sbc hl,de
        jr .e
.add:   add hl,de
.e:     ld de,-8
        add hl,de
        ret

; HL = x, DE = y, B = w, C = h, (mn_hp) = hp: hero contact: the box centre inside the hero's
; [x+10-w/2, x+22+w/2] x [y+8-h/2 (crouching y+28-h/2), y+38+h/2] costs him ((hp+1) >> 5) + 5 and kills the
; monster (hp -1), except in guardian fights
mn_contact_at:
        ld (mn_htx),hl
        ld (mn_hty),de
        ld a,b
        ld (mn_htw),a
        ld a,c
        ld (mn_hth),a
        ld a,(g_dying)
        or a
        ret nz
        ld a,(mn_htw)
        srl a
        ld (mn_t8),a
        ld hl,(h_x)
        ld a,10
        call mn_addhl
        ld a,(mn_t8)
        call mn_subhl
        ex de,hl
        ld hl,(h_x)
        ld a,22
        call mn_addhl
        ld a,(mn_t8)
        call mn_addhl
        ld b,h
        ld c,l
        ld hl,(mn_htx)
        ld a,(mn_t8)
        call mn_addhl
        call mn_rng
        ret c
        ld a,(mn_hth)
        srl a
        ld (mn_t8),a
        ld c,8
        ld a,(h_st + 1)
        or a
        jr nz,.t
        ld a,(h_st)
        sub 18
        cp 2
        jr nc,.t
        ld c,28
.t:     ld a,c
        ld hl,(h_y)
        call mn_addhl
        ld a,(mn_t8)
        call mn_subhl
        ex de,hl
        ld hl,(h_y)
        ld a,38
        call mn_addhl
        ld a,(mn_t8)
        call mn_addhl
        ld b,h
        ld c,l
        ld hl,(mn_hty)
        ld a,(mn_t8)
        call mn_addhl
        call mn_rng
        ret c
        ld hl,(mn_hp)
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
        ld a,l
        add a,5
        call hurt_hero
        ld a,(g_guardian)
        or a
        jr nz,.s
        ld hl,-1
        ld (mn_hp),hl
.s:     ld a,4                          ; fx 4, priority 120
        ld c,120
        jp sfx

; ---- the weapons' hook ------------------------------------------------------------------------------------
; HL = x, DE = y (level), B = w, C = h -> HL = damage, 0 = no hit. The box (screen, rounded to 8, clipped to
; -16..336 x -16..208) against the hero's shot map in page SHOT_PAGE (8x8 screen cells, 48 a row, +100 = screen
; (0, 0)): h/8 rows by w/8 - 1 columns, the first non-zero cell is the hit. The damage of a
; shot id belongs to the weapons module (shot_hit): MN_OWNHITS 0 uses that instead of this
; routine with a call to its shot_hit API when it exists. Placeholder damage: ids 1-27 and $FF 1, $FD 0, the rest
; ($FE orbit / level-exit fill, $FC and below starburst) 10000.
mn_wpn_hit:
        push bc
        push hl
        ex de,hl
        call mn_scry
        ld a,4
        call mn_addhl
        ld a,l
        and $f8
        ld l,a
        ld (mn_csy),hl
        pop hl
        call mn_scrx
        ld a,4
        call mn_addhl
        ld a,l
        and $f8
        ld l,a
        ld (mn_csx),hl
        pop bc
        ld l,b
        ld h,0
        ld (mn_cw),hl
        ld l,c
        ld (mn_ch),hl
        ld hl,(mn_csy)                  ; top: sy <= -16 shrinks h
        ld de,15
        add hl,de
        bit 7,h
        jr z,.ylo
        inc hl
        ld de,(mn_ch)
        add hl,de
        ld (mn_ch),hl
        call .pos
        jp c,.none
        ld hl,-16
        ld (mn_csy),hl
        jr .x
.ylo:   ld hl,(mn_csy)                  ; bottom: sy + h >= 208 shrinks h
        ld de,(mn_ch)
        add hl,de
        ld de,-208
        add hl,de
        bit 7,h
        jr nz,.x
        ex de,hl
        ld hl,(mn_ch)
        or a
        sbc hl,de
        ld (mn_ch),hl
        call .pos
        jr c,.none
.x:     ld hl,(mn_csx)
        ld de,15
        add hl,de
        bit 7,h
        jr z,.xhi
        inc hl
        ld de,(mn_cw)
        add hl,de
        ld (mn_cw),hl
        call .pos
        jr c,.none
        ld hl,-16
        ld (mn_csx),hl
        jr .scan
.xhi:   ld hl,(mn_csx)                  ; sx >= 336: nothing
        ld de,-336
        add hl,de
        bit 7,h
        jr z,.none
.scan:  ld hl,(mn_csy)                  ; $C000 + 100 + sx / 8 + sy * 6
        add hl,hl
        ld d,h
        ld e,l
        add hl,hl
        add hl,de
        ld de,(mn_csx)
        sra d
        rr e
        sra d
        rr e
        sra d
        rr e
        add hl,de
        ld de,$c000 + 100
        add hl,de
        ld a,(mn_ch)
        srl a
        srl a
        srl a
        jr nz,.r
        inc a
.r:     ld b,a
        ld a,(mn_cw)
        srl a
        srl a
        srl a
        dec a
        jr z,.c1
        jp p,.c
.c1:    ld a,1
.c:     ld c,a
        nextreg $56,SHOT_PAGE
.row:   push bc
        push hl
        ld b,c
.col:   ld a,(hl)
        or a
        jr nz,.found
        inc hl
        djnz .col
        pop hl
        ld de,48
        add hl,de
        pop bc
        djnz .row
.none:  ld hl,0
        ret
.found: pop hl
        pop bc
        ld hl,1                         ; (placeholder damage, see above)
        cp 28
        ret c
        cp $ff
        ret z
        dec l
        cp $fd
        ret z
        ld hl,10000
        ret
.pos:   bit 7,h                         ; carry if HL <= 0
        scf
        ret nz
        ld a,h
        or l
        scf
        ret z
        or a
        ret

; ==== debugging: the hero's trigger cells for kinds 1 and 2 (MN_SELFTRIG) ========================================
    IF MN_SELFTRIG
mn_selftrig:
        ld a,(g_dying)
        or a
        ret nz
        ld hl,(h_x)
        ld de,16
        add hl,de
        ld de,(h_y)
        call .col
        ld a,(h_x)
        and 31
        cp 16
        ret c
        ld hl,(h_x)
        ld de,(h_y)
.col:   ld b,3
.r:     push bc
        call coll_at                    ; (maps MMU7)
        nextreg $57,MN_DPAGE
        cp 3
        call nc,.fire
        ex de,hl
        ld bc,16
        add hl,bc
        ex de,hl
        pop bc
        djnz .r
        ret
.fire:  push hl
        push de
        sub 3
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        ld de,$c000 + 804
        add hl,de
        nextreg $56,LT_ALF
        ld a,(hl)                       ; kind (big-endian word): only 1 and 2 here
        inc hl
        or a
        jr nz,.x
        ld a,(hl)
        cp 1
        jr z,.k
        cp 2
        jr nz,.x
.k:     ld b,a
        inc hl
        inc hl
        ld c,(hl)                       ; param
        dec hl
        dec hl
        ld (hl),$ff                     ; disarmed
        dec hl
        ld (hl),$ff
        push bc
        call mon_on_trigger
        pop bc
        ld a,c
        dec b
        jr nz,.p
        call mon_start_flyer
        jr .x
.p:     call mon_start_patrol
.x:     pop de
        pop hl
        ret
    ENDIF

    IF MN_TEST = 1
; test script: every 32 passes from pass 16 a straight shot from (300, 950) left and an aimed one from (300, 880);
; from pass 140 to 160 the whole shot map holds id 1 (everything on screen is hit once a pass)
mn_test:
        ld hl,(mn_tcount)
        inc hl
        ld (mn_tcount),hl
        ld a,h
        or a
        ret nz
        ld a,l
        cp 140
        jr c,.sh
        cp 162
        ret nc
        cp 161                          ; 161: empty again
        ld c,1
        jr c,.fill
        dec c
.fill:
        nextreg $56,SHOT_PAGE
        ld hl,$c000
        ld de,$c001
        ld a,c
        ld bc,1599
        ld (hl),a
        ldir
        ret
.sh:    sub 16
        ret c
        and 31
        ret nz
        ld hl,300
        ld de,950
        ld a,-5
        call mon_shot_straight
        ld hl,300
        ld de,880
        ld a,4
        jp mon_shot_hero
    ENDIF

; ==== helpers ====================================================================================================

; A = index, HL = table of routines: jump to it
mn_jump:
        add a,a
        add a,l
        ld l,a
        adc a,h
        sub l
        ld h,a
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        jp (hl)
mn_ret: ret

; HL = level x / y -> screen (minus the game camera); DE lost
mn_scrx:
        ld de,(c_x)
        or a
        sbc hl,de
        ret
mn_scry:
        ld de,(c_y)
        or a
        sbc hl,de
        ret

; HL = v, DE = lo, BC = hi (signed, small): NC if lo <= v <= hi, else carry; HL kept, DE lost
mn_rng:
        push hl
        or a
        sbc hl,de
        jp m,.out
        pop hl
        push hl
        ld d,b
        ld e,c
        ex de,hl
        or a
        sbc hl,de
        jp m,.out
        pop hl
        or a
        ret
.out:   pop hl
        scf
        ret

; HL = x, DE = y -> HL = collision cell offset (y >> 4) * 128 + (x >> 5) (signed, unbounded); DE lost
mn_cell_off:
        push bc
        ld a,h
        add a,a
        sbc a,a
        ld b,a
        add hl,hl
        add hl,hl
        add hl,hl
        ld l,h
        ld h,b
        ld a,e
        and $f0
        ld e,a
        ex de,hl
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,de
        pop bc
        ret

; HL = cell offset, DE = delta -> A = that collision byte (wrapped into the page, read through MMU6); HL, DE kept
mn_cell_rd:
        push hl
        add hl,de
        ld a,h
        and $1f
        or $c0
        ld h,a
        nextreg $56,COLL_PAGE
        ld a,(hl)
        pop hl
        ret

; IX = record (x at +0, y at +2) -> HL = its cell offset
mn_rec_cell:
        ld l,(ix + 0)
        ld h,(ix + 1)
        ld e,(ix + 2)
        ld d,(ix + 3)
        jr mn_cell_off

; record x += A (signed) -> A = the new x's low byte
mn_addx:
        ld l,(ix + 0)
        ld h,(ix + 1)
        call mn_adds
        ld (ix + 0),l
        ld (ix + 1),h
        ld a,l
        ret

; HL += A (signed); DE kept
mn_adds:
        push de
        ld e,a
        add a,a
        sbc a,a
        ld d,a
        add hl,de
        pop de
        ret

; HL += A (0-255)
mn_addhl:
        add a,l
        ld l,a
        adc a,h
        sub l
        ld h,a
        ret

; HL -= A (0-255)
mn_subhl:
        push de
        ld e,a
        ld d,0
        or a
        sbc hl,de
        pop de
        ret

; DE += A (0-255)
mn_adde:
        add a,e
        ld e,a
        adc a,d
        sub e
        ld d,a
        ret

; IX = entry (x at +1, y at +3): draw frame BC there
mn_draw_s:
        ld l,(ix + 1)
        ld h,(ix + 2)
        ld e,(ix + 3)
        ld d,(ix + 4)
        jp spr_add

; ==== data =======================================================================================================

mn_pp:      db 0, 1, 2, 1               ; frame steps: demons, turret, spitter, flame drops
mn_turret_f equ mn_pp
mn_spit_f   equ mn_pp
mn_rock_v:  db 4, 4, -4, 4
mn_shard_v: db -1, -6, 0, -7, 1, -6

; per-world type tables. The patrol frame
; base is what each movement routine hard-codes (the table's own frame word is only read by waves A/B); entries the
; table leaves at -1 (world 3 and 4 type 7, world 1 flyer type 3) repeat type 0.
    MACRO MN_WT mv, base, w, h, fi
        db mv
        dw base
        db w, h, fi
    ENDM
    MACRO MN_FT an, base, md, w, h, ff
        db an
        dw base
        db md, w, h, ff
    ENDM

mn_wtypes:
; world 1
        MN_WT MV_PATROL, 460, 32, 32, FI_WALKER
        MN_WT MV_PATROL, 460, 32, 32, FI_WALKER
        MN_WT MV_PATROL, 496, 32, 32, FI_WALKER
        MN_WT MV_PATROL, 496, 32, 32, FI_WALKER
        MN_WT MV_STATIC, 522, 24, 24, FI_WALKER
        MN_WT MV_TURRET, 530, 24, 24, FI_TURRET
        MN_WT MV_TURRET, 530, 24, 24, FI_TURRET
        MN_WT MV_TURRET, 530, 24, 24, FI_TURRET
; world 2
        MN_WT MV_PATROL, 448, 32, 32, FI_WALKER
        MN_WT MV_PATROL, 466, 32, 32, FI_WALKER
        MN_WT MV_DROPPER, 519, 24, 24, FI_ANIM
        MN_WT MV_TURRET, 530, 24, 24, FI_TURRET
        MN_WT MV_PATROL, 484, 32, 32, FI_WALKER
        MN_WT MV_DROPPER, 519, 24, 24, FI_ANIM
        MN_WT MV_DROPPER, 519, 24, 24, FI_ANIM
        MN_WT MV_DROPPER, 519, 24, 24, FI_ANIM
; world 3
        MN_WT MV_PATROL, 448, 32, 32, FI_WALKER
        MN_WT MV_PATROL, 448, 32, 32, FI_WALKER
        MN_WT MV_PATROL, 466, 32, 32, FI_WALKER
        MN_WT MV_SPITTER, 514, 24, 24, FI_ANIM
        MN_WT MV_PATROL, 448, 32, 32, FI_WALKER
        MN_WT MV_PATROL, 448, 32, 32, FI_WALKER
        MN_WT MV_PATROL, 448, 32, 32, FI_WALKER
        MN_WT MV_PATROL, 448, 32, 32, FI_WALKER
; world 4
        MN_WT MV_PATROL, 448, 32, 32, FI_WALKER
        MN_WT MV_HOPPER, 484, 32, 32, FI_WALKER
        MN_WT MV_PATROL, 466, 32, 32, FI_WALKER
        MN_WT MV_TURRET4, 545, 24, 24, FI_TURRET
        MN_WT MV_HOPPER, 484, 32, 32, FI_WALKER
        MN_WT MV_HOPPER, 484, 32, 32, FI_WALKER
        MN_WT MV_HOPPER, 484, 32, 32, FI_WALKER
        MN_WT MV_PATROL, 448, 32, 32, FI_WALKER

mn_ftypes:
; world 1
        MN_FT AN_DEMON, 448, 0, 32, 32, FF_STD
        MN_FT AN_CYC, 514, 6, 32, 32, FF_NONE
        MN_FT AN_DEMON, 454, 0, 32, 32, FF_STD
        MN_FT AN_DEMON, 448, 0, 32, 32, FF_STD
; world 2
        MN_FT AN_W23, 502, 0, 32, 32, FF_STD
        MN_FT AN_W23, 510, 0, 32, 32, FF_STD
        MN_FT AN_W23, 502, 0, 32, 32, FF_STD
        MN_FT AN_W23, 502, 0, 32, 32, FF_STD
; world 3
        MN_FT AN_CYC, 484, 6, 32, 32, FF_STD
        MN_FT AN_W23, 521, 0, 32, 32, FF_STD
        MN_FT AN_CYC, 484, 6, 32, 32, FF_STD
        MN_FT AN_CYC, 484, 6, 32, 32, FF_STD
; world 4 (the third is 32x48)
        MN_FT AN_CYC, 494, 8, 32, 32, FF_STD
        MN_FT AN_CYC, 522, 7, 32, 32, FF_STD
        MN_FT AN_BIG, 502, 0, 32, 48, FF_BIG
        MN_FT AN_BOMBER, 529, 0, 32, 32, FF_BOMBER

; ==== state: data page MN_DPAGE, mapped at MMU7 ($E000) while this module runs ===================================

mn_code_end:
        MMU 7, MN_DPAGE, $e000          ; (assembly-time: the labels below are in the data page)
mn_world:   db 0                        ; 0-3
mn_wtab:    dw 0
mn_ftab:    dw 0
mn_half:    db 0                        ; this pass's h_half / h_alt
mn_alt:    db 0
mn_rec0:    dw 0                        ; the slot's first record
mn_acc:     dw 0
mn_q:       dw 0
mn_inact:   db 0
mn_dying:   db 0
mn_kills:   db 0
mn_frame:   dw 0
mn_oldx:    dw 0
mn_lastx:   dw 0                        ; the last kill (level)
mn_lasty:   dw 0
mn_step:    dw 0
mn_hcell:   dw 0
mn_hp:      dw 0
mn_htx:     dw 0                        ; the box under test
mn_hty:     dw 0
mn_htw:     db 0
mn_hth:     db 0
mn_csx:     dw 0
mn_csy:     dw 0
mn_cw:      dw 0
mn_ch:      dw 0
mn_t8:      db 0
mn_t16:     dw 0
mn_tx:      dw 0
mn_ty:      dw 0
mn_px:      dw 0
mn_kx:      dw 0
mn_ky:      dw 0
mn_kv:      dw 0
mn_svx:     db 0
mn_spd:     db 0
mn_tx2:     dw 0
mn_ty2:     dw 0
mn_dx:      dw 0
mn_dy:      dw 0
mn_tcount:  dw 0

mn_zero:                                ; cleared at level start
mn_fw:      ds MN_NFW * FW_SIZE
mn_pw:      ds MN_NPW * PW_SIZE
mn_fl:      ds MN_NFL * 7
mn_rk:      ds MN_NRK * 8
mn_sh:      ds MN_NSH * 8
mn_sp:      ds MN_NSP * 7
mn_zero_end:
mn_ff:                                  ; set to $FF at level start
mn_ap:      ds MN_NAP * 5
mn_ss:      ds MN_NSS * 6
mn_as:      ds MN_NAS * 15
mn_ff_end:
mn_fr:      ds MN_NFW * MN_NFR * FR_SIZE
mn_pr:      ds MN_NPW * MN_NPR * PR_SIZE
        ASSERT $ <= $10000
        ORG mn_code_end
