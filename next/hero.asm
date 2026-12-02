; The hero: its states (walk, turn, jump, fall, ladders, fire), collision with the map, and the camera. One call
; of hero_update is one game pass. Firing itself is weapons.asm's (x_wpn_try, x_wpn_spawn_r/_l). test_hero.py
; checks it against a recording of the original game.
;
; The collision layer (page COLL_PAGE) is mapped at $E000 while the hero runs: cell (c, r) = $E000 + r*128 + c.

COLL_PAGE   equ 27
UP          equ 1
DOWN        equ 2
LEFT        equ 4
RIGHT       equ 8

; ---- entry -------------------------------------------------------------------------------------

; flip the half-rate toggles at the start of every pass, before the systems and the death sequence (not in the
; hero test, which supplies them)
hero_toggles:
        ld a,(h_test)
        or a
        ret nz
        ld hl,(h_half)
        ld a,h
        cpl
        ld h,a
        ld a,l
        cpl
        ld l,a
        ld (h_half),hl
        ld a,(h_alt)
        xor 1
        ld (h_alt),a
        ret

; one pass with input h_in
hero_update:
        nextreg $57,COLL_PAGE
        ld a,(g_hold)                   ; the shopkeeper (keeper.asm): 1 / 2 = RIGHT / LEFT until facing right /
        or a                            ; left, then no update; 3 = no update
        jr z,.disp
        cp 3
        ret z
        ld bc,RIGHT << 8 | 1
        dec a
        jr z,.f
        ld bc,LEFT << 8 | 0
.f:     ld a,(h_st)
        cp c
        ret z
        ld a,b
        ld (h_in),a
.disp:  ld a,(h_st)
        add a,a
        ld l,a
        ld h,0
        ld de,hero_states
        add hl,de
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        jp (hl)

hero_states:
        dw st_walk_left, st_walk_right, st_turn_lr, st_turn_rl, st_front, st_fire_right, st_fire_left, st_none
        dw st_jump_left, st_jump_right, st_fall10, st_fall11, st_fall12, st_ladder_down, st_ladder_up
        dw st_front_fall, st_land_right, st_land_left, st_crouch_right, st_crouch_left
        dw st_jfire_right, st_jfire_left, st_ffire_right, st_ffire_left, st_lfire_right, st_lfire_left
        dw st_back, st_back_left, st_back_right

st_none:
        ret

; -> A = sprite frame: the state's base + step (52/54/55 remapped)
hero_frame:
        ld a,(h_st)
        cp 5                            ; standing fire: base + fire_frames[counter]
        jr z,.fire
        cp 6
        jr nz,.nf
.fire:  ld e,a
        ld d,0
        ld hl,frame_base
        add hl,de
        ld b,(hl)
        ld a,(h_step)
        ld e,a
        ld hl,fire_frames
        add hl,de
        ld a,(hl)
        add a,b
        ret
.nf:    ld a,(h_st)
        ld e,a
        ld d,0
        ld hl,frame_base
        add hl,de
        ld a,(h_step)
        add a,(hl)
        cp 52
        jr nz,.f1
        ld a,25
.f1:    cp 54
        jr nz,.f2
        ld a,35
.f2:    cp 55
        ret nz
        ld a,38
        ret

fire_frames:
        db 2, 1, 0, 1, 2

frame_base:
        db 0, 11, 8, 8, 9, 19, 22, 9, 31, 29, 25, 55, 54, 25, 25, 25, 29, 31, 29, 31, 45, 48, 45, 48, 39, 42
        db 52, 51, 53

; ---- collision ---------------------------------------------------------------------------------

; h_cell = $E000 + (y >> 4) * 128 + (x >> 5): the cell under the top-left
get_cell:
        ld hl,(h_y)
        ld a,l
        and $f0
        ld l,a
        ld a,h
        and 3
        ld h,a
        add hl,hl
        add hl,hl
        add hl,hl
        ex de,hl
        ld hl,(h_x)
        add hl,hl
        add hl,hl
        add hl,hl
        ld a,h
        and 127
        ld l,a
        ld h,$e0
        add hl,de
        ld (h_cell),hl
        ret

; DE = offset (row * 128 + column) from h_cell -> A = cell
cell_at:
        ld hl,(h_cell)
        add hl,de
        ld a,(hl)
        ret

; carry set if standing on solid ground
on_ground:
        call get_cell
on_ground_nc:                           ; (with h_cell as it is)
        ld de,3 * 128
        call cell_at
        cp 1
        jp z,yes
        ld a,(h_x)
        and 31
        cp 8
        jp c,no
        ld de,3 * 128 + 1
        call cell_at
        cp 1
        jp z,yes
no:     or a
        ret
yes:    scf
        ret

; carry set if the head row is solid
head_blocked:
        call get_cell
        ld de,0
        call cell_at
        cp 1
        jp z,yes
        ld a,(h_x)
        and 31
        cp 8
        jp c,no
        ld de,1
        call cell_at
        cp 1
        jp z,yes
        jp no

; C = column offset (-1 / +1), B = 1 to add the 4th row when y & 15 -> carry set if any of the rows is solid
column_solid:
        call get_cell
        ld a,c
        ld e,a
        rla
        sbc a,a
        ld d,a
        ld hl,(h_cell)
        add hl,de
        ld de,128
        ld a,(hl)
        cp 1
        jp z,yes
        add hl,de
        ld a,(hl)
        cp 1
        jp z,yes
        add hl,de
        ld a,(hl)
        cp 1
        jp z,yes
        ld a,b
        or a
        jp z,no
        ld a,(h_y)
        and 15
        jp z,no
        add hl,de
        ld a,(hl)
        cp 1
        jp z,yes
        jp no

