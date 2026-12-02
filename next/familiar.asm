; The familiar: the companion creature of object 39. Code in page PG_ITEMS (included after items.asm); its state is
; fixed memory (engine.asm, fam_*), so the weapons, items, shop and heal code read it directly.
;
; * Created by object 39 (picked up or bought) 160 px above the hero, energy 1000, contact damage 4, wings 0, facing
;   right, frame 389. A second one while it lives: energy + 1000, damage + 1.
; * Magic wings (40): wings + 1; power claws (41): damage + 2. Both apply even without a familiar (and creating one
;   resets them: 0 and 4). The shop offers 40 / 41 only while it lives.
; * Each pass (after the weapons and starbursts, before the monsters) it flies at a point, its velocity stepping 1 a
;   pass toward it, at most 2*wings + 3 across and 2*wings + 2 up or down; on the point's column (row) a random step
;   either way. The point:
;     - when it fires a bank (fam_bank, see below): the hero's x and the hunter target's y, or 36 above the hero
;       with no target;
;     - else: the hunter target (it rams it), or 36 above the hero with no target, then at the base speed (wings
;       ignored for that pass).
;   The target is the hunter's (the listed monster with the most hp; its entry zeroed), from the list the
;   monsters filled last pass: monsters list themselves while a hunter is held or the familiar lives.
;   The list (weapons.asm) holds world positions, so a target is where it was last pass, not shifted by the
;   camera's move.
; * Facing: the way it last stepped across; within 8 px of the hero's x it takes the hero's facing from his state
;   (states that face neither way keep the facing it had before this pass's step).
; * Frame 389 + (0 1 2 3 2 1)[anim] (+4 facing right): obj2 58-65, 32x24, in the fixed sprite bank; anim steps on
;   every other pass (h_half). Drawn after the monsters' effects (game.asm).
; * Marks $FF in the shot map, 2x2 cells from 8 px right and down of its top-left. A monster finding $FF
;   takes damage = fam_dmg and the familiar loses the monster's hp; below 0 it dies: a starburst at its
;   top-left + 4, no bank, not drawn.
; * Fires: with two or more weapons held and the fireball (weapon 2) among them, the fireball bank's volleys start
;   from it, (x + 8, y + 16) facing right or (x, y + 16) left, instead of the hero.
; * Lives on through deaths and levels: the level start and teleports put it 40 px above the hero; a
;   respawn leaves it where it is. A new game removes it (silently: engine.asm new_game).
; * Health objects past 24 energy: the excess * 32 to its energy (engine.asm heal_hero).
; Unlike the original it looks the same in world 4 too, and a continue never sets off a dead one's starburst.
;
; Test builds (make.sh ASMDEFS): FAMTEST a familiar at the level start (FAMWINGS=n wings, FAMCLAWS=n claws, FAMLOW
; energy 0, FAMWPN then a knife and the fireball picked up); FAMITEMS objects 39, 40, 41 and 0 (health) to the
; hero's right.

FAM_FRAME   equ 389
    IFNDEF FAMWINGS
        DEFINE FAMWINGS 0
    ENDIF
    IFNDEF FAMCLAWS
        DEFINE FAMCLAWS 0
    ENDIF

; ---- each pass: from wpn_pass (MMU6 = SHOT_PAGE), carry = a hunter target at DE = x, HL = y (world) ------
fam_pass:
        push af
        ld a,(fam_energy + 1)
        rla
        jr nc,.alive
        pop af
        ret                             ; none
.alive: pop af                          ; (carry: the target)
        ld a,(fam_speed)                ; kept: the way home runs at the base speed
        ld (fam_spd0),a
        ld a,(fam_bank)
        inc a                           ; (inc keeps the carry)
        jr z,.nob
        jr c,.ox                        ; a bank: at the target's height
        ld hl,(h_y)                     ; none: 36 above the hero
        ld de,-36
        add hl,de
.ox:    ld de,(h_x)                     ; over the hero
        jr .go
.nob:   jr c,.go                        ; no bank: at the target
        ld hl,(h_y)                     ; none: 36 above the hero, base speed
        ld de,-36
        add hl,de
        ld de,(h_x)
        xor a
        ld (fam_speed),a
.go:    ld (fam_tx),de
        ld (fam_ty),hl
        ld a,(fam_face)
        ld (fam_face0),a
        call fam_move
        ld hl,(h_x)                     ; within 8 px of the hero's x: his facing
        ld de,-8
        add hl,de
        ex de,hl
        ld hl,(fam_x)
        call cmp_signed
        jr c,.frame                     ; x < hx - 8
        ld hl,16
        add hl,de
        ld de,(fam_x)
        call cmp_signed
        jr c,.frame                     ; hx + 8 < x
        ld a,(h_st)
        cp 30
        jr nc,.frame                    ; (no such state)
        ld hl,fam_hface
        add hl,a
        ld a,(hl)
        or a
        jr nz,.f
        ld a,(fam_face0)
.f:     ld (fam_face),a
.frame: ld a,(fam_anim)                 ; frame 389 + (0 1 2 3 2 1)[anim], + 4 facing right
        ld hl,fam_atab
        add hl,a
        ld a,(fam_face)
        rla
        ld a,(hl)
        jr c,.l
        add a,4
.l:     ld hl,FAM_FRAME
        add hl,a
        ld (fam_frame),hl
        ld hl,(fam_x)                   ; the draw record
        ld (fam_dx),hl
        ld hl,(fam_y)
        ld (fam_dy),hl
        ld hl,(h_half)                  ; anim on every other pass (h_half is flipped later in
        ld a,h                          ; the pass, so the test here is the inverse)
        or l
        jr nz,.na
        ld a,(fam_anim)
        inc a
        cp 6
        jr c,.a
        xor a
.a:     ld (fam_anim),a
.na:    call fam_mark
        ld a,(fam_spd0)
        ld (fam_speed),a
        ret

; step the velocity toward (fam_tx, fam_ty), then move
fam_move:
        ld a,(fam_speed)
        cp 60
        jr c,.s
        ld a,60                         ; (keeps 2s + 3 in a byte)
.s:     add a,a
        add a,2
        ld (fam_maxy),a                 ; 2s + 2
        inc a
        ld (fam_maxx),a                 ; 2s + 3
        ld hl,(fam_x)
        ld de,(fam_tx)
        call cmp_signed
        jr c,.right
        jr nz,.left
        call rand16                     ; on the column: either way
        bit 0,l
        jr z,.left
.right: ld a,(fam_maxx)
        ld b,a
        ld a,(fam_vx)
        call fam_up
        ld (fam_vx),a
        ld a,1
        jr .face
.left:  ld a,(fam_maxx)
        neg
        ld b,a
        ld a,(fam_vx)
        call fam_down
        ld (fam_vx),a
        ld a,$ff
.face:  ld (fam_face),a
        ld hl,(fam_y)
        ld de,(fam_ty)
        call cmp_signed
        jr c,.dn
        jr nz,.upw
        call rand16
        bit 0,l
        jr z,.upw
.dn:    ld a,(fam_maxy)
        ld b,a
        ld a,(fam_vy)
        call fam_up
        jr .vy
.upw:   ld a,(fam_maxy)
        neg
        ld b,a
        ld a,(fam_vy)
        call fam_down
.vy:    ld (fam_vy),a
        ld hl,(fam_x)
        ld a,(fam_vx)
        call fam_add
        ld (fam_x),hl
        ld hl,(fam_y)
        ld a,(fam_vy)
        call fam_add
        ld (fam_y),hl
        ret

; A = v, B = max: unless v = max, v + 1, at most max (signed)
fam_up: cp b
        ret z
        inc a
        ld c,a
        xor $80
        ld e,a
        ld a,b
        xor $80
        cp e
        ld a,c
        ret nc
        ld a,b
        ret

; A = v, B = min: unless v = min, v - 1, at least min (signed)
fam_down:
        cp b
        ret z
        dec a
        ld c,a
        xor $80
        ld e,a
        ld a,b
        xor $80
        cp e
        ld a,c
        ret c
        ret z
        ld a,b
        ret

; HL += A (signed)
fam_add:
        ld e,a
        rla
        sbc a,a
        ld d,a
        add hl,de
        ret

; $FF into the shot map: 2x2 cells from (x + 8, y + 8), when the cell of (x, y) is in 48 .. 1499
fam_mark:
        nextreg $56,SHOT_PAGE
        ld hl,(fam_y)
        ld de,(c_y)
        or a
        sbc hl,de
        sra h
        rr l
        sra h
        rr l
        sra h
        rr l                            ; (sy >> 3) * 48
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        ld d,h
        ld e,l
        add hl,hl
        add hl,de
        push hl
        ld hl,(fam_x)
        ld de,(c_x)
        or a
        sbc hl,de
        sra h
        rr l
        sra h
        rr l
        sra h
        rr l
        pop de
        add hl,de
        ld de,100
        add hl,de                       ; the cell index
        ld de,48
        call cmp_signed
        ret c
        ld de,1500
        call cmp_signed
        ret nc
        ld de,$c000 + 49                ; GRID
        add hl,de
        ld (hl),$ff
        inc hl
        ld (hl),$ff
        ld de,47
        add hl,de
        ld (hl),$ff
        inc hl
        ld (hl),$ff
        ret

; ---- object 39 / 40 / 41 (A = the type): picked up or bought ------------------------
fam_item:
        cp 40
        jr z,.wings
        cp 41
        jr nz,fam_create
        ld hl,(fam_dmg)                 ; power claws: damage + 2
        inc hl
        inc hl
        ld (fam_dmg),hl
        ret
.wings: ld hl,fam_speed                 ; magic wings: + 1
        inc (hl)
        ret

; the familiar: a new one above the hero, or more energy and damage for the one there is
fam_create:
        ld hl,(fam_energy)
        bit 7,h
        jr nz,.new
        ld de,1000
        add hl,de
        ld (fam_energy),hl
        ld hl,(fam_dmg)
        inc hl
        ld (fam_dmg),hl
        ret
.new:   ld hl,(h_x)
        ld (fam_x),hl
        ld (fam_dx),hl
        ld hl,(h_y)
        ld de,-160
        add hl,de
        ld (fam_y),hl
        ld (fam_dy),hl
        ld hl,FAM_FRAME
        ld (fam_frame),hl
        xor a
        ld (fam_vx),a
        ld (fam_vy),a
        ld (fam_anim),a
        ld (fam_speed),a
        inc a
        ld (fam_face),a
        ld hl,1000
        ld (fam_energy),hl
        ld hl,4
        ld (fam_dmg),hl                 ; (shot_hit lists targets while it lives)
        ; fall through

; the bank it fires (also after every new weapon): with 2+ weapons held, the bank holding weapon 2 (the
; fireball; of several the first), else none
fam_bankset:
        ld a,(fam_energy + 1)
        rla
        ret c
        ld a,$ff
        ld (fam_bank),a
        ld hl,g_weapon
        ld bc,3 << 8
.n:     ld a,(hl)
        inc hl
        inc a
        jr z,.e
        inc c
.e:     djnz .n
        ld a,c
        cp 2
        ret c
        ld hl,g_weapon
.f:     ld a,(hl)
        cp 2
        jr z,.got
        inc hl
        inc b
        ld a,b
        cp 3
        jr c,.f
        ret
.got:   ld a,b
        ld (fam_bank),a
        ret

; ---- a monster hit its $FF cells: DE = the monster's hp. Carry: it died, HL = x + 4, DE = y + 4 for the
; caller's starburst (the caller has SHOT_PAGE mapped)
fam_hit:
        ld hl,(fam_energy)
        or a
        sbc hl,de
        ld (fam_energy),hl
        bit 7,h
        jr nz,.dead
        or a
        ret
.dead:  call fam_off
        ld hl,(fam_y)
        ld de,4
        add hl,de
        ex de,hl
        ld hl,(fam_x)
        inc hl
        inc hl
        inc hl
        inc hl
        scf
        ret

; no familiar: energy -1, no bank, not drawn
fam_off:
        ld hl,-1
        ld (fam_energy),hl
        ld (fam_frame),hl
        ld a,l
        ld (fam_bank),a
        ret

; ---- level start and teleports: 40 px above the hero, if it lives -------------------------------
fam_init:
    IFDEF FAMTEST
        ld a,(fam_energy + 1)           ; (test builds: a familiar at the level start, with FAMWINGS wings and
        rla                             ; FAMCLAWS claws)
        jr nc,fam_follow
        call fam_create
        ld a,FAMWINGS
        ld (fam_speed),a
        ld hl,4 + 2 * FAMCLAWS
        ld (fam_dmg),hl
      IFDEF FAMLOW
        ld hl,0                         ; (energy 0: it dies on its first monster)
        ld (fam_energy),hl
      ENDIF
      IFDEF FAMWPN
        xor a                           ; (and a knife and the fireball, picked up: the familiar fires bank 2)
        call x_weapon_pickup
        ld a,2
        call x_weapon_pickup
      ENDIF
    ENDIF
    IFDEF FAMITEMS
        ld b,0                          ; (test builds: objects 39, 40, 41 and 0 (health) to the hero's right)
.it:    push bc
        ld a,b
        add a,a
        add a,a
        add a,a
        add a,a
        add a,a
        add a,40
        ld hl,(h_x)
        add hl,a
        ld de,(h_y)
        ld a,b
        ld c,b
        ld b,0
        push hl
        ld hl,fam_titems
        add hl,bc
        ld a,(hl)
        pop hl
        call x_item_spawn
        pop bc
        inc b
        ld a,b
        cp 4
        jr c,.it
        jr fam_follow
fam_titems: db 39, 40, 41, 0
    ENDIF
fam_follow:
        ld a,(fam_energy + 1)
        rla
        ret c
        ld hl,(h_x)
        ld (fam_x),hl
        ld hl,(h_y)
        ld de,-40
        add hl,de
        ld (fam_y),hl
        ret

; ---- the draw (after the monsters' effects) ---------------------------------------------------------------------
fam_draw:
        ld bc,(fam_frame)
        bit 7,b
        ret nz
        ld hl,(fam_dx)
        ld de,(fam_dy)
        jp spr_add

; ---- data -------------------------------------------------------------------------------------------------------
fam_atab:   db 0, 1, 2, 3, 2, 1
fam_hface:  db -1, 1, 1, -1, 0, 1, -1, 0, -1, 1, 0, -1, 1, 0, 0  ; by hero state, 0 = keep
            db 0, 1, -1, 1, -1, 1, -1, 1, -1, 1, -1, 0, -1, 1, 0
fam_tx:     dw 0
fam_ty:     dw 0
fam_face0:  db 0
fam_spd0:   db 0
fam_maxx:   db 0
fam_maxy:   db 0
