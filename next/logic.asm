; Triggers, events, gates and trapdoors, doors (teleport, level exit), levers, restart points, energy and death,
; progress records (world and level ends, the b map, the next level).
;
; Data (engine.md): the trigger table and switches in calfils (page LT_ALF, raw big-endian), event records and
; messages in the map tail (page LT_TAIL). Work that needs the map in MMU3 (redrawing changed cells, loading a level,
; restoring the screen after a tally or the shop) can't run here, where this code occupies MMU3: it is queued in
; fixed memory (g_redraw, g_req) for after_pass (engine.asm) to do.
;
; Entry points: logic_init (level start, or the b half: A = 1), trig_cell (A = collision value 3..255),
; logic_pass (each pass, last), logic_death (each pass while dying, in place of the hero update).

TRIG_TAB    equ $c000 + 800 + 4         ; (calfils in MMU6) entry for value v: TRIG_TAB + (v-3)*4: kind, param words
SWITCHES    equ $c000 + 5616            ; 64 x (x, y, word): byte +5 bit 0 = on
EVENTS      equ $e000 + 3040            ; (tail in MMU7) 100 x 24
MESSAGES    equ $e000 + 1200            ; 40 longs (offset from MESSAGES), then the texts

; ---- level start -------------------------------------------------------------------------------------------------
; A = 0: a new level (hero to its start); A = 1: the b half swapped in (the hero stays)
logic_init:
        call walls_init                 ; (walls.asm; A kept)
        push af
        ld a,(cur_level)
        srl a
        inc a
        ld (g_level),a
        ld a,(cur_level)
        and 1
        ld (g_half),a
        nextreg $56,LT_ALF              ; triggers 254 = guardian (11, 0), 255 = restart point (6, 0)
        ld hl,TRIG_TAB + 251 * 4
        ld (hl),0
        inc hl
        ld (hl),11
        inc hl
        ld (hl),0
        inc hl
        ld (hl),0
        inc hl
        ld (hl),0
        inc hl
        ld (hl),6
        inc hl
        ld (hl),0
        inc hl
        ld (hl),0
        ld a,(g_level)                  ; the level's gate and trapdoor blocks
        dec a
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        ld e,l
        ld d,h
        add hl,hl
        add hl,de                       ; *12
        ld de,lg_tiles
        add hl,de
        ld de,lg_tile
        ld bc,6
        ldir
        xor a
        ld (lg_doors_n),a
        ld (lg_lastkeys),a
        call mb_reset
        pop af
        or a
        ret nz                          ; the b half: everything else carries on
        xor a                           ; the stones' list from the level's start
        ld (lg_tp_req),a
        call lg_tp_base
    IFDEF TPTEST
        ld hl,lg_tpt                    ; (test builds: a teleport door TPT_P at (TPT_X, TPT_Y), as a pad's record)
        ld de,lg_doors
        ld bc,8
        ldir
        ld a,1
        ld (lg_doors_n),a
    ENDIF
        ld hl,0
        ld (g_time),hl
        ld (g_freeze),hl
        xor a
        ld (lg_rcount),a
        ld (lg_rec),a
        ld (g_dying),a
        ld (g_halfdmg),a
        ld (g_guardian),a
        ld (lg_end),a
        ld (lg_shopt),a
        ld (g_hold),a
        ld (shot_fill),a
        call x_kpr_init
    IFDEF SHOPTEST
        inc a                           ; (test builds: the shop potion at once, 100,000 gold)
        ld (g_shop_req),a
        ld hl,100000 & $ffff
        ld (g_gold),hl
        ld hl,100000 >> 16
        ld (g_gold + 2),hl
        xor a
    ENDIF
    IFDEF NEXTTEST
        ld a,(g_level)                  ; (test builds: LEVEL ONE completed, its password, level 2; once)
        dec a
        jr nz,.nt
        ld hl,t_l1
        ld (g_tally_title),hl
        ld a,REQ_TALLY | REQ_PASSWORD | REQ_NEXT
        ld (g_req),a
.nt:    xor a
    ENDIF
        ld a,(g_level)                  ; the hero at the level start, the ring filled with it
        dec a
        add a,a
        add a,a
        ld e,a
        ld d,0
        ld hl,lg_start
        add hl,de
        ld e,(hl)
        inc hl
        ld d,(hl)
        inc hl
        ld (h_x),de
        ld (lg_restart),de
        ld c,(hl)
        inc hl
        ld b,(hl)
        ld (h_y),bc
        ld (lg_restart + 2),bc
        ld a,e                          ; the ring: six copies of the start & $FF80FF80
        and $80
        ld (lg_ring),a
        ld a,d
        ld (lg_ring + 1),a
        ld a,c
        and $80
        ld (lg_ring + 2),a
        ld a,b
        ld (lg_ring + 3),a
        ld hl,lg_ring
        ld de,lg_ring + 4
        ld bc,20
        ldir
    IFDEF WALLTEST
        ld hl,672                       ; (test builds: level 4a, the hero next to the breakable wall at column 23;
        ld de,496                       ; level 1b: under its nests)
        ld a,(g_level)
        dec a
        jr nz,.wt
        ld hl,2950
        ld de,176
.wt:    ld (h_x),hl
        ld (h_y),de
    ENDIF
        ld a,(g_energy)
        ld (lg_prev),a
        ld hl,lg_start_state            ; facing the camera
        ld a,(hl)
        ld (h_st),a
        xor a
        ld (h_st + 1),a
    IFDEF DIETEST
        ld a,-1                         ; (test builds: dead at once, then the respawn)
        ld (g_energy),a
        ld hl,1440                      ; (level 1a's restart point at (1440,944), touched a little off it)
        ld (lg_restart),hl
        ld hl,940
        ld (lg_restart + 2),hl
    ENDIF
    IFDEF SCORETEST
        ld hl,49950                     ; (test builds: just under the first extra life)
        ld (g_score),hl
        ld hl,0
        ld (g_score + 2),hl
    ENDIF
    IFDEF INVTEST
        ld hl,$1615                     ; (test builds: items 21 22 23 4 carried, for the inventory's icons)
        ld (g_inv),hl
        ld hl,$0417
        ld (g_inv + 2),hl
    ENDIF
    IFDEF POSX
        ld hl,POSX                      ; (test builds: the hero placed at ASMDEFS="-DPOSX=x -DPOSY=y")
        ld (h_x),hl
        ld hl,POSY
        ld (h_y),hl
    ENDIF
    IFDEF ENDTEST
        ld a,(g_level)                  ; (test builds, level 4: the ending's timer as the last guardian died 120
        cp 4                            ; passes ago; the hero in the guardian's room, where the gift falls)
        ret nz
        ld a,1
        ld (lg_end),a
        ld hl,120
        ld (lg_endt),hl
        ld hl,2960
        ld (h_x),hl
        ld hl,200
        ld (h_y),hl
    ENDIF
        ret

; ---- triggers --------------------------------------------------------------------------------------------------
; A = collision value 3..255 under the hero
trig_cell:
        ld (lg_v),a
        nextreg $56,LT_ALF
        sub 3
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        ld de,TRIG_TAB
        add hl,de
        ld a,(hl)                       ; kind (big-endian word): < 0 used up, 0 nothing
        or a
        ret nz                          ; (high byte non-zero: negative, or out of range)
        inc hl
        ld a,(hl)
        or a
        ret z
        ld (lg_kind),a
        inc hl
        inc hl
        ld a,(hl)                       ; param (low byte; params are < 256)
        ld (lg_param),a
        dec hl
        dec hl
        dec hl
        ld (lg_entry),hl
        call x_mon_on_trigger           ; (patrol waves with off-screen rule 1 end here)
        ld a,(lg_kind)
        cp 3
        jp z,lg_event
        cp 6
        jp z,lg_restartpt
        call lg_disarm                  ; the rest fire once
        ld a,(lg_kind)
        ld b,a
        ld a,(lg_param)
        djnz .k2
        jp x_mon_start_flyer            ; 1
.k2:    djnz .k4
        jp x_mon_start_patrol           ; 2
.k4:    dec b
        djnz .k5
        jp x_wav_start_a                ; 4
.k5:    djnz .k7
        jp x_wav_start_b                ; 5
.k7:    ld a,(lg_kind)
        cp 11
        jp z,x_grd_start
        sub 7                           ; 7-10: a moving block, mode column kind - 7
        cp 4
        ret nc
        jp mb_start

; the trigger entry at lg_entry: used up (kind = -1)
lg_disarm:
        nextreg $56,LT_ALF
        ld hl,(lg_entry)
        ld (hl),$ff
        inc hl
        ld (hl),$ff
        ret

; ---- restart points (kind 6) ---------------------------------------------------------------------------------
lg_restartpt:
        ld hl,lg_ring                   ; new if more than 64 px (x or y) from all 6 in the ring
        ld b,6
.r:     push bc
        ld e,(hl)
        inc hl
        ld d,(hl)
        inc hl
        push hl
        ld hl,(h_x)
        call lg_absdiff
        pop hl
        ld e,(hl)
        inc hl
        ld d,(hl)
        inc hl
        pop bc
        jr nc,.far                      ; x apart by more than 64
        push bc
        push hl
        ld hl,(h_y)
        call lg_absdiff
        pop hl
        pop bc
        ret c                           ; within 64 of this one: not new
.far:   djnz .r
        ld hl,lg_ring + 4               ; push the hero into the ring
        ld de,lg_ring
        ld bc,20
        ldir
        ld hl,(h_x)
        ld (lg_ring + 20),hl
        ld (lg_restart),hl
        ld hl,(h_y)
        ld (lg_ring + 22),hl
        ld (lg_restart + 2),hl
        ld hl,lg_rcount
        inc (hl)
        ld a,(hl)
        ld b,a
        call lg_record                  ; IX -> the next progress record
        ld a,(ix + 0)
        cp b
        ret nz
        jp lg_fire

; HL - DE: carry if |HL - DE| <= 64
lg_absdiff:
        or a
        sbc hl,de
        jp p,.p
        ex de,hl
        ld hl,0
        sbc hl,de
.p:     ld de,65
        or a
        sbc hl,de
        ret

; ---- event records (kind 3) ----------------------------------------------------------------------------------
lg_event:
        ld a,(g_req)
        and REQ_TALLY
        ret nz                          ; not during a section end
        nextreg $57,LT_TAIL
        ld a,(lg_param)
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl                       ; 8p
        ld e,l
        ld d,h
        add hl,hl
        add hl,de                       ; 24p
        ld de,EVENTS
        add hl,de
        push hl
        pop iy                          ; IY -> the record (words, big-endian)
        ld b,3
        push iy
.c:     push bc
        ld a,(iy + 1)                   ; condition type
        ld c,(iy + 3)                   ; value (low byte)
        ld d,(iy + 2)                   ; (high byte, for scores)
        call lg_cond
        pop bc
        jr nc,.no
        inc iy
        inc iy
        inc iy
        inc iy
        djnz .c
        pop iy
.go:    call lg_disarm                  ; conditions hold: used up
        ld a,(iy + 21)                  ; its message
        call lg_message
        ld a,(iy + 17)                  ; action low byte (bits 0-7; < 15)
        and $7f
        cp 2                            ; gate / teleport / exit / trapdoor actions use up the keys named
        jr c,.nk
        cp 5
        jr c,.k
        cp 7
        jr c,.nk
        cp 9
        jr nc,.nk
.k:     ld b,18                         ; keys 18..23, 127..129
        call lg_takeitems
.nk:    bit 7,(iy + 16)                 ; bit 15: give the class 0 / 2 items named
        jr z,.act
        ld b,0
        call lg_takeitems
.act:   ld a,(iy + 17)
        and $7f
        cp 15
        ret nc
        add a,a
        ld e,a
        ld d,0
        ld hl,lg_actions
        add hl,de
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        jp (hl)
.no:    pop iy
        ret

; A = condition type, C = value (D = value high byte): carry if it holds
lg_cond:
        cp 17
        ret nc                          ; (unknown: false)
        add a,a
        ld e,a
        push de
        ld d,0
        ld hl,lg_conds
        add hl,de
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        pop de
        ld a,c
        jp (hl)

lg_conds:
        dw .c0, .c1, .c2, .c3, .c4, .c5, .c6, .c7, .c8, .c9, .c10, .c11, .c12, .c13, .c14, .c15, .c16
.c0:    scf                             ; always
        ret
.c1:    call lg_has                     ; item in the inventory
        ret
.c2:    call lg_has
        ccf
        ret
.c3:    call lg_hasweapon
        ret
.c4:    call lg_hasweapon
        ccf
        ret
.c5:    call lg_fired                   ; trigger n (value n+2) used up
        ret
.c6:    call lg_fired
        ccf
        ret
.c7:    ld b,a                          ; energy > v
        ld a,(g_energy)
        cp b
        jr z,.f
        jp m,.f
        scf
        ret
.f:     or a
        ret
.c8:    ld b,a                          ; energy < v
        ld a,(g_energy)
        cp b
        jp m,.t
        or a
        ret
.t:     scf
        ret
.c9:    call lg_timecmp                 ; level time > 5v seconds
        ccf
        ret
.c10:   call lg_timecmp                 ; level time < 5v seconds
        ret
.c11:   call lg_switch                  ; switch v on
        ret
.c12:   call lg_switch
        ccf
        ret
.c13:   call lg_scorecmp                ; score > 5000 v
        ccf
        ret
.c14:   call lg_scorecmp                ; score < 5000 v
        ret
.c15:   ld b,a                          ; lives > v
        ld a,(g_lives)
        cp b
        jr z,.f
        ccf
        ret
.c16:   ld b,a                          ; lives < v
        ld a,(g_lives)
        cp b
        ret

; carry if item A is in the inventory
lg_has:
        ld hl,g_inv
        ld b,4
.h:     cp (hl)
        scf
        ret z
        inc hl
        djnz .h
        or a
        ret

; carry if weapon A is in a slot
lg_hasweapon:
        ld hl,g_weapon
        ld b,3
        jr lg_has.h

; carry if trigger n = A (entry n-1) is used up
lg_fired:
        or a
        ret z
        dec a
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        ld de,TRIG_TAB
        add hl,de
        nextreg $56,LT_ALF
        ld a,(hl)
        rla                             ; carry = negative
        ret

; carry if the level time is under 5v seconds: passes * 3 (VBLs) < 250 v
lg_timecmp:
        ld h,a                          ; 256 v
        ld l,0
        ld e,a
        ld d,0
        push hl
        ld h,d
        ld l,e
        add hl,hl
        add hl,de
        add hl,hl                       ; 6 v
        ex de,hl
        pop hl
        or a
        sbc hl,de                       ; 250 v
        ex de,hl
        ld hl,(g_time)
        ld b,h
        ld c,l
        add hl,hl
        add hl,bc                       ; passes * 3
        or a
        sbc hl,de
        ret

; carry if switch A is on (SWITCHES + 6A, byte +5 bit 0)
lg_switch:
        ld l,a
        ld h,0
        add hl,hl
        ld e,l
        ld d,h
        add hl,hl
        add hl,de                       ; 6A
        ld de,SWITCHES + 5
        add hl,de
        nextreg $56,LT_ALF
        ld a,(hl)
        rra
        ret

; carry if score < 5000 v (v: D high byte, C low byte)
lg_scorecmp:
        ld b,d                          ; BC = v
        ld de,5000
        call lg_mul16                   ; DEHL = 5000 v
        ld a,(g_score)
        sub l
        ld a,(g_score + 1)
        sbc a,h
        ld a,(g_score + 2)
        sbc a,e
        ld a,(g_score + 3)
        sbc a,d
        ret

; DEHL = BC * DE (unsigned)
lg_mul16:
        ld hl,0
        ld a,16
.m:     add hl,hl
        rl e
        rl d
        jr nc,.n
        add hl,bc
        jr nc,.n
        inc de
.n:     dec a
        jr nz,.m
        ret

; B = 18: remove keys (18-23, 127-129) named by the record's type-1 conditions; B = 0: remove class 0 / 2 items
lg_takeitems:
        push iy
        ld c,3
.t:     ld a,(iy + 1)
        cp 1
        jr nz,.n
        ld a,(iy + 3)
        ld e,a
        ld a,b
        or a
        ld a,e
        jr z,.any
        cp 18                           ; a key?
        jr c,.n
        cp 24
        jr c,.rm
        cp 127
        jr c,.n
        cp 130
        jr nc,.n
.rm:    push bc
        call lg_has
        pop bc
        jr nc,.n
        ld (hl),$ff
        ld a,(g_hud)
        or 8
        ld (g_hud),a
        jr .n
.any:   push bc                         ; class 0 or 2
        call x_obj_class                ; C = class (it maps the objects into MMU7:
        nextreg $57,LT_TAIL             ; the event at IY is in the tail page again)
        ld a,c
        pop bc
        cp 1
        jr z,.n
        cp 3
        jr nc,.n
        ld a,e
        jr .rm
.n:     inc iy
        inc iy
        inc iy
        inc iy
        dec c
        jr nz,.t
        pop iy
        ret

; A = message number: its text into the message bar (priority 50)
lg_message:
        cp 40
        ret nc
        nextreg $57,LT_TAIL
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        ld de,MESSAGES
        add hl,de
        ld a,(hl)                       ; long, big-endian; <= 0 or huge: none
        or a
        ret nz
        inc hl
        ld a,(hl)
        or a
        ret nz
        inc hl
        ld d,(hl)
        inc hl
        ld e,(hl)
        ld a,d
        or e
        ret z
        ld hl,MESSAGES
        add hl,de
        ld de,msg_buf
        ld b,47
.c:     ld a,(hl)
        ld (de),a
        or a
        jr z,.e
        inc hl
        inc de
        djnz .c
        xor a
        ld (de),a
.e:     ld hl,msg_buf
        ld a,50
        jp msg_post

; ---- event actions, IY -> the record -------------------------------------------------------------------------
lg_actions:
        dw lg_a_item, lg_a_weapon, lg_a_gate, lg_a_teleport, lg_a_exit, lg_a_trigger, lg_a_spikes
        dw lg_a_trapopen, lg_a_trapclose, lg_a_gateclose, lg_a_takeweapon, lg_a_skyon, lg_a_skyoff, lg_a_none
        dw lg_a_time

lg_xy:  ld h,(iy + 12)                  ; HL = x, DE = y
        ld l,(iy + 13)
        ld d,(iy + 14)
        ld e,(iy + 15)
        ret

lg_a_item:
        call lg_xy
        push hl
        push de
        call x_it_sparkle
        pop de
        pop hl
        ld a,54
        ld c,30
        call sfx_at                     ; (panned at x)
        ld a,(iy + 19)
        jp x_item_spawn

lg_a_weapon:
        call lg_xy
        ld a,(iy + 19)
        add a,192
        jp x_item_spawn

lg_a_none:
        ret

lg_a_time:
        ld hl,0
        ld (g_time),hl
        ret

lg_a_skyon:                             ; 11: the sky gradient on, and fire again next time
        ld a,1
        jr lg_a_sky
lg_a_skyoff:                            ; 12: off
        xor a
lg_a_sky:
        ld (sky_on),a
lg_a_rearm:
        nextreg $56,LT_ALF
        ld hl,(lg_entry)
        ld (hl),0
        inc hl
        ld (hl),3
        ret

lg_a_trigger:
        ld a,(iy + 19)                  ; fire trigger p as if touched (collision value p + 2)
        add a,2
        jp trig_cell

lg_a_takeweapon:
        ld a,(iy + 19)
        ld hl,g_weapon
        ld b,3
.f:     cp (hl)
        jr z,.t
        inc hl
        djnz .f
        ret
.t:     ld (hl),$ff
        ret

; gate at (x, y): column c = x >> 5 (x & ~31), row r = (y + 8) >> 4; 2 x 3 cells
lg_gatecell:
        call lg_xy
        ld a,l
        and $e0
        ld l,a
        ex de,hl
        ld bc,8
        add hl,bc
        ex de,hl                        ; DE = y + 8
        ld a,7
        ld (lg_snd),a
        ret

lg_a_gate:
        call lg_gatecell
        ld a,(lg_tile)                  ; T, T+1 / T+10, T+11 / T+20, T+21; collision of column c = 0
        ld b,3
.r:     push bc
        push af
        call map_set                    ; (HL, DE) = A, collision unchanged
        push hl
        ld bc,32
        add hl,bc
        inc a
        call map_set
        pop hl
        xor a
        call coll_set
        ex de,hl
        ld bc,16
        add hl,bc
        ex de,hl
        pop af
        add a,10
        pop bc
        djnz .r
        jr lg_snd7

lg_a_gateclose:
        call lg_gatecell
        ld a,(lg_tile + 1)              ; C, C+10, C+20 in column c (collision 1), R in column c+1
        ld b,3
.r:     push bc
        push af
        call map_set
        ld a,1
        call coll_set
        push hl
        ld bc,32
        add hl,bc
        ld a,(lg_tile + 4)
        call map_set
        pop hl
        ex de,hl
        ld bc,16
        add hl,bc
        ex de,hl
        pop af
        add a,10
        pop bc
        djnz .r
lg_snd7:
        ld a,7
        ld c,5
        jp sfx

lg_a_trapopen:
        call lg_xy
        ld a,(lg_tile + 2)
        call map_set
        xor a
        call coll_set
        jr lg_snd7

lg_a_trapclose:
        call lg_xy
        ld a,(lg_tile + 3)
        call map_set
        ld a,1
        call coll_set
        jr lg_snd7

; remove up to 2 class-4 items (spikes) within +-12 px of (x, y)
lg_a_spikes:
        call lg_xy
        ld a,4
        ld c,15
        call sfx_at                     ; (panned at x)
        jp x_item_clear_near            ; (items.asm)

; doors: teleport (type 1, param = dest column << 8 | dest row) and level exit (type 3, param 2..5)
lg_a_teleport:
        ld b,1
        jr lg_adddoor
lg_a_exit:
        ld b,3
lg_adddoor:
        ld a,(lg_doors_n)
        cp 10
        ret nc
        ld e,a
        inc a
        ld (lg_doors_n),a
        ld d,0
        ld hl,lg_doors
        add hl,de
        add hl,de
        add hl,de
        add hl,de
        add hl,de
        add hl,de
        add hl,de
        add hl,de                       ; 8 bytes each: x, y, type, param low (row), param high (column), -
        push hl
        call lg_xy
        ld a,l                          ; (x & ~31) - 16, (y + 8) & ~15
        and $e0
        ld l,a
        ld bc,-16
        add hl,bc
        ex de,hl
        ld bc,8
        add hl,bc
        ld a,l
        and $f0
        ld l,a
        ex de,hl
        ld b,h
        ld c,l
        pop hl
        ld (hl),c
        inc hl
        ld (hl),b
        inc hl
        ld (hl),e
        inc hl
        ld (hl),d
        inc hl
        ld a,(iy + 17)                  ; the action (low byte of the big-endian word): 3 a teleport -> type 1
        and $7f
        cp 3
        ld a,1
        jr z,.t
        ld a,3
.t:     ld (hl),a
        inc hl
        ld a,(iy + 19)                  ; param (teleport: row low, column high; exit: 2..5)
        ld (hl),a
        inc hl
        ld a,(iy + 18)
        ld (hl),a
        jp lg_snd7

; ---- each pass, last (main loop steps 22-25) ---------------------------------------------------------------
logic_pass:
        call .body
        jp lg_tp_pass                   ; a teleport requested this pass: last
.body:  call sc_pass                    ; extra lives and gems from the score
    IFDEF EVTTEST
        ld hl,lg_etime                  ; (test builds: the level's events in turn, every 25 passes, conditions
        inc (hl)                        ; ignored, empty records skipped)
        ld a,(hl)
        cp 25
        jr c,.et
        ld (hl),0
.evn:   ld a,(lg_eidx)
        cp 100
        jr nc,.et
        inc a
        ld (lg_eidx),a
        dec a
        ld (lg_param),a
        nextreg $57,LT_TAIL
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        ld e,l
        ld d,h
        add hl,hl
        add hl,de
        ld de,EVENTS
        add hl,de
        push hl
        pop iy
        ld b,24                         ; all zero: not a record
        xor a
.z:     or (hl)
        inc hl
        djnz .z
        or a
        jr z,.evn
        ld hl,lg_edummy
        ld (lg_entry),hl
        call lg_event.go
.et:
    ENDIF
    IFDEF FLOWTEST
        ld a,(g_req)                    ; (test builds: the level's next progress record every 100 passes)
        or a
        jr nz,.ft
        ld hl,lg_ftime
        inc (hl)
        ld a,(hl)
        cp 100
        jr c,.ft
        ld (hl),0
        call lg_record
        ld a,(ix + 0)
        cp $ff
        call nz,lg_fire
.ft:
    ENDIF
        ld hl,(g_time)
        inc hl
        ld (g_time),hl
    IFDEF OVERTEST
        DEFINE LATETEST
    ENDIF
    IFDEF TALLYTEST
        DEFINE LATETEST
    ENDIF
    IFDEF LATETEST
        ld a,h                          ; (test builds, 20 passes into the level: the sprites are on screen)
        or a
        jr nz,.tt
        ld a,l
        cp 20
        jr nz,.tt
      IFDEF OVERTEST
        ld hl,12000                     ; game over, with a score for the table
        ld (g_score),hl
        ld a,REQ_GAMEOVER
      ELSE
        ld hl,t_w1                      ; the WORLD ONE tally, then the b half
        ld (g_tally_title),hl
        ld a,REQ_TALLY | REQ_HALFB
      ENDIF
        ld (g_req),a
.tt:
    ENDIF
        ld hl,(g_freeze)
        ld a,h
        or l
        jr z,.fz
        dec hl
        ld (g_freeze),hl
.fz:    ld a,(cheat_energy)
        or a
        jr z,.en
        ld a,24
        ld (g_energy),a
.en:    ld a,(g_halfdmg)                ; half damage: half of this pass's loss given back
        or a
        jr z,.hd
        ld a,(lg_prev)                  ; (signed: energy may be far below 0, so compare with the sign bits
        xor $80                         ; flipped, unsigned)
        ld b,a
        ld a,(g_energy)
        xor $80
        cp b
        jr nc,.hd                       ; no loss
        ld c,a                          ; loss = prev - energy (0-255), half of it back
        ld a,b
        sub c
        srl a
        ld c,a
        ld a,(g_energy)
        add a,c
        ld (g_energy),a
.hd:    ld a,(g_energy)
        ld (lg_prev),a
        ld a,(g_energy_shown)           ; the shown energy steps 1 toward the target
        ld b,a
        ld a,(g_energy)
        cp b
        jr z,.es
        xor $80                         ; (signed compare: target > shown?)
        ld c,a
        ld a,b
        xor $80
        cp c
        jr c,.up
        dec b
        jr .set
.up:    ld a,b
        cp 24
        jr nc,.es
        inc b
.set:   ld a,b
        ld (g_energy_shown),a
        ld hl,g_hud
        set 2,(hl)
.es:    ld a,(g_dying)
        or a
        jr nz,.inv
        ld a,(g_energy_shown)           ; death when the shown energy reaches 0
        dec a
        jp p,.inv
        ld a,1
        ld (g_dying),a
        xor a
        ld (lg_death),a
        ld a,4
        ld c,127
        call sfx
.inv:
        call lg_doorprobe
        call lg_special
        call lg_guardian
        ld a,(g_shop_req)               ; the shop potion: the shopkeeper sequence
        or a
        jr z,.shop
        xor a
        ld (g_shop_req),a
        ld a,65
        ld (lg_shopt),a
        call x_kpr_summon               ; the hero turns to face where the shopkeeper comes from, then waits
        ld a,$fe
        ld (shot_fill),a                ; everything on screen dies (the weapons' shot map)
        ret
.shop:  ld a,(lg_shopt)
        or a
        ret z
        dec a
        ld (lg_shopt),a
        cp 25                           ; at 25 the flyers and monster waves go
        jr nz,.s0
        call x_mon_init
        call x_wav_init
        ret
.s0:    or a
        ret nz
        ld (shot_fill),a                ; the shopkeeper walks in; he opens the shop (keeper.asm)
        jp x_kpr_start

; in the back view (state 26): UP on a door goes through it; FIRE on a lever toggles it
lg_doorprobe:
        ld a,(h_st)
        cp 26
        jr z,.back
        xor a
        ld (lg_lastkeys),a
        ret
.back:  ld a,(h_in)
        and 1
        ld b,a
        ld a,(key_fire)
        or a
        jr z,.nf
        set 1,b
.nf:    ld a,(lg_lastkeys)
        cpl
        and b
        ld c,a
        ld a,b
        ld (lg_lastkeys),a
        bit 1,c
        call nz,x_lever_toggle          ; (items.asm: the lever under the hero)
        bit 0,b                         ; UP held in state 26's own update: the pass after the hero turned his back
        ret z                           ; (the state at the pass's start)
        ld a,(hs_st)
        cp 26
        ret nz
        ld a,(lg_doors_n)               ; a door within +-16 x, +-8 y of the hero
        or a
        ret z
        ld b,a
        ld ix,lg_doors
.d:     push bc
        ld e,(ix + 0)
        ld d,(ix + 1)
        ld hl,(h_x)
        or a
        sbc hl,de
        ld de,16
        add hl,de
        ld de,33
        or a
        sbc hl,de
        jr nc,.n
        ld e,(ix + 2)
        ld d,(ix + 3)
        ld hl,(h_y)
        or a
        sbc hl,de
        ld de,8
        add hl,de
        ld de,17
        or a
        sbc hl,de
        jr nc,.n
        pop bc
        ld a,(ix + 4)
        cp 3
        jr z,.exit
        ld e,(ix + 5)                   ; teleport: its destination word
        ld d,(ix + 6)
        or a
        jp lg_teleport
.exit:  ld a,(ix + 5)                   ; exit param 2..5: the level's exit record
        jp lg_exitrec
.n:     ld bc,8
        add ix,bc
        pop bc
        djnz .d
        ret

; the ending (each pass from the last guardian's death, g_time = its frame count): at 400 frames (133
; passes) the GAME COMPLETED tally; at 450 (150) "you have destroyed the last great guardian ... collect your gift"
; when that has scrolled off, the gift: 10 extra lives (object 42) in a row from (2954, 112), 23 px apart;
; once lives reach their count then + 10, the payoff screen and the quest again, harder (after_pass)
lg_guardian:
        ld a,(g_grd_dead)
        or a
        jr z,.t
        xor a
        ld (g_grd_dead),a
        ld a,(g_level)
        cp 4
        ret nz
        ld hl,0
        ld (lg_endt),hl
        ld a,1
        ld (lg_end),a
        ret
.t:     ld a,(lg_end)
        or a
        ret z
        dec a
        jr z,.timed
        dec a
        jr z,.gift
        ld a,(lg_gift)                  ; 3: every life collected -> the payoff
        ld b,a
        ld a,(g_lives)
        cp b
        ret c
        xor a
        ld (lg_end),a
        inc a
        ld (g_payoff),a
        ld a,(g_req)
        or REQ_NEXT
        ld (g_req),a
        ret
.gift:  ld a,(msg_prio)                 ; 2: the message gone
        or a
        ret nz
        ld a,3
        ld (lg_end),a
        ld a,(g_lives)
        add a,10
        ld (lg_gift),a
        ld hl,2954
        ld b,10
.g:     push bc
        push hl
        ld de,112
        ld a,42
        call x_item_spawn
        pop hl
        ld de,23
        add hl,de
        pop bc
        djnz .g
    IFDEF ENDTEST
        ld a,(lg_gift)                  ; (test builds: the gift taken at once, so the payoff follows)
        ld (g_lives),a
    ENDIF
        ret
.timed: ld hl,(lg_endt)                 ; 1: counting passes
        inc hl
        ld (lg_endt),hl
        ld a,h
        or a
        ret nz
        ld a,l
        cp 133
        jr nz,.n1
        ld a,5
        jp lg_exitrec
.n1:    cp 150
        ret nz
        ld a,2
        ld (lg_end),a
        ld hl,t_lastg
        ld a,250
        jp msg_post

; level 3's special zone fires its first record
lg_special:
        ld a,(g_level)
        cp 3
        ret nz
        ld a,(g_half)
        or a
        ret nz
        call lg_record
        ld a,(ix + 0)
        cp $fe
        ret nz
        ld hl,(h_x)
        ld de,1104
        or a
        sbc hl,de
        ret c
        ld hl,(h_y)
        ld de,768
        or a
        sbc hl,de
        ret c
        ld de,17
        sbc hl,de
        ret nc
        jp lg_fire

; ---- progress records ----------------------------------------------------------------------------------------
; IX -> the level's current record: count ($FE special, 0 exit door only), tally, title (word), actions (word),
; exit param
lg_record:
        ld a,(g_level)
        dec a
        add a,a
        ld e,a
        ld d,0
        ld hl,lg_records
        add hl,de
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        ld a,(lg_rec)
        ld e,a
        add a,a
        add a,a
        add a,e
        add a,e
        add a,e                         ; 7 bytes a record
        ld e,a
        ld d,0
        add hl,de
        push hl
        pop ix
        ret

; exit door param A: jump to the record with that exit param, then fire it
lg_exitrec:
        ld c,a
        xor a
        ld (lg_rec),a
.f:     call lg_record
        ld a,(ix + 0)
        cp $ff
        ret z
        ld a,(ix + 6)
        cp c
        jr z,lg_fire
        ld hl,lg_rec
        inc (hl)
        jr .f

; fire the record at IX: tally, then its actions (bits 10..0)
lg_fire:
        ld hl,lg_rec
        inc (hl)
        ld a,(ix + 1)
        or a
        jr z,.act
        ld l,(ix + 2)                   ; the tally screen (page 62) is shown by after_pass: title queued
        ld h,(ix + 3)
        ld (g_tally_title),hl
        ld a,(g_req)
        or REQ_TALLY
        ld (g_req),a
.act:   ld e,(ix + 4)
        ld d,(ix + 5)
        bit 0,e                         ; 0 / 3: the b half
        jr nz,.b
        bit 3,e
        jr z,.nb
.b:     ld a,(g_req)
        or REQ_HALFB
        ld (g_req),a
.nb:    bit 6,e                         ; 6: the stone list from this record's offset
        jr z,.n6
        ld a,d                          ; (the offset / 2 in actions bits 11-15)
        rrca
        rrca
        and $3e
        call lg_tp_base
.n6:    bit 1,e                         ; 1: next level
        jr z,.nl
        ld a,(g_req)
        or REQ_NEXT
        ld (g_req),a
.nl:    bit 5,e                         ; 5: the level timer
        jr z,.n5
        ld hl,0
        ld (g_time),hl
.n5:    bit 7,e                         ; 7: the door list
        jr z,.n7
        xor a
        ld (lg_doors_n),a
.n7:    bit 1,d                         ; 9: monster waves reset
        jr z,.n9
        push de                         ; (D still holds action 10's bit: the inits below lose DE)
        call walls_reset                ; (and the broken walls rebuilt: walls.asm)
        call x_mon_init
        call x_wav_init
        pop de
.n9:    bit 2,d                         ; 10: the password screen
        ret z
        ld a,(g_req)
        or REQ_PASSWORD
        ld (g_req),a
        ret

; ---- death, in place of the hero update -----------------------------------------------------------------------
logic_death:
        ld a,(lg_death)
        inc a
        ld (lg_death),a
        cp 6
        jr nz,.d
        push af
        ld a,18
        ld c,127
        call sfx
        pop af
.d:     cp 18
        jr nc,.done
        add a,90                        ; explosion frames 91..107 at the hero
        ld c,a
        ld b,0
        ld hl,(h_x)
        ld de,(h_y)
        jp spr_add
.done:  xor a
        ld (g_dying),a
        ld a,(cheat_lives)
        or a
        jr nz,.respawn
        ld a,(g_lives)
        dec a
        jp m,.over
        ld (g_lives),a
        ld hl,g_hud
        set 1,(hl)
.respawn:
        ld a,24                         ; energy 24, shown 1 (the jar refills), 85 passes invulnerable
        ld (g_energy),a
        ld (lg_prev),a
        ld a,1
        ld (g_energy_shown),a
        call x_wpn_shield               ; the orbit shield, for 85 passes
        ld hl,85
        ld (g_invuln_t),hl
        call x_grd_respawn              ; the camera lock off; in a fight the guardian resets
        ld hl,(lg_restart)              ; the restart point, cell-aligned: ((x + 16) & ~31, (y + 8) & ~15)
        ld de,16
        add hl,de
        ld a,l
        and $e0
        ld l,a
        ld (lg_cx),hl
        ld hl,(lg_restart + 2)
        ld de,8
        add hl,de
        ld a,l
        and $f0
        ld l,a
        ld (lg_cy),hl
        ld ix,lg_rscan                  ; the first of the 15 cells around it that is a restart cell (255);
        ld b,15                         ; the last entry is the cell itself
.scan:  push bc
        ld a,(ix + 0)
        ld l,a
        rla
        sbc a,a
        ld h,a
        ld de,(lg_cx)
        add hl,de
        push hl
        ld a,(ix + 1)
        ld e,a
        rla
        sbc a,a
        ld d,a
        ld hl,(lg_cy)
        add hl,de
        ex de,hl
        pop hl
        pop bc
        ld a,b
        dec a
        jr z,.at                        ; (the fallback)
        push hl
        push de
        push bc
        call coll_at
        pop bc
        pop de
        pop hl
        cp 255
        jr z,.at
        inc ix
        inc ix
        djnz .scan
.at:    ld (h_x),hl
        ld (h_y),de
        ld a,4                          ; facing the camera; step, fall and ladder facing = 0
        ld (h_st),a
        xor a
        ld (h_st + 1),a
        ld hl,0
        ld (h_step),hl
        ld (h_fall),hl
        ld (h_face),hl
        ld a,10
        ld c,127
        call sfx
        ld a,(g_req)
        or REQ_SCREEN | REQ_CENTRE
        ld (g_req),a
        ret
.over:  ld a,(g_req)
        or REQ_GAMEOVER
        ld (g_req),a
        ret

; ---- moving blocks (mblocks) -------------------------------------------------------------------------------
; record (calfils + 6300, 25 x 28, big-endian): +0 x, +2 y, +4 block cell, +5 speed-1, +6/10/14/18 waypoints (x, y;
; x = 0 unused), +22..25 mode for steps 0..3, +26 width-1 (bits 0-2; bit 7: no collision), +27 height-1
; state (mb_state, 12 bytes each): x, y, mode ($FF idle, 0 cycle on, 1 cycle back, 2 once), target waypoint (1-4,
; $FF arrived), target x, target y, speed
MB_REC      equ $c000 + 6300
MB_N        equ 25

mb_reset:
        ld hl,mb_state
        ld b,MB_N
.r:     ld (hl),0
        inc hl
        ld (hl),0
        inc hl
        ld (hl),0
        inc hl
        ld (hl),0
        inc hl
        ld (hl),$ff
        ld de,8
        add hl,de
        djnz .r
        xor a
        ld (mb_saved_n),a
        ret

; IX -> record A (MMU6 = calfils), IY -> its state
mb_ptrs:
        push af
        nextreg $56,LT_ALF
        ld l,a
        ld h,0
        ld e,l
        ld d,h
        add hl,hl
        add hl,hl
        add hl,hl                       ; 8n
        ex de,hl
        add hl,hl
        add hl,hl                       ; 4n
        push hl
        add hl,de                       ; 12n
        ld de,mb_state
        add hl,de
        push hl
        pop iy
        pop hl                          ; 4n
        add hl,hl
        add hl,hl
        add hl,hl                       ; 32n
        ex de,hl
        pop af
        push af
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl                       ; 4n
        ex de,hl
        or a
        sbc hl,de                       ; 28n
        ld de,MB_REC
        add hl,de
        push hl
        pop ix
        pop af
        ret

; A = mode column (kind - 7), lg_param = the block: start it moving (the trigger is already used up)
mb_start:
        ld (mb_col),a
        ld a,(lg_param)
        cp MB_N
        ret nc
        call mb_ptrs
        ld a,(iy + 4)                   ; idle: start from the record's position
        cp $ff
        jr nz,.pos
        ld a,(ix + 1)
        ld (iy + 0),a
        ld a,(ix + 0)
        ld (iy + 1),a
        ld a,(ix + 3)
        ld (iy + 2),a
        ld a,(ix + 2)
        ld (iy + 3),a
        ld (iy + 5),0                   ; (no waypoint yet)
.pos:   ld a,(ix + 5)
        inc a
        ld (iy + 10),a                  ; speed
        ld a,(mb_col)
        ld e,a
        ld d,0
        push ix
        pop hl
        ld bc,22
        add hl,bc
        add hl,de
        ld a,(hl)                       ; mode
        or a
        jr z,.cyc
        cp 1
        jr z,.back
        cp 6
        jr z,.back
        cp 2
        ret c
        cp 6
        jr c,.once                      ; 2..5: waypoint 1..4
        cp 11
        ret nc
        sub 5                           ; 7..10: waypoint 1..4 (2..5 after the sub below)
.once:  dec a
        ld (iy + 5),a
        ld (iy + 4),2
        jr mb_target
.cyc:   ld (iy + 4),0
        jp mb_next
.back:  ld (iy + 4),1
        jp mb_next

; the next waypoint along the cycle (forward for mode 0, back for 1), skipping empty ones
mb_next:
        ld b,4
.n:     ld a,(iy + 5)
        ld c,(iy + 4)
        dec c
        jr z,.dn
        inc a                           ; forward: 1..4
        cp 5
        jr c,.ok
        ld a,1
        jr .ok
.dn:    cp 2                            ; back: 4..1
        jr c,.w4
        dec a
        jr .ok
.w4:    ld a,4
.ok:    ld (iy + 5),a
        call mb_wp                      ; HL = its x
        ld a,h
        or l
        jr nz,mb_target
        djnz .n
        ld (iy + 4),$ff                 ; no waypoints at all
        ret

; IY's target = waypoint (iy + 5) of record IX
mb_target:
        call mb_wp
        ld (iy + 6),l
        ld (iy + 7),h
        ld (iy + 8),e
        ld (iy + 9),d
        ret

; HL = x, DE = y of waypoint (iy + 5) (1-4) of record IX
mb_wp:
        ld a,(iy + 5)
        dec a
        and 3
        add a,a
        add a,a
        add a,6
        ld e,a
        ld d,0
        push ix
        pop hl
        add hl,de
        ld d,(hl)
        inc hl
        ld e,(hl)
        inc hl
        push de
        ld d,(hl)
        inc hl
        ld e,(hl)
        pop hl
        ret

; each pass, before the items (main loop step 13): move, make solid, draw
mb_pass:
        nextreg $57,COLL_PAGE           ; the cells the blocks made solid last pass, back as they were
        ld a,(mb_saved_n)
        or a
        jr z,.go
        ld b,a
        ld hl,mb_saved
.rs:    ld e,(hl)
        inc hl
        ld d,(hl)
        inc hl
        ld a,(hl)
        inc hl
        ld (de),a
        djnz .rs
        xor a
        ld (mb_saved_n),a
.go:    ld b,0
.blk:   push bc
        ld a,b
        call mb_ptrs
        ld a,(iy + 4)
        cp $ff
        call nz,mb_one
        pop bc
        inc b
        ld a,b
        cp MB_N
        jr c,.blk
        ret

; one active block (IX record, IY state)
mb_one:
        ld a,(iy + 5)
        cp $ff
        jr z,.solid                     ; arrived: stays
        ld l,(iy + 6)                   ; x toward the target, speed px at most
        ld h,(iy + 7)
        ld e,(iy + 0)
        ld d,(iy + 1)
        call mb_step
        ld (iy + 0),l
        ld (iy + 1),h
        ld c,a                          ; (arrived in x: A = 0)
        ld l,(iy + 8)
        ld h,(iy + 9)
        ld e,(iy + 2)
        ld d,(iy + 3)
        call mb_step
        ld (iy + 2),l
        ld (iy + 3),h
        or c
        jr nz,.solid
        ld a,(iy + 4)                   ; at the waypoint: once -> stop; cycle -> the next
        cp 2
        jr nz,.cyc
        ld (iy + 5),$ff
        jr .solid
.cyc:   call mb_next
.solid: bit 7,(ix + 26)
        call z,mb_collide
        jp mb_draw

; HL = target, DE = position, speed (iy + 10): HL = new position, A = 0 if it reached the target
mb_step:
        push hl
        or a
        sbc hl,de                       ; HL = target - position
        ld a,h
        or l
        jr z,.at
        ld c,(iy + 10)
        ld b,0
        bit 7,h
        jr nz,.neg
        sbc hl,bc                       ; remaining > speed: move speed
        jr c,.at
        jr z,.at
        ex de,hl
        add hl,bc
        pop de
        ld a,1
        ret
.neg:   add hl,bc                       ; (negative remaining)
        jr c,.at
        jr z,.at
        ex de,hl
        or a
        sbc hl,bc
        pop de
        ld a,1
        ret
.at:    pop hl
        xor a
        ret

; its (w+1) x (h+1) cells from cell ((x+16) & ~31, (y+8) & ~15): saved, then made solid
mb_collide:
        ld a,(ix + 27)
        inc a
        ld b,a                          ; rows
        ld l,(iy + 2)
        ld h,(iy + 3)
        ld de,8
        add hl,de
        ex de,hl
.row:   push bc
        push de
        ld a,(ix + 26)
        and 7
        inc a
        ld b,a                          ; columns
        ld l,(iy + 0)
        ld h,(iy + 1)
        ld de,16
        add hl,de
        pop de
        push de
.col:   push bc
        push hl
        push de
        call cell_addr                  ; (COLL_PAGE is in MMU7)
        ld a,(mb_saved_n)
        cp 64
        jr nc,.full
        inc a
        ld (mb_saved_n),a
        dec a
        ld c,a
        add a,a
        add a,c
        ld c,a
        ld b,0
        push hl
        ld hl,mb_saved
        add hl,bc
        pop bc                          ; BC = the cell
        ld (hl),c
        inc hl
        ld (hl),b
        inc hl
        ld a,(bc)
        ld (hl),a
        ld a,1
        ld (bc),a
.full:  pop de
        pop hl
        ld bc,32
        add hl,bc
        pop bc
        djnz .col
        pop de
        ex de,hl
        ld bc,16
        add hl,bc
        ex de,hl
        pop bc
        djnz .row
        ret

; draw: frame SPR_BLK_FIRST + 100 * half + cell, at every cell of the rectangle
mb_draw:
        ld a,(g_half)
        ld b,a
        ld a,(ix + 4)
        ld l,a
        ld h,0
        ld de,SPR_BLK_FIRST
        add hl,de
        ld a,b
        or a
        jr z,.a
        ld de,100
        add hl,de
.a:     ld (mb_frame),hl
        ld a,(ix + 27)
        inc a
        ld b,a
        ld e,(iy + 2)
        ld d,(iy + 3)
.r:     push bc
        ld a,(ix + 26)
        and 7
        inc a
        ld b,a
        ld l,(iy + 0)
        ld h,(iy + 1)
.c:     push bc
        push hl
        push de
        ld bc,(mb_frame)
        call spr_add
        pop de
        pop hl
        ld bc,32
        add hl,bc
        pop bc
        djnz .c
        ex de,hl
        ld bc,16
        add hl,bc
        ex de,hl
        pop bc
        djnz .r
        ret

; ---- teleports: a door of kind 1 or a stone asks (lg_tp_req / lg_tp_dest, sound (5,25)); the pass's end places
; the hero, the same for both. x_teleport (a stone, items.asm): DE = the destination word (column << 8
; | row), or carry: the next word of the level's stone list
lg_teleport:
        call c,lg_tp_next
        ld (lg_tp_dest),de
        ld a,1
        ld (lg_tp_req),a
        ld a,5
        ld c,25
        jp sfx

; DE = the stone list's next word (lg_tp_off += 2); past the list 0 (levels 3 and 4's lists are zeros)
lg_tp_next:
        ld a,(lg_tp_off)
        ld e,a
        cp 254
        jr nc,.k
        add a,2
        ld (lg_tp_off),a
.k:     ld a,e
        ld de,0
        cp LG_TP_N * 2
        ret nc
        ld hl,lg_tp_list
        add hl,a
        ld e,(hl)
        inc hl
        ld d,(hl)
        ret

; A = an offset: the stone list = the level's (lg_tp_lev) + A
lg_tp_base:
        ld c,a
        ld a,(g_level)
        dec a
        and 3
        ld hl,lg_tp_lev
        add hl,a
        ld a,(hl)
        add a,c
        ld (lg_tp_off),a
        ret

; the end of every pass: a teleport asked -> the hero at (column * 32 + 16, row * 16), the row a signed byte, facing the
; camera (state 4, step 0); the familiar along; every wave B record cleared; the camera centred and
; the screen redrawn (after_pass)
lg_tp_pass:
        ld a,(lg_tp_req)
        or a
        ret z
        xor a
        ld (lg_tp_req),a
        ld de,(lg_tp_dest)
        ld l,d
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        ld bc,16
        add hl,bc
        ld (h_x),hl
        ld a,e
        ld l,a
        rla
        sbc a,a
        ld h,a
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        ld (h_y),hl
        call x_fam_follow
        ld hl,4
        ld (h_st),hl
        ld l,h
        ld (h_step),hl
        nextreg $56,WD_PAGE
        ld hl,WB_REC
        ld de,WB_REC + 1
        ld bc,WB_N * WREC_B - 1
        ld (hl),0
        ldir
        ld a,(g_req)
        or REQ_SCREEN | REQ_CENTRE
        ld (g_req),a
        ret

; ---- data -------------------------------------------------------------------------------------------------
; the stones' destination lists, all four levels' in a row (then zeros); a level starts at lg_tp_lev
lg_tp_list: dw $182c, $2027, $3129, $4804, $5009, $3129, $3129, $3129, $282c, $282c, $282c, $282c, $350c
LG_TP_N     equ ($ - lg_tp_list) / 2
lg_tp_lev:  db 0, 16, 26, 42
    IFDEF TPTEST
lg_tpt:     dw TPT_X, TPT_Y
            db 1, TPT_P & 255, TPT_P >> 8, 0
    ENDIF
lg_start:   dw 64, 944, 3888, 112, 64, 48, 384, 496
lg_start_state: db 4                                           ; facing the camera
lg_tiles:   ; per level: gate open T, gate close C, trapdoor open, trapdoor closed, gate close right, -
            db $3b, $38, $03, $20, $07, 0
            dw 0, 0, 0
            db $2e, $49, $3c, $4c, $02, 0
            dw 0, 0, 0
            db $47, $2b, $22, $21, $0a, 0
            dw 0, 0, 0
            db $1c, $2b, $42, $41, $4b, 0
            dw 0, 0, 0
lg_circle:  ; (dx, dy) x 32 around the hero's top-left
            db 11, 50, 15, 50, 20, 48, 24, 45, 27, 41, 30, 36, 33, 31, 34, 25, 34, 19, 34, 12, 33, 6, 30, 1
            db 27, -4, 24, -8, 20, -11, 15, -13, 11, -13, 7, -13, 2, -11, -2, -8, -5, -4, -8, 1, -11, 6
            db -12, 12, -12, 19, -12, 25, -11, 31, -8, 36, -5, 41, -2, 45, 2, 48, 7, 50
lg_records: dw lg_r1, lg_r2, lg_r3, lg_r4
; count ($FE special zone, 0 door only, $FF end), tally, title, actions (bit n = action n; bits 11-15 action 6's offset
; / 2, the record's +32), exit param
lg_r1:      db 3, 1
            dw t_w1, (1 << 6) | (1 << 8) | ((0 / 2) << 11)
            db 0
            db 6, 1
            dw t_w2, 1 | (1 << 5) | (1 << 6) | (1 << 8) | (1 << 9) | ((4 / 2) << 11)
            db 0
            db 8, 0
            dw 0, 0
            db 0
            db 12, 1
            dw t_l1, (1 << 1) | (1 << 8)
            db 2
            db $ff
lg_r2:      db 6, 1
            dw t_w1, (1 << 7) | (1 << 8) | (1 << 10)
            db 0
            db 10, 1
            dw t_w2, 1 | (1 << 6) | (1 << 7) | (1 << 8) | (1 << 9) | ((8 / 2) << 11)
            db 0
            db 11, 0
            dw 0, (1 << 7) | (1 << 8)
            db 0
            db 15, 0
            dw 0, (1 << 7)
            db 0
            db 0, 1
            dw t_l2, (1 << 1) | (1 << 8)
            db 3
            db $ff
lg_r3:      db $fe, 1
            dw t_w1, 1 | (1 << 7) | (1 << 8) | (1 << 9) | (1 << 10)
            db 0
            db 6, 1
            dw t_w2, (1 << 5) | (1 << 7) | (1 << 8) | (1 << 9)
            db 0
            db 0, 1
            dw t_l3, (1 << 1) | (1 << 8) | (1 << 9)
            db 4
            db $ff
lg_r4:      db 5, 1
            dw t_w1, 1 | (1 << 8) | (1 << 9) | (1 << 10)
            db 0
            db 6, 0
            dw 0, (1 << 9)
            db 0
            db 9, 0
            dw 0, (1 << 9)
            db 0
            db 12, 1
            dw t_w2, (1 << 7) | (1 << 9)
            db 0
            db 20, 1                        ; GAME: the tally only (count 20, no actions; the ending
            dw t_game, 0                    ; follows: lg_guardian)
            db 5
            db $ff
t_w1:       db "WORLD ONE", 0
t_w2:       db "WORLD TWO", 0
t_l1:       db "LEVEL ONE", 0
t_l2:       db "LEVEL TWO", 0
t_l3:       db "LEVEL THREE", 0
t_game:     db "GAME", 0
t_lastg:    db "                                "      ; (the text starts with a bar's width of spaces)
            db "you have destroyed the last great guardian.  reluctantly, the gods bestow upon you the greatest "
            db "gift of all - immortality.......    collect your gift", 0

lg_v:       db 0
lg_kind:    db 0
lg_param:   db 0
lg_entry:   dw 0
lg_tile:    ds 6
lg_snd:     db 0
lg_rcount:  db 0
lg_rec:     db 0
    IFDEF EVTTEST
lg_etime:   db 0
lg_eidx:    db 0
lg_edummy:  ds 4
    ENDIF
    IFDEF FLOWTEST
lg_ftime:   db 0
    ENDIF
lg_ring:    ds 24                       ; 6 x (x, y)
lg_restart: dw 0, 0
lg_cx:      dw 0
lg_cy:      dw 0
lg_rscan:   db 32, 0, -32, 0, 0, -16, 32, -16, -32, -16, 0, 16, 32, 16, -32, 16    ; RESPAWN_SCAN as dx, dy
            db 0, 32, 32, 32, -32, 32, 0, 48, 32, 48, -32, 48, 0, 0
lg_prev:    db 24
lg_death:   db 0
lg_orbit:   db 0
lg_lastkeys: db 0
lg_doors_n: db 0
lg_doors:   ds 10 * 8
lg_tp_req:  db 0                        ; kind 1: a teleport this pass
lg_tp_dest: dw 0
lg_tp_off:  db 0                        ; offset into lg_tp_list
lg_shopt:   db 0                        ; shopkeeper countdown (0 idle)
lg_end:     db 0                        ; the ending: 0 off, 1 timing, 2 message, 3 the gift
lg_endt:    dw 0
lg_gift:    db 0
mb_col:     db 0
mb_frame:   dw 0
mb_saved_n: db 0
mb_saved:   ds 64 * 3                   ; cell address, old value
mb_state:   ds MB_N * 12