wall_left_walk:                         ; wall to the left at walking height (also the jump test)
        ld a,(h_x)
        and 31
        jp nz,no
        ld bc,$00ff
        jr column_solid

wall_right_walk:                        ; wall to the right at walking height (also the jump test)
        ld a,(h_x)
        and 31
        cp 8
        jp nc,no
        ld bc,$0001
        jr column_solid

wall_left_air:                          ; wall to the left in the air
        ld a,(h_x)
        and 31
        jp nz,no
        ld bc,$01ff
        jr column_solid

wall_right_fall:                        ; wall to the right while falling
        ld a,(h_x)
        and 31
        cp 8
        jr c,.t
        cp 28
        jp c,no
.t:     ld bc,$0101
        jr column_solid

; ---- small helpers -----------------------------------------------------------------------------

; HL = x & ~31 ; A = x & 31 kept in xa
x_align:
        ld hl,(h_x)
        ld a,l
        and $e0
        ld l,a
        ld (h_x),hl
        ret

x_next_col:                             ; x = (x + 32) & ~31
        ld hl,(h_x)
        ld de,32
        add hl,de
        ld (h_x),hl
        jr x_align

; A = new state, E = step: climb setup (face, pp, hl, hr cleared)
climb_init:
        ld (h_st),a
        ld d,0
        ld a,e
        ld (h_step),a
        rla
        sbc a,a
        ld (h_step + 1),a
        ld hl,0
        ld (h_face),hl
        ld (h_pp),hl
        ld (h_hl),hl
        ld (h_hr),hl
        ret

; A = state: start a fall (v, steer, fall, step = 0)
start_fall:
        ld (h_st),a
        ld hl,0
        ld (h_v),hl
        ld (h_steer),hl
        ld (h_fall),hl
        ld (h_step),hl
        ret

; A = state, D = step (signed byte)
set_st_step:
        ld (h_st),a
        ld a,d
        ld (h_step),a
        rla
        sbc a,a
        ld (h_step + 1),a
        ret

; x += A (signed)
add_x:  ld hl,(h_x)
add_sgn:
        ld e,a
        rla
        sbc a,a
        ld d,a
        add hl,de
        ret

; ---- states 0 / 1: stand and walk (facing left / right) ---------------------------------------

st_walk_left:
        call on_ground
        ld a,11
        jp nc,start_fall
        ld a,(h_in)
        bit 3,a                         ; right: turn
        jr z,.nr
        ld a,2
        ld d,0
        jp set_st_step
.nr:    bit 1,a
        jp nz,.down
        bit 0,a
        jr z,.left
        bit 2,a                         ; up+left: jump left
        jr z,.ladup
        ld a,8
        jp start_jump
.ladup: call ladder_above
        ret c                           ; climbing
.left:  call try_fire                   ; fire: state 6, counter 0
        jr nc,.nofire
        ld a,6
        ld d,0
        jp set_st_step
.nofire:
        ld a,(h_in)
        bit 2,a
        jr z,.up
        call wall_left_walk
        ret c
        ld a,-4
        call add_x
        ld (h_x),hl
        ld a,(h_step)
        cp 8
        jr c,.step
        ld a,4
        call add_x
        ld (h_x),hl
        ld a,7
.step:  inc a
        and 7
        ld (h_step),a
        xor a
        ld (h_step + 1),a
        ret
.up:    bit 0,a
        jr z,.idle
        ld a,26
        ld d,-1
        jp set_st_step
.idle:  ld hl,(h_step)
        ld a,h
        or l
        ret z
        ld hl,57
        ld (h_step),hl
        ret
.down:  call get_cell
        ld a,(h_x)
        and 31
        cp 12
        jr c,.d2
        ld de,3 * 128 + 1
        call cell_at
        cp 2
        jr nz,.d2
        ld a,(h_in)
        and LEFT | RIGHT
        jr nz,.crouch
        call x_next_col
        jr .climb
.d2:    ld a,(h_x)
        and 31
        cp 21
        jr nc,.crouch
        ld de,3 * 128
        call cell_at
        cp 2
        jr nz,.crouch
        call x_align
.climb: ld a,13
        ld e,26
        jp climb_init
.crouch:
        call x_inv_reset                ; (items.asm: the inventory search starts again)
        ld a,19
        ld d,0
        jp set_st_step

st_walk_right:
        call on_ground
        ld a,12
        jp nc,start_fall
        ld a,(h_in)
        bit 2,a                         ; left: turn
        jr z,.nl
        ld a,3
        ld d,2
        jp set_st_step
.nl:    bit 1,a
        jp nz,.down
        bit 0,a
        jr z,.right
        bit 3,a                         ; up+right: jump right
        jr z,.ladup
        ld a,9
        jp start_jump
.ladup: call ladder_above
        ret c
.right: call try_fire                   ; fire: state 5
        jr nc,.nofire
        ld a,5
        ld d,0
        jp set_st_step
.nofire:
        ld a,(h_in)
        bit 3,a
        jr z,.up
        call wall_right_walk
        ret c
        ld a,4
        call add_x
        ld (h_x),hl
        ld a,(h_step)
        cp 8
        jr c,.step
        ld a,-4
        call add_x
        ld (h_x),hl
        ld a,7
