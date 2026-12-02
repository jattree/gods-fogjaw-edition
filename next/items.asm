; Items: placement list, activity window, fall and bounce, touch-collect, power-ups, chests, drops, sparkles, the
; inventory (crouch + fire).
;
; The item list is in ITEM_PAGE (engine.md), mapped at $C000 (MMU6) while this code runs: 200 records of 8 bytes,
; x (word), y (word), type (0-131 object type, 192+n weapon n, $FF empty), active (in the activity window), fall
; state ($FF falling / testing, 0-23 bounce step, 24 resting), spare. ITEM_VIS: the active collectable
; items for the monsters' targeting: count, then 20 x (x word, y word, type).
; Object types (objects.00N, page LT_OBJ, raw big-endian, 48 bytes each: +0 frame, +4 class, +6 value, +8 name,
; +24 description) are read through MMU7.
;
; Entry points: items_init, items_pass, item_spawn (HL = x, DE = y, A = type), item_drop (HL = x, DE = y, A = drop
; code: >= 11 object type code-11, < 11 weapon code), inv_reset / inv_crouch / inv_stand (the hero's crouch states).

ITEMS       equ $c000
ITEM_N      equ 200
ITEM_VIS    equ $c700
ITEM_DRAW_MAX equ 20                    ; sprites a pass for items (leave room for the hero and monsters)

; ---- level start ---------------------------------------------------------------------------------------------
items_init:
        ld a,$ff                        ; no lever swinging
        ld (it_lev_step),a
        nextreg $56,ITEM_PAGE
        ld hl,ITEMS                     ; all empty
        ld b,ITEM_N
.clr:   ld (hl),0
        inc hl
        ld (hl),0
        inc hl
        ld (hl),0
        inc hl
        ld (hl),0
        inc hl
        ld (hl),$ff
        inc hl
        ld (hl),0
        inc hl
        ld (hl),$ff
        inc hl
        ld (hl),0
        inc hl
        djnz .clr
        ld a,LT_TAIL                    ; placements: 200 x (x, y, type) big-endian words
        nextreg $57,a
        ld hl,$e000
        ld ix,ITEMS
        ld b,ITEM_N
.pl:    ld d,(hl)                       ; x
        inc hl
        ld e,(hl)
        inc hl
        ld (ix + 0),e
        ld (ix + 1),d
        ld d,(hl)                       ; y
        inc hl
        ld e,(hl)
        inc hl
        ld (ix + 2),e
        ld (ix + 3),d
        ld a,(hl)                       ; type: high byte $FF = none
        inc hl
        ld c,(hl)
        inc hl
        inc a
        jr z,.none
        dec a
        jr nz,.none                     ; (>= 256: not a type)
        ld a,c
        cp 203
        jr nc,.none
        ld (ix + 4),a
.none:  ld de,8
        add ix,de
        djnz .pl
        call it_sort
        ld hl,$8000                     ; (the window refreshed on the first pass)
        ld (it_lx),hl
        ld hl,it_seen                   ; nothing announced yet, no toss, no particles, no sparkles
        ld de,it_seen + 1
        ld bc,it_end - it_seen - 1
        ld (hl),0
        ldir
        ld a,$ff
        ld (it_toss + 4),a
        ld hl,it_parts + 6
        ld b,10
.zp:    ld (hl),a
        ld de,7
        add hl,de
        djnz .zp
        xor a
        ld (inv_flags),a
        ret

; sort the list, levers first (level start and the b map): 199 passes of a bubble over the 199 pairs
; (i, i+1): swap when i is empty or a weapon pickup; else not when i+1 is empty or a weapon, or i is class 3 / 5;
; else swap when i+1 is class 3 / 5. Levers and scenery end up first (drawn behind), empties and weapon pickups at
; the back: the order the monsters' item list (first entry: the wave B thief's target) and drawing follow.
it_sort:
        ld e,0                          ; each type's rank first: 0 lever / scenery (class 3, 5), 1 another object,
        ld hl,it_rank                   ; 2 empty or a weapon pickup
.r:     push de
        push hl
        ld a,e
        ld c,2
        cp 192
        jr nc,.rs
        call obj_class
        ld a,c
        ld c,0
        cp 3
        jr z,.rs
        cp 5
        jr z,.rs
        inc c
.rs:    pop hl
        ld (hl),c
        inc hl
        pop de
        inc e
        jr nz,.r
        ld b,199
.o:     push bc
        ld ix,ITEMS
        ld b,199
.i:     ld hl,it_rank
        ld a,(ix + 4)
        add hl,a
        ld a,(hl)
        cp 2
        jr z,.swap                      ; i empty or a weapon: swap
        ld c,a
        ld hl,it_rank
        ld a,(ix + 12)
        add hl,a
        ld a,(hl)
        cp 2
        jr z,.next                      ; i+1 empty or a weapon: not
        dec c
        jp m,.next                      ; i a lever / scenery: not
        or a
        jr nz,.next                     ; i+1 not a lever / scenery: not
.swap:  push bc
        push ix
        pop hl
        ld d,h
        ld e,l
        ld a,8
        add de,a
        ld b,8
.sw:    ld a,(de)
        ld c,(hl)
        ld (hl),a
        ld a,c
        ld (de),a
        inc hl
        inc de
        djnz .sw
        pop bc
.next:  ld de,8
        add ix,de
        djnz .i
        pop bc
        djnz .o
        ret

; ---- each pass ----------------------------------------------------------------------------------------------------
items_pass:
        nextreg $56,ITEM_PAGE
        call it_counters
        xor a
        ld (it_drawn),a
        ld (ITEM_VIS),a
        call it_window
        ld ix,ITEMS
        ld b,ITEM_N
.it:    push bc
        ld a,(ix + 4)
        cp $ff
        jr z,.next
        ld a,(ix + 5)
        or a
        jr z,.next
        call it_update
.next:  ld bc,8
        add ix,bc
        pop bc
        djnz .it
        call it_toss_pass
        call it_parts_pass
        jp it_sparkles

; the activity window, refreshed only when the camera x is a multiple of 32 (once, until it leaves it)
; or when the camera y has moved since the last refresh by a distance with bit 5 set; a camera jump of 64 or more
; also refreshes it (level start, teleports, the b map). Items
; dropped or spawned outside it stay active until a refresh
it_window:
        ld a,(c_x)
        and 31
        jr z,.x0
        xor a
        ld (it_dce),a
        jr .dy
.x0:    ld a,(it_dce)
        or a
        jr z,it_window_now
.dy:    ld hl,(c_y)
        ld de,(it_ly)
        call .abs
        bit 5,l
        jr nz,it_window_now
        call .far
        jr nc,it_window_now
        ld hl,(c_x)
        ld de,(it_lx)
        call .abs
        call .far
        ret c
        jr it_window_now
.abs:   or a                            ; HL = |HL - DE|
        sbc hl,de
        bit 7,h
        ret z
        ex de,hl
        ld hl,0
        or a
        sbc hl,de
        ret
.far:   ld a,h                          ; carry if HL < 64
        or a
        ret nz
        ld a,l
        cp 64
        ret

