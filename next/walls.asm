; Breakable walls. Code page
; PG_LOGIC (after logic.asm). Map block 21 is the breakable wall of worlds 3 and 4 (every block-21 cell of lev3a/3b/
; lev4a/4b has collision 1; block 11 is the open background behind it).
;
; How they break:
;   A hit on a cell (wall_shot, wall_bomb) looks for it in the list (40 x 6: x, y, hp) among
;     entries still being hit (hp < 0). Found: hp -= damage (+50 when the weapon in that bank is weapon 10, the mace);
;     hp < -200 -> hp = 0 (crumbling starts). Not found: the first free entry gets (x, y, hp = -1),
;     so the first hit only registers the cell, it does no damage.
;   Shots: collision 1 at the test point, map byte 21 and world 3 or 4; damage =
;     the bank's weapon power. Falling bombs: map byte 21 at ((x + 5) >> 5, (y >> 4) + 2), no world
;     or collision test; damage 250, the mace test on bank 0.
;   Each pass, before the moving blocks: for every entry
;     with hp >= 0: draw 32-wide frame base + hp at the cell (517 in worlds 1-3, 518 in world 4: the four crumbling
;     frames of the level sheets, 517-520 in level3a/b, 518-521 in level4a/b); on h_half passes hp++, and past
;     3 the cell is logged (100 at most), opened (collision 0, map 11; log full:
;     nothing changes) and the entry freed. So frames 0..3 show for two passes each.
;   A full level load clears the log and the list; the b
;     half's load keeps both. Record action 9 rebuilds every logged
;     cell as map 21 / collision 1 and clears the list. At a level start the log is already empty; action 9 is
;     what rebuilds walls in play (world 3 WORLD TWO, world 4 records at 5, 6, 9, 12 restart points).
;   Player time bombs do not break walls: the explosion removes class-4 items (spikes) instead
;     (items.asm item_clear_box).
;
; The lists live in page SHOT_PAGE (12) at +$1000 (engine.md), in MMU6 while this code runs (the caller's MMU6
; is put back). An all-zero entry is free (wpn_init clears the whole page at a new level, which is a valid state).
;   list  WL_LIST: 40 x 6: used (0 free), column, row, 0, hp (word, signed)
;   log   WL_LOG: 100 x 2: column | $80 (0 = free), row
; The cell changes go through map_set / coll_set, so both Layer 2 buffers redraw the cell's column.
;
; Entry points:
;   walls_init   (logic_init) A = 0 a new level: list and log cleared; A = 1 the b half: kept. AF kept
;   walls_reset  (record action 9) logged cells rebuilt, list cleared
;   walls_pass   (x_walls_pass, each pass before the moving blocks)
;   wall_shot    (x_wall_shot, weapons' wall test) HL = x, DE = y of the solid test point, A = bank
;   wall_bomb    (x_wall_bomb, falling bombs) HL = bomb x, DE = bomb y

WL_LIST     equ $c000 + $1000
WL_N        equ 40
WL_LOG      equ $c000 + $1100
WL_LOGN     equ 100
WL_END      equ WL_LOG + WL_LOGN * 2

; ---- level start / record action 9 -------------------------------------------------------------------------------
walls_init:
        or a
        ret nz                          ; the b half: as they are
        push af
        call wl_map
        ld hl,WL_LIST
        ld de,WL_LIST + 1
        ld bc,WL_END - WL_LIST - 1
        ld (hl),0
        ldir
        xor a
        ld (wl_any),a
        call wl_unmap
        pop af
        ret

walls_reset:
        call wl_map
        ld hl,WL_LOG                    ; every logged cell back to block 21, collision 1
        ld b,WL_LOGN
.r:     ld a,(hl)
        or a
        jr z,.n
        push bc
        push hl
        and $7f
        inc hl
        ld e,(hl)
        call wl_cellxy
        ld a,21
        call map_set
        ld a,1
        call coll_set
        pop hl
        pop bc
        ld (hl),0
.n:     inc hl
        inc hl
        djnz .r
        ld hl,WL_LIST                   ; the list emptied (crumbles in progress stop where they are)
        ld de,WL_LIST + 1
        ld bc,WL_N * 6 - 1
        ld (hl),0
        ldir
        ld a,(g_redraw_n)               ; more columns than the redraw queue holds: the whole screen instead
        cp 8
        jr c,.q
        ld a,(g_req)
        or REQ_SCREEN
        ld (g_req),a
.q:     jp wl_unmap

; ---- each pass --------------------------------------------------------------------------------------------
walls_pass:
    IFDEF WALLBOMB
        ld a,(wl_tb)                    ; (test builds: a falling bomb onto the wall at column 23 of level 4a)
        inc a
        ld (wl_tb),a
        cp 10
        jr nz,.tb
        ld hl,725
        ld de,384
        call x_wav_bomb
.tb:    cp 60                           ; (and record action 9's rebuild 50 passes later)
        call z,walls_reset
    ENDIF
    IFDEF WALLSPIKE
        ld a,(wl_tb)                    ; (test builds: level 1a's two spikes at (443, 960), (462, 960) as a time
        inc a                           ; bomb at (456, 970) would clear them, item_clear_box)
        ld (wl_tb),a
        cp 10
        jr nz,.ts
        ld hl,456 - 16
        ld de,970 - 20
        call x_item_clear_box
.ts:
    ENDIF
        ld a,(wl_any)                   ; (nothing to do until a cell is registered)
        or a
        ret z
        call wl_map
        ld ix,WL_LIST
        ld b,WL_N
.e:     push bc
        ld a,(ix + 0)
        or a
        jr z,.n
        bit 7,(ix + 5)                  ; hp < 0: still being hit
        jr nz,.n
        call wl_xy                      ; frame base + hp at the cell
        ld bc,517
        ld a,(g_level)
        cp 4
        jr nz,.w
        inc c
.w:     ld a,(ix + 4)
        add a,c
        ld c,a
        call spr_add
        ld hl,(h_half)                  ; every second pass the next frame; after the fourth the cell opens
        ld a,h
        or l
        jr z,.n
        inc (ix + 4)
        ld a,(ix + 4)
        cp 4
        jr c,.n
        call wl_open
        ld (ix + 0),0
.n:     ld de,6
        add ix,de
        pop bc
        djnz .e
        jp wl_unmap

; IX = entry: the cell logged and opened (map 11, collision 0); the log full: nothing
wl_open:
        ld hl,WL_LOG
        ld b,WL_LOGN
.f:     ld a,(hl)
        or a
        jr z,.got
        inc hl
        inc hl
        djnz .f
        ret
.got:   ld a,(ix + 1)
        or $80
        ld (hl),a
        inc hl
        ld a,(ix + 2)
        ld (hl),a
        call wl_xy
        ld a,11
        call map_set
        xor a
        jp coll_set

; ---- hits ----------------------------------------------------------------------------------------------------------
; the weapons' wall test: HL = x, DE = y of the test point (collision 1 there), A = bank
wall_shot:
        ld c,a
        ld a,(g_level)                  ; world >= 3 and map block 21
        cp 3
        ret c
        call wl_block
        cp 21
        ret nz
        ld a,c
        push hl
        ld hl,g_power                   ; damage = the bank's power (W.+8), +50 for the mace
        add hl,a
        ld c,(hl)
        pop hl
        ld b,0
        jr wl_damage

; a falling bomb: HL = x, DE = y; map block 21 at (x + 5, y + 32): 250 (+50 if bank 0 holds the mace)
wall_bomb:
        ex de,hl
        ld bc,32
        add hl,bc
        ex de,hl                        ; DE = y + 32 (past the map's last row:
        ld a,d                          ; no value is 21 in play: skipped)
        cp 4
        ret nc
        ld bc,5
        add hl,bc
        call wl_block
        cp 21
        ret nz
        xor a
        ld bc,250

; HL = x, DE = y in the cell, BC = damage, A = bank for the mace test
wl_damage:
        push hl
        ld hl,g_weapon
        add hl,a
        ld a,(hl)
        cp 10
        jr nz,.nm
        ld hl,50
        add hl,bc
        ld c,l
        ld b,h
.nm:    pop hl
        ld (wl_dmg),bc
        call wl_cell                    ; A = column, E = row
        ld (wl_c),a
        ld a,e
        ld (wl_r),a
        call wl_map
        ld ix,WL_LIST                   ; the cell among those still being hit
        ld b,WL_N
.f:     ld a,(ix + 0)
        or a
        jr z,.fn
        ld a,(wl_c)
        cp (ix + 1)
        jr nz,.fn
        ld a,(wl_r)
        cp (ix + 2)
        jr nz,.fn
        bit 7,(ix + 5)
        jr nz,.hit
.fn:    ld de,6
        add ix,de
        djnz .f
        ld ix,WL_LIST                   ; not there: the first free entry, hp -1 (no damage yet)
        ld b,WL_N
.g:     ld a,(ix + 0)
        or a
        jr z,.reg
        ld de,6
        add ix,de
        djnz .g
        jp wl_unmap                     ; (full)
.reg:   inc a
        ld (ix + 0),a
        ld (wl_any),a
        ld a,(wl_c)
        ld (ix + 1),a
        ld a,(wl_r)
        ld (ix + 2),a
        ld (ix + 3),0
        ld (ix + 4),$ff
        ld (ix + 5),$ff
        jp wl_unmap
.hit:   ld l,(ix + 4)                   ; hp -= damage; below -200: 0, the crumbling starts
        ld h,(ix + 5)
        ld de,(wl_dmg)
        or a
        sbc hl,de
        ld de,-200
        call cmp_signed
        jr nc,.st
        ld hl,0
.st:    ld (ix + 4),l
        ld (ix + 5),h
        jp wl_unmap

; ---- helpers -------------------------------------------------------------------------------------------------------
; HL = x, DE = y -> A = map byte there (MMU7 = the map). HL, DE, BC kept
wl_block:
        push hl
        push de
        nextreg $57,MAP_PAGE
        call cell_addr
        ld a,(hl)
        pop de
        pop hl
        ret

; HL = x, DE = y -> A = column, E = row
wl_cell:
        push de
        ex de,hl
        ld b,5
        bsrl de,b
        ld a,e
        pop de
        ld b,4
        bsrl de,b
        ret

; IX = entry -> HL = column * 32, DE = row * 16
wl_xy:
        ld a,(ix + 1)
        ld e,(ix + 2)
; A = column, E = row -> HL = column * 32, DE = row * 16
wl_cellxy:
        ld d,0
        ld b,4
        bsla de,b
        push de
        ld e,a
        ld d,0
        ld b,5
        bsla de,b
        ex de,hl
        pop de
        ret

; MMU6 = SHOT_PAGE (the lists), the caller's page kept for wl_unmap. BC, AF lost
wl_map:
        ld a,$56
        call rdreg
        ld (wl_mmu6),a
        nextreg $56,SHOT_PAGE
        ret

wl_unmap:
        push af
        ld a,(wl_mmu6)
        nextreg $56,a
        pop af
        ret

wl_mmu6:    db 0
wl_any:     db 0                        ; a cell was registered
wl_dmg:     dw 0
wl_c:       db 0
wl_r:       db 0
wl_tb:      db 0                        ; (test builds' pass counter)