.step:  inc a
        and 7
        ld (h_step),a
        xor a
        ld (h_step + 1),a
        ret
.up:    bit 0,a
        jr z,.idle
        ld a,26
        ld d,1
        jp set_st_step
.idle:  ld hl,(h_step)
        ld a,h
        or l
        ret z
        ld hl,45
        ld (h_step),hl
        ret
.down:  call get_cell
        ld a,(h_x)
        and 31
        cp 12
        jr c,.d2
        ld de,3 * 128 + 1
        call cell_at
        cp 2
        jr nz,.d1
        call x_next_col
        jr .climb
.d1:    ld a,(h_x)
        and 31
        cp 21
        jr nc,.crouch
.d2:    ld a,(h_in)
        and LEFT | RIGHT
        jr nz,.crouch
        ld de,3 * 128
        call cell_at
        cp 2
        jr nz,.crouch
        call x_align
.climb: ld a,13
        ld e,28
        jp climb_init
.crouch:
        call x_inv_reset
        ld a,18
        ld d,0
        jp set_st_step

; up with no left/right: grab a ladder above -> carry set if it did. Step 26 (state 0) / 28 (state 1)
ladder_above:
        call get_cell
        ld a,(h_x)
        and 31
        cp 21
        jr nc,.next
        ld de,0
        call cell_at
        cp 2
        jr nz,.next
        call x_align
        jr .climb
.next:  ld a,(h_x)
        and 31
        cp 12
        jp c,no
        ld de,1
        call cell_at
        cp 2
        jp nz,no
        call x_next_col
.climb: ld a,(h_st)
        ld e,26
        or a
        jr z,.l
        ld e,28
.l:     ld a,14
        call climb_init
        scf
        ret

; A = 8 / 9: start a jump (jx = x, step = 0, ji = 0)
start_jump:
        ld d,0
        call set_st_step
        ld hl,(h_x)
        ld (h_jx),hl
        ld hl,0
        ld (h_ji),hl
        ret

; ---- turns, front view, back view ---------------------------------------------------------------

st_turn_lr:                             ; 2
        ld a,(h_in)
        bit 2,a
        jr z,.t
        ld a,3
        ld (h_st),a
        ret
.t:     ld a,(h_step)
        inc a
        ld (h_step),a
        cp 3
        ret c
        ld a,1
        ld d,6
        jp set_st_step

st_turn_rl:                             ; 3
        ld a,(h_in)
        bit 3,a
        jr z,.t
        ld a,2
        ld (h_st),a
        ret
.t:     ld hl,(h_step)
        dec hl
        ld (h_step),hl
        bit 7,h
        ret z
        xor a
        ld d,6
        jp set_st_step

st_front:                               ; 4
        ld a,(h_in)
        bit 3,a
        jr z,.nr
        ld a,2
        ld d,2
        jp set_st_step
.nr:    bit 2,a
        jr z,stand_or_fall
        ld a,3
        ld d,0
        jp set_st_step

st_front_fall:                          ; 15
stand_or_fall:
        call on_ground
        ret c
        ld a,12
        jp start_fall

st_back:                                ; 26
        ld hl,0
        ld (h_step),hl
        ld a,(h_in)
        bit 3,a
        jr z,.nr
        ld a,28
        ld (h_st),a
        ret
.nr:    bit 2,a
        jr z,.nl
        ld a,27
        ld (h_st),a
        ret
.nl:    bit 0,a
        jr z,stand_or_fall
        call get_cell
        ld a,(h_x)
        and 31
        cp 16
        jr c,.this
        ld de,1
        call cell_at
        cp 2
        ret nz
        ld de,128 + 1
        call cell_at
        cp 2
        ret nz
        call x_next_col
        jr .climb
.this:  ld de,0
        call cell_at
        cp 2
        jr z,.al
        ld de,128
        call cell_at
        cp 2
        ret nz
.al:    call x_align
.climb: ld a,14
        ld e,26
        jp climb_init

st_back_left:                           ; 27
        xor a
        ld d,2
        jp set_st_step

st_back_right:                          ; 28
        ld a,1
        ld d,2
        jp set_st_step

; ---- jumps (8 left, 9 right) --------------------------------------------------------------------

jump_table:
        dw 0, 0, 0, 0, 6, 6, 5, 4, 4, 3, 2, 1, 1, 0, -1, -1, -2, -3, -4, -4, -5, -6, -6     ; rise per pass, by h_ji

st_jump_left:
        ld a,(h_step)                     ; animation
        ld b,a
        ld a,(h_ji)
        cp 4
        ld a,b
        jr c,.early
        cp 13
        jr z,.six
        cp 0
        jr nz,.six
        ld a,5
        jr .stp
.early: cp 13
        jr z,.stp
        cp 0
        jr z,.stp
.six:   ld a,6
.stp:    ld (h_step),a
        xor a
        ld (h_step + 1),a
        ld a,(h_ji)                     ; horizontal
        cp 4
        jr c,.grab
        call wall_left_walk
        jr c,.grab
        ld a,-4
        call add_x
        ld (h_x),hl
.grab:  call jump_grab
        ret c
        xor a
        ld (j_mode),a
        ld a,17
        ld b,11
        jp jump_vertical

st_jump_right:
        ld a,(h_step)
        ld b,a
        ld a,(h_ji)
        cp 4
        ld a,b
        jr c,.early
        cp 12
        jr z,.five
        cp 0
        jr nz,.five
        ld a,4
        jr .stp
