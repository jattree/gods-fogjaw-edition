; The shopkeeper walking in before the shop (page 80, PG_FRONT). logic.asm runs the countdown
; (lg_shopt); this file has the rest. Entry points (far.asm stubs x_kpr_<name>):
;   kpr_init: level start (visit 0, walker off)
;   kpr_summon: the shop potion: g_hold = 1 (the walker comes from the right: turn right) or 2 (turn left), from
;       the coming visit's spot. hero.asm feeds RIGHT / LEFT into the hero until he faces that way, then skips his
;       update; g_hold = 3 skips it too (frozen while he walks)
;   kpr_start: the countdown ran out: the walk frames loaded, the walker at the visit's spot (visit + 1),
;       g_hold = 3
;   kpr_pass: each pass while g_hold = 3 (game.asm): walk, draw, and on touching the hero the shop
;       (g_req REQ_SHOP, g_hold = 0)
;
; Frames: shopspr 0-15 (32 x 48: 0-7 walking left, 8-15 walking right), disk frame 448 + dir * 4 + 4 + step. The
; level's monsters stay in their bank, so the 16 frames come
; from /gods/data/sprkpr.pat (96 raw 4-bit patterns, scripts/sprites.py keeper_pat) into the top 12 KB of the
; guardian bank (page KPR_PAGE + $1000 .. KPR_PAGE + 1 end: past every guardian file but sprgrd2's), as global
; frames 940-955 (sprites.asm spr_frame). If a guardian has been loaded in this half (fighting or dead), its file
; is read again when the walker reaches the hero. There is no "LOADING PLEASE WAIT" while it loads the shop group
; (a few frames from the card), as grd_load leaves it out.

kpr_init:
        xor a
        ld (kpr_visit),a
        ret

; -> HL = the coming visit's spot (x, y, dir: words) in kpr_spots (((level - 1) * 2 + visit) * 6)
kpr_spot:
        ld a,(g_level)
        dec a
        add a,a
        ld hl,kpr_visit
        add a,(hl)
        cp 8
        jr c,.ok
        ld a,7                          ; (past the table: its last spot)
.ok:    ld l,a
        add a,a
        add a,l
        add a,a
        ld l,a
        ld h,0
        ld de,kpr_spots
        add hl,de
        ret

kpr_summon:
        call kpr_spot
        ld de,5
        add hl,de
        ld a,(hl)                       ; dir < 0: he comes from the right, the hero turns right (state 1)
        rlca
        and 1
        ld b,a
        ld a,2
        sub b                           ; 1 = face right, 2 = face left
        ld (g_hold),a
        ret

kpr_start:
        call kpr_spot
        ld de,kpr_x
        ld bc,6
        ldir
        ld hl,kpr_visit
        inc (hl)
    IFDEF KPRTEST
        ld hl,(h_x)                     ; (test builds: he starts 192 px right of the hero, walking left)
        ld de,192
        add hl,de
        ld (kpr_x),hl
        ld hl,(h_y)
        ld (kpr_y),hl
        ld a,-1
        ld (kpr_dir),a
    ENDIF
        xor a
        ld (kpr_step),a
        ld a,3
        ld (g_hold),a
        ld ix,kpr_path                  ; the walk frames (no file: he walks unseen)
        call lv_open
        ret c
        nextreg $56,KPR_PAGE
        ld ix,$d000
        ld bc,$1000
        call lv_read
        jp c,lv_close
        nextreg $56,KPR_PAGE + 1
        ld ix,$c000
        ld bc,$2000
        call lv_read
        jp lv_close

kpr_pass:
        ld hl,(kpr_x)
        ld a,(h_half)                   ; h_half != 0: a step of 6 px
        or a
        jr z,.draw
        ld a,(kpr_dir)
        ld e,a
        add a,a
        add a,e
        add a,a
        ld e,a
        rla
        sbc a,a
        ld d,a
        add hl,de
        ld (kpr_x),hl
        ld a,l                          ; near a column edge (x & 31 <= 4 or >= 28): the wall test
        and 31
        cp 5
        jr c,.wall
        cp 28
        jr c,.draw
.wall:  call kpr_wall
        jr nz,.draw
        ld a,(kpr_dir)
        neg
        ld (kpr_dir),a
.draw:  ld a,(kpr_dir)                  ; frame 940 + dir * 4 + 4 + step
        add a,a
        add a,a
        add a,4
        ld hl,kpr_step
        add a,(hl)
        ld c,a
        ld b,0
        ld hl,SPR_KPR_FIRST
        add hl,bc
        ld b,h
        ld c,l
        ld hl,(kpr_x)
        ld de,(kpr_y)
        call spr_add
        ld a,(h_half)                   ; the step on the other passes
        or a
        jr nz,.hit
        ld a,(kpr_step)
        inc a
        and 7
        ld (kpr_step),a
.hit:   call kpr_touch                  ; hero contact with a 32 x 48 box (no damage here)
        ret nc
        xor a                           ; walker off, into the shop
        ld (g_hold),a
        ld a,(g_req)
        or REQ_SHOP
        ld (g_req),a
        ld a,(g_guardian)               ; a guardian's frames under ours: read them again
        ld hl,g_grd_dead
        or (hl)
        ret z
        ld a,(g_level)
        jp load_grd

; the wall test: the 4 cells in the column ahead (x >> 5 + dir), from row y >> 4: Z = turn round (a wall in the
; top 3, or no floor in the 4th)
kpr_wall:
        nextreg $57,COLL_PAGE
        ld hl,(kpr_y)                   ; row * 128
        ld a,l
        and $f0
        ld l,a
        add hl,hl
        add hl,hl
        add hl,hl
        ld de,(kpr_x)                   ; + (x >> 5) + dir
        sla e
        rl d
        sla e
        rl d
        sla e
        rl d
        ld a,(kpr_dir)
        add a,d
        and $7f
        ld e,a
        ld d,0
        add hl,de
        ld a,h
        and $1f
        or $e0
        ld h,a
        ld de,128
        ld b,3
.w:     ld a,(hl)
        cp 1
        ret z
        add hl,de
        ld a,h
        and $1f
        or $e0
        ld h,a
        djnz .w
        ld a,(hl)
        cp 1
        jr z,.fl
        xor a                           ; no floor: Z
        ret
.fl:    or a                            ; NZ
        ret

; carry if the walker's box touches the hero's (centre x + 16 in hero x + 10 - 16 .. hero x + 22 + 16,
; centre y + 24 in hero y + 8 (+ 20 crouching, states 18/19) - 24 .. hero y + 38 + 24)
kpr_touch:
        ld hl,(kpr_x)                   ; hero x - 22 <= x <= hero x + 22
        ld de,(h_x)
        or a
        sbc hl,de
        ld de,22
        add hl,de
        bit 7,h
        ret nz                          ; (NC)
        ld de,45
        or a
        sbc hl,de
        ret nc
        ld a,(h_st)                     ; hero y - 40 (crouching - 20) <= y <= hero y + 38
        sub 18
        cp 2
        ld de,40
        jr nc,.top
        ld de,20
.top:   ld hl,(kpr_y)
        ld bc,(h_y)
        or a
        sbc hl,bc
        add hl,de                       ; HL = y - hero y + top
        bit 7,h
        ret nz
        ex de,hl
        ld bc,39
        add hl,bc                       ; HL = top + 39
        ex de,hl
        or a
        sbc hl,de                       ; carry: touching
        ret

; x, y, dir per level and visit (1 then 2); dir 0 = he stands (level 4's second)
kpr_spots:
        dw 1664, 944, -1,  3680, 384, 1
        dw 704, 960, 1,    480, 960, -1
        dw 1440, 784, -1,  768, 160, 1
        dw 704, 176, -1,   384, 800, 0

kpr_path:   db "data/sprkpr.pat", 0
kpr_visit:  db 0                        ; visits this level
kpr_x:      dw 0
kpr_y:      dw 0
kpr_dir:    dw 0
kpr_step:   db 0