; the window now: x in [cx-64, cx+384], y in [cy-48, cy+240], cx = c_x & ~31, cy = c_y & ~15; items entering it
; start falling again (fall state $FF)
it_window_now:
        ld a,1
        ld (it_dce),a
        ld hl,(c_y)
        ld (it_ly),hl
        ld hl,(c_x)
        ld (it_lx),hl
        ld hl,(c_x)
        ld a,l
        and $e0
        ld l,a
        ld de,-64
        add hl,de
        ld (it_wx0),hl
        ld de,64 + 384
        add hl,de
        ld (it_wx1),hl
        ld hl,(c_y)
        ld a,l
        and $f0
        ld l,a
        ld de,-48
        add hl,de
        ld (it_wy0),hl
        ld de,48 + 240
        add hl,de
        ld (it_wy1),hl
        ld ix,ITEMS
        ld b,ITEM_N
.w:     ld a,(ix + 4)
        cp $ff
        jr z,.wn
        ld l,(ix + 0)
        ld h,(ix + 1)
        ld de,(it_wx0)
        call it_signed_ge               ; x >= wx0
        jr c,.out
        ex de,hl
        ld hl,(it_wx1)
        call it_signed_ge               ; wx1 >= x
        jr c,.out
        ld l,(ix + 2)
        ld h,(ix + 3)
        ld de,(it_wy0)
        call it_signed_ge
        jr c,.out
        ex de,hl
        ld hl,(it_wy1)
        call it_signed_ge
        jr c,.out
        ld a,(ix + 5)
        or a
        jr nz,.wn
        ld (ix + 5),1
        ld (ix + 6),$ff
        jr .wn
.out:   ld (ix + 5),0
.wn:    ld de,8
        add ix,de
        djnz .w
        ret

; carry if HL < DE (signed)
it_signed_ge:
        push hl
        or a
        sbc hl,de
        ld a,h
        pop hl
        jp po,.nv                       ; no overflow: the sign of the difference decides
        xor $80
.nv:    rla
        ret

; IX = an active item: fall, bounce, draw, touch
it_update:
        ld a,(ix + 4)
        call obj_class                  ; C = class (weapons: 0)
        ld a,c
        ld (it_class),a
        cp 3
        jr nc,.drawn                    ; classes 3-5 never move
        call it_fall
        ld a,(ix + 4)                   ; it may have fallen out of the level
        cp $ff
        ret z
.drawn: ld a,(it_class)
        cp 4
        jr nz,.draw
        ld l,(ix + 0)                   ; class 4: the waves module may hatch it (a bat, a spore plant)
        ld h,(ix + 1)
        ld e,(ix + 2)
        ld d,(ix + 3)
        ld a,(ix + 4)
        call x_wav_hatch
        jp c,it_remove
.draw:  call it_draw
        ld a,(it_class)
        cp 4
        jp z,it_hazard
        cp 3
        ret nc
        call it_visible                 ; for the monsters' targeting
        call it_touch
        ret nc
        jp it_collect

; fall / bounce
it_fall:
        ld a,(ix + 6)
        cp 24
        jr nc,.test                     ; $FF or 24
        ld e,a                          ; bounce step: y += BOUNCE_DY[step]
        ld d,0
        ld hl,it_bounce_dy
        add hl,de
        ld a,(hl)
        ld e,a
        rla
        sbc a,a
        ld d,a
        ld l,(ix + 2)
        ld h,(ix + 3)
        add hl,de
        ld (ix + 2),l
        ld (ix + 3),h
        ld a,(ix + 6)                   ; bounce sounds at steps 9, 16, 21 (22, 23, 24)
        ld c,22
        cp 9
        jr z,.snd
        inc c
        cp 16
        jr z,.snd
        inc c
        cp 21
        jr nz,.st
.snd:   ld a,c
        ld c,5
        ld l,(ix + 0)                   ; (panned at the item)
        ld h,(ix + 1)
        call sfx_at
.st:    inc (ix + 6)
        ret
.test:  ld l,(ix + 0)                   ; supported = (BL==1 and AL!=1 and AR!=1) or (BL!=1 and BR==1 and AR!=1)
        ld h,(ix + 1)
        ld e,(ix + 2)
        ld d,(ix + 3)
        call coll_at                    ; AL: the row the item is in (left edge)
        ld (it_al),a
        push hl
        ld bc,15
        add hl,bc
        call coll_at                    ; AR
        ld (it_ar),a
        ex de,hl
        ld bc,16
        add hl,bc
        ex de,hl
        call coll_at                    ; BR: the row below
        ld (it_br),a
        pop hl
        call coll_at                    ; BL
        ld c,a
        ld a,(it_ar)
        dec a
        jr z,.fall
        ld a,c
        dec a
        jr nz,.right
        ld a,(it_al)
        dec a
        jr z,.fall
        jr .sup
.right: ld a,(it_br)
        dec a
        jr nz,.fall
.sup:   ld a,(ix + 2)                   ; supported, and y on a 16-line boundary (y & 12 == 0)
        and 12
        jr nz,.fall
        ld a,(ix + 2)
        and $fc
        ld (ix + 2),a
        ld a,(ix + 6)
        cp 24
        ret z                           ; resting
        ld (ix + 6),0                   ; landed: bounce
        ld a,21
        ld c,5
        ld l,(ix + 0)                   ; (panned at the item)
        ld h,(ix + 1)
        jp sfx_at
.fall:  ld l,(ix + 2)                   ; y += 4, aligned to 4
        ld h,(ix + 3)
        ld de,4
        add hl,de
        ld a,l
        and $fc
        ld l,a
        ld (ix + 2),l
        ld (ix + 3),h
        ld (ix + 6),$ff
        ld a,h                          ; y >= 1024: gone
        cp 4
        ret c
        ld (ix + 4),$ff
        ld (ix + 5),0
        ret

; draw it (frame 170 + type; weapon pickups 302 + n; the animated ones from it_anims),
; at most ITEM_DRAW_MAX a pass
it_draw:
        ld a,(it_drawn)
        cp ITEM_DRAW_MAX
        ret nc
        inc a
        ld (it_drawn),a
        ld l,(ix + 0)
        ld h,(ix + 1)
        ld e,(ix + 2)
        ld d,(ix + 3)
        ld a,(ix + 4)
        cp 192
        jr c,.obj
        sub 192                         ; a weapon pickup: 302 + n
        ld c,a
        ld b,0
        push hl
        ld hl,302
        add hl,bc
        ld b,h
        ld c,l
        pop hl
        jp spr_add
.obj:   push hl
        ld hl,it_anims                  ; (type, kind, table) a row
.look:  ld a,(hl)
        cp $ff
        jr z,.plain
        cp (ix + 4)
        jr z,.found
        inc hl
        inc hl
        inc hl
        inc hl
        jr .look
.found: inc hl
        ld a,(hl)                       ; kind
        inc hl
        ld c,(hl)
        inc hl
        ld b,(hl)                       ; BC -> its frames
        pop hl
        or a
        jp z,it_d_potion
        dec a
        jp z,it_d_stone
        dec a
        jp z,it_d_high
        dec a
        jp z,it_d_flame
        dec a
        jp z,it_d_torch
        dec a
        jp z,it_d_spike50
        dec a
        jp z,it_d_spike117
        jp it_d_cycle6
.plain: pop hl
        ld a,(ix + 4)
        call it_lever_frame             ; (a lever being pulled: its swing)
        ret c
it_d_frame:                             ; A = type: frame 170 + A
        ld c,a
        ld b,0
        push hl
        ld hl,170
        add hl,bc
        ld b,h
        ld c,l
        pop hl
        jp spr_add