.early: cp 12
        jr z,.stp
        cp 0
        jr z,.stp
.five:  ld a,5
.stp:    ld (h_step),a
        xor a
        ld (h_step + 1),a
        ld a,(h_ji)
        cp 4
        jr c,.grab
        call wall_right_walk
        jr c,.grab
        ld a,4
        call add_x
        ld (h_x),hl
.grab:  call jump_grab
        ret c
        xor a
        ld (j_mode),a
        ld a,16
        ld b,12
        jp jump_vertical

; grab a ladder in the air: only if x != jx and x & 31 == 0 -> carry set if caught
jump_grab:
        ld hl,(h_x)
        ld de,(h_jx)
        or a
        sbc hl,de
        jp z,no
        ld a,(h_x)
        and 31
        jp nz,no
        call get_cell
        ld a,(h_in)
        bit 0,a
        jr z,.down
        ld de,0
        call cell_at
        cp 2
        jr nz,.down
        ld a,14
        jr .grab
.down:  ld a,(h_in)
        bit 1,a
        jp z,no
        ld de,0
        call cell_at
        cp 2
        jr z,.d
        ld de,128
        call cell_at
        cp 2
        jp nz,no
.d:     ld a,13
.grab:  push af
        call x_align
        ld a,(h_y)
        and $f8
        ld (h_y),a
        pop af
        ld e,2
        call climb_init
        scf
        ret

; A = landing state, B = fall state: the vertical part of a jump
jump_vertical:
        ld (j_land),a
        ld a,b
        ld (j_fall),a
        ld a,(h_ji)
        cp 22
        jr c,.move
        call on_ground
        jp c,.land
.move:  ld a,(h_ji)
        ld e,a
        ld d,0
        ld hl,jump_table
        add hl,de
        ld e,(hl)
        inc hl
        ld d,(hl)
        ld hl,(h_y)
        or a
        sbc hl,de
        ld a,(h_hijump)
        or a
        jr z,.once
        or a
        sbc hl,de
.once:  ld (h_y),hl
        call head_blocked
        jr nc,.nohead
        ld hl,(h_y)                     ; y = (y & ~15) + 16
        ld a,l
        and $f0
        ld l,a
        ld de,16
        add hl,de
        ld (h_y),hl
        ld a,(j_fall)
        jp start_fall
.nohead:
        ld a,(h_ji)
        cp 18
        jr c,.next
        call on_ground
        jr c,.land
.next:  ld a,(j_mode)
        or a
        jr nz,.fst
        ld a,(h_ji)                     ; 8 / 9: fire from h_ji 4 on: 21 / 20
        cp 4
        jr c,.step
        call try_fire
        jr nc,.step
        ld a,(h_ji)
        cp 44
        jr nc,.step
        ld a,(j_fall)
        neg
        add a,32                        ; 11 -> 21, 12 -> 20
        ld d,1
        call set_st_step
        ld a,1
        ld (h_jf),a
        ld a,(h_ji)
        add a,2
        ld (h_ji),a
        ret
.fst:   ld a,(h_step)                     ; 20 / 21: back to the jump at step 3, spawn at step 1
        cp 3
        jr c,.f1
        ld a,(j_fall)
        sub 3                           ; 11 -> 8 (step 6), 12 -> 9 (step 5)
        ld d,6
        cp 8
        jr z,.f8
        ld d,5
.f8:    call set_st_step
        jr .step
.f1:    cp 1
        jr nz,.step
        ld a,(j_fall)
        cp 11
        call z,x_wpn_spawn_l
        ld a,(j_fall)
        cp 12
        call z,x_wpn_spawn_r
.step:  ld a,(h_ji)
        add a,2
        ld (h_ji),a
        cp 46
        ret nz
        ld a,(j_fall)
        jp start_fall

.land:  ld a,(j_land)
        ld d,0
        call set_st_step
        ld a,(h_y)
        and $f0
        ld (h_y),a
        ld hl,0
        ld (h_land),hl
        ret

; 20 / 21: jump and fire right / left: step by jf_step, x +-4 (jump wall test), the jump's vertical part
st_jfire_right:
        call jf_step
        call wall_right_walk
        jr c,.v
        ld a,4
        call add_x
        ld (h_x),hl
.v:     ld a,1
        ld (j_mode),a
        ld a,16
        ld b,12
        jp jump_vertical

st_jfire_left:
        call jf_step
        call wall_left_walk
        jr c,.v
        ld a,-4
        call add_x
        ld (h_x),hl
.v:     ld a,1
        ld (j_mode),a
        ld a,17
        ld b,11
        jp jump_vertical

; the fire states' step: back one the first update (h_jf set at entry), then forward. B kept.
jf_step:  ld hl,(h_step)
        ld a,(h_jf)
        or a
        jr z,.inc
        xor a
        ld (h_jf),a
        dec hl
        jr .st
.inc:   inc hl
.st:    ld (h_step),hl
        ret

; carry set if fire is held and x_wpn_try armed a volley
try_fire:
        ld a,(key_fire)
        or a
        ret z
        jp x_wpn_try

; 5 / 6: standing fire right / left: counter in h_step, spawn at 3, frames 2,1,0,1,2; at 5 again if fire and
; x_wpn_try, else step 2 and state 1 / 0 runs now
st_fire_right:
        ld a,1
        jr fire_stand
st_fire_left:
        xor a
