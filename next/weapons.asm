; The hero's weapons: firing, projectiles, the shot map, the orbit shield, starbursts, spark effects.
; Code page PG_WEAPONS at $6000.
;
; Entry points (fixed code calls them through far.asm's x_<name> stubs; registers pass both ways):
;   wpn_init       level start: the held weapons re-read from this world's table (power kept); everything in flight
;                  cleared. cheat_weapons <> 0: a test set (w_cheat: 1 = knife power 3 + hunter + fireball)
;   wpn_pass       each pass after the items: shot map cleared, every bank's projectiles
;                  moved, painted into the shot map and drawn, then the starburst shards
;   wpn_post       after the hero: the orbit shield
;   wpn_effects    after the monsters: the spark effects (wall hits, lost hunters, monster hits)
;   wpn_try        for the hero: carry set if at least one bank armed a volley. Sets the fire latch
;   wpn_spawn_r    the hero's fire states spawn the armed volleys facing right / left
;   wpn_spawn_l
;   weapon_pickup  A = weapon number: the hero takes it (power +1 if held, else into a bank), message.
;                  The pickup sound (6,6) is the caller's
;   wpn_power_up   A = 1 (item type 2) or 2 (type 3): every held weapon's power + A, sound (50,10)
;   wpn_spread     A = 0 normal / 1 narrow / 2 wide, or the item type 51 / 52 / 53
;   wpn_starburst  HL = x, DE = y (world): a starburst (item 36 passes the hero's x + 8, y + 32)
;   wpn_shield     the orbit shield + sound (39,2): item 38, and level start / respawn
;   wpn_clear      new game / continue: all banks empty, normal spread
;   wpn_spark      HL = x, DE = y (world), B = dx, C = dy (signed): a spark effect
;   shot_hit       a monster's box against the shot map (the hero-contact test is not in it):
;                  in  HL = x, DE = y (world top-left), B = width, C = height, IX = hp (signed)
;                  out A = 0: no hit (IX unchanged). A <> 0: the shot map byte that hit; IX = hp after the hit, or -1
;                      when it died (sound (4,15) played); HL = the damage taken (difficulty applied)
;                  Also: IX < 0 on entry plays (4,15) and returns A = 0; a surviving monster that took
;                  damage gets a spark near its centre; a hit removes a bank shot whose weapon dies on hits (+73);
;                  a starburst shard ($FC) hit starts a new starburst there; while a hunter is held the box is listed
;                  as a hunter target. At most one hit a call (the first non-zero cell, row by row). MMU6 is restored.
;
; THE SHOT MAP: page SHOT_PAGE (12). Bytes 0-1599 are the hit grid: one byte per 8x8 cell, 48 cells
; a row, cell of a point at index 100 + (sx >> 3) + 48 * (sy >> 3) (arithmetic shifts), where (sx, sy) = world -
; (shot_cx, shot_cy), the game camera of the pass (c_x, c_y when wpn_pass started; a copy is at page offset $1F00 /
; $1F02, words). So the grid starts 32 px left of and 16 px above the 320x192 view. Values: 0 nothing; 1-27 a bank
; projectile (bank (v-1)/9, record (v-1) mod 9; damage = that weapon's power); $FE shield / level-exit fill (10000,
; 0 in a guardian fight); $FD nothing; $FC starburst shard (10000 and a new starburst; 50 in a guardian fight); $FF
; the familiar (familiar.asm: damage fam_dmg, and it loses the monster's hp). Cleared to 0 (to shot_fill when it is
; non-zero: $FE while the level-exit walk runs) at the start of every wpn_pass, then painted; read it during the same
; pass.
; Also in the page: starburst shards at $0700, hunter targets at $0900.

GRID        equ $c000                   ; SHOT_PAGE at MMU6 while the weapons run
GRID_CLR    equ 1664                    ; cleared each pass (marks reach index 1650)
SHARDS      equ $c700                   ; 80 x 6: x, y (words; x < 0 = free), dx, dy (bytes)
TARGETS     equ $c900                   ; 32 x 6: x, y, hp (words, world)
NTARG       equ 32
SHOT_CAM    equ $df00                   ; shot_cx, shot_cy for readers of the page
WTAB        equ $c000                   ; weapons.00N (LT_WPN) at MMU6 while a bank is set up

; bank info (16 bytes a bank, from the weapon table entry)
BI_DRAW     equ 0                       ; +2 draw mode
BI_ANIM     equ 1                       ; +4 animation counter
BI_BASE     equ 2                       ; +6 base power
BI_MAXV     equ 3                       ; +10 volleys alive at once
BI_FRAME    equ 4                       ; +12 first frame (word)
BI_DIR      equ 6                       ; +14 direction of the last volley (+1 / -1)
BI_SPL      equ 7                       ; +16 spawn routine facing left
BI_SPR      equ 8                       ; +20 spawn routine facing right
BI_UPD      equ 9                       ; +24 update routine
BI_LAST     equ 10                      ; +28 last animation frame
BI_FRL      equ 11                      ; +30 left-facing frame base (word)
BI_WALL     equ 13                      ; +72 dies on walls
BI_HIT      equ 14                      ; +73 dies on hits
BI_CLASS    equ 15                      ; +0 class

; ---- level start ---------------------------------------------------------------------------------------------

wpn_init:
        push ix
        push iy
        call w_mmu6_save
        ld a,(g_level)                  ; expected firepower of the world
        dec a
        and 3
        ld hl,w_fp_world
        add hl,a
        ld a,(hl)
        ld (w_fp_exp),a
        nextreg $56,SHOT_PAGE
        ld hl,GRID                      ; the whole page: grid, shards, targets
        ld de,GRID + 1
        ld bc,$1fff
        ld (hl),0
        ldir
        ld hl,SHARDS                    ; shards free
        ld b,80
.sh:    inc hl
        ld (hl),$80
        ld a,6
        dec hl
        add hl,a
        djnz .sh
        xor a
        ld (w_tg_n),a
        ld (w_sb_on),a
        call w_clear_moving
        ld a,(cheat_weapons)
        or a
        jr nz,.cheat
        ld b,0                          ; held weapons: this world's entries (frames, base); power kept
.re:    push bc
        ld hl,g_weapon
        ld a,b
        add hl,a
        ld a,(hl)
        cp $ff
        jr z,.ren
        ld hl,g_power
        push af
        ld a,b
        add hl,a
        pop af
        ld c,(hl)                       ; the power held
        push bc
        call w_set_bank                 ; resets the power to the base...
        pop bc
        ld hl,g_power
        ld a,b
        add hl,a
        ld a,c                          ; ...so put it back, at least the base (world 3 raises some bases)
        cp (hl)
        jr c,.ren
        ld (hl),a
.ren:   pop bc
        inc b
        ld a,b
        cp 3
        jr c,.re
        jr .done
.cheat:
        IFDEF WPN_FAKE_MON              ; (test builds: DEFINE WPN_FAKE_MON at the top)
        cp 7                            ; test build: the pickup paths
        jr nz,.c6
        call wpn_clear
        ld a,0
        call weapon_pickup
        ld a,0
        call weapon_pickup              ; knife power 2
        ld a,2
        call weapon_pickup              ; fireball -> bank 2
        ld a,8
        call weapon_pickup              ; hunter -> bank 1
        ld a,1
        call weapon_pickup              ; time bomb -> replaces the lower power (hunter 5 vs fireball 5: bank 2)
        ld a,2
        call wpn_power_up
        ld a,53
        call wpn_spread                 ; wide
        call w_mmu6_save
        jr .done
.c6:
        ENDIF
        call w_cheat
.done:  call w_firepower
        call w_hunt_flag
        call w_mmu6_restore
        pop iy
        pop ix
        ret

; cheat_weapons = n: test set n (1 = the options' "ALL"); bank 0 at power base + 2 (3 shots), the others at base
w_cheat:
        dec a
.mod:   cp 6
        jr c,.ok
        sub 6
        jr .mod
.ok:    ld e,a
        ld d,3
        mul d,e
        ld hl,w_cheat_sets
        add hl,de
        ld b,0
.b:     push bc
        push hl
        ld a,(hl)
        call w_set_bank                 ; A = weapon, B = bank
        pop hl
        pop bc
        inc hl
        inc b
        ld a,b
        cp 3
        jr c,.b
        ld hl,g_power
        ld a,(hl)
        add a,2
        ld (hl),a
        ld a,(cheat_weapons)
        cp 6
        ret c
        call w_shield_start             ; set 6: the shield and a starburst at the hero too
        ld hl,(h_x)
        ld de,8
        add hl,de
        push hl
        ld hl,(h_y)
        ld de,32
        add hl,de
        ex de,hl
        pop hl
        nextreg $56,SHOT_PAGE
        jp w_starburst

w_cheat_sets:
        db 0, 8, 2                      ; knife, hunter, fireball
        db 7, 1, 9                      ; axe, time bomb, magic axe
        db 6, 4, 2                      ; spear, lightning, fireball
        db 5, 8, 1                      ; throwing star, hunter, time bomb
        db 10, 9, 4                     ; mace, magic axe, lightning
        db 0, 8, 2                      ; knife, hunter, fireball (+ shield, starburst)

w_fp_world: db 0, 14, 22, 34

; records, bomb, shrapnel, blasts, effects, armed groups: nothing in flight
w_clear_moving:
        ld hl,w_recs
        ld de,w_recs + 1
        ld bc,3 * 72 - 1
        ld (hl),0
        ldir
        ld hl,w_fx
        ld de,w_fx + 1
        ld bc,20 * 8 - 1
        ld (hl),0
        ldir
        ld hl,w_shr
        ld b,10
.s:     ld a,6
        add hl,a
        ld (hl),$ff
        inc hl
        djnz .s
        ld hl,w_arm
        ld (hl),$ff
        inc hl
        ld (hl),$ff
        inc hl
        ld (hl),$ff
        ret

; new game / continue: every bank empty, normal spread
wpn_clear:
        ld hl,g_weapon
        ld (hl),$ff
        inc hl
        ld (hl),$ff
        inc hl
        ld (hl),$ff
        ld hl,w_recs
        ld de,w_recs + 1
        ld bc,3 * 72 - 1
        ld (hl),0
        ldir
        ld a,$ff
        ld (w_hunt),a
        xor a
        jp wpn_spread

; ---- taking weapons ------------------------------------------------------------------------------------------

; A = weapon
weapon_pickup:
        push ix
        push iy
        ld c,a
        call w_mmu6_save
        ld hl,g_weapon
        ld b,0
.held:  ld a,(hl)
        cp c
        jr z,.more
        inc hl
        inc b
        ld a,b
        cp 3
        jr c,.held
        ld a,c                          ; a new one: its bank, the weapon replaces what was there
        call w_sel_bank
        ld a,c
        push bc
        call w_set_bank
        pop bc
        push bc
        call w_hunt_flag
        call x_fam_bankset              ; the familiar's bank
        pop bc
        jr .msg
.more:  ld hl,g_power                   ; held: power + 1 (a byte here, kept at 255)
        ld a,b
        add hl,a
        inc (hl)
        jr nz,.msg
        dec (hl)
.msg:   ld a,c
        call w_message
        call w_firepower
        call w_mmu6_restore
        pop iy
        pop ix
        ret

; A = weapon -> B = bank for it: fireball bank 2; class 0 bank 0; else bank 1 if empty, bank 2 if empty, else
; the one with the lower power (bank 2 on a tie)
w_sel_bank:
        ld b,2
        cp 2
        ret z
        push af
        call w_entry
        ld a,(ix + 1)                   ; class (low byte of the word)
        pop de
        ld b,0
        or a
        ret z
        ld b,1
        ld a,(g_weapon + 1)
        cp $ff
        ret z
        ld b,2
        ld a,(g_weapon + 2)
        cp $ff
        ret z
        ld a,(g_power + 1)
        ld hl,g_power + 2
        cp (hl)
        ret nc
        ld b,1
        ret

; A = weapon -> IX = its table entry (LT_WPN mapped at MMU6)
w_entry:
        nextreg $56,LT_WPN
        ld e,a
        ld d,80
        mul d,e
        ld ix,WTAB
        add ix,de
        ret

; A = weapon, B = bank: the bank takes the weapon, its info from the table, power = base,
; animation 0, the bank's records cleared. MMU6 left on LT_WPN.
w_set_bank:
        ld c,a
        ld hl,g_weapon
        ld a,b
        add hl,a
        ld (hl),c
        ld a,b
        call w_bank_sel                 ; IX = the bank's records, IY = its info
        push ix
        pop hl
        ld d,h
        ld e,l
        inc de
        push bc
        ld bc,71
        ld (hl),0
        ldir
        pop bc
        push ix
        ld a,c
        call w_entry                    ; IX = the table entry
        ld a,(ix + 3)
        cp 3                            ; draw mode 3 becomes 0
        jr nz,.d
        xor a
.d:     ld (iy + BI_DRAW),a
        ld (iy + BI_ANIM),0
        ld a,(ix + 7)
        ld (iy + BI_BASE),a
        ld hl,g_power
        ld e,a
        ld a,b
        add hl,a
        ld (hl),e
        ld a,(ix + 11)
        ld (iy + BI_MAXV),a
        ld a,(ix + 13)
        ld (iy + BI_FRAME),a
        ld a,(ix + 12)
        ld (iy + BI_FRAME + 1),a
        ld a,(ix + 15)
        ld (iy + BI_DIR),a
        ld a,(ix + 19)
        ld (iy + BI_SPL),a
        ld a,(ix + 23)
        ld (iy + BI_SPR),a
        ld a,(ix + 27)
        ld (iy + BI_UPD),a
        ld a,(ix + 29)
        ld (iy + BI_LAST),a
        ld a,(ix + 31)
        ld (iy + BI_FRL),a
        ld a,(ix + 30)
        ld (iy + BI_FRL + 1),a
        ld a,(ix + 72)
        ld (iy + BI_WALL),a
        ld a,(ix + 73)
        ld (iy + BI_HIT),a
        ld a,(ix + 1)
        ld (iy + BI_CLASS),a
        pop ix
        ret

; w_hunt = 0 while a bank holds the hunter (monsters register as targets), else $FF
w_hunt_flag:
        ld hl,g_weapon
        ld b,3
        xor a
.h:     ld c,(hl)
        inc hl
        ld a,c
        cp 8
        jr z,.on
        djnz .h
        ld a,$ff
        ld (w_hunt),a
        ret
.on:    xor a
        ld (w_hunt),a
        ret

; w_fp_cur = sum over the banks of base * min(n, 3) + max(0, n - 3), n = power - base + 1
w_firepower:
        ld hl,0
        ld b,0
.b:     push bc
        ld de,g_weapon
        ld a,b
        add de,a
        ld a,(de)
        cp $ff
        jr z,.n
        push hl
        ld a,b
        call w_bank_sel
        pop hl
        ld de,g_power
        ld a,b
        add de,a
        ld a,(de)
        ld e,(iy + BI_BASE)
        ld d,0
        add hl,de                       ; base
        sub e                           ; k = power - base
        jr z,.n
        add hl,de
        dec a
        jr z,.n
        add hl,de
        dec a
        ld e,a
        ld d,0
        bit 7,a
        jr z,.p
        dec d
.p:     add hl,de
.n:     pop bc
        inc b
        ld a,b
        cp 3
        jr c,.b
        ld (w_fp_cur),hl
        ret

; A = 1 or 2: power-up items, sound (50,10) = AM 56. Empty banks skipped.
wpn_power_up:
        push ix
        push iy
        ld c,a
.n:     ld hl,g_weapon
        ld de,g_power
        ld b,3
.b:     ld a,(hl)
        cp $ff
        jr z,.s
        ld a,(de)
        inc a
        jr z,.s
        ld (de),a
.s:     inc hl
        inc de
        djnz .b
        dec c
        jr nz,.n
        call w_firepower
        ld a,50                         ; (50,10)
        ld c,10
        call w_sfx
        pop iy
        pop ix
        ret

; A = 0 normal / 1 narrow / 2 wide (51 / 52 / 53 also accepted): the velocity table
wpn_spread:
        cp 51
        jr c,.m
        sub 51
.m:     cp 3
        ret nc
        ld e,a
        ld d,12
        mul d,e
        ld hl,w_spreads
        add hl,de
        ld de,w_vel
        ld bc,12
        ldir
        ret

w_spreads:
        db 12, -3, 12, 0, 12, 3, -12, -3, -12, 0, -12, 3
        db 12, -1, 12, 0, 12, 1, -12, -1, -12, 0, -12, 1
        db 10, -10, 10, 0, 10, 10, -10, -10, -10, 0, -10, 10

; A = weapon (entry at IX, LT_WPN mapped): the pickup message: 17 name 17 [description 17] Power n 17
; Value nnnnn 17, priority 30
w_message:
        call w_entry
        ld de,msg_buf
        ld a,17
        ld (de),a
        inc de
        call w_space
        push ix
        pop hl
        ld bc,32
        add hl,bc
        ld b,16
        call w_copy
        call w_sep
        push ix
        pop hl
        ld bc,48
        add hl,bc
        ld a,(hl)
        or a
        jr z,.nodesc
        ld b,24
        call w_copy
        call w_sep
.nodesc:
        ld hl,w_s_power
        ld b,8
        call w_copy
        call w_space
        ld l,(ix + 7)                   ; the base power (as the game shows it)
        ld h,(ix + 6)
        call w_div10
        push af                         ; units
        call w_div10
        push af                         ; tens
        call w_div10                    ; hundreds
        or a
        jr z,.nh
        add a,'0'
        ld (de),a
        inc de
        pop af
        jr .t
.nh:    pop af
        or a
        jr z,.u
.t:     add a,'0'
        ld (de),a
        inc de
.u:     pop af
        add a,'0'
        ld (de),a
        inc de
        call w_sep
        ld hl,w_s_value
        ld b,8
        call w_copy
        call w_space
        ld l,(ix + 75)                  ; price, five digits
        ld h,(ix + 74)
        ld b,5
.d:     call w_div10
        push af
        djnz .d
        ld b,5
.o:     pop af
        add a,'0'
        ld (de),a
        inc de
        djnz .o
        call w_space
        ld a,17
        ld (de),a
        inc de
        xor a
        ld (de),a
        ld hl,msg_buf
        ld a,30
        jp msg_post

w_sep:  call w_space
        ld a,17
        ld (de),a
        inc de
w_space:
        ld a,' '
        ld (de),a
        inc de
        ret

; HL -> text, up to B characters or a 0, to DE
w_copy: ld a,(hl)
        or a
        ret z
        ld (de),a
        inc de
        inc hl
        djnz w_copy
        ret

; HL = HL / 10, A = remainder (DE kept)
w_div10:
        push bc
        ld b,16
        xor a
.l:     add hl,hl
        rla
        cp 10
        jr c,.n
        sub 10
        inc l
.n:     djnz .l
        pop bc
        ret

w_s_power:  db "Power", 0
w_s_value:  db "Value", 0

; ---- firing --------------------------------------------------------------------------------------------------

; carry set if a volley was armed. Needs a fresh press: the latch is set by every call that finds
; it clear (even when nothing could fire) and cleared by game_pass while fire is up.
wpn_try:
        push ix
        push iy
        call w_try
        pop iy
        pop ix
        ret

w_try:  ld a,(g_firelatch)
        or a
        ret nz
        inc a
        ld (g_firelatch),a
        xor a
        ld (w_single),a
        ld (w_tryok),a
        ld b,0
.bank:  push bc
        ld hl,w_arm
        ld a,b
        add hl,a
        ld (hl),$ff
        ld hl,g_weapon
        add hl,a
        ld a,(hl)
        cp $ff
        jr z,.next
        ld a,b
        call w_bank_sel
        ld c,(iy + BI_MAXV)
        ld a,b
        or a
        jr z,.go
        bit 7,c                         ; banks 1 / 2 skip a negative v
        jr nz,.next
.go:    ld d,c                          ; groups to try
        ld e,0
.grp:   call w_grp_free
        jr z,.free
        dec d
        jr z,.next
        inc e
        ld a,e
        cp 3
        jr c,.grp
        jr .next
.free:  ld a,b
        or a
        jr z,.arm
        ld a,c
        cp 1
        jr nz,.arm
        ld a,(w_single)                    ; bank 0 fired a single-volley weapon: no single-volley special now
        or a
        jr nz,.next
.arm:   ld hl,w_arm
        ld a,b
        add hl,a
        ld (hl),e
        ld a,e                          ; first id = 1 + 9 * bank + 3 * group
        add a,a
        add a,e
        ld d,a
        ld a,b
        add a,a
        add a,a
        add a,a
        add a,b
        add a,d
        inc a
        ld hl,w_armid
        push af
        ld a,b
        add hl,a
        pop af
        ld (hl),a
        ld a,1
        ld (w_tryok),a
        ld a,b
        or a
        jr nz,.next
        ld a,c
        cp 1
        jr nz,.next
        ld (w_single),a
.next:  pop bc
        inc b
        ld a,b
        cp 3
        jr c,.bank
        ld a,(w_tryok)
        rra
        ret

; IX = bank records, E = group: Z if its 3 records are free
w_grp_free:
        push ix
        push de
        ld a,e
        ld e,24
        ld d,a
        mul d,e
        add ix,de
        pop de
        ld a,(ix + 0)
        or (ix + 1)
        or (ix + 8)
        or (ix + 9)
        or (ix + 16)
        or (ix + 17)
        pop ix
        ret

; spawn every armed volley from the hero (x, y + 24) facing right / left
wpn_spawn_r:
        ld a,1
        jr w_spawn
wpn_spawn_l:
        xor a
w_spawn:
        push ix
        push iy
        push af
        push bc
        push de
        push hl
        ld (w_sp_right),a
        ld b,0
.bank:  push bc
        ld hl,w_arm
        ld a,b
        add hl,a
        ld a,(hl)
        cp $ff
        jr z,.next
        ld (w_sp_grp),a
        ld hl,g_weapon
        ld a,b
        add hl,a
        ld a,(hl)
        cp $ff
        jr z,.next
        ld a,b
        call w_bank_sel
        ld a,(w_sp_grp)
        ld e,a
        ld d,24
        mul d,e
        add ix,de                       ; the group's first record
        ld hl,w_armid
        ld a,b
        add hl,a
        ld a,(hl)
        ld (w_sp_id),a
        xor a
        ld (w_sp_neg),a
        ld a,2                          ; sound (2,4)
        ld c,4
        call w_sfx
        ld hl,(h_y)
        ld de,24
        add hl,de
        ex de,hl                        ; DE = Py
        ld hl,(h_x)                     ; HL = Px
        pop bc
        push bc
        ld a,(fam_bank)                 ; the familiar fires this bank
        cp b
        call z,w_fam_p
        ld a,(w_sp_right)
        or a
        ld a,(iy + BI_SPL)
        jr z,.l
        ld a,(iy + BI_SPR)
.l:     cp 16
        jr nc,.next
        add a,a
        push hl
        ld hl,w_spawn_tab
        add hl,a
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        ld (w_jp + 1),hl
        pop hl
        call w_jp
.next:  pop bc
        inc b
        ld a,b
        cp 3
        jr c,.bank
        pop hl
        pop de
        pop bc
        pop af
        pop iy
        pop ix
        ret

w_jp:   jp 0                            ; (patched)

; the familiar's volley start: (x + 8, y + 16) facing right, (x, y + 16) left
w_fam_p:
        ld hl,(fam_y)
        ld de,16
        add hl,de
        ex de,hl
        ld hl,(fam_x)
        ld a,(w_sp_right)
        or a
        ret z
        ld bc,8
        add hl,bc
        ret

w_spawn_tab:
        dw w_sp_str_l, w_sp_str_r, w_sp_fb_l, w_sp_fb_r, w_sp_none, w_sp_none, w_sp_spear_l, w_sp_spear_r
        dw w_sp_bomb_l, w_sp_bomb_r, w_sp_hunt_l, w_sp_hunt_r, w_sp_12, w_sp_13, w_sp_axe_l, w_sp_axe_r

w_sp_none:                              ; flame
        ret

; spawn routines: HL = Px, DE = Py, IX = first record of the group, IY = bank info, w_sp_id = first id

w_sp_str_r:                             ; (Px + 16, Py - 12), kinds 1, 0, 2
        ld bc,16
        add hl,bc
w_sp_r12:
        ex de,hl
        ld bc,-12
        add hl,bc
        ex de,hl
        jr w_body_r

w_sp_str_l:                             ; (Px, Py - 12), kinds 4, 3, 5
        ex de,hl
        ld bc,-12
        add hl,bc
        ex de,hl
        jr w_body_l

w_sp_spear_r:                           ; sound (31,4) = AM 35; (Px, Py - 4)
        call w_spear_snd
        dec de
        dec de
        dec de
        dec de
        jr w_body_r

w_sp_spear_l:                           ; (Px - 24, Py - 4)
        call w_spear_snd
        ld bc,-24
        add hl,bc
        dec de
        dec de
        dec de
        dec de
        jr w_body_l

w_sp_12:                                ; no weapon uses it: (Px, Py - 8) left
        call w_spear_snd
        ex de,hl
        ld bc,-8
        add hl,bc
        ex de,hl
        jr w_body_l

w_sp_13:                                ; (Px, Py - 8) right
        call w_spear_snd
        ex de,hl
        ld bc,-8
        add hl,bc
        ex de,hl
        jr w_body_r

w_spear_snd:
        push de
        push hl
        ld a,31                         ; spear throw (31,4)
        ld c,4
        call w_sfx
        pop hl
        pop de
        ret

; min(3, power - base + 1) records at (HL, DE): kinds 1, 0, 2 (right, dir +1) / 4, 3, 5 (left, dir -1)
w_body_r:
        ld (iy + BI_DIR),1
        ld bc,w_kinds_r
        jr w_body
w_body_l:
        ld (iy + BI_DIR),-1
        ld bc,w_kinds_l
w_body: ld (w_sp_kp),bc
        call w_count
.r:     push bc
        ld bc,(w_sp_kp)
        ld a,(bc)
        inc bc
        ld (w_sp_kp),bc
        ld c,a
        ld b,0
        call w_put
        pop bc
        djnz .r
        ret

w_kinds_r:  db 1, 0, 2
w_kinds_l:  db 4, 3, 5

; -> B = records a volley writes: n = power - base + 1, 1..3 (3 when n is 0 or less)
w_count:
        push hl
        ld hl,g_power
        ld a,(w_bank)
        add hl,a
        ld a,(hl)
        pop hl
        sub (iy + BI_BASE)
        inc a
        ld b,3
        bit 7,a
        ret nz
        or a
        ret z
        cp 3
        ret nc
        ld b,a
        ret

; record at IX = (w_sp_id, or -w_sp_id when w_sp_neg, HL, DE, BC); IX += 8, w_sp_id + 1
w_put:  ld a,(w_sp_neg)
        or a
        ld a,(w_sp_id)
        ld (ix + 0),a
        ld (ix + 1),0
        jr z,.p
        neg
        ld (ix + 0),a
        ld (ix + 1),$ff
.p:     ld (ix + 2),l
        ld (ix + 3),h
        ld (ix + 4),e
        ld (ix + 5),d
        ld (ix + 6),c
        ld (ix + 7),b
        push de
        ld de,8
        add ix,de
        pop de
        ld a,(w_sp_id)
        inc a
        ld (w_sp_id),a
        ret

w_sp_fb_r:                              ; (Px, Py - 6), arcs -6
        call w_fb_arcs
        ex de,hl
        ld bc,-6
        add hl,bc
        ex de,hl
        jp w_body_r

w_sp_fb_l:                              ; (Px + 16, Py - 6)
        call w_fb_arcs
        ld bc,16
        add hl,bc
        ex de,hl
        ld bc,-6
        add hl,bc
        ex de,hl
        jp w_body_l

; the group's 3 fireball arc speeds = -6
w_fb_arcs:
        push hl
        ld a,(w_sp_grp)
        ld b,a
        add a,a
        add a,b
        ld hl,w_fb_arc
        add hl,a
        ld (hl),-6
        inc hl
        ld (hl),-6
        inc hl
        ld (hl),-6
        pop hl
        ret

w_sp_bomb_r:                            ; (Px + 16, (Py - 32) & ~3), fuse 47; rolls right
        ld bc,16
        add hl,bc
        ld a,4
        jr w_bomb
w_sp_bomb_l:
        ld a,-4
w_bomb: ld (w_b_dx),a
        xor a
        ld (w_b_fall),a
        dec a
        ld (w_b_bnc),a
        ex de,hl
        ld bc,-32
        add hl,bc
        ld a,l
        and $fc
        ld l,a
        ex de,hl
        ld bc,47
        jp w_put

w_sp_hunt_r:                            ; (Px, Py - 12), ids negative while launching; dx 11, dy 0 / 7 / -7
        ld bc,w_hunt_r
        jr w_hunters
w_sp_hunt_l:                            ; (Px + 16, Py - 12), dx -11
        ld bc,16
        add hl,bc
        ld bc,w_hunt_l
w_hunters:
        ld (w_sp_kp),bc
        ld a,1
        ld (w_sp_neg),a
        ex de,hl
        ld bc,-12
        add hl,bc
        ex de,hl
        call w_count
.r:     push bc
        push hl
        ld hl,(w_sp_kp)
        ld c,(hl)
        inc hl
        ld b,(hl)
        inc hl
        ld (w_sp_kp),hl
        pop hl
        call w_put
        pop bc
        djnz .r
        ret

w_hunt_r:   dw $0b00, $0b07, $0bf9
w_hunt_l:   dw $f500, $f507, $f5f9

w_sp_axe_r:                             ; (Px + 16, Py - 16), then (-3, -5), then (+6, +10); dx +4
        ld a,4
        ld bc,w_axe_r
        jr w_axes
w_sp_axe_l:                             ; then (-3, -5), then (-6, +10); dx -4
        ld a,-4
        ld bc,w_axe_l
w_axes: ld (w_ax_dx),a
        ld (w_sp_kp),bc
        ld bc,16
        add hl,bc
        ex de,hl
        ld bc,-16
        add hl,bc
        ex de,hl
        push hl
        ld a,(w_sp_grp)                 ; state slot = (id - 1) mod 9 = 3 * group
        ld b,a
        add a,a
        add a,b
        ld b,a
        add a,a
        add a,b                         ; 3 bytes a slot
        ld hl,w_ax
        add hl,a
        ld (w_ax_p),hl
        pop hl
        call w_count
        ld a,1
        ld (w_ax_k),a
.r:     push bc
        push hl
        ld hl,(w_sp_kp)                 ; (offset dx, offset dy, velocity kind for dy, record kind)
        ld a,(hl)
        inc hl
        ld c,(hl)
        inc hl
        ld b,(hl)                       ; velocity kind
        inc hl
        push af
        ld a,(hl)
        ld (w_ax_k),a
        inc hl
        ld (w_sp_kp),hl
        ld a,b
        call w_vel_ptr
        inc hl
        ld b,(hl)                       ; that kind's dy
        ld hl,(w_ax_p)
        ld a,(w_ax_dx)
        ld (hl),a
        inc hl
        ld (hl),b
        inc hl
        ld (hl),50
        inc hl
        ld (w_ax_p),hl
        pop af
        pop hl
        call add_sa                     ; position offset
        ex de,hl
        ld a,c
        call add_sa
        ex de,hl
        ld a,(w_ax_k)
        ld c,a
        ld b,0
        call w_put
        pop bc
        djnz .r
        ret

w_axe_r:    db 0, 0, 1, 1,  -3, -5, 0, 0,  6, 10, 2, 2
w_axe_l:    db 0, 0, 4, 1,  -3, -5, 3, 0,  -6, 10, 5, 2

; ---- the pass ------------------------------------------------------------------------------------------------

wpn_pass:                               ; (the fire latch's clearing while fire is up, $3130, is game_pass's: this
        push ix                         ; may run a frame before the pass's input is read, game.asm pass_early)
        push iy
        nextreg $56,SHOT_PAGE
        ld hl,(c_x)                     ; the camera this pass's shot map uses
        ld (shot_cx),hl
        ld (SHOT_CAM),hl
        ld hl,(c_y)
        ld (shot_cy),hl
        ld (SHOT_CAM + 2),hl
        ld bc,$6b                       ; clear the hit grid: shot_fill into the grid by DMA, 128 bytes
        ld a,$83                        ; a transfer (about 640 T: the sample interrupt waits no longer), CONTINUE
        out (c),a                       ; between them. WR6: disable
        ld a,$7d                        ; WR0: A -> B, port A's address, the length
        out (c),a
        ld hl,shot_fill
        out (c),l
        out (c),h
        ld a,128
        out (c),a
        xor a
        out (c),a
        ld a,$64                        ; WR1: port A memory, fixed, timing 2
        out (c),a
        ld a,2
        out (c),a
        ld a,$50                        ; WR2: port B memory, incrementing, timing 2
        out (c),a
        ld a,2
        out (c),a
        ld a,$ad                        ; WR4: continuous, port B's address
        out (c),a
        ld hl,GRID
        out (c),l
        out (c),h
        ld a,$82                        ; WR5: stop at the end
        out (c),a
        ld a,$cf                        ; WR6: load
        out (c),a
        ld d,GRID_CLR / 128
        ld e,$87
        ld a,$d3
.clr:   out (c),e                       ; WR6: enable (128 bytes now)
        dec d
        jr z,.clrd
        out (c),a                       ; WR6: continue
        jr .clr
.clrd:  ld hl,GRID + GRID_CLR - 1       ; (the registers as the LDIR left them)
        ld de,GRID + GRID_CLR
        ld bc,0
            ASSERT GRID_CLR % 128 == 0
        ld b,0                          ; every bank's projectiles
.bank:  push bc
        ld hl,g_weapon
        ld a,b
        add hl,a
        ld a,(hl)
        cp $ff
        jr z,.next
        ld a,b
        call w_bank_sel
        ld a,(iy + BI_UPD)
        cp 6
        jr nc,.next
        add a,a
        ld hl,w_upd_tab
        add hl,a
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        ld (w_jp + 1),hl
        call w_jp
.next:  pop bc
        inc b
        ld a,b
        cp 3
        jr c,.bank
        call w_shards                   ; the starburst shards
        call w_find_target              ; the familiar, with the hunter's target
        call x_fam_pass
        xor a                           ; the hunter target list restarts for the monsters
        ld (w_tg_n),a
        pop iy
        pop ix
        ret

w_upd_tab:
        dw w_upd_str, w_upd_fire, w_upd_none, w_upd_bomb, w_upd_hunt, w_upd_axe

w_upd_none:
        ret

; A = bank -> w_bank, IX = its records, IY = its info
w_bank_sel:
        ld (w_bank),a
        push de
        ld e,a
        ld d,72
        mul d,e
        ld ix,w_recs
        add ix,de
        ld e,a
        ld d,16
        mul d,e
        ld iy,w_binfo
        add iy,de
        pop de
        ret

; ---- position helpers ----------------------------------------------------------------------------------------

; HL = x, DE = y (world): w_cx/w_cy, and w_sx/w_sy relative to the shot map's camera. HL, DE kept.
w_set_cur:
        ld (w_cx),hl
        ld (w_cy),de
        push hl
        push de
        ld de,(shot_cx)
        or a
        sbc hl,de
        ld (w_sx),hl
        pop hl
        push hl
        ld de,(shot_cy)
        or a
        sbc hl,de
        ld (w_sy),hl
        pop de
        pop hl
        ret

; carry set if (w_sx, w_sy) is off the view: sx <= -32, sy <= -32, sx >= 320, sy >= 192
w_view32:
        ld de,31
        ld hl,(w_sx)
        add hl,de
        bit 7,h
        scf
        ret nz
        ld hl,(w_sy)
        add hl,de
        bit 7,h
        scf
        ret nz
w_view_hi:
        ld hl,(w_sx)
        ld de,-320
        add hl,de
        bit 7,h
        scf
        ret z
        ld hl,(w_sy)
        ld de,-192
        add hl,de
        bit 7,h
        scf
        ret z
        or a
        ret

; carry set if sx < -8, sy < -8, sx > 319 or sy > 191 (shards, shrapnel)
w_view8:
        ld de,8
        ld hl,(w_sx)
        add hl,de
        bit 7,h
        scf
        ret nz
        ld hl,(w_sy)
        add hl,de
        bit 7,h
        scf
        ret nz
        jr w_view_hi

; carry set unless -16 <= sx <= 320 and -16 <= sy <= 192 (hunters)
w_view16:
        ld de,16
        ld hl,(w_sx)
        add hl,de
        bit 7,h
        scf
        ret nz
        ld hl,(w_sy)
        add hl,de
        bit 7,h
        scf
        ret nz
        ld hl,(w_sx)
        ld de,-321
        add hl,de
        bit 7,h
        scf
        ret z
        ld hl,(w_sy)
        ld de,-193
        add hl,de
        bit 7,h
        scf
        ret z
        or a
        ret

; HL = x, DE = y (world) -> HL = its collision cell at $E000 (COLL_PAGE in MMU7): +1 right, +128 down
w_cell: nextreg $57,COLL_PAGE
        push de
        ld a,e
        and $f0
        ld e,a
        ld a,d
        and 3
        ld d,a
        ex de,hl
        add hl,hl
        add hl,hl
        add hl,hl
        ex de,hl
        add hl,hl
        add hl,hl
        add hl,hl
        ld a,h
        and 127
        ld h,$e0
        ld l,a
        add hl,de
        pop de
        ret

; HL += A (signed)
add_sa: push de
        ld e,a
        rla
        sbc a,a
        ld d,a
        add hl,de
        pop de
        ret

; A = kind -> HL -> its (dx, dy) in the velocity table
w_vel_ptr:
        and 7
        add a,a
        ld hl,w_vel
        add hl,a
        ret

; draw frame BC at (w_cx, w_cy)
w_draw: ld hl,(w_cx)
        ld de,(w_cy)
        jp spr_add

; ---- the shot map ----------------------------------------------------------------------------------------------

; HL = grid index of (w_sx, w_sy): 100 + (sx >> 3) + 48 * (sy >> 3)
w_gidx: ld hl,(w_sy)
        ld a,l
        and $f8
        ld l,a
        ld d,h
        ld e,l
        add hl,hl
        add hl,de
        add hl,hl
        ex de,hl
        ld hl,(w_sx)
        sra h
        rr l
        sra h
        rr l
        sra h
        rr l
        add hl,de
        ld de,100
        add hl,de
        ret

; HL = index: -> HL = GRID + index and NC if 48 <= index < DE, else carry
w_grange:
        bit 7,h
        scf
        ret nz
        push de
        ld de,48
        or a
        sbc hl,de
        pop de
        ret c
        push hl
        ld hl,-48
        add hl,de
        ex de,hl                        ; DE = limit - 48
        pop hl
        or a
        sbc hl,de
        ccf
        ret c
        add hl,de
        ld de,GRID + 48
        add hl,de
        or a
        ret

; A = id: 2 x 2 cells at (w_sx, w_sy), one row lower when sy & 4
w_mark16:
        ld c,a
        call w_gidx
        ld de,1500
        call w_grange
        ret c
        ld a,(w_sy)
        and 4
        jr z,.t
        ld de,48
        add hl,de
.t:     ld (hl),c
        inc hl
        ld (hl),c
        ld de,47
        add hl,de
        ld (hl),c
        inc hl
        ld (hl),c
        ret

; A = id: 3 x 3 cells
w_mark32:
        ld c,a
        call w_gidx
        ld a,(w_sy)
        and 4
        jr z,.t
        ld de,48
        add hl,de
.t:     ld de,1553
        call w_grange
        ret c
        ld b,3
.r:     ld (hl),c
        inc hl
        ld (hl),c
        inc hl
        ld (hl),c
        ld de,46
        add hl,de
        djnz .r
        ret

; IX = record, IY = bank info, (w_cx, w_cy) its position: if the weapon dies on walls and the point (x + 8, y + 8) is
; solid: sound (3,4), a breakable wall hit (map block 21, worlds 3-4, walls.asm), a spark, the
; record freed; else mark 2 x 2 cells with its id.
w_wall_mark:
        ld a,(iy + BI_WALL)
        or a
        jr z,.mark
        ld hl,(w_cy)
        ld de,8
        add hl,de
        ex de,hl
        ld hl,(w_cx)
        ld bc,8
        add hl,bc
        push hl
        push de
        call coll_at
        cp 1
        jr nz,.nw
        ld a,3
        ld c,4
        ld hl,(w_cx)                    ; (panned at the shot; HL popped next)
        call w_sfx_at
        pop de
        pop hl
        ld a,(w_bank)
        call x_wall_shot
        ld hl,(w_cx)
        ld de,(w_cy)
        ld bc,0
        call wpn_spark
        xor a
        ld (ix + 0),a
        ld (ix + 1),a
        ret
.nw:    pop de
        pop hl
.mark:  ld a,(ix + 0)
        jp w_mark16

; ---- straight projectiles: knife, star, spear, axe, mace, lightning -----------------------------------

w_upd_str:
        ld b,9
.rec:   push bc
        ld a,(ix + 0)
        or (ix + 1)
        jp z,.next
        call w_move_kind                ; x, y += vel[kind]
        call w_set_cur
        call w_view32
        jr c,.kill
        call w_frame
        ld a,(iy + BI_DRAW)
        cp 1
        jr z,.d1
        cp 2
        jr z,.d2
        cp 3
        jr z,.d3
        push bc                         ; 0: wall check and mark; drawn even when the wall killed it
        call w_wall_mark
        pop bc
        call w_draw
        jr .next
.d3:    push bc
        call w_wall_mark
        pop bc
        ld a,(ix + 0)
        or (ix + 1)
        call nz,w_draw
        jr .next
.d1:    push bc                         ; 1: 32 wide, 3 x 3 cells, no wall check
        ld a,(ix + 0)
        call w_mark32
        pop bc
        call w_draw
        jr .next
.d2:    call w_spear
        jr .next
.kill:  xor a
        ld (ix + 0),a
        ld (ix + 1),a
.next:  ld de,8
        add ix,de
        pop bc
        djnz .rec
        ld a,(iy + BI_DIR)              ; the weapon's animation runs the way of its last volley
        bit 7,a
        ld a,(iy + BI_ANIM)
        jr nz,.back
        inc a
        cp (iy + BI_LAST)
        jr z,.st
        jr c,.st
        xor a
        jr .st
.back:  dec a
        jp p,.st
        ld a,(iy + BI_LAST)
.st:    ld (iy + BI_ANIM),a
        ret

; record x, y += the velocity of its kind; -> HL = x, DE = y
w_move_kind:
        ld a,(ix + 6)
        call w_vel_ptr
        ld c,(hl)
        inc hl
        ld b,(hl)
        ld l,(ix + 2)
        ld h,(ix + 3)
        ld a,c
        call add_sa
        ld (ix + 2),l
        ld (ix + 3),h
        ld e,(ix + 4)
        ld d,(ix + 5)
        ex de,hl
        ld a,b
        call add_sa
        ld (ix + 4),l
        ld (ix + 5),h
        ex de,hl
        ret

; BC = the weapon's frame + animation (the left-facing base when the last volley went left and there is one)
w_frame:
        ld c,(iy + BI_FRAME)
        ld b,(iy + BI_FRAME + 1)
        bit 7,(iy + BI_DIR)
        jr z,.add
        ld a,(iy + BI_FRL)
        or (iy + BI_FRL + 1)
        jr z,.add
        ld c,(iy + BI_FRL)
        ld b,(iy + BI_FRL + 1)
.add:   ld a,(iy + BI_ANIM)
        add a,c
        ld c,a
        adc a,b
        sub c
        ld b,a
        ret

; the spear (draw mode 2): 3 x 3 cells from 16 px above; right: shaft f at (x, y + 2), head f + 1 at
; (x + 32, y); left: head f at (x, y), shaft f + 1 at (x + 16, y + 2). Through walls and monsters.
w_spear:
        push bc
        ld hl,(w_sy)
        push hl
        ld de,-16
        add hl,de
        ld (w_sy),hl
        ld a,(ix + 0)
        call w_mark32
        pop hl
        ld (w_sy),hl
        pop bc
        bit 7,(iy + BI_DIR)
        jr nz,.left
        push bc
        ld hl,(w_cx)
        ld de,(w_cy)
        inc de
        inc de
        call spr_add
        pop bc
        inc bc
        ld hl,(w_cx)
        ld de,32
        add hl,de
        ld de,(w_cy)
        jp spr_add
.left:  push bc
        call w_draw
        pop bc
        inc bc
        ld hl,(w_cx)
        ld de,16
        add hl,de
        ld de,(w_cy)
        inc de
        inc de
        jp spr_add

; ---- fireballs: an arc, -6 then gravity 1 a pass ------------------------------------------------------

w_upd_fire:
        ld b,9
.rec:   push bc
        ld a,(ix + 0)
        or (ix + 1)
        jr z,.next
        ld a,9                          ; slot = 9 - B
        sub b
        ld hl,w_fb_arc
        add hl,a
        push hl
        ld a,(ix + 6)
        call w_vel_ptr
        ld c,(hl)
        inc hl
        ld a,(hl)
        pop hl
        add a,(hl)                      ; dy + arc
        inc (hl)
        ld b,a
        ld l,(ix + 2)
        ld h,(ix + 3)
        ld a,c
        call add_sa
        ld (ix + 2),l
        ld (ix + 3),h
        ld e,(ix + 4)
        ld d,(ix + 5)
        ex de,hl
        ld a,b
        call add_sa
        ld (ix + 4),l
        ld (ix + 5),h
        ex de,hl
        call w_set_cur
        call w_view32
        jr c,.kill
        call w_wall_mark
        ld a,(ix + 0)
        or (ix + 1)
        jr z,.next
        ld c,(iy + BI_FRAME)
        ld b,(iy + BI_FRAME + 1)
        ld a,(iy + BI_ANIM)
        add a,c
        ld c,a
        adc a,b
        sub c
        ld b,a
        call w_draw
        jr .next
.kill:  xor a
        ld (ix + 0),a
        ld (ix + 1),a
.next:  ld de,8
        add ix,de
        pop bc
        djnz .rec
        ld a,(iy + BI_ANIM)
        add a,(iy + BI_DIR)
        and 3
        ld (iy + BI_ANIM),a
        ret

; ---- hunters: launch, hover, then home on the toughest listed monster ----------------------------------

w_upd_hunt:
        ld b,9
.rec:   push bc
        ld a,(ix + 0)
        or (ix + 1)
        jp z,.next
        bit 7,(ix + 1)
        jp nz,.launch
        call w_find_target              ; homing: DE = target x, HL = target y; carry if there is one
        jp nc,.lost
        ld bc,6
        add hl,bc
        ld (w_ty),hl
        ex de,hl
        add hl,bc
        ld (w_tx),hl
        ld hl,g_power                   ; acceleration 1, or 2 when power - base > 3
        ld a,(w_bank)
        add hl,a
        ld a,(hl)
        sub (iy + BI_BASE)
        sub 2
        ld c,1
        jp m,.acc
        jr z,.acc
        cp 1
        jr z,.acc
        inc c
.acc:   ld a,c
        ld (w_acc),a
        ld l,(ix + 2)                   ; x += dx, then steer dx
        ld h,(ix + 3)
        ld a,(ix + 7)
        call add_sa
        ld (ix + 2),l
        ld (ix + 3),h
        ld de,(w_tx)
        ld a,(ix + 7)
        call w_steer
        ld (ix + 7),a
        ld l,(ix + 4)
        ld h,(ix + 5)
        ld a,(ix + 6)
        call add_sa
        ld (ix + 4),l
        ld (ix + 5),h
        ld de,(w_ty)
        ld a,(ix + 6)
        call w_steer
        ld (ix + 6),a
        jr .draw
.launch:
        ld l,(ix + 6)
        ld h,(ix + 7)
        ld de,$0f00
        call cmp_signed
        jr c,.fly
        inc h                           ; hover: kind + $100 until $0F00 + ((n + 2) & 3) * $400
        ld (ix + 6),l
        ld (ix + 7),h
        pop bc
        push bc
        ld a,b                          ; n = 8 - slot = B - 1
        inc a
        and 3
        add a,a
        add a,a
        add a,$0f
        ld d,a
        ld e,0
        call cmp_signed
        jr c,.draw
        xor a                           ; homing from now
        ld (ix + 6),a
        ld (ix + 7),a
        ld a,(ix + 0)
        neg
        ld (ix + 0),a
        ld (ix + 1),0
        jr .draw
.fly:   ld l,(ix + 2)                   ; x += dx, y += dy, both toward 0
        ld h,(ix + 3)
        ld a,(ix + 7)
        call add_sa
        ld (ix + 2),l
        ld (ix + 3),h
        ld l,(ix + 4)
        ld h,(ix + 5)
        ld a,(ix + 6)
        call add_sa
        ld (ix + 4),l
        ld (ix + 5),h
        ld a,(ix + 7)
        call w_to0
        ld (ix + 7),a
        ld c,a
        ld a,(ix + 6)
        call w_to0
        ld (ix + 6),a
        or c
        jr nz,.draw
        ld (ix + 7),$0f                 ; stopped: hover
.draw:  ld l,(ix + 2)
        ld h,(ix + 3)
        ld e,(ix + 4)
        ld d,(ix + 5)
        call w_set_cur
        call w_view16
        jr c,.dr
        ld a,(ix + 0)                   ; the id's magnitude
        bit 7,(ix + 1)
        jr z,.pos
        neg
.pos:   call w_mark16
.dr:    ld c,(iy + BI_FRAME)
        ld b,(iy + BI_FRAME + 1)
        ld a,(iy + BI_ANIM)
        add a,c
        ld c,a
        adc a,b
        sub c
        ld b,a
        call w_draw
        jr .next
.lost:  ld l,(ix + 2)                   ; no target: a spark carrying its speed, gone
        ld h,(ix + 3)
        ld e,(ix + 4)
        ld d,(ix + 5)
        ld b,(ix + 7)
        ld c,(ix + 6)
        call wpn_spark
        xor a
        ld (ix + 0),a
        ld (ix + 1),a
.next:  ld de,8
        add ix,de
        pop bc
        dec b
        jp nz,.rec
        ld a,(iy + BI_ANIM)
        inc a
        and 3
        ld (iy + BI_ANIM),a
        ret

; A = speed toward 0 by 1
w_to0:  or a
        ret z
        jp m,.n
        dec a
        ret
.n:     inc a
        ret

; HL = new position, DE = target + 6, A = speed -> A = new speed: below the target speed up (at most 6),
; else slow down (below -6: -6 + acc)
w_steer:
        ld c,a
        call cmp_signed
        ld a,(w_acc)
        jr c,.up
        ld b,a
        ld a,c
        sub b
        ld c,a
        add a,6
        ld a,c
        ret p
        ld a,-6
        add a,b
        ret
.up:    add a,c
        ld c,a
        sub 7
        ld a,c
        ret m
        ld a,6
        ret

; the hunter target with the highest hp: carry set, DE = x, HL = y, its hp zeroed so the next hunter picks
; another (a zeroed one still beats none). No carry when the list is empty.
w_find_target:
        ld a,(w_tg_n)
        or a
        ret z
        ld b,a
        ld hl,-1
        ld (w_best),hl
        ld hl,TARGETS
.t:     push hl
        inc hl
        inc hl
        inc hl
        inc hl
        ld e,(hl)
        inc hl
        ld d,(hl)                       ; hp
        ld hl,(w_best)
        call cmp_signed                 ; best < hp: this one
        jr nc,.no
        ld (w_best),de
        pop hl
        push hl
        ld (w_bestp),hl
.no:    pop hl
        ld de,6
        add hl,de
        djnz .t
        ld hl,(w_best)
        bit 7,h
        jr z,.yes
        or a
        ret
.yes:   ld hl,(w_bestp)
        ld e,(hl)
        inc hl
        ld d,(hl)
        inc hl
        ld c,(hl)
        inc hl
        ld b,(hl)
        inc hl
        ld (hl),0
        inc hl
        ld (hl),0
        ld h,b
        ld l,c
        scf
        ret

; ---- magic axes: bounce off floors and walls, 50 passes --------------------------------------------------

w_upd_axe:
        ld b,9
        ld hl,w_ax
        ld (w_ax_p),hl
.rec:   push bc
        ld a,(ix + 0)
        or (ix + 1)
        jp z,.next
        ld l,(ix + 2)
        ld h,(ix + 3)
        ld e,(ix + 4)
        ld d,(ix + 5)
        ld bc,(w_ax_p)
        ld a,(bc)
        bit 7,a
        jr nz,.wl
        ld a,l                          ; going right: (x & 31) > 12 and a wall right -> dx = -4
        and 31
        cp 13
        jr c,.mv
        call w_wall_r
        jr nz,.mv
        ld a,-4
        jr .sdx
.wl:    ld a,l                          ; going left: (x & 31) < 4 and a wall left -> dx = +4
        and 31
        cp 4
        jr nc,.mv
        call w_wall_l
        jr nz,.mv
        ld a,4
.sdx:   ld bc,(w_ax_p)
        ld (bc),a
.mv:    ld bc,(w_ax_p)
        ld l,(ix + 2)
        ld h,(ix + 3)
        ld a,(bc)
        call add_sa
        ld (ix + 2),l
        ld (ix + 3),h
        inc bc
        ld e,(ix + 4)
        ld d,(ix + 5)
        ex de,hl
        ld a,(bc)
        call add_sa
        ex de,hl                        ; DE = new y
        xor a
        ld (w_bounced),a
        ld a,(bc)
        bit 7,a
        jr nz,.fall
        push bc                         ; falling: floor under (cell (c, r+1) solid, (c, r) not) -> bounce
        call w_cell
        ld bc,128
        add hl,bc
        ld a,(hl)
        cp 1
        jr nz,.nofl
        or a
        sbc hl,bc
        ld a,(hl)
        cp 1
        jr z,.nofl
        pop bc
        ld a,e                          ; y = (y + dy) & ~15, dy = -dy (or -4)
        and $f0
        ld e,a
        ld a,1
        ld (w_bounced),a
        ld a,(bc)
        neg
        jr nz,.dy
        ld a,-4
.dy:    ld (bc),a
        jr .sty
.nofl:  pop bc
.fall:  ld a,(bc)                       ; dy + 2 while that stays <= 8
        add a,2
        ld l,a
        sub 9
        jp p,.sty
        ld a,l
        ld (bc),a
.sty:   ld (ix + 4),e
        ld (ix + 5),d
        ld l,(ix + 2)
        ld h,(ix + 3)
        call w_set_cur
        call w_view32
        jr c,.kill
        ld bc,(w_ax_p)
        inc bc
        inc bc
        ld a,(bc)
        dec a
        ld (bc),a
        jp m,.die
        ld bc,426                       ; 426 bouncing, else 427 + (anim + n) mod 6
        ld a,(w_bounced)
        or a
        jr nz,.fr
        pop de
        push de
        ld a,d                          ; n = B - 1
        dec a
        add a,(iy + BI_ANIM)
.m6:    cp 6
        jr c,.m
        sub 6
        jr .m6
.m:     inc a
        add a,c
        ld c,a
        adc a,b
        sub c
        ld b,a
.fr:    push bc
        call w_wall_mark
        pop bc
        call w_draw
        jr .next
.die:   ld bc,(w_ax_p)                  ; worn out: a spark with its speed
        ld a,(bc)
        inc bc
        ld e,a
        ld a,(bc)
        ld c,a
        ld b,e
        ld hl,(w_cx)
        ld de,(w_cy)
        call wpn_spark
.kill:  xor a
        ld (ix + 0),a
        ld (ix + 1),a
.next:  ld de,8
        add ix,de
        ld hl,(w_ax_p)
        inc hl
        inc hl
        inc hl
        ld (w_ax_p),hl
        pop bc
        dec b
        jp nz,.rec
        ld a,(iy + BI_ANIM)
        inc a
        cp 6
        jr c,.a
        xor a
.a:     ld (iy + BI_ANIM),a
        ret

; HL = x, DE = y: Z if a wall right: cell (c+1, r+1) when y & 15, or cell (c+1, r)
w_wall_r:
        push hl
        push de
        call w_cell
        ld a,e
        and 15
        jr z,w_wr0
        push hl
        ld de,129
        add hl,de
        ld a,(hl)
        pop hl
        cp 1
        jr z,w_wout
w_wr0:  inc hl
        ld a,(hl)
        cp 1
w_wout: pop de
        pop hl
        ret

; Z if a wall left: y & 15 == 0 tests cell (c+1, r), as the original does; else (c-1, r+1) or (c-1, r)
w_wall_l:
        push hl
        push de
        call w_cell
        ld a,e
        and 15
        jr z,w_wr0
        push hl
        ld de,127
        add hl,de
        ld a,(hl)
        pop hl
        cp 1
        jr z,w_wout
        dec hl
        ld a,(hl)
        cp 1
        jr w_wout

; ---- time bomb: rolls, bounces, explodes into shrapnel and a blast column ----------------------------

w_upd_bomb:
        ld a,(ix + 0)
        or (ix + 1)
        ret z
        bit 7,(ix + 7)
        jp nz,w_bomb_after
        ld l,(ix + 2)
        ld h,(ix + 3)
        ld e,(ix + 4)
        ld d,(ix + 5)
        ld (w_bx),hl
        ld (w_by),de
        call w_cell
        ld (w_bcell),hl
        ld a,(w_b_dx)
        or a
        jp z,.still
        ld a,(ix + 6)                   ; thrown: every 4th pass the drop speeds up, to 4
        add a,2
        and 3
        jr nz,.nf
        ld a,(w_b_fall)
        inc a
        cp 5
        jr c,.f1
        ld a,4
.f1:    ld (w_b_fall),a
.nf:    ld hl,(w_by)                    ; into a new 16 px row?
        ld a,(w_b_fall)
        call add_sa
        ld a,l
        and $f0
        ld c,a
        ld a,(w_by)
        and $f0
        cp c
        jr z,.move
        ld hl,(w_bcell)                 ; floor 2 rows down and none 1 row down: lands
        ld de,256
        add hl,de
        ld a,(hl)
        cp 1
        jr nz,.c2
        ld de,-128
        add hl,de
        ld a,(hl)
        cp 1
        jr nz,.land
.c2:    ld a,(w_bx)
        and 31
        cp 16
        jr c,.move
        ld hl,(w_bcell)
        ld de,257
        add hl,de
        ld a,(hl)
        cp 1
        jr nz,.move
        ld de,-128
        add hl,de
        ld a,(hl)
        cp 1
        jr z,.move
.land:  ld hl,(w_by)
        ld a,(w_b_fall)
        call add_sa
        ld a,l
        and $f0
        ld l,a
        ld (w_by),hl
        xor a
        ld (w_b_dx),a
        ld (w_b_fall),a
        ld (w_b_bnc),a
        call w_bounce_snd
        jp .draw
.move:  ld hl,(w_by)                    ; y += drop, x += dx
        ld a,(w_b_fall)
        call add_sa
        ld (w_by),hl
        ld hl,(w_bx)
        ld a,(w_b_dx)
        call add_sa
        ld (w_bx),hl
        ld a,(ix + 6)                   ; friction every 4th pass
        and 3
        ld c,0
        jr nz,.fr
        ld c,1
.fr:    ld a,(w_b_dx)
        bit 7,a
        jr nz,.left
        sub c
        ld (w_b_dx),a
        ld hl,(w_bx)                    ; wall ahead at x + 15
        ld de,15
        add hl,de
        jr .wall
.left:  add a,c
        ld (w_b_dx),a
        ld hl,(w_bx)
.wall:  ld de,(w_by)
        call w_cell
        ld a,(hl)
        cp 1
        jr z,.bnc
        ld de,128
        add hl,de
        ld a,(hl)
        cp 1
        jp nz,.draw
.bnc:   call w_bounce_snd
        ld a,(w_b_dx)
        neg
        ld (w_b_dx),a
        jp .draw
.still: ld a,(w_b_bnc)
        bit 7,a
        jr nz,.drop
        or a
        jp z,.draw
        cp 100
        jr z,.b100
        ld c,a                          ; the bounce table and its sounds
        ld hl,w_bnc_tbl
        add hl,a
        ld a,(hl)
        ld hl,(w_by)
        call add_sa
        ld (w_by),hl
        ld a,c
        ld hl,w_bnc_snd
        add hl,a
        ld a,(hl)
        or a
        push bc
        call nz,w_bounce_snd
        pop bc
        ld a,c
        inc a
        ld (w_b_bnc),a
        ld a,c
        cp 23
        jr c,.draw
        xor a
        ld (w_b_bnc),a
        jr .draw
.b100:  call w_bounce_snd               ; landed after a drop: a hop
        ld hl,(w_by)
        ld de,-4
        add hl,de
        ld (w_by),hl
        ld a,1
        ld (w_b_bnc),a
        jr .draw
.drop:  ld hl,(w_by)                    ; dropping straight (dx ran out)
        ld a,(w_b_fall)
        call add_sa
        ld (w_by),hl
        ex de,hl
        ld hl,(w_bx)
        call w_cell
        push hl
        ld de,128
        add hl,de
        ld a,(hl)
        pop hl
        cp 1
        jr nz,.d2
        ld a,(hl)
        cp 1
        jr nz,.dland
.d2:    ld a,(w_bx)
        and 31
        cp 16
        jr c,.draw
        inc hl
        push hl
        ld de,128
        add hl,de
        ld a,(hl)
        pop hl
        cp 1
        jr nz,.draw
        ld a,(hl)
        cp 1
        jr z,.draw
.dland: ld hl,(w_by)
        ld a,l
        and $f0
        ld l,a
        ld (w_by),hl
        xor a
        ld (w_b_fall),a
        ld a,100
        ld (w_b_bnc),a
.draw:  ld hl,(w_bx)
        ld (ix + 2),l
        ld (ix + 3),h
        ld de,(w_by)
        ld (ix + 4),e
        ld (ix + 5),d
        ld a,(ix + 6)                   ; frame 339 + (t & 3), t - 1
        and 3
        ld bc,339
        add a,c
        ld c,a
        ld l,(ix + 6)
        ld h,(ix + 7)
        dec hl
        ld (ix + 6),l
        ld (ix + 7),h
        ld hl,(w_bx)
        jp spr_add

w_bounce_snd:
        ld a,12                         ; bomb bounce (12,6)
        ld c,6
        push hl                         ; (panned at the bomb)
        ld hl,(w_bx)
        call w_sfx_at
        pop hl
        ret

w_bnc_tbl:  db -4, -3, -2, -1, 0, 1, 2, 3, 4, -3, -2, -1, 0, 1, 2, 3, -2, -1, 0, 1, 2, -1, 0, 1
w_bnc_snd:  db 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0

; t < 0: at -1 the explosion, then the shrapnel and the blast column every pass until both are gone
w_bomb_after:
        ld a,(ix + 6)
        and (ix + 7)
        inc a
        jp nz,w_bomb_parts
        ld a,4                          ; (4,16)
        ld c,16
        ld l,(ix + 2)                   ; (panned at the bomb)
        ld h,(ix + 3)
        call w_sfx_at
        ld hl,w_shr + 6                 ; shrapnel all free
        ld b,10
.f:     ld (hl),$ff
        ld a,7
        add hl,a
        djnz .f
        ld hl,g_power                   ; l = power - base
        ld a,(w_bank)
        add hl,a
        ld a,(hl)
        sub (iy + BI_BASE)
        ld (w_bl),a
        ld b,a                          ; pairs: l, or 5 when l < 0 or l > 5
        or a
        jr z,.blast
        cp 6
        jr c,.np
        ld b,5
.np:    ld hl,w_shr
        ld de,w_shr_dy
.pair:  push bc
        ld a,(de)
        inc de
        ld c,5
        call w_shr_put
        ld c,-5
        call w_shr_put
        pop bc
        djnz .pair
.blast: ld l,(ix + 2)                   ; 7 blasts at (x - 8, y - 142 + 21k), counters -12 + 2k
        ld h,(ix + 3)
        ld de,-8
        add hl,de
        ld (w_tmpx),hl
        ld l,(ix + 4)
        ld h,(ix + 5)
        ld de,-142
        add hl,de
        ld (w_tmpy),hl
        ld hl,w_blast
        ld c,-12
        ld b,7
.bl:    ld de,(w_tmpx)
        ld (hl),e
        inc hl
        ld (hl),d
        inc hl
        ld de,(w_tmpy)
        ld (hl),e
        inc hl
        ld (hl),d
        inc hl
        ld (hl),c
        inc hl
        ld a,c
        rla
        sbc a,a
        ld (hl),a
        inc hl
        push hl
        ld hl,21
        add hl,de
        ld (w_tmpy),hl
        pop hl
        inc c
        inc c
        djnz .bl
        ld l,(ix + 6)                   ; t = -2
        ld h,(ix + 7)
        dec hl
        ld (ix + 6),l
        ld (ix + 7),h
        ld a,(w_bl)                     ; only the bottom l + 2 blasts: the others -10000
        add a,2
        ld c,a
        ld hl,w_blast + 6 * 6 + 4
        ld b,7
.keep:  dec c
        bit 7,c
        jr z,.k
        ld (hl),low -10000
        inc hl
        ld (hl),high -10000
        dec hl
.k:     ld de,-6
        add hl,de
        djnz .keep
        ld l,(ix + 2)                   ; class-4 items (spikes) in (x - 16 .. x + 16, y - 20 .. y + 4) go
        ld h,(ix + 3)
        ld de,-16
        add hl,de
        push hl
        ld l,(ix + 4)
        ld h,(ix + 5)
        ld de,-20
        add hl,de
        ex de,hl
        pop hl
        call x_item_clear_box
        ; fall through: this pass's shrapnel and blasts

w_bomb_parts:
        xor a
        ld (w_bcount),a
        ld hl,w_shr                     ; shrapnel
        ld b,10
.s:     push bc
        push hl
        push hl
        pop iy                          ; (IY = piece; the bank info is re-selected below)
        ld a,(iy + 6)
        bit 7,a
        jr nz,.sn
        ld hl,w_bcount
        inc (hl)
        inc a                           ; anim 0..2, the fall speeds up when it wraps
        cp 3
        jr c,.a
        xor a
        inc (iy + 5)
.a:     ld (iy + 6),a
        ld l,(iy + 0)
        ld h,(iy + 1)
        ld a,(iy + 4)
        call add_sa
        ld (iy + 0),l
        ld (iy + 1),h
        ex de,hl
        ld l,(iy + 2)
        ld h,(iy + 3)
        ld a,(iy + 5)
        call add_sa
        ld (iy + 2),l
        ld (iy + 3),h
        ex de,hl
        call w_set_cur
        call w_view8
        jr nc,.on
        ld (iy + 6),$ff
        jr .sn
.on:    ld a,(iy + 6)
        add a,77
        ld (w_tmp),a
        push iy
        ld a,(w_bank)
        call w_bank_sel                 ; IX = the bomb record, IY = the bomb's info
        call w_wall_mark
        pop iy
        ld a,(ix + 0)
        or (ix + 1)
        jr nz,.dr
        ld (ix + 0),1                   ; a piece hit a wall: the bomb id becomes 1 (as the original), the piece goes
        ld (iy + 6),$ff
        jr .sn
.dr:    ld a,(w_tmp)
        ld c,a
        ld b,0
        call w_draw
.sn:    pop hl
        ld a,7
        add hl,a
        pop bc
        dec b
        jp nz,.s
        ld a,(w_bank)
        call w_bank_sel
        ld hl,w_blast                   ; blasts
        ld b,7
.b:     push bc
        push hl
        ld e,(hl)
        inc hl
        ld d,(hl)
        inc hl
        ld c,(hl)
        inc hl
        ld b,(hl)
        inc hl
        ld a,(hl)                       ; counter
        inc hl
        bit 7,(hl)
        jr nz,.bn
        ld (w_tmp),a
        ld hl,w_bcount
        inc (hl)
        ex de,hl
        ld d,b
        ld e,c
        call w_set_cur
        ld a,(ix + 0)
        call w_mark32
        ld a,(w_tmp)
        and 3
        jr nz,.nh
        ld a,(g_invuln)
        or a
        call z,w_blast_hurt
.nh:    ld a,(w_tmp)
        add a,108
        ld c,a
        ld b,0
        call w_draw
.bn:    pop hl                          ; counter + 1; at 7 done (-100)
        push hl
        ld de,4
        add hl,de
        ld e,(hl)
        inc hl
        ld d,(hl)
        inc de
        ld a,d
        or a
        jr nz,.st
        ld a,e
        cp 7
        jr c,.st
        ld de,-100
.st:    ld (hl),d
        dec hl
        ld (hl),e
        pop hl
        ld de,6
        add hl,de
        pop bc
        djnz .b
        ld a,(w_bcount)
        or a
        ret nz
        ld (ix + 0),a                   ; nothing left: the bomb is gone
        ld (ix + 1),a
        ret

; HL -> next shrapnel entry: (bomb x, bomb y, C, A, 0); HL += 7
w_shr_put:
        push af
        push de
        ld e,(ix + 2)
        ld d,(ix + 3)
        ld (hl),e
        inc hl
        ld (hl),d
        inc hl
        ld e,(ix + 4)
        ld d,(ix + 5)
        ld (hl),e
        inc hl
        ld (hl),d
        inc hl
        ld (hl),c
        inc hl
        pop de
        pop af
        ld (hl),a
        inc hl
        ld (hl),0
        inc hl
        ret

w_shr_dy:   db -8, -6, -4, -2, -10

; the blast at (w_cx, w_cy) on its frames 108 / 112: the hero loses 1 energy if (x+5 or x+27, y+4 or y+44) is inside
; the 32 x 32 square
w_blast_hurt:
        ld hl,(h_x)
        ld de,5
        add hl,de
        ld de,(w_cx)
        call w_in32
        jr c,.y
        ld hl,(h_x)
        ld de,27
        add hl,de
        ld de,(w_cx)
        call w_in32
        ret nc
.y:     ld hl,(h_y)
        ld de,4
        add hl,de
        ld de,(w_cy)
        call w_in32
        jr c,.hit
        ld hl,(h_y)
        ld de,44
        add hl,de
        ld de,(w_cy)
        call w_in32
        ret nc
.hit:   ld a,1
        jp hurt_hero

; carry set if DE <= HL <= DE + 32 (signed)
w_in32: call cmp_signed
        ccf
        ret nc
        ex de,hl
        ld bc,33
        add hl,bc
        ex de,hl
        jp cmp_signed

; ---- starbursts: shards that kill outright and set off more bursts --------------------------

; HL = x, DE = y (world), from anywhere: SHOT_PAGE mapped for it, MMU6 put back
wpn_starburst:
        push af
        push bc
        push de
        push hl
        call w_mmu6_save
        nextreg $56,SHOT_PAGE
        call w_starburst
        call w_mmu6_restore
        pop hl
        pop de
        pop bc
        pop af
        ret

; HL = x, DE = y; SHOT_PAGE mapped
w_starburst:
        ld a,(w_sb_on)
        or a
        jr z,.go
        push hl
        ld hl,(w_sb_age)
        ld bc,190
        or a
        sbc hl,bc
        pop hl
        ret nc                          ; an old burst: no more
.go:    ld (w_tmpx),hl
        ld (w_tmpy),de
        ld hl,w_sb_dirs
        ld (w_sp_kp),hl
        ld hl,SHARDS
        ld b,80
        ld c,8
.f:     inc hl
        bit 7,(hl)
        dec hl
        jr z,.n
        push bc
        push hl
        ld a,30                         ; (30,45), for each shard
        ld c,45
        ld hl,(w_tmpx)                  ; (panned at the burst)
        call w_sfx_at
        pop hl
        ld de,(w_tmpx)
        ld (hl),e
        inc hl
        ld (hl),d
        inc hl
        ld de,(w_tmpy)
        ld (hl),e
        inc hl
        ld (hl),d
        inc hl
        ld de,(w_sp_kp)
        ld a,(de)
        ld (hl),a
        inc hl
        inc de
        ld a,(de)
        ld (hl),a
        inc de
        ld (w_sp_kp),de
        ld de,-5
        add hl,de
        ld a,(w_sb_on)
        or a
        jr nz,.on
        ld de,0
        ld (w_sb_age),de
        dec a
        ld (w_sb_on),a
        ld de,-10
        ld (w_sb_cool),de
.on:    pop bc
        dec c
        ret z
.n:     ld a,6
        add hl,a
        djnz .f
        ret

w_sb_dirs:  db 8, -1, 8, 5, 0, 5, -8, 5, -8, -1, -8, -6, 0, -6, 8, -6

; each pass while a burst lives; SHOT_PAGE mapped
w_shards:
        ld a,(w_sb_on)
        or a
        ret z
        ld hl,(w_sb_age)
        inc hl
        inc hl
        ld (w_sb_age),hl
        ld hl,(w_sb_cool)
        inc hl
        ld (w_sb_cool),hl
        ld a,(w_sb_anim)
        inc a
        cp 3
        jr c,.a
        xor a
.a:     ld (w_sb_anim),a
        ld a,(w_sb_ph)
        inc a
        and 7
        ld (w_sb_ph),a
        xor a
        ld (w_bcount),a
        ld ix,SHARDS
        ld b,80
.s:     push bc
        bit 7,(ix + 1)
        jp nz,.n
        ld hl,w_bcount
        inc (hl)
        ld l,(ix + 0)
        ld h,(ix + 1)
        ld a,(ix + 4)
        call add_sa
        ld (ix + 0),l
        ld (ix + 1),h
        ex de,hl
        ld l,(ix + 2)
        ld h,(ix + 3)
        ld a,(ix + 5)
        call add_sa
        ld (ix + 2),l
        ld (ix + 3),h
        ex de,hl
        ld a,(w_sb_ph)
        or a
        jr nz,.p
        inc (ix + 5)
.p:     call w_set_cur
        call w_view8
        jr nc,.on
        ld (ix + 1),$ff
        jr .n
.on:    ld a,$fc
        call w_mark16
        ld a,(w_sb_anim)
        add a,77
        ld c,a
        ld b,0
        call w_draw
        ld a,(w_sb_cool+1)
        bit 7,a
        jr nz,.n
        ld hl,190                       ; a new burst here with chance (190 - age) * 2 / 65536
        ld de,(w_sb_age)
        or a
        sbc hl,de
        add hl,hl
        push hl
        call rand16
        pop de
        or a
        sbc hl,de                       ; rand - limit: no borrow and non-zero -> rand > limit
        jr z,.burst
        jr nc,.n
.burst: ld hl,-10
        ld (w_sb_cool),hl
        push ix
        ld l,(ix + 0)
        ld h,(ix + 1)
        ld e,(ix + 2)
        ld d,(ix + 3)
        call w_starburst
        pop ix
.n:     ld de,6
        add ix,de
        pop bc
        dec b
        jp nz,.s
        ld a,(w_bcount)
        or a
        ret nz
        ld (w_sb_on),a
        ret

; ---- the orbit shield -----------------------------------------------------------------------

wpn_shield:
        push af
        push bc
        push hl
        call w_shield_start
        ld a,39                         ; (39,2)
        ld c,2
        call w_sfx
        pop hl
        pop bc
        pop af
        ret

w_shield_start:
        ld hl,255
        ld (g_invuln_t),hl
        ld hl,w_sh_ang
        ld (hl),0
        inc hl
        ld (hl),16
        inc hl
        ld (hl),32
        inc hl
        ld (hl),48
        xor a
        ld (w_sh_anim),a
        inc a
        ld (g_invuln),a
        ret

; after the hero: 4 balls around him, each marking one cell $FE (kills outright); 256 passes
wpn_post:
        IFDEF WPN_FAKE_MON              ; (test builds: DEFINE WPN_FAKE_MON at the top)
        call w_fake_mon
        ENDIF
        ld a,(g_invuln)
        cp 1
        ret nz
        call w_mmu6_save
        nextreg $56,SHOT_PAGE
        ld hl,w_sh_ang
        ld b,4
.b:     push bc
        push hl
        ld a,(hl)                       ; (dx, dy) = table[angle]
        ld hl,w_orbit
        add hl,a
        ld a,(hl)
        inc hl
        ld c,(hl)
        ld hl,(h_x)
        call add_sa
        ex de,hl
        ld hl,(h_y)
        ld a,c
        call add_sa
        ex de,hl
        call w_set_cur
        call w_gidx                     ; one cell: the row above when sy & 8 is clear, else the row below
        ld de,1500
        call w_grange
        jr c,.d
        ld de,-48
        ld a,(w_sy)
        and 8
        jr z,.u
        ld de,48
.u:     add hl,de
        ld (hl),$fe
.d:     pop hl
        pop bc
        push bc
        push hl
        ld a,b                          ; frame 87 + ((2 * n + anim) & 3), n = B - 1
        dec a
        add a,a
        ld hl,w_sh_anim
        add a,(hl)
        and 3
        add a,87
        ld c,a
        ld b,0
        call w_draw
        pop hl
        ld a,(hl)
        add a,2
        and 63
        ld (hl),a
        inc hl
        pop bc
        djnz .b
        ld hl,(h_half)
        ld a,h
        or l
        jr nz,.t
        ld a,(w_sh_anim)
        inc a
        and 3
        ld (w_sh_anim),a
.t:     ld hl,(g_invuln_t)
        dec hl
        ld (g_invuln_t),hl
        bit 7,h
        jr z,.x
        xor a
        ld (g_invuln),a
.x:     jp w_mmu6_restore

w_orbit:                                ; 32 (dx, dy) around the hero
        db 11, 50, 15, 50, 20, 48, 24, 45, 27, 41, 30, 36, 33, 31, 34, 25
        db 34, 19, 34, 12, 33, 6, 30, 1, 27, -4, 24, -8, 20, -11, 15, -13
        db 11, -13, 7, -13, 2, -11, -2, -8, -5, -4, -8, 1, -11, 6, -12, 12
        db -12, 19, -12, 25, -11, 31, -8, 36, -5, 41, -2, 45, 2, 48, 7, 50

; ---- spark effects (20 entries; frames 58-68) ---------------------------------------------------------------

; HL = x, DE = y, B = dx, C = dy (signed): a spark; none when all 20 are busy
wpn_spark:
        push hl
        push de
        ld (w_tmpx),hl
        ld (w_tmpy),de
        ld hl,w_fx
        ld e,20
.f:     ld a,(hl)
        or a
        jr z,.free
        ld a,8
        add hl,a
        dec e
        jr nz,.f
        pop de
        pop hl
        ret
.free:  ld (hl),58
        inc hl
        ld de,(w_tmpx)
        ld (hl),e
        inc hl
        ld (hl),d
        inc hl
        ld de,(w_tmpy)
        ld (hl),e
        inc hl
        ld (hl),d
        inc hl
        ld (hl),b
        inc hl
        ld (hl),c
        pop de
        pop hl
        ret

; after the monsters: each spark moves, shows its frame, and ends after frame 68
wpn_effects:
        push ix
        ld ix,w_fx
        ld b,20
.e:     push bc
        ld a,(ix + 0)
        or a
        jr z,.n
        ld l,(ix + 1)
        ld h,(ix + 2)
        ld a,(ix + 5)
        call add_sa
        ld (ix + 1),l
        ld (ix + 2),h
        ex de,hl
        ld l,(ix + 3)
        ld h,(ix + 4)
        ld a,(ix + 6)
        call add_sa
        ld (ix + 3),l
        ld (ix + 4),h
        ex de,hl
        ld c,(ix + 0)
        ld b,0
        call spr_add
        ld a,(ix + 0)
        inc a
        cp 69
        jr c,.k
        xor a
.k:     ld (ix + 0),a
.n:     ld de,8
        add ix,de
        pop bc
        djnz .e
        pop ix
        ret

; ---- monsters against the shot map ---------------------------------------------------------------

shot_hit:
        push hl
        ld hl,0
        ld (w_dmg),hl
        pop hl
        ld (w_hx),hl
        ld (w_hy),de
        ld (w_hp),ix
        ld a,b
        ld (w_hw0),a
        ld l,a
        ld h,0
        ld (w_hw),hl
        ld a,c
        ld (w_hh0),a
        ld l,a
        ld (w_hh),hl
        ld a,ixh
        bit 7,a
        jr z,.alive
        ld a,(g_ksnd)                   ; already dying: the explosion sound; (49,15) when g_ksnd is set
        or a
        ld a,4
        jr z,.k4
        ld a,49
.k4:    ld c,15
        call w_sfx_hx                   ; (panned at the box)
        xor a
        ret
.alive: push iy
        call w_mmu6_save
        nextreg $56,SHOT_PAGE
        call w_hit
        push af
        call w_mmu6_restore
        pop af
        pop iy
        ld ix,(w_hp)
        ld hl,(w_dmg)
        ret

; -> A = the cell value that hit, 0 for none
w_hit:  ld hl,(w_hx)                    ; sx = (x - cam + 4) & ~7, sy likewise
        ld de,(shot_cx)
        or a
        sbc hl,de
        ld de,4
        add hl,de
        ld a,l
        and $f8
        ld l,a
        ld (w_hsx),hl
        ld hl,(w_hy)
        ld de,(shot_cy)
        or a
        sbc hl,de
        ld de,4
        add hl,de
        ld a,l
        and $f8
        ld l,a
        ld (w_hsy),hl
        ld de,15                        ; clip to the grid: top
        add hl,de
        bit 7,h
        jr z,.ylo
        inc hl                          ; h += sy + 16
        ld de,(w_hh)
        add hl,de
        call .pos
        ret c
        ld (w_hh),hl
        ld hl,-16
        ld (w_hsy),hl
        jr .x
.ylo:   ld hl,(w_hsy)                   ; bottom: sy + h past 208 is cut
        ld de,(w_hh)
        add hl,de
        ld de,-208
        add hl,de
        bit 7,h
        jr nz,.x
        ex de,hl
        ld hl,(w_hh)
        or a
        sbc hl,de
        call .pos
        ret c
        ld (w_hh),hl
.x:     ld hl,(w_hsx)                   ; left
        ld de,15
        add hl,de
        bit 7,h
        jr z,.xhi
        inc hl
        ld de,(w_hw)
        add hl,de
        call .pos
        ret c
        ld (w_hw),hl
        ld hl,-16
        ld (w_hsx),hl
        jr .list
.xhi:   ld hl,(w_hsx)                   ; right: sx >= 336 is off (w left alone otherwise)
        ld de,-336
        add hl,de
        bit 7,h
        jr nz,.list
        xor a
        ret
.list:  ld a,(fam_energy + 1)           ; a hunter target while a hunter is held or the familiar lives
        and $80
        ld hl,w_hunt
        and (hl)
        jr nz,.scan
        ld a,(w_tg_n)
        cp NTARG
        jr nc,.scan
        ld e,a
        inc a
        ld (w_tg_n),a
        ld d,6
        mul d,e
        ld hl,TARGETS
        add hl,de
        ex de,hl
        ld hl,(w_hsx)
        ld bc,(shot_cx)
        add hl,bc
        ex de,hl
        ld (hl),e
        inc hl
        ld (hl),d
        inc hl
        ex de,hl
        ld hl,(w_hsy)
        ld bc,(shot_cy)
        add hl,bc
        ex de,hl
        ld (hl),e
        inc hl
        ld (hl),d
        inc hl
        ld de,(w_hp)
        ld (hl),e
        inc hl
        ld (hl),d
.scan:  ld hl,(w_hsx)                   ; the box's first cell
        ld (w_sx),hl
        ld hl,(w_hsy)
        ld (w_sy),hl
        call w_gidx
        ld de,GRID
        add hl,de
        ld a,(w_hh)                     ; rows = max(1, h >> 3), columns = max(1, (w >> 3) - 1)
        ld de,(w_hh)
        srl d
        rr e
        srl d
        rr e
        srl d
        rr e
        ld a,e
        or a
        jr nz,.r1
        inc a
.r1:    ld c,a
        ld de,(w_hw)
        srl d
        rr e
        srl d
        rr e
        srl d
        rr e
        ld a,e
        dec a
        jr z,.c1
        bit 7,a
        jr z,.c2
.c1:    ld a,1
.c2:    ld b,a
        ld (w_cols),a
.row:   push hl
        ld a,(w_cols)
        ld b,a
.col:   ld a,(hl)
        or a
        jr nz,.found
        inc hl
        djnz .col
        pop hl
        ld de,48
        add hl,de
        dec c
        jr nz,.row
        xor a
        ret
.found: pop de
        ld (w_cellp),hl
        ld (w_cellv),a
        call w_damage                   ; HL = damage
        ld (w_dmg),hl
        ld de,(w_hp)                    ; the difficulty loop takes some off
        ld a,(g_difficulty)
        or a
        jr z,.easy
        ld b,a
        ld a,3
        sub b
        jr nc,.sh
        xor a
.sh:    ld b,a                          ; t = dmg >> (3 - loop)
        ld hl,(w_dmg)
        or a
        jr z,.same0
.shl:   srl h
        rr l
        djnz .shl
.same0: ld de,(w_dmg)
        push hl
        or a
        sbc hl,de
        pop hl
        jr nz,.t
        ld h,d                          ; t == dmg: t = dmg/2 + (dmg - dmg/2)/2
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
.t:     ex de,hl                        ; damage taken = dmg - t
        ld hl,(w_dmg)
        or a
        sbc hl,de
        ld (w_dmg),hl
.easy:  ld hl,(w_hp)
        ld de,(w_dmg)
        or a
        sbc hl,de
        jp m,.dead
        jr z,.dead
        jp pe,.dead
        ld (w_hp),hl
        ld a,d
        or e
        call nz,w_hit_spark
        ld a,(w_cellv)
        ret
.dead:  ld hl,-1
        ld (w_hp),hl
        ld c,15
        ld a,(g_ksnd)                   ; (4,15); g_ksnd set: (49,15) and (4,14)
        or a
        jr z,.d4
        ld a,49
        call w_sfx_hx
        ld c,14
.d4:    ld a,4
        call w_sfx_hx                   ; (panned at the box)
        ld a,(w_cellv)
        ret

; HL = a clipped size: carry if <= 0
.pos:   bit 7,h
        scf
        ret nz
        ld a,h
        or l
        scf
        ret z
        or a
        ret

; A = cell value, (w_cellp) its address -> HL = damage
w_damage:
        bit 7,a
        jr nz,.spec
        ld b,0                          ; bank (v - 1) / 9, record (v - 1) mod 9
        dec a
.bk:    cp 9
        jr c,.slot
        sub 9
        inc b
        jr .bk
.slot:  ld c,a
        ld a,b
        cp 3
        jr nc,.zero
        ld hl,g_weapon
        add hl,a
        ld a,(hl)
        cp $ff
        jr z,.zero
        push bc
        ld a,b
        call w_bank_sel
        pop bc
        ld hl,g_power
        ld a,b
        add hl,a
        ld l,(hl)
        ld h,0
        ld a,(w_fp_exp)                 ; under-armed: + (expected - current) >> 3
        ld e,a
        ld d,0
        push hl
        ld hl,(w_fp_cur)
        ex de,hl
        or a
        sbc hl,de
        jr z,.nob
        jp m,.nob
        sra h
        rr l
        sra h
        rr l
        sra h
        rr l
        ex de,hl
        pop hl
        add hl,de
        push hl
.nob:   pop hl
        ld a,(g_guardian)
        or a
        jr z,.ng
        push hl
        push bc
        ld a,3
        ld c,4
        call w_sfx
        pop bc
        pop hl
.ng:    ld a,(iy + BI_HIT)              ; used up on a hit
        or a
        ret z
        ld a,c
        add a,a
        add a,a
        add a,a
        push hl
        push ix
        pop hl
        add hl,a
        ld (hl),0
        inc hl
        ld (hl),0
        pop hl
        ret
.zero:  ld hl,0
        ret
.spec:  cp $ff                          ; the familiar: its damage; it loses the monster's hp
        jr nz,.nfam
        ld de,(w_hp)
        call x_fam_hit
        call c,w_starburst              ; it died
        ld hl,(fam_dmg)
        ret
.nfam:  cp $fd
        jr z,.zero
        ld hl,10000
        cp $fe
        jr nz,.burst
        ld a,(g_guardian)               ; shield / exit fill: 0 in a guardian fight
        or a
        ret z
        jr .zero
.burst: ld a,(g_guardian)               ; a shard: 50 to a guardian, else a new starburst at the cell
        or a
        jr z,.sb
        ld hl,50
        ret
.sb:    ld hl,(w_cellp)                 ; index + 1 - 100 (one past the cell) -> row, column
        ld de,-GRID + 1 - 100 + 144
        add hl,de
        ld c,0
        ld de,48
.dv:    or a
        sbc hl,de
        jr c,.dd
        inc c
        jr .dv
.dd:    add hl,de
        add hl,hl
        add hl,hl
        add hl,hl
        ld de,(shot_cx)
        add hl,de
        push hl
        ld a,c
        sub 3
        ld l,a
        rla
        sbc a,a
        ld h,a
        add hl,hl
        add hl,hl
        add hl,hl
        ld de,(shot_cy)
        add hl,de
        ex de,hl
        pop hl
        call w_starburst
        ld hl,10000
        ret

; a monster survived a hit: a spark near its box centre: (x + w/2 +- rand & m, y + h/2 +- rand & m) - 8,
; m = ((size / 2) & ~15 or 16) - 1
w_hit_spark:
        ld hl,(w_hx)
        ld a,(w_hw0)
        call .axis
        push hl
        ld hl,(w_hy)
        ld a,(w_hh0)
        call .axis
        ex de,hl
        pop hl
        ld bc,0
        jp wpn_spark
.axis:  srl a
        ld c,a
        ld b,0
        add hl,bc
        and $f0
        jr nz,.m
        ld a,16
.m:     dec a
        ld c,a
        push hl
        call rand16
        ld a,l
        and c
        ld c,a
        bit 7,h
        pop hl
        ld b,0
        jr nz,.sub
        add hl,bc
        jr .o
.sub:   or a
        sbc hl,bc
.o:     ld bc,-8
        add hl,bc
        ret

; w_sfx panned at shot_hit's box (w_hx)
w_sfx_hx:
        push hl
        ld hl,(w_hx)
        call w_sfx_at
        pop hl
        ret

; w_sfx panned at world x HL (sfx.asm sfx_at)
w_sfx_at:
        ld (sfx_x),hl
        ; fall through

; A = effect, C = priority: sfx with every other register kept
w_sfx:  push bc
        push de
        push hl
        push ix
        push iy
        call sfx
        pop iy
        pop ix
        pop hl
        pop de
        pop bc
        ret

; hero test build only (viewer.asm run_test): bank 0 holds a knife at power 1, nothing in flight
wpn_test:
        ld hl,g_weapon
        ld (hl),0
        inc hl
        ld (hl),$ff
        inc hl
        ld (hl),$ff
        ld a,1
        ld (g_power),a
        ld hl,w_recs
        ld de,w_recs + 1
        ld bc,3 * 72 - 1
        ld (hl),0
        ldir
        ld hl,w_test_knife
        ld de,w_binfo
        ld bc,16
        ldir
        ret

w_test_knife:
        db 0, 0, 1, 3
        dw 331
        db 1, 0, 1, 0, 7
        dw 0
        db 1, 1, 0

        IFDEF WPN_FAKE_MON              ; (test builds: DEFINE WPN_FAKE_MON at the top)
; test build only: a 32 x 48 box at (200, 944) with w_fm_hp, tested like a monster each pass, drawn while alive
w_fake_mon:
        ld a,(w_fm_hp + 1)
        bit 7,a
        ret nz
        ld hl,200
        ld de,944
        ld bc,448
        call spr_add
        ld hl,200
        ld de,944
        ld bc,$2030
        ld ix,(w_fm_hp)
        call shot_hit
        ld (w_fm_hp),ix
        or a
        ret z
        ld (w_fm_last),a
        ld hl,w_fm_hits
        inc (hl)
        ret
w_fm_hp:    dw 20
w_fm_last:  db 0
w_fm_hits:  db 0
        ENDIF

; ---- MMU6 save / restore (NR $56) -------------------------------------------------------------------------------

w_mmu6_save:
        push bc
        ld a,$56
        call rdreg
        ld (w_mmu6),a
        pop bc
        ret

w_mmu6_restore:
        push af
        ld a,(w_mmu6)
        nextreg $56,a
        pop af
        ret

; ---- state ------------------------------------------------------------------------------------------------------

shot_cx:    dw 0                        ; the camera the shot map was painted with
shot_cy:    dw 0
w_mmu6:     db 0
w_bank:     db 0
w_recs:     ds 3 * 72                   ; 9 records a bank: id, x, y, kind (words)
w_binfo:    ds 3 * 16                   ; the banks' weapon entries (BI_*)
w_arm:      db $ff, $ff, $ff            ; armed group, $FF none
w_armid:    db 0, 0, 0                  ; its first id
w_single:      db 0
w_tryok:    db 0
w_vel:      db 12, -3, 12, 0, 12, 3, -12, -3, -12, 0, -12, 3
w_fb_arc:   ds 9
w_ax:       ds 9 * 3                    ; dx, dy, life
w_ax_p:     dw 0
w_ax_dx:    db 0
w_ax_k:     db 0
w_bounced:  db 0
w_b_dx:     db 0
w_b_fall:   db 0
w_b_bnc:    db 0
w_bx:       dw 0
w_by:       dw 0
w_bcell:    dw 0
w_bl:       db 0
w_bcount:   db 0
w_shr:      ds 10 * 7                   ; x, y, dx, dy, anim ($FF free)
w_blast:    ds 7 * 6                    ; x, y, counter
w_fx:       ds 20 * 8                   ; frame (0 free), x, y, dx, dy
w_sh_ang:   ds 4
w_sh_anim:  db 0
w_sb_on:    db 0
w_sb_anim:  db 0
w_sb_ph:    db 0
w_sb_age:   dw 0
w_sb_cool:  dw 0
w_hunt:     db $ff
w_tg_n:     db 0
w_best:     dw 0
w_bestp:    dw 0
w_tx:       dw 0
w_ty:       dw 0
w_acc:      db 0
w_fp_exp:   db 0
w_fp_cur:   dw 0
w_sp_right: db 0
w_sp_grp:   db 0
w_sp_id:    db 0
w_sp_neg:   db 0
w_sp_kp:    dw 0
w_cx:       dw 0
w_cy:       dw 0
w_sx:       dw 0
w_sy:       dw 0
w_tmp:      db 0
w_tmpx:     dw 0
w_tmpy:     dw 0
w_hx:       dw 0
w_hy:       dw 0
w_hw:       dw 0
w_hh:       dw 0
w_hw0:      db 0
w_hh0:      db 0
w_hsx:      dw 0
w_hsy:      dw 0
w_hp:       dw 0
w_dmg:      dw 0
w_cols:     db 0
w_cellp:    dw 0
w_cellv:    db 0