; BC -> a word table, A = index: BC = the frame
it_d_pick:
        add a,a
        add a,c
        ld c,a
        adc a,b
        sub c
        ld b,a
        ld a,(bc)
        push af
        inc bc
        ld a,(bc)
        ld b,a
        pop af
        ld c,a
        ret

it_d_potion:                              ; the shop potion: (253, 433 .. 436)[it_potion]
        ld a,(it_potion)
        call it_d_pick
        jp spr_add
it_d_stone:                             ; the teleport stone: 224, or 402 + it_stone when it_stone != 0
        ld a,(it_stone)
        or a
        ld bc,224
        jr z,.s
        ld c,a
        ld b,0
        push hl
        ld hl,402
        add hl,bc
        ld b,h
        ld c,l
        pop hl
.s:     jp spr_add
it_d_high:                              ; the gem, the big chest: [it_gem], 8 px higher
        ld a,(it_gem)
        call it_d_pick
        push hl
        ex de,hl
        ld de,-8
        add hl,de
        ex de,hl
        pop hl
        jp spr_add
it_d_flame:                             ; 55, 81: the base, then its flame [(screen x / 32 + it_gem) & 3] 16 px above
        push bc
        push hl
        push de
        ld a,(ix + 4)
        call it_d_frame
        pop de
        pop hl
        pop bc
        call it_d_phase
        call it_d_pick
        push hl
        ex de,hl
        ld de,-16
        add hl,de
        ex de,hl
        pop hl
        jp spr_add
it_d_torch:                             ; 82: the frame [(screen x / 32 + it_gem) & 3]
        call it_d_phase
        call it_d_pick
        jp spr_add
it_d_cycle6:                              ; 130: (300, 421 .. 425)[it_cycle6], 32 x 32
        ld a,(it_cycle6)
        call it_d_pick
        jp spr_add

; -> A = ((x - camera x) / 32 + it_gem) & 3
it_d_phase:
        push hl
        push de
        ld de,(c_x)
        or a
        sbc hl,de
        ex de,hl                        ; / 32, signed (the barrel shifter)
        push bc
        ld b,5
        bsra de,b
        pop bc
        ex de,hl
        ld a,(it_gem)
        add a,l
        and 3
        pop de
        pop hl
        ret