fire_stand:
        ld (f_side),a
        ld hl,(h_step)
        inc hl
        ld (h_step),hl
        ld a,l
        cp 3
        call z,spawn_side
        ld a,(h_step)
        cp 5
        ret c
        call try_fire
        jr nc,.end
        ld hl,0
        ld (h_step),hl
        ret
.end:   ld hl,2
        ld (h_step),hl
        ld a,(f_side)
        ld (h_st),a
        or a
        jp z,st_walk_left
        jp st_walk_right

spawn_side:
        ld a,(f_side)
        or a
        jp z,x_wpn_spawn_l
        jp x_wpn_spawn_r

; ---- falling (10 back view, 11 left, 12 right) ---------------------------------------------------

st_fall10:
        ld a,10
        jr fall_plain
st_fall11:
        ld a,11
        jr fall_plain
st_fall12:
        ld a,12
fall_plain:
        ld b,0
        jr falling
st_ffire_right:                         ; 22: falls as 12, lands as 12
        ld a,12
        jr fall_fire
st_ffire_left:                          ; 23: as 11
        ld a,11
fall_fire:
        ld b,a
        call jf_step
        ld a,b
        ld b,1
falling:
        ld (f_handler),a
        ld a,b
        ld (f_fire),a
        ld hl,(h_v)                     ; fall += v >> 2
        srl h
        rr l
        srl h
        rr l
        ex de,hl
        ld hl,(h_fall)
        add hl,de
        inc hl                          ; fall += 1
        ld (h_fall),hl
        ld a,(h_alt)                   ; v = min(v + 1, 10) on the passes where h_alt is 0
        or a
        jr nz,.nov
        ld a,(h_v)
        cp 10
        jr nc,.nov
        inc a
        ld (h_v),a
.nov:   ld hl,(h_y)                     ; y += 4 + v
        ld de,(h_v)
        add hl,de
        ld de,4
        add hl,de
        ld (h_y),hl
        ld a,(f_fire)                   ; 22 / 23 test the ground at the cell from before the steer
        or a
        jr z,.steer
        call get_cell
        ld hl,(h_cell)
        ld (f_cell),hl
.steer: ld a,(h_in)                     ; air steer
        bit 2,a
        jr z,.nl
        ld a,11
        ld (h_st),a
        ld a,(h_steer)
        cp 3
        jr nc,.nl
        call wall_left_air
        jr c,.nl
        ld a,-4
        call add_x
        ld (h_x),hl
        ld hl,h_steer
        inc (hl)
.nl:    ld a,(h_in)
        bit 3,a
        jr z,.nr
        ld a,12
        ld (h_st),a
        ld a,(h_steer)
        cp 3
        jr nc,.nr
        call wall_right_fall
        jr c,.nr
        ld a,4
        call add_x
        ld (h_x),hl
        ld hl,h_steer
        inc (hl)
.nr:    ld a,(f_fire)
        or a
        jr nz,.ground
        ld a,(f_handler)
        cp 10
        jr z,.ground
        ld hl,0
        ld (h_step),hl
.ground:
        ld a,(f_fire)
        or a
        jr z,.og
        ld hl,(f_cell)
        ld (h_cell),hl
        call on_ground_nc
        jr .og2
.og:    call on_ground
.og2:   jr nc,.air
        ld a,(f_handler)
        cp 10
        jr nz,.side
        ld a,16                         ; 10: right unless facing left
        ld hl,(h_face)
        bit 7,h
        jr z,.ls
        ld a,17
        jr .ls
.side:  cp 11
        ld a,17
        jr z,.lr
        ld a,16
.lr:    ld hl,0
        ld (h_land),hl
.ls:    ld (h_st),a
        ld a,(h_y)
        and $f0
        ld (h_y),a
        ld hl,0
        ld (h_step),hl
        ret
.air:   ld a,(f_fire)                   ; in the air
        or a
        jr nz,.ff
        ld a,(f_handler)                ; 11 / 12: fire -> 23 / 22, step 1
        cp 10
        ret z
        call try_fire
        ret nc
        ld a,(f_handler)
        neg
        add a,34
        ld d,1
        call set_st_step
        ld a,1
        ld (h_jf),a
        ret
.ff:    ld a,(h_step)                     ; 22 / 23: step 3 -> 12 / 11; step 1 -> spawn
        cp 3
        jr z,.back
        cp 1
        ret nz
        ld a,(f_handler)
        cp 11
        jp z,x_wpn_spawn_l
        jp x_wpn_spawn_r
.back:  ld a,(f_handler)
        ld d,0
        jp set_st_step

; ---- landing (16 right, 17 left), crouch (18 right, 19 left) ------------------------------------

st_land_right:
        ld b,1
        jr landing
st_land_left:
        ld b,0
landing:
        ld hl,(h_land)
        ld a,h
        or l
        jr nz,.count
        inc hl
        ld (h_land),hl
        ret
.count: ld hl,(h_fall)
        ld de,4
        or a
        sbc hl,de
        ld (h_fall),hl
        bit 7,h
        ret z
        ld a,b
        ld d,2
        jp set_st_step

st_crouch_right:
        ld b,1
        jr crouch
st_crouch_left:
        ld b,0
crouch: ld a,(h_in)
        bit 1,a
        jr z,.up
        ld hl,1
        ld (h_step),hl
        jp x_inv_crouch                 ; (items.asm: pick up, cycle, drop)
.up:    call x_inv_stand                ; standing up drops the selected item
        ld hl,(h_step)
        dec hl
        ld (h_step),hl
        bit 7,h
        ret z
        ld a,b
        ld d,2
        jp set_st_step

; ---- ladders (13 down, 14 up), at half rate (h_half) ----------------------------------------------

; the shared animation step: h_step runs 1,2,3,2,1,2,...
pingpong:
        ld hl,0
        ld (h_hl),hl
        ld (h_hr),hl
        ld a,(h_pp)
        or a
        jr nz,.back
        ld hl,(h_step)
        inc hl
        ld (h_step),hl
        ld a,l
        cp 4
        ret c
        ld hl,(h_pp)
        ld a,h
        cpl
        ld h,a
        ld a,l
        cpl
        ld l,a
        ld (h_pp),hl
        ld hl,(h_step)
        dec hl
        ld (h_step),hl
.back:  ld hl,(h_step)
        dec hl
        ld (h_step),hl
        ld a,h
        or l
        ret nz
        inc hl
        ld (h_step),hl
        ld hl,(h_pp)
        ld a,h
        cpl
        ld h,a
        ld a,l
        cpl
        ld l,a
        ld (h_pp),hl
        jr pingpong

climb_down_step:
        call pingpong
        ld hl,(h_y)
        ld de,6
        add hl,de
        ld (h_y),hl
        call get_cell
        ld de,3 * 128
        call cell_at
        cp 1
        jr nz,.on
        ld a,(h_y)
        and $f0
        ld (h_y),a
        ld a,26
        ld d,0
        jp set_st_step
.on:    ld de,2 * 128
        call cell_at
        cp 2
        ret z
        ld de,3 * 128
        call cell_at
        cp 2
        ret z
        ld a,10
        jp start_fall

climb_up_step:
        call pingpong
        ld hl,(h_y)
        ld (h_sy),hl
        ld de,-6
        add hl,de
        ld (h_y),hl
        call get_cell
        ld de,128
        call cell_at
        cp 2
        ret z
        ld de,-128
        call cell_at
        cp 2
        ret z
        ld hl,(h_climb_step)
        ld (h_step),hl
        ld hl,(h_sy)
        ld (h_y),hl
        ret

; left/right on a ladder. B = 1 to reset hr when it passes 2 (state 14)
; -> carry set if it acted (jumped off or stepped off)
ladder_sides:
        ld a,(h_in)
        bit 3,a
        jr z,.left
        ld a,(key_fire)                 ; right + fire: face right, to the fire test
        or a
        jr z,.rnf
        ld hl,1
        ld (h_face),hl
        jp no
.rnf:   ld a,(h_in)
        bit 0,a
        jr z,.rdown
        ld a,9
        call start_jump
        ld a,12
        ld (h_step),a
        scf
        ret
.rdown: bit 1,a
        jr z,.left
        ld hl,0
        ld (h_hl),hl
        ld hl,(h_hr)
        inc hl
        ld (h_hr),hl
        ld a,l
        cp 3
        jr c,.left
        ld a,b
        or a
        jr z,.rtest
        ld hl,0
        ld (h_hr),hl
.rtest: push bc
        ld bc,$0101
        call column_solid
        pop bc
        jr c,.left
        ld a,1
        ld d,6
        call set_st_step
        ld a,8
        call add_x
        ld (h_x),hl
        jr .yup
.left:  ld a,(h_in)
        bit 2,a
        jp z,no
        ld a,(key_fire)                 ; left + fire: face left
        or a
        jr z,.lnf
        ld hl,-1
        ld (h_face),hl
        jp no
.lnf:   ld a,(h_in)
        bit 0,a
        jr z,.ldown
        ld a,8
        call start_jump
        ld a,13
        ld (h_step),a
        scf
        ret
.ldown: bit 1,a
        jp z,no
        ld hl,0
        ld (h_hr),hl
        ld hl,(h_hl)
        inc hl
        ld (h_hl),hl
        ld a,l
        cp 3
        jp c,no
        ld bc,$01ff
        call column_solid
        jp c,no
        xor a
        ld d,6
        call set_st_step
        ld a,-8
        call add_x
        ld (h_x),hl
.yup:   ld hl,(h_y)
        ld de,-4
        add hl,de
        ld (h_y),hl
        scf
        ret

clear_hl_hr:
        ld hl,0
        ld (h_hl),hl
        ld (h_hr),hl
        ret

flip_pp:
        ld hl,(h_pp)
        ld a,h
        cpl
        ld h,a
        ld a,l
        cpl
        ld l,a
        ld (h_pp),hl
        jr clear_hl_hr

st_ladder_down:                         ; 13
        ld hl,(h_half)
        ld a,h
        or l
        ret z
        ld a,(h_step)
        cp 20
        jr c,.n
        ld hl,0
        ld (h_step),hl
        jp climb_down_step
.n:     ld a,(h_in)
        cp DOWN
        jp z,climb_down_step
        and LEFT | RIGHT
        call z,clear_hl_hr
        ld b,0
        call ladder_sides
        ret c
        call ladder_fire
        ret c
        ld a,(h_in)
        bit 0,a
        ret z
        call flip_pp
        ld a,14
        ld (h_st),a
        ret

st_ladder_up:                           ; 14
        ld hl,(h_half)
        ld a,h
        or l
        ret z
        ld a,(h_step)
        cp 20
        jr c,.n
        ld hl,0
        ld (h_step),hl
        jp climb_up_step
.n:     ld hl,(h_step)
        ld (h_climb_step),hl
        ld a,(h_in)
        cp UP
        jp z,climb_up_step
        and LEFT | RIGHT
        call z,clear_hl_hr
        ld b,1
        call ladder_sides
        ret c
        call ladder_fire
        ret c
        ld a,(h_in)
        bit 1,a
        ret z
        call flip_pp
        ld a,13
        ld (h_st),a
        ret

; fire on a ladder with a facing: y and step saved, y - 4 on an even step, state 24 / 25 -> carry set
ladder_fire:
        ld a,(key_fire)
        or a
        ret z
        ld hl,(h_face)
        ld a,h
        or l
        jr nz,.f
        ld hl,(h_lastdir)               ; fire alone (the original needs left or right with it): the way last walked
        ld (h_face),hl
.f:     call x_wpn_try
        ret nc
        ld hl,(h_y)
        ld (h_fy),hl
        ld hl,(h_step)
        ld (h_lfire_step),hl
        bit 0,l
        jr nz,.odd
        ld hl,(h_y)
        ld de,-4
        add hl,de
        ld (h_y),hl
.odd:   ld a,(h_face + 1)
        rla
        ld a,24
        adc a,0                         ; 25 facing left
        ld d,0
        call set_st_step
        scf
        ret

; 24 / 25: ladder fire right / left: spawn at step 1, back to 14 at step 3 with y and step restored
; (an odd saved step becomes 3 / 1)
st_lfire_right:
        ld hl,1
        ld b,3
        jr lfire
st_lfire_left:
        ld hl,-1
        ld b,1
lfire:  ld (h_face),hl
        ld hl,(h_step)
        inc hl
        ld (h_step),hl
        ld a,l
        cp 1
        jr nz,.n
        push bc
        ld a,b
        cp 3
        call z,x_wpn_spawn_r
        ld a,b
        cp 1
        call z,x_wpn_spawn_l
        pop bc
.n:     ld a,(h_step)
        cp 3
        ret c
        ld a,14
        ld (h_st),a
        ld hl,(h_lfire_step)
        bit 0,l
        jr z,.e
        ld l,b
        ld h,0
.e:     ld (h_step),hl
        ld hl,(h_fy)
        ld (h_y),hl
        ret

; ---- camera follow (every pass) ---------------------------------------------------------------

; c_x, c_y: the game camera, a 320x192 view as in the original; moves toward the hero
camera_follow:
        ld hl,(h_x)                     ; dx = x - cam x
        ld de,(c_x)
        or a
        sbc hl,de
        ld de,81
        call cmp_signed                 ; dx <= 80: cam x -= 4
        jr nc,.r
        ld hl,(c_x)
        ld de,-4
        add hl,de
        bit 7,h
        jr z,.sx
        ld hl,0
        jr .sx
.r:     ld hl,(h_x)
        ld de,(c_x)
        or a
        sbc hl,de
        ld de,208
        call cmp_signed
        jr c,.y
        ld hl,(c_x)
        ld de,4
        add hl,de
        ld de,3777
        call cmp_signed
        jr c,.sx
        ld hl,3776
.sx:    ld (c_x),hl
.y:     ld hl,(h_y)                     ; dy = y - cam y
        ld de,(c_y)
        or a
        sbc hl,de
        push hl
        ld de,113
        call cmp_signed
        pop hl
        jr c,.up
        ld de,-112                      ; cam y += max(1, (dy - 112) >> 1), cap 832
        add hl,de
        sra h
        rr l
        ld a,h
        or l
        jr nz,.d1
        inc hl
.d1:    ld de,(c_y)
        add hl,de
        ld de,833
        call cmp_signed
        jr c,.sy
        ld hl,832
        jr .sy
.up:    push hl
        ld de,32
        call cmp_signed
        pop hl
        ret nc
        ex de,hl                        ; cam y -= max(1, (32 - dy) >> 1), floor 0
        ld hl,32
        or a
        sbc hl,de
        sra h
        rr l
        ld a,h
        or l
        jr nz,.u1
        inc hl
.u1:    ex de,hl
        ld hl,(c_y)
        or a
        sbc hl,de
        bit 7,h
        jr z,.sy
        ld hl,0
.sy:    ld (c_y),hl
        ret

; HL, DE signed -> carry set if HL < DE (HL kept)
cmp_signed:
        push hl
        ld a,h
        xor d
        jp m,.diff
        sbc hl,de                       ; (carry clear from xor)
        pop hl
        ret
.diff:  pop hl
        bit 7,h
        scf
        ret nz
        or a
        ret

; cam = hero - (144, 72), clamped to 0..3776 / 0..832
camera_centre:
        ld hl,(h_x)
        ld de,-144
        add hl,de
        bit 7,h
        jr z,.x1
        ld hl,0
.x1:    ld de,3777
        call cmp_signed
        jr c,.x2
        ld hl,3776
.x2:    ld (c_x),hl
        ld hl,(h_y)
        ld de,-72
        add hl,de
        bit 7,h
        jr z,.y1
        ld hl,0
.y1:    ld de,833
        call cmp_signed
        jr c,.y2
        ld hl,832
.y2:    ld (c_y),hl
        ret

; ---- jump buffer (not in the original) ----------------------------------------------------------
; In the original a jump (up + left / right) happens only if the keys are down on the very pass the hero can take
; it (states 0 / 1, the end of a standing shot 5 / 6, a ladder's active pass 13 / 14), so a press a little early
; or between two passes is lost. Here a new press of up + left or up + right is kept for JB_TICKS of the pass
; clock (18 a pass, 6 a frame at 50 Hz, 5 at 60): that pass and the next three. It counts on the first of those
; passes where the hero stands or walks facing that way (or ends a standing shot that way), or hangs on the
; ladder it was pressed on, and none of up, down or the other way is held then: up still held does it anyway,
; down or the other way means a change of mind. In those states up + a direction is always a jump, never a climb.
; A jump that starts (h_ji 0 in state 8 / 9) uses it up.
        IFDEF JB_OFF
JB_TICKS    equ 0                       ; (a test build: no buffer, as the original)
        ELSE
JB_TICKS    equ 72
        ENDIF

; each display frame (and each pass in the hero test): A = the keys as h_in, B = this frame's ticks
jb_frame:
        and UP | LEFT | RIGHT
        cp UP | LEFT
        jr z,.combo
        cp UP | RIGHT
        jr z,.combo
        xor a
.combo: ld hl,jb_prev
        ld c,(hl)
        ld (hl),a
        or a
        jr z,.count
        cp c
        jr z,.count                     ; (still held)
        and LEFT | RIGHT
        ld (jb_dir),a
        ld a,JB_TICKS
        ld (jb_t),a
        ld a,(h_st)                     ; pressed on a ladder (13 / 14, or firing from one, 24 / 25)?
        ld c,1
        cp 13
        jr z,.l
        cp 14
        jr z,.l
        cp 24
        jr z,.l
        cp 25
        jr z,.l
        dec c
.l:     ld a,c
        ld (jb_lad),a
        ret
.count: ld a,(jb_t)
        sub b
        jr nc,.t
        xor a
.t:     ld (jb_t),a
        ret

; at a pass: A = the pass's keys -> A with up + the buffered way added if the press counts now (above)
jb_apply:
        ld c,a
        ld a,(jb_t)
        or a
        ld a,c
        ret z
        ld a,(jb_dir)
        ld b,a
        xor UP | DOWN | LEFT | RIGHT    ; up, down or the other way held: the keys as they are
        and c
        ld a,c
        ret nz
        ld a,(h_st)
        cp 13
        jr z,.lad
        cp 14
        jr z,.lad
        ld e,LEFT
        or a
        jr z,.face
        cp 6
        jr z,.face
        ld e,RIGHT
        cp 1
        jr z,.face
        cp 5
        ld a,c
        ret nz
.face:  ld a,e
        cp b
        ld a,c
        ret nz
        jr .go
.lad:   ld a,(jb_lad)
        or a
        ld a,c
        ret z
.go:    or b
        or UP
        ret

; after the hero's pass: a jump began (either way), so the press is used
jb_after:
        ld a,(h_st)
        sub 8
        cp 2
        ret nc
        ld a,(h_ji)
        or a
        ret nz
        ld (jb_t),a
        ret

; ---- state --------------------------------------------------------------------------------------

; logged in this order by the test build (14 words, then half and alt are inputs)
h_vars:
h_st:   dw 4                    ; state, an index into hero_states
h_step:   dw 0                    ; the state's step: animation frame or counter
h_x:    dw 64                   ; top-left of the 32x48 frame
h_y:    dw 944
h_land: dw 0                    ; landing: 0 on its first pass
h_fall: dw 0                    ; fall length; the landing takes it down 4 a pass
h_jx:   dw 0                    ; x where the jump began
h_steer: dw 0                   ; air steers so far in this fall (3 at most)
h_hl:   dw 0                    ; passes of left + down on a ladder (3: step off)
h_hr:   dw 0                    ; the same, right
h_v:    dw 0                    ; fall speed (10 at most)
h_ji:   dw 0                    ; jump index, 2 a pass (jump_table)
h_face: dw 0                    ; ladder facing: 1 right, -1 left, 0 none
h_pp:   dw 0                    ; ladder animation going back (pingpong)
H_VARS_SIZE equ $ - h_vars
h_climb_step:  dw 0                    ; step saved by a climb up
h_sy:   dw 0                    ; y saved by a climb up
h_hijump: db 0                  ; != 0: high jump (pickup; not set yet)
h_lastdir: dw 1                 ; +1 / -1: the last of right / left held
h_half: dw 0                    ; 0 / -1, flipped every pass: half-rate moves
h_alt: db 0                    ; 0 / 1, flipped every pass
h_in:   db 0                    ; this pass's keys (UP DOWN LEFT RIGHT)
h_test: db 0                    ; set by the test build
h_cell: dw 0                    ; the cell under the top-left (get_cell)
j_land: db 0
j_mode: db 0                    ; 0 jump (8/9), 1 jump + fire (20/21)
h_jf:   db 0                    ; set on a fire state's first update (jf_step)
h_fy:   dw 0                    ; y saved by a ladder shot
h_lfire_step:  dw 0                    ; step saved by a ladder shot
f_side: db 0
f_fire: db 0
f_cell: dw 0
j_fall: db 0
f_handler: db 0
c_x:    dw 0                    ; the camera (camera_follow)
c_y:    dw 0
jb_t:   db 0                    ; the jump buffer (jb_frame): ticks left, 0 = none
jb_dir: db 0                    ; LEFT / RIGHT
jb_prev: db 0                   ; last frame's up + left / up + right (0 neither)
jb_lad: db 0                    ; 1: pressed on a ladder