; the rising spikes: h = it_spike_cnt & 15, counted back down when bit 4 is set; the pole (h + 1 lines of the
; frame from its line 16) at y + 31 - h, the turning head 16 above it
it_d_spike50:
        ld a,(it_head50)                  ; head (220's top, 313, 314, 315)[it_head50]
        call it_d_pick
        ld (it_head),bc
        ld bc,SPK_FIRST
        jr it_d_spike
it_d_spike117:
        ld a,(it_cycle6)                  ; head (287's top, 416 .. 420)[it_cycle6]
        call it_d_pick
        ld (it_head),bc
        ld bc,SPK_FIRST + 16
it_d_spike:                             ; HL = x, DE = y, BC = the poles' first frame
        call it_spike_h
        push hl
        ld l,a
        ld h,0
        add hl,bc
        ld b,h
        ld c,l                          ; the pole of height h
        pop hl
        push hl
        push de
        ex de,hl
        ld a,31                         ; at y + 31 - h
        call .down
        ex de,hl
        call spr_add
        pop de
        pop hl
        ex de,hl
        ld a,15                         ; the head at y + 15 - h
        call .down
        ex de,hl
        ld bc,(it_head)
        jp spr_add
.down:  push bc                         ; HL += A - h
        ld bc,(it_h)
        sub c
        ld c,a
        ld b,0
        add hl,bc
        pop bc
        ret

; -> A = the spikes' height now (0-15), also in it_h
it_spike_h:
        ld a,(it_spike_cnt)
        bit 4,a
        jr z,.u
        cpl
.u:     and 15
        ld (it_h),a
        ret

; IX = a lever: if it is the one being pulled, draw its swing (the world's 5 frames, it_lev_tab) and step it;
; carry if drawn. (A = type, HL / DE = x / y kept)
it_lever_frame:
        push af
        ld a,(it_lev_step)
        or a
        jp m,.no
        push hl
        push ix
        pop hl
        ld bc,(it_lev_item)
        or a
        sbc hl,bc
        pop hl
        jr nz,.no
        pop af
        push hl
        ld a,(g_level)                  ; table + (world - 1) * 10 + step * 2
        dec a
        ld c,a
        add a,a
        add a,a
        add a,c
        ld c,a
        ld a,(it_lev_step)
        add a,c
        ld bc,it_lev_tab
        call it_d_pick
        pop hl
        call spr_add
        ld a,(it_lev_step)              ; on: the switch flips at step 3, done after 5
        inc a
        ld (it_lev_step),a
        cp 3
        call z,it_lev_flip
        ld a,(it_lev_step)
        cp 5
        jr nz,.d
        ld a,$ff
        ld (it_lev_step),a
.d:     scf
        ret
.no:    pop af
        or a
        ret

; append it to ITEM_VIS: every active class 0-2 item and weapon pickup, on screen or not, in list order, the first
; 20 (no screen test; the monsters' targeting works with what the activity window holds)
it_visible:
        ld a,(ITEM_VIS)
        cp 20
        ret nc
        ld a,(ITEM_VIS)
        ld e,a
        inc a
        ld (ITEM_VIS),a
        ld d,0
        ld h,d
        ld l,e
        add hl,hl
        add hl,hl
        add hl,de                       ; 5 * n
        ld de,ITEM_VIS + 1
        add hl,de
        ld a,(ix + 0)
        ld (hl),a
        inc hl
        ld a,(ix + 1)
        ld (hl),a
        inc hl
        ld a,(ix + 2)
        ld (hl),a
        inc hl
        ld a,(ix + 3)
        ld (hl),a
        inc hl
        ld a,(ix + 4)
        ld (hl),a
        ret

; carry if the item touches the hero: centre (x+8, y+8) in [hx-4, hx+36] x [hy-4, hy+52]
it_touch:
        ld a,(g_dying)
        or a
        ret nz                          ; (NC)
        ld l,(ix + 0)                   ; x + 8 - (hx - 4) in [0, 40]
        ld h,(ix + 1)
        ld de,12
        add hl,de
        ld de,(h_x)
        or a
        sbc hl,de
        jr c,.no
        ld de,41
        sbc hl,de
        jr nc,.no
        ld l,(ix + 2)                   ; y + 8 - (hy - 4) in [0, 56]
        ld h,(ix + 3)
        ld de,12
        add hl,de
        ld de,(h_y)
        or a
        sbc hl,de
        jr c,.no
        ld de,57
        sbc hl,de
        ret                             ; carry: inside
.no:    or a
        ret

; ---- collecting ---------------------------------------------------------------------------------------------------
it_collect:
        ld a,(ix + 4)
        cp 192
        jr c,.obj
        sub 192                         ; weapon pickup
        push af
        call it_remove
        call it_sparkle_here
        ld a,6
        ld c,6
        call sfx
        pop af
        jp x_weapon_pickup
.obj:   ld a,(it_class)
        or a
        jr z,it_powerup
        dec a
        ret nz                          ; class 2: crouch + fire only
        ld a,(ix + 4)                   ; treasure; 12-17 are chests (even closed, odd open)
        cp 12
        jr c,.loot
        cp 18
        jr nc,.loot
        bit 0,a
        ret nz                          ; open chest: nothing
        sub 12                          ; key = 21 + (type - 12) / 2
        srl a
        add a,21
        call inv_find                   ; HL -> its slot, or NC
        ret nc
        ld (hl),$ff
        ld a,(ix + 4)
        or 1
        ld (ix + 4),a                   ; opened: stays in the world
        ld a,28
        ld c,5
        call sfx
        call it_value_gold
        jp it_chest_burst
.loot:  call it_announce
        call it_value_gold
        ld a,6
        ld c,6
        call sfx
        call it_sparkle_here
        jp it_remove

; gold += value, score += value / 8
it_value_gold:
        ld a,(ix + 4)
        call obj_value                  ; HL = value
        push hl
        ld de,(g_gold)
        add hl,de
        ld (g_gold),hl
        jr nc,.g
        ld hl,(g_gold + 2)
        inc hl
        ld (g_gold + 2),hl
.g:     pop hl
        srl h
        rr l
        srl h
        rr l
        srl h
        rr l
        jp score_add

; class 0: the handler by type
it_powerup:
        ld a,(ix + 4)
        push af
        call it_announce
        call it_remove
        call it_sparkle_here
        ld a,6
        ld c,6
        call sfx
        pop af
        ld hl,it_handlers
.h:     ld c,(hl)                       ; (type, routine) until $FF
        inc c
        ret z
        dec c
        inc hl
        ld e,(hl)
        inc hl
        ld d,(hl)
        inc hl
        cp c
        jr nz,.h
        ex de,hl
        jp (hl)

it_handlers:
        db 0
        dw .h0
        db 35
        dw .h35
        db 70
        dw .h70
        db 71
        dw .h71
        db 72
        dw .h72
        db 2
        dw .h2
        db 3
        dw .h3
        db 37
        dw .h37
        db 38
        dw .h38
        db 42
        dw .h42
        db 44
        dw .h44
        db 47
        dw .h47
        db 51
        dw .h51
        db 52
        dw .h52
        db 53
        dw .h53
        db 83
        dw .h83
        db 69
        dw .h69
        db 54
        dw .h54
        db 39                           ; the familiar, magic wings, power claws (familiar.asm)
        dw fam_item
        db 40
        dw fam_item
        db 41
        dw fam_item
        db $ff
.h0:    ld a,25                         ; health: +12
        ld c,55
        call sfx
        ld a,12
        jp heal_hero
.h35:   ld a,26                         ; health: +24
        ld c,55
        call sfx
        ld a,24
        jp heal_hero
.h70:   ld a,2                          ; food
        jp heal_hero
.h71:   ld a,4
        jp heal_hero
.h72:   ld a,3
        jp heal_hero
.h2:    ld a,1                          ; power potions: +1 / +2 to every weapon
        jp x_wpn_power_up
.h3:    ld a,2
        jp x_wpn_power_up
.h37:   ld a,1                          ; shield: half damage
        ld (g_halfdmg),a
        ret
.h38:   jp x_wpn_shield                 ; shield: invulnerability, 255 passes (the weapons module's orbit)
.h42:   ld a,27                         ; extra life
        ld c,55
        call sfx
        ld hl,g_lives
        inc (hl)
        ld hl,g_hud
        set 1,(hl)
        ret
.h44:   ld hl,170                       ; freeze aliens 170 passes
        ld (g_freeze),hl
        ret
.h47:   ld a,1                          ; giant jump
        ld (h_hijump),a
        ret
.h51:   xor a                           ; weapon arc: standard / intense / wide
        jp x_wpn_spread
.h52:   ld a,1
        jp x_wpn_spread
.h53:   ld a,2
        jp x_wpn_spread
.h83:   ld a,1                          ; shop potion: the shopkeeper (logic module runs the shop)
        ld (g_shop_req),a
        ret
.h69:   jp it_tablet
.h54:   jp it_teleport

; the teleport stone (type 54): level 2's a half with the stone's x in 1472..1600 goes to
; $202E whatever the table says; else its x in the level's teleport table (calfils +6000: 30 x (stone x, dest x, dest y))
; gives (dest x >> 5) << 8 | dest y >> 4; else the next word of the level's stone list. The logic module places the hero
; at the pass's end (x_teleport)
it_teleport:
        ld e,(ix + 0)                   ; DE = the stone's x
        ld d,(ix + 1)
        ld a,(g_level)
        cp 2
        jr nz,.tab
        ld a,(g_half)
        or a
        jr nz,.tab
        ld hl,-1472
        add hl,de
        ld bc,129
        or a
        sbc hl,bc
        jr nc,.tab
        ld de,$202e
        or a
        jp x_teleport
.tab:   xor a
        ld (it_cnt),a
        ld hl,6000
.f:     call it_alf_word
        ld a,c
        cp e
        jr nz,.n
        ld a,b
        cp d
        jr z,.got
.n:     ld bc,6
        add hl,bc
        ld a,(it_cnt)
        inc a
        ld (it_cnt),a
        cp 30
        jr c,.f
        scf                             ; (not found: the list)
        jp x_teleport
.got:   inc hl                          ; dest x >> 5: the column
        inc hl
        call it_alf_word
        ld a,b
        ld b,5
.sx:    srl a
        rr c
        djnz .sx
        ld d,c
        inc hl                          ; dest y >> 4: the row
        inc hl
        call it_alf_word
        ld a,b
        ld b,4
.sy:    sra a
        rr c
        djnz .sy
        ld e,c
        or a
        jp x_teleport

; HL = offset in calfils -> BC = the big-endian word there (B high, C low); HL kept
it_alf_word:
        push hl
        call it_alf_byte
        ld b,a
        pop hl
        push hl
        inc hl
        call it_alf_byte
        ld c,a
        pop hl
        ret

; a tablet: the hint whose x (calfils +7000: 40 words) is the tablet's, its text (+7080: 40 x 40 bytes) in the
; message bar, "HINT ..." at priority 100
it_tablet:
        ld e,(ix + 0)
        ld d,(ix + 1)
        ld b,40
        ld hl,7000
.f:     push hl
        call it_alf_byte
        ld c,a
        pop hl
        push hl
        inc hl
        call it_alf_byte
        pop hl
        cp e
        jr nz,.n
        ld a,c
        cp d
        jr z,.got
.n:     inc hl
        inc hl
        djnz .f
        ret
.got:   ld a,40                         ; hint k = 40 - B: text at 7080 + 40 k
        sub b
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl                       ; 8k
        ld d,h
        ld e,l
        add hl,hl
        add hl,hl                       ; 32k
        add hl,de                       ; 40k
        ld de,7080
        add hl,de
        ld de,msg_buf
        ld bc,it_hint_pre
.p:     ld a,(bc)
        or a
        jr z,.t
        ld (de),a
        inc bc
        inc de
        jr .p
.t:     ld b,40
.c:     push hl
        call it_alf_byte
        pop hl
        or a
        jr z,.e
        ld (de),a
        inc hl
        inc de
        djnz .c
.e:     xor a
        ld (de),a
        ld hl,msg_buf
        ld a,100
        jp msg_post

; HL = offset in calfils (pages LT_ALF, LT_ALF+1) -> A = its byte (MMU7)
it_alf_byte:
        ld a,h
        cp $20
        ld a,LT_ALF
        jr c,.p0
        inc a
        res 5,h
.p0:    nextreg $57,a
        ld a,h
        or $e0
        ld h,a
        ld a,(hl)
        ret

it_hint_pre: db "HINT  ", 0

; ---- hazards (class 4): spikes 50 / 117 hurt 2 a pass while their head's top-middle (x + 8, y + 15 - h) is in
; the hero's [hx, hx+32] x [hy, hy+40]; 130 while (x + 16, y + 16) is in [hx-4, hx+36] x [hy-8, hy+56] ---
it_hazard:
        ld a,(g_dying)
        or a
        ret nz
        ld a,(ix + 4)
        cp 130
        jr z,.h130
        cp 50
        jr z,.sp
        cp 117
        ret nz
.sp:    call it_spike_h
        ld c,a
        ld l,(ix + 2)                   ; y + 15 - h
        ld h,(ix + 3)
        ld a,15
        sub c
        ld e,a
        ld d,0
        add hl,de
        ld de,(h_y)
        or a
        sbc hl,de
        ret c
        ld de,41
        sbc hl,de
        ret nc
        ld l,(ix + 0)                   ; x + 8
        ld h,(ix + 1)
        ld de,8
        add hl,de
        ld de,(h_x)
        or a
        sbc hl,de
        ret c
        ld de,33
        sbc hl,de
        ret nc
        jr .hurt
.h130:  ld l,(ix + 2)                   ; y + 16 in [hy - 8, hy + 56]
        ld h,(ix + 3)
        ld de,16 + 8
        add hl,de
        ld de,(h_y)
        or a
        sbc hl,de
        ret c
        ld de,65
        sbc hl,de
        ret nc
        ld l,(ix + 0)                   ; x + 16 in [hx - 4, hx + 36]
        ld h,(ix + 1)
        ld de,16 + 4
        add hl,de
        ld de,(h_x)
        or a
        sbc hl,de
        ret c
        ld de,41
        sbc hl,de
        ret nc
.hurt:  ld a,2
        jp hurt_hero

; the counters, once a pass before the items
it_counters:
        ld hl,it_spike_cnt
        inc (hl)
        ld a,(hl)
        and 31
        ld (hl),a
        ld a,(h_half)
        or a
        jr z,.nhalf
        ld hl,it_head50
        inc (hl)
        ld a,(hl)
        and 3
        ld (hl),a
        ld hl,it_gem
        inc (hl)
        ld a,(hl)
        and 3
        ld (hl),a
        jr .e0
.nhalf:  ld hl,it_potion
        inc (hl)
        ld a,(hl)
        cp 5
        jr c,.e0
        ld (hl),0
.e0:    ld hl,it_cycle6
        inc (hl)
        ld a,(hl)
        cp 6
        jr c,.de
        ld (hl),0
.de:    ld hl,it_stone
        inc (hl)
        ld a,(hl)
        and 7
        ld (hl),a
        ret

; the animated types: type, kind (0 [it_potion], 1 stone, 2 [it_gem] 8 higher, 3 base + flame, 4 [flame phase],
; 5 spike 50, 6 spike 117, 7 [it_cycle6]), its frames
it_anims:
        db 83, 0
        dw it_f83
        db 54, 1
        dw 0
        db 109, 2
        dw it_f109
        db 110, 2
        dw it_f110
        db 55, 3
        dw it_f55
        db 81, 3
        dw it_f81
        db 82, 4
        dw it_f82
        db 50, 5
        dw it_f50
        db 117, 6
        dw it_f117
        db 130, 7
        dw it_f130
        db $ff
SPK_FIRST   equ 128                     ; sprites.py SPIKE_FIRST: poles 128 + h / 144 + h, heads alone 160 / 161
it_f83:     dw 253, 433, 434, 435, 436
it_f109:    dw 279, 397, 398, 399
it_f110:    dw 280, 400, 401, 402
it_f55:     dw 316, 317, 318, 317
it_f81:     dw 324, 325, 326, 325
it_f82:     dw 252, 327, 328, 327
it_f50:     dw SPK_FIRST + 32, 313, 314, 315
it_f117:    dw SPK_FIRST + 33, 416, 417, 418, 419, 420
it_f130:    dw 300, 421, 422, 423, 424, 425
it_lev_tab: dw 410, 411, 289, 411, 410, 329, 330, 233, 330, 329 ; (worlds 1-4)
            dw 412, 413, 291, 413, 412, 414, 415, 293, 415, 414

; step 3 of a lever's swing: its switch bit flips
it_lev_flip:
        nextreg $57,LT_ALF
        ld hl,(it_lev_sw)
        ld a,(hl)
        xor 1
        ld (hl),a
        ret

; ---- helpers ---------------------------------------------------------------------------------------------------

it_remove:
        ld (ix + 4),$ff
        ld (ix + 5),0
        ret

; A = type -> C = class (weapon pickups: 0); HL -> the object record (MMU7 = LT_OBJ)
obj_class:
        ld c,0
        cp 192
        ret nc
        call obj_rec
        inc hl
        inc hl
        inc hl
        inc hl
        inc hl
        ld c,(hl)                       ; +5: class (low byte of the word at +4)
        ret

; A = type -> HL = value (word at +6)
obj_value:
        ld hl,0
        cp 192
        ret nc
        call obj_rec
        ld de,6
        add hl,de
        ld d,(hl)
        inc hl
        ld e,(hl)
        ex de,hl
        ret

; A = type -> HL -> its 48-byte record in MMU7
obj_rec:
        push de
        nextreg $57,LT_OBJ
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl                       ; 16 t
        ld d,h
        ld e,l
        add hl,hl                       ; 32 t
        add hl,de                       ; 48 t
        ld de,$e000
        add hl,de
        pop de
        ret

; the first time a type is collected on this level: its name and description in the message bar
it_announce:
        ld a,(ix + 4)
        cp 192
        ret nc
        ld e,a
        srl a
        srl a
        srl a
        ld hl,it_seen
        add a,l
        ld l,a
        jr nc,.b
        inc h
.b:     ld a,e
        and 7
        ld b,a
        ld a,1
        jr z,.got
.sh:    rlca
        djnz .sh
.got:   ld b,a                          ; B = 1 << (type & 7)
        and (hl)
        ret nz
        ld a,(hl)
        or b
        ld (hl),a
        ld a,e
; A = type: its name in the message bar now: "<17> NAME <17> DESCRIPTION <17> Value 00000  <17>"
; (no description part when it is empty, no value part when the value is 0), priority 25; <17> is the font's diamond
it_name_msg:
        push ix
        call obj_rec                    ; HL -> the record (+8 name 16, +24 description 24, +6 value word)
        ld de,msg_buf
        call .dia
        push hl
        ld bc,8
        add hl,bc
        ld b,16
        call it_copytrim
        pop hl
        call .sdia
        push hl
        ld bc,24
        add hl,bc
        ld a,(hl)
        cp ' ' + 1
        jr c,.nd
        ld b,24
        call it_copytrim
        call .sdia
.nd:    pop hl
        ld bc,6                         ; the value (big-endian)
        add hl,bc
        ld a,(hl)
        inc hl
        ld l,(hl)
        ld h,a
        or l
        jr z,.end
        push hl
        ld hl,it_t_value
.v:     ld a,(hl)
        or a
        jr z,.vd
        ld (de),a
        inc hl
        inc de
        jr .v
.vd:    pop hl
        ld ix,it_pow                    ; 5 digits, leading zeros kept
.p:     ld c,(ix + 0)
        ld b,(ix + 1)
        ld a,'0' - 1
.s:     inc a
        or a
        sbc hl,bc
        jr nc,.s
        add hl,bc
        ld (de),a
        inc de
        inc ix
        inc ix
        ld a,c
        dec a
        or b
        jr nz,.p
        ld a,' '
        ld (de),a
        inc de
        ld (de),a
        inc de
        ld a,17
        ld (de),a
        inc de
.end:   xor a
        ld (de),a
        pop ix
        ld hl,msg_buf
        ld a,25
        jp msg_post
.sdia:  ld a,' '                        ; " <17> "
        ld (de),a
        inc de
.dia:   ld a,17                         ; "<17> "
        ld (de),a
        inc de
        ld a,' '
        ld (de),a
        inc de
        ret

it_t_value: db "Value ", 0
it_pow:     dw 10000, 1000, 100, 10, 1

; copy up to B chars from HL to DE, stopping at a 0, then drop trailing spaces; HL ends B past where it began
it_copytrim:
        push hl
        push bc
.c:     ld a,(hl)
        or a
        jr z,.e
        ld (de),a
        inc hl
        inc de
        djnz .c
.e:     pop bc
        pop hl
        ld c,b
        ld b,0
        add hl,bc
.t:     dec de
        ld a,(de)
        cp ' '
        jr z,.t
        inc de
        ret

; ---- spawning, drops, chests --------------------------------------------------------------------------------------

; HL = x, DE = y, A = type: into the first free slot, falling
item_spawn:
        push ix
        push af
        nextreg $56,ITEM_PAGE
        ld ix,ITEMS
        ld b,ITEM_N
.f:     ld a,(ix + 4)
        cp $ff
        jr z,.got
        push de
        ld de,8
        add ix,de
        pop de
        djnz .f
        pop af
        pop ix
        ret
.got:   pop af
        ld (ix + 0),l
        ld (ix + 1),h
        ld (ix + 2),e
        ld (ix + 3),d
        ld (ix + 4),a
        ld a,(it_act)
        ld (ix + 5),a
        ld (ix + 6),$ff
        pop ix
        ret

; the same, the item inactive until the window takes it in again (a bat turned back into an item)
item_spawn_off:
        push af
        xor a
        ld (it_act),a
        pop af
        call item_spawn
        push af
        ld a,1
        ld (it_act),a
        pop af
        ret

; HL = x, DE = y, A = drop code: code 61 (spike) placed at once, otherwise tossed up (one at a time)
item_drop:
        cp 11
        jr c,.wpn
        sub 11                          ; object type
        jr .t
.wpn:   add a,192                       ; weapon pickup
.t:     cp 50
        jr nz,.toss
        ld b,a
        ld a,e
        and $f0
        ld e,a
        ld a,b
        jr item_spawn
.toss:  ld b,a
        ld a,(it_toss + 4)
        cp $ff
        ld a,b
        jr nz,item_spawn                ; one in flight already: placed at once
        ld (it_toss),hl
        ld (it_toss + 2),de
        ld (it_toss + 4),a
        ld a,-6
        ld (it_toss + 5),a
        ret

it_toss_pass:
        ld a,(it_toss + 4)
        cp $ff
        ret z
        ld a,(it_toss + 5)              ; y += dy; dy += 1; placed when dy reaches 4 (10 passes, an arc)
        ld e,a
        rla
        sbc a,a
        ld d,a
        ld hl,(it_toss + 2)
        add hl,de
        ld (it_toss + 2),hl
        ld a,(it_toss + 5)
        inc a
        ld (it_toss + 5),a
        cp 4
        jr z,.place
        ld a,(it_toss + 4)
        ld c,a
        ld b,0
        ld hl,170
        cp 192
        jr c,.o
        ld hl,302 - 192
.o:     add hl,bc
        ld b,h
        ld c,l
        ld hl,(it_toss)
        ld de,(it_toss + 2)
        jp spr_add
.place: ld hl,(it_toss)
        ld de,(it_toss + 2)
        ld a,(it_toss + 4)
        call item_spawn
        ld a,$ff
        ld (it_toss + 4),a
        ret

; a chest opens: 10 items fly out (types from it_burst by chest kind)
it_chest_burst:
        ld a,(ix + 4)
        sub 12
        srl a                           ; 0 gold, 1 steel, 2 iron
        ld e,a
        add a,a
        add a,a
        add a,e
        add a,a                         ; *10
        ld e,a
        ld d,0
        ld hl,it_burst
        add hl,de
        ld (it_bsrc),hl
        ld iy,it_parts
        ld b,10
.p:     push bc
        ld l,(ix + 0)
        ld h,(ix + 1)
        ld (iy + 0),l
        ld (iy + 1),h
        ld l,(ix + 2)
        ld h,(ix + 3)
        ld (iy + 2),l
        ld (iy + 3),h
        call rand16                     ; dx = +-(1..8), dy = -(3..10)
        ld a,l
        and 7
        inc a
        bit 3,h
        jr z,.r
        neg
.r:     ld (iy + 4),a
        ld a,h
        and 7
        add a,3
        neg
        ld (iy + 5),a
        ld hl,(it_bsrc)
        ld a,(hl)
        inc hl
        ld (it_bsrc),hl
        ld (iy + 6),a
        ld de,7
        add iy,de
        pop bc
        djnz .p
        ret

; particles: x += dx, y += dy, dy += 1 (max 4), dx toward 0; at dy 4 and dx 0 they become items
it_parts_pass:
        ld iy,it_parts
        ld b,10
.p:     push bc
        ld a,(iy + 6)
        cp $ff
        jp z,.n
        ld a,(iy + 4)
        ld e,a
        rla
        sbc a,a
        ld d,a
        ld l,(iy + 0)
        ld h,(iy + 1)
        add hl,de
        ld (iy + 0),l
        ld (iy + 1),h
        ld a,(iy + 5)
        ld e,a
        rla
        sbc a,a
        ld d,a
        ld l,(iy + 2)
        ld h,(iy + 3)
        add hl,de
        ld (iy + 2),l
        ld (iy + 3),h
        ld a,(iy + 5)
        cp 4
        jr z,.dyok
        inc (iy + 5)
.dyok:  ld a,(iy + 4)
        or a
        jr z,.dx0
        jp p,.dxp
        inc (iy + 4)
        jr .dx0
.dxp:   dec (iy + 4)
.dx0:   ld a,(iy + 4)
        or a
        jr nz,.draw
        ld a,(iy + 5)
        cp 4
        jr nz,.draw
        ld l,(iy + 0)
        ld h,(iy + 1)
        ld e,(iy + 2)
        ld d,(iy + 3)
        ld a,(iy + 6)
        call item_spawn
        ld (iy + 6),$ff
        jr .n
.draw:  ld a,(iy + 6)
        ld c,a
        ld b,0
        ld hl,170
        add hl,bc
        ld b,h
        ld c,l
        ld l,(iy + 0)
        ld h,(iy + 1)
        ld e,(iy + 2)
        ld d,(iy + 3)
        call spr_add
.n:     ld de,7
        add iy,de
        pop bc
        dec b
        jp nz,.p
        ret

; pickup sparkle at the item (7 frames, global 86 down to 80)
it_sparkle_here:
        ld l,(ix + 0)
        ld h,(ix + 1)
        ld e,(ix + 2)
        ld d,(ix + 3)
; HL = x, DE = y
it_sparkle:
        xor a
        ld (it_lastspk),a
        push ix
        ld ix,it_sparks
        ld b,10
.f:     ld a,(ix + 4)
        or a
        jr z,.got
        ld a,5
        add a,ixl
        ld ixl,a
        jr nc,.n
        inc ixh
.n:     djnz .f
        pop ix
        ret
.got:   ld (ix + 0),l
        ld (ix + 1),h
        ld (ix + 2),e
        ld (ix + 3),d
        ld (ix + 4),7
        ld (it_lastspk_p),ix
        ld a,1
        ld (it_lastspk),a
        pop ix
        ret

it_sparkles:
        ld ix,it_sparks
        ld b,10
.s:     push bc
        ld a,(ix + 4)
        or a
        jr z,.n
        dec (ix + 4)
        ld l,(ix + 0)
        ld h,(ix + 1)
        ld e,(ix + 2)
        ld d,(ix + 3)
        bit 7,a
        jr nz,.puff
        add a,79                        ; 86 .. 80
.draw:  ld c,a
        ld b,0
        call spr_add
.n:     ld bc,5
        add ix,bc
        pop bc
        djnz .s
        ret
.puff:  and $7f                         ; a puff: frames 108 .. 114 at (x - 8, y)
        jr nz,.pf
        ld (ix + 4),a                   ; (done)
        jr .n
.pf:    ld c,a
        ld a,115
        sub c
        push af
        ld bc,-8
        add hl,bc
        pop af
        jr .draw

; IX = a removed hazard: a puff of smoke where it was (frames 108-114)
; instead of the pickup sparkle
it_puff_here:
        ld l,(ix + 0)
        ld h,(ix + 1)
        ld e,(ix + 2)
        ld d,(ix + 3)
        push ix
        call it_sparkle
        pop ix
        ld a,(it_lastspk)               ; that entry: 7 steps, marked a puff
        or a
        ret z
        push ix
        ld ix,(it_lastspk_p)
        ld (ix + 4),$87
        pop ix
        ret

; ---- inventory, from the hero's crouch states -----------------------------------------------------------------------

; A = type -> HL -> the inventory slot holding it (carry), or NC
inv_find:
        ld hl,g_inv
        ld b,4
.f:     cp (hl)
        scf
        ret z
        inc hl
        djnz .f
        or a
        ret

; entering a crouch
inv_reset:
        xor a
        ld (inv_flags),a                ; bit 0 searched, 1 nothing under, 2 fire latch
        ret

; standing up (or drop on empty floor): drop the selected item
inv_stand:
        ld a,(g_inv_sel)
        ld e,a
        ld d,0
        ld hl,g_inv
        add hl,de
        ld a,(hl)
        cp $ff
        ret z
        ld (hl),$ff
        add a,11                        ; drop code
        ld hl,g_hud
        set 3,(hl)
        ld hl,(h_x)
        ld de,8
        add hl,de
        push hl
        ld hl,(h_y)
        ld de,32
        add hl,de
        ex de,hl
        pop hl
        jp item_drop

; crouching (DOWN held), every update
inv_crouch:
        ld hl,inv_flags
        bit 0,(hl)
        jr z,.search
        bit 1,(hl)
        jr z,.panel
        ld a,(key_fire)
        or a
        jr z,inv_stand                  ; nothing under the hero, no fire: drop the selection
        set 2,(hl)
        res 1,(hl)
.panel: res 1,(hl)
        bit 2,(hl)
        jr z,.p2
        ld a,(key_fire)                 ; wait for fire release
        or a
        ret nz
        res 2,(hl)
        ret
.p2:    ld a,(key_fire)
        or a
        ret z
        set 2,(hl)                      ; next slot
        set 0,(hl)
        ld a,29
        ld c,40
        call sfx
        ld a,(g_inv_sel)
        inc a
        and 3
        ld (g_inv_sel),a
        ld hl,g_hud
        set 3,(hl)
        ld e,a
        ld d,0
        ld hl,g_inv
        add hl,de
        ld a,(hl)
        cp $ff
        ret z
        nextreg $56,ITEM_PAGE
        jp it_name_msg
.search:
        set 0,(hl)
        nextreg $56,ITEM_PAGE           ; an active class-2 item with (hx+16, hy+40) in [ix-4, ix+20] x [iy-12, iy+16]
        ld ix,ITEMS
        ld b,ITEM_N
.s:     push bc
        ld a,(ix + 4)
        cp 192
        jr nc,.sn
        ld a,(ix + 5)
        or a
        jr z,.sn
        ld a,(ix + 4)
        call obj_class
        ld a,c
        cp 2
        jr nz,.sn
        ld hl,(h_x)                     ; hx + 16 - (ix - 4) in [0, 24]
        ld de,20
        add hl,de
        ld e,(ix + 0)
        ld d,(ix + 1)
        or a
        sbc hl,de
        jr c,.sn
        ld de,25
        sbc hl,de
        jr nc,.sn
        ld hl,(h_y)                     ; hy + 40 - (iy - 12) in [0, 28]
        ld de,52
        add hl,de
        ld e,(ix + 2)
        ld d,(ix + 3)
        or a
        sbc hl,de
        jr c,.sn
        ld de,29
        sbc hl,de
        jr c,.found
.sn:    ld de,8
        add ix,de
        pop bc
        djnz .s
        ld hl,inv_flags                 ; nothing under the hero
        set 1,(hl)
        ret
.found: pop bc
        ld a,(key_fire)
        or a
        jr nz,.take
        ld hl,inv_flags                 ; no fire yet: search again next update
        res 0,(hl)
        ret
.take:  ld a,(ix + 4)
        push af
        call it_remove
        ld hl,inv_flags
        set 2,(hl)
        ld a,(g_inv_sel)                ; (unlike the original game: there it goes in the selected slot, and standing
        call inv_free                   ; up drops the selected item, so a key taken was dropped again unless
        ld e,a                          ; fire moved the selection first. Here it goes in the selected slot or
        ld d,0                          ; the next free one, and the selection moves on to a free slot after it,
        ld hl,g_inv                     ; so standing up keeps it; a full inventory works as in the original)
        add hl,de
        pop af
        ld (hl),a
        push af
        ld a,e
        inc a
        and 3
        call inv_free
        ld (g_inv_sel),a
        pop af
        ld hl,g_hud
        set 3,(hl)
        jp it_name_msg

; A = a slot: it if free, else the next free one round from it; if none, A unchanged
inv_free:
        push bc
        push hl
        ld c,a
        ld b,4
.f:     ld a,c
        ld hl,g_inv
        add a,l
        ld l,a
        adc a,h
        sub l
        ld h,a
        ld a,(hl)
        cp $ff
        jr z,.got
        ld a,c
        inc a
        and 3
        ld c,a
        djnz .f
        pop hl
        pop bc
        ld a,c                          ; (C back where it began)
        ret
.got:   ld a,c
        pop hl
        pop bc
        ret

; HL = x, DE = y: remove up to 2 class-4 items (spikes) within +-12 px (event action 6)
item_clear_near:
        ld (it_cx),hl
        ld (it_cy),de
        nextreg $56,ITEM_PAGE
        ld ix,ITEMS
        ld b,ITEM_N
        ld c,2
.f:     push bc
        ld a,(ix + 4)
        cp 192
        jr nc,.n
        call obj_class
        ld a,c
        cp 4
        jr nz,.n
        ld l,(ix + 0)
        ld h,(ix + 1)
        ld de,(it_cx)
        call it_near12
        jr nc,.n
        ld l,(ix + 2)
        ld h,(ix + 3)
        ld de,(it_cy)
        call it_near12
        jr nc,.n
        call it_puff_here
        call it_remove
        pop bc
        dec c
        ret z
        push bc
.n:     ld de,8
        add ix,de
        pop bc
        djnz .f
        ret

; the time bomb's explosion: up to 2 class-4 items (spikes) whose (x, y) is in [HL, HL + 32] x [DE, DE + 24]
; removed, sound (4,15) each, a puff of smoke (it_puff_here). The caller's MMU6 is kept
item_clear_box:
        ld (it_cx),hl
        ld (it_cy),de
        ld a,$56
        call rdreg
        push af
        nextreg $56,ITEM_PAGE
        ld ix,ITEMS
        ld b,ITEM_N
        ld c,2
.f:     push bc
        ld a,(ix + 4)
        cp 192
        jr nc,.n
        call obj_class
        ld a,c
        cp 4
        jr nz,.n
        ld l,(ix + 0)
        ld h,(ix + 1)
        ld de,(it_cx)
        ld a,33
        call it_inside
        jr nc,.n
        ld l,(ix + 2)
        ld h,(ix + 3)
        ld de,(it_cy)
        ld a,25
        call it_inside
        jr nc,.n
        ld a,4
        ld c,15
        push hl
        ld l,(ix + 0)                   ; (panned at the item)
        ld h,(ix + 1)
        call sfx_at
        pop hl
        call it_puff_here
        call it_remove
        pop bc
        dec c
        jr z,.x
        push bc
.n:     ld de,8
        add ix,de
        pop bc
        djnz .f
.x:     pop af
        nextreg $56,a
        ret

; carry if 0 <= HL - DE < A
it_inside:
        or a
        sbc hl,de
        jp m,.no
        ld e,a
        ld d,0
        or a
        sbc hl,de
        ret
.no:    or a
        ret

; carry if |HL - DE| <= 12
it_near12:
        or a
        sbc hl,de
        ld de,12
        add hl,de
        ld de,25
        or a
        sbc hl,de
        ret

; fire in the back view: toggle the lever under the hero (item [x, x+16] x [y, y+16] against the hero
; [hx+12, hx+20] x [hy, hy+48]): its type ^= 1 and its switch record (calfils +5616, x, y, word) bit 0 ^= 1
lever_toggle:
        nextreg $56,ITEM_PAGE
        ld ix,ITEMS
        ld b,ITEM_N
.f:     push bc
        ld a,(ix + 4)
        cp 192
        jp nc,.n
        ld a,(ix + 5)
        or a
        jp z,.n
        ld a,(ix + 4)
        call obj_class
        ld a,c
        cp 3
        jp nz,.n
        ld hl,(h_x)                     ; hx + 12 - x in [-8 .. 16] : overlap of [x, x+16] and [hx+12, hx+20]
        ld de,12 + 16
        add hl,de
        ld e,(ix + 0)
        ld d,(ix + 1)
        or a
        sbc hl,de
        jp c,.n
        ld de,25
        sbc hl,de
        jp nc,.n
        ld hl,(h_y)                     ; [y, y+16] against [hy, hy+48]
        ld de,16
        add hl,de
        ld e,(ix + 2)
        ld d,(ix + 3)
        or a
        sbc hl,de
        jp c,.n
        ld de,65
        sbc hl,de
        jp nc,.n
        pop bc
        ld a,(it_lev_step)              ; (a swing still running: not again)
        or a
        ret p
        ld a,11
        ld c,6
        call sfx
        ld a,(ix + 4)                   ; the spring levers (frames 232, 288, 290, 292: types 62, 118, 120, 122)
        cp 62                           ; swing and flip their switch at step 3; others flip now
        jr z,.swing
        cp 118
        jr z,.swing
        cp 120
        jr z,.swing
        cp 122
        jr z,.swing
        xor 1
        ld (ix + 4),a
        xor a
        ld (it_lev_new),a
        jr .find
.swing: ld (it_lev_item),ix
        ld a,1
        ld (it_lev_new),a
.find:  nextreg $57,LT_ALF              ; the switch at the lever's (x, y)
        ld hl,$e000 + 5616
        ld b,64
.s:     ld a,(hl)
        cp (ix + 1)
        jr nz,.sn
        inc hl
        ld a,(hl)
        dec hl
        cp (ix + 0)
        jr nz,.sn
        inc hl
        inc hl
        ld a,(hl)
        dec hl
        dec hl
        cp (ix + 3)
        jr nz,.sn
        inc hl
        inc hl
        inc hl
        ld a,(hl)
        dec hl
        dec hl
        dec hl
        cp (ix + 2)
        jr nz,.sn
        ld de,5
        add hl,de
        ld a,(it_lev_new)
        or a
        jr nz,.later
        ld a,(hl)
        xor 1
        ld (hl),a
        ret
.later: ld (it_lev_sw),hl
        xor a
        ld (it_lev_step),a
        ret
.sn:    ld de,6
        add hl,de
        djnz .s
        ret
.n:     ld de,8
        add ix,de
        pop bc
        dec b
        jp nz,.f
        ret

; ---- data ------------------------------------------------------------------------------------------------------
it_bounce_dy:
        db -4, -3, -2, -1, 0, 1, 2, 3, 4, -3, -2, -1, 0, 1, 2, 3, -2, -1, 0, 1, 2, -1, 0, 1
it_burst:   db 80, 80, 80, 80, 5, 79, 9, 9, 9, 9            ; gold chest (types)
            db 9, 9, 80, 80, 80, 80, 5, 78, 10, 5           ; steel
            db 10, 5, 9, 9, 80, 80, 80, 80, 5, 78           ; iron
it_rank:    ds 256                      ; it_sort's rank of each type
it_dce:     db 0
it_act:     db 1                        ; item_spawn's active flag
it_ly:      dw 0
it_lx:      dw 0
it_wx0:     dw 0
it_wx1:     dw 0
it_wy0:     dw 0
it_wy1:     dw 0
it_class:   db 0
it_drawn:   db 0
it_lastspk: db 0
it_lastspk_p: dw 0
it_spike_cnt:    db 0                        ; the animation counters: 0-31 a pass (spike height)
it_head50:    db 0                        ; 0-3 on h_half passes (head 50)
it_gem:    db 0                        ; 0-3 on h_half passes (gem, chest, flames)
it_potion:    db 0                        ; 0-4 on the other passes (shop potion)
it_cycle6:    db 0                        ; 0-5 a pass (head 117, hazard 130)
it_stone:    db 0                        ; 0-7 a pass (teleport stone)
it_h:       dw 0
it_pole:    dw 0
it_head:    dw 0
it_lev_step: db $ff                     ; the lever swing's step, $FF none
it_lev_item: dw 0                       ; the lever being pulled (its record)
it_lev_sw:  dw 0                        ; its switch record's word (calfils +5616, LT_ALF in MMU7)
it_lev_new: db 0
it_al:      db 0
it_ar:      db 0
it_br:      db 0
it_bsrc:    dw 0
it_cx:      dw 0
it_cnt:     db 0
it_cy:      dw 0
inv_flags:  db 0
; cleared by items_init (it_seen .. it_sparks, in this order)
it_seen:    ds 17                       ; types announced this level
it_toss:    ds 6                        ; x, y, type ($FF none), dy
            ds 1
it_parts:   ds 10 * 7                   ; x, y, dx, dy, type ($FF none)
it_sparks:  ds 10 * 5                   ; x, y, frames left (bit 7: a puff)
it_end:
