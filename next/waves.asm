; "Intelligent" monster waves A (trigger kind 4, walkers with a path search) and B (trigger kind 5, steering flyers):
; Code page 84 (PG_WAVES) in MMU3, page 15 (WD_PAGE, waves3.asm) in MMU6 at $C000 for the
; wave state, shared helpers and the path search, and page 95 (PG_WAVES2, waves2.asm, through stubs) for the wave A
; movement handlers and the item- and map-spawned monsters. A far call can change MMU6, so every one is
; followed by nextreg $56,WD_PAGE.
; The shared hit test, monster shots and appear sparkles are the monsters module's (x_mon_hit, x_mon_shot_*,
; x_mon_sparkle).
;
; Entry points (far.asm stubs x_<name>):
;   wav_init       level start
;   wav_pass       each pass after the hero (not called in guardian fights)
;   wav_start_a    A = param: trigger kind 4 (descriptor alfils + 4516 + 22p)
;   wav_start_b    A = param: trigger kind 5 (descriptor alfils + 3416 + 22p)
;   (wav_hatch, wav_bomb, wav_bombs: waves2.asm)
; Words are little-endian here; record offsets are the ones the level files' descriptors use.

WD_PAGE     equ 15                      ; this module's state and the movement code (waves3.asm), MMU6 at $C000
WV_ITEMPG   equ 13                      ; the item list: 200 x 8 (x, y, type, active, fall, spare)

; Memory: page 84 (this code), page 95 (waves2.asm: wave A movement, the families) and page 15 (waves3.asm, MMU6:
; the wave state, shared helpers, the path search). Wave B gets 6 waves (its 10 records share room for 6
; waves' slots); their leaders' trails are in page 1 above calfils (WB_TRPG, MMU7 while one is read or written).
; WAV_EXTRA (pot turrets and crawlers, falling bombs, chain formations $40 / $80 / $C0, shot dodging) is on.
WAV_EXTRA   equ 1
WA_N        equ 10                      ; wave A waves, 10 members each
WB_N        equ 6                       ; wave B waves (10 records, room for 6), 10 members each
WREC_A      equ 36                      ; wave A record: +0 state, +1 bonus given, +12 descriptor (22)
TRAIL       equ 400                     ; the leader's trail ring: 100 x (x, y)
WREC_B      equ 36                      ; wave B record: +12 descriptor; the trail in page 1
WB_TRPG     equ 1                       ; trails: page 1 +$0400 (calfils ends at +$0238), wave w at +$0400 + 400w
WB_TRAILS   equ $e400                   ; (page 1 in MMU7)
RD          equ 12                      ; descriptor copy in a record (IY + RD + field)
D_N         equ 0
D_HP        equ 1
D_FLH       equ 4                       ; flags word, big-endian: high byte
D_FLL       equ 5                       ; low byte
D_SHOT      equ 6
D_TYPE      equ 7
D_MODE      equ 8
D_PROB      equ 9
D_P10       equ 10
D_SPD       equ 11
D_JMP       equ 12
D_BUD       equ 13
D_DODGE     equ 15
D_DROPH     equ 16
D_DROPL     equ 17
D_COL       equ 18
D_ROW       equ 19
D_GAP       equ 20

; wave B record fields
RB_SPC      equ 2                       ; special member (-1 none)
RB_CLEN     equ 3                       ; chain length
RB_ALIVE    equ 4
RB_ANG      equ 5                       ; orbit angle 0..127
RB_MASK     equ 6                       ; chain mask (word)
RB_TLEN     equ 8                       ; trail entries (word)
RB_TOFF     equ 10                      ; trail write offset (word, 0..396)

; ---- entry points ------------------------------------------------------------------------------------------------

wav_init:
        nextreg $56,WD_PAGE
        ld hl,WA_REC                    ; every wave free, every list empty
        ld de,WA_REC + 1
        ld bc,WD_END - WA_REC - 1
        ld (hl),0
        ldir
        xor a
        ld (pf_mode),a
        ld (vis_ok),a
        call x_wv2_init
        nextreg $56,WD_PAGE
        ret

; A = param: a wave A (kind 4) into the first free record (none free: nothing, the trigger is used up anyway)
wav_start_a:
        ld c,a
        nextreg $56,WD_PAGE
        ld iy,WA_REC
        ld de,WREC_A
        ld b,WA_N
.f:     ld a,(iy + 0)
        or a
        jr z,.got
        add iy,de
        djnz .f
        ret
.got:   ld (iy + 0),2
        ld d,c
        ld e,22
        mul d,e
        ld hl,4516
        add hl,de
        jr desc_copy

; A = param: a wave B (kind 5)
wav_start_b:
        ld c,a
        nextreg $56,WD_PAGE
        ld iy,WB_REC
        ld de,WREC_B
        ld b,WB_N
.f:     ld a,(iy + 0)
        or a
        jr z,.got
        add iy,de
        djnz .f
        ret
.got:   ld (iy + 0),2
        ld d,c
        ld e,22
        mul d,e
        ld hl,3416
        add hl,de

; HL = alfils offset (< 8192, page 0): its 22 bytes to IY + RD
desc_copy:
        nextreg $57,LT_ALF
        ld a,h
        or $e0
        ld h,a
        push iy
        pop de
        ld a,RD
        add de,a
        ld bc,22
        ldir
        ret

; each pass after the hero
wav_pass:
        nextreg $56,WD_PAGE
        call wcam
    IFDEF WVT_TPRE
        call wvt_test                   ; (test builds: traced before the bats, as the recording)
    ENDIF
        xor a
        ld (vis_ok),a
        call vis_get                    ; this pass's visible items (the path search in page 67 reads them)
        call zone_weights               ; the zone weights, right after the hero
        call x_wv2_pre                  ; homing bats, crawlers, pot turrets
        nextreg $56,WD_PAGE
    IFDEF WVTEST
      IFNDEF WVT_TPRE
        call wvt_test                   ; (test builds: traced as wave A starts, as the recording)
      ENDIF
    ENDIF
    IFDEF WVT_RNG
      IFDEF WVT_A
        call wvt_rzero
      ENDIF
    ENDIF
        call wa_update
        call hero_mark
    IFDEF WVT_RNG
      IFNDEF WVT_A
        call wvt_rzero
      ENDIF
    ENDIF
        call wb_update
        jp x_wv2_post                   ; bombs, nests, nest flyers, spore plants, spores

    IFDEF WVTEST
; Test builds (ASMDEFS="-DWVTEST -DWVT_X=x -DWVT_Y=y -DWVT_B=param ..."): on pass WVT_HP the hero to (WVT_X, WVT_Y) with
; the camera centred; on pass WVT_T (> 2) wave WVT_A / WVT_B (param) started, item WVT_I hatched at (WVT_IX, WVT_IY).
; Every pass from WVT_TS on a trace record into page 1 +$0E00 (MMU7 $EE00, until full): hero x, y, camera x, y,
; hero state, random index (words), then for each of WVT_CNT records WVT_STRIDE apart from WVT_SRC (page 15) the
; fields of wvt_fl (WVT_KIND 1 wave B, 2 wave A; 3: 16 * WVT_CNT bytes of page 95 at WVT_SRC, a family's list),
; for comparing with a recording of the original game. Read from a snapshot.
      IFNDEF WVT_T
WVT_T       equ 3
      ENDIF
      IFNDEF WVT_TS
WVT_TS      equ 1
      ENDIF
      IFNDEF WVT_HP
WVT_HP      equ WVT_T - 9               ; the hero placed: the recording's setup pass
      ENDIF
      IFNDEF WVT_KIND
WVT_KIND    equ 1
      ENDIF
      IFNDEF WVT_CNT
WVT_CNT     equ 3
      ENDIF
      IFNDEF WVT_XL
WVT_XL      equ 0
      ENDIF
      IF WVT_XL
wvt_xbuf:   ds WVT_XL
      ENDIF
      IF WVT_KIND == 1
        IFNDEF WVT_SRC
WVT_SRC     equ WB_SLOT
        ENDIF
WVT_STRIDE  equ 40
wvt_fl:     db 0, 4, 4, 2, 8, 2, 18, 4, 25, 2, 36, 1, 39, 1, 0         ; 16 bytes a member
      ELSE
        IF WVT_KIND == 2
          IFNDEF WVT_SRC
WVT_SRC     equ WA_SLOT
          ENDIF
WVT_STRIDE  equ 24
wvt_fl:     db 0, 4, 4, 4, 8, 3, 18, 2, 14, 2, 16, 1, 0                 ; 16 bytes a member
        ELSE                            ; WVT_KIND 3: 16 * WVT_CNT bytes as they are from WVT_SRC in page 95 (a list)
wvt_buf:    ds 16 * WVT_CNT
        ENDIF
      ENDIF
wvt_test:
        ld hl,(wvt_n)
        inc hl
        ld (wvt_n),hl
        ld de,WVT_T
        or a
        sbc hl,de
        jr z,.go
        ld hl,(wvt_n)
        ld de,WVT_HP
        or a
        sbc hl,de
        jr nz,.tr
      IFDEF WVT_X
        ld hl,WVT_X
        ld (h_x),hl
        ld hl,WVT_Y
        ld (h_y),hl
        ld a,(g_req)
        or REQ_SCREEN | REQ_CENTRE
        ld (g_req),a
        call camera_centre              ; (and the camera at once, for the rest of the pass, as the recording)
        ld hl,(c_x)
        ld (wv_cx),hl
        ld hl,(c_y)
        ld (wv_cy),hl
      ENDIF
        xor a                           ; (no level-start orbit shield: in the recording it has run out)
        ld (g_invuln),a
        ld (h_alt),a                   ; (h_half, h_alt and the random index from 0 before wave B,
        ld h,a                          ; as in the recording)
        ld l,a
        ld (h_half),hl
      IFDEF WVT_RNG
        inc a
        ld (wvt_rz),a
      ENDIF
        nextreg $57,PG_WAVES2           ; (the w1b nest round from slot 0, as the recording)
        xor a
        ld (nest_i - $6000 + $e000),a
        ld hl,$ffff
        ld (g_invuln_t),hl
      IFDEF WVT_BOMB
        ld hl,WVT_X + WVT_BOMB - 11     ; (falling bombs at (hero x + WVT_BOMB, hero y - 96) and 64 to the right)
        ld de,WVT_Y - 96
        call x_wav_bomb
        ld hl,WVT_X + WVT_BOMB + 64 - 11
        ld de,WVT_Y - 96
        call x_wav_bomb
        nextreg $56,WD_PAGE
      ENDIF
      IFDEF WVT_SX
        ld hl,WVT_SX                    ; (a teleport stone at (WVT_SX, WVT_SY), as the recording)
        ld de,WVT_SY
        ld a,54
        call x_item_spawn
        nextreg $56,WD_PAGE
      ENDIF
      IFDEF WVT_W
        ld a,WVT_W                      ; (and weapon WVT_W in hand)
        call x_weapon_pickup
        nextreg $56,WD_PAGE
      ENDIF
        jr .tr
.go:
      IFDEF WVT_RNG
        ld a,1                          ; (the random index from 0 just before the wave's updater, as the recording)
        ld (wvt_rz),a
      ENDIF
      IFDEF WVT_B
        IFDEF WVT_BN
        ld b,WVT_BN                     ; (WVT_BN waves of it at once: the wave records' limit)
.bn:    push bc
        ld a,WVT_B
        call wav_start_b
        pop bc
        djnz .bn
        ELSE
        ld a,WVT_B
        call wav_start_b
        ENDIF
      ENDIF
      IFDEF WVT_A
        ld a,WVT_A
        call wav_start_a
      ENDIF
      IFDEF WVT_I
        ld hl,WVT_IX
        ld de,WVT_IY
        ld a,WVT_I
        call x_wav_hatch
      ENDIF
        nextreg $56,WD_PAGE
.tr:    ld hl,(wvt_n)
        ld de,WVT_TS
        or a
        sbc hl,de
        ret c
      IF WVT_KIND == 3
        nextreg $57,PG_WAVES2
        ld hl,WVT_SRC - $6000 + $e000
        ld de,wvt_buf
        ld bc,16 * WVT_CNT
        ldir
      ENDIF
      IF WVT_XL
        nextreg $57,WVT_XP              ; (and WVT_XL bytes of page WVT_XP at WVT_XA, a code page's $6000 address)
        ld hl,WVT_XA - $6000 + $e000
        ld de,wvt_xbuf
        ld bc,WVT_XL
        ldir
      ENDIF
        ld hl,(wvt_p)
        ld de,12 + 16 * WVT_CNT + WVT_XL
        add hl,de
        ret c                           ; full
        nextreg $57,WB_TRPG
        ld de,(wvt_p)
        ld (wvt_p),hl
        ld hl,h_x
        ld bc,4
        ldir
        ld hl,wv_cx                     ; (the camera the waves see, as the recording)
        ld bc,4
        ldir
        ld hl,h_st
        ld bc,2
        ldir
      IFDEF WVT_RNG
        ld hl,wvt_ri
      ELSE
        ld hl,wvt_n
      ENDIF
        ld bc,2
        ldir
      IF WVT_KIND == 3
        ld hl,wvt_buf
        ld bc,16 * WVT_CNT
        ldir
        jr .x
      ELSE
        ld ix,WVT_SRC
        ld b,WVT_CNT
.m:     push bc
        ld hl,wvt_fl
.f:     ld a,(hl)
        inc hl
        ld c,(hl)
        inc hl
        ld b,0
        push hl
        push ix
        pop hl
        add hl,a
        ldir
        pop hl
        ld a,(hl)
        or a
        jr nz,.f
        ld bc,WVT_STRIDE
        add ix,bc
        pop bc
        djnz .m
      ENDIF
.x:
      IF WVT_XL
        ld hl,wvt_xbuf
        ld bc,WVT_XL
        ldir
      ENDIF
        ret
wvt_n:      dw 0
wvt_p:      dw $ee00
      IFDEF WVT_RNG
; WVT_RNG: rand16 returns the recording's random words, from the level snapshot's table
; (build/rng.bin), so random choices can match pass for pass. HL = word, A lost.
wvt_rand:
        push de
      IFDEF WVT_RLOG                    ; (and each call's caller into page 1 +$0D70, 64 words by the index: the caller
        push bc                         ; of rand16 is below far_call's frame)
        ld hl,10
        add hl,sp
        ld e,(hl)
        inc hl
        ld d,(hl)
        ld bc,$243b
        ld a,$57
        out (c),a
        inc b
        in a,(c)
        push af
        nextreg $57,WB_TRPG
        ld a,(wvt_ri)
        and 127
        ld hl,$ed70
        add hl,a
        ld (hl),e
        inc hl
        ld (hl),d
        pop af
        nextreg $57,a
        pop bc
      ENDIF
        ld hl,(wvt_ri)
        ld de,wvt_rtab
        add hl,de
        ld d,(hl)                       ; big-endian
        inc hl
        ld e,(hl)
        ld hl,(wvt_ri)
        inc hl
        inc hl
        ld a,h
        and 1
        ld h,a
        ld (wvt_ri),hl
        ex de,hl
        pop de
        ret
wvt_rzero:
        ld a,(wvt_rz)
        or a
        ret z
        xor a
        ld (wvt_rz),a
        ld h,a
        ld l,a
        ld (wvt_ri),hl
        ret
wvt_rz:     db 0
wvt_ri:     dw 0
wvt_rtab:   INCBIN "build/rng.bin", 0, 512
      ENDIF
    ENDIF

; the hero's box into the shot map, between wave A and wave B: $FD in four cells (its
; corners: +1 / +4 columns, rows 0 / 6 from its top-left cell). Wave B and everything after it see them: the shot test
; stops at one (no damage), wave B's dodge probe skips them unless strict. Pass-start camera. (Written without
; a bounds test; the grid's 1600 bytes are kept here.)
hero_mark:
        nextreg $57,SHOT_PAGE
        ld hl,(h_y)
        ld de,(wv_cy)
        or a
        sbc hl,de
        ld a,l                          ; threshold = ((hy - cy) & ~7) * 4 is what wave B's first member meets: bits 8-15
        rlca                            ; (wb_home)
        rlca
        and 3
        ld b,a
        ld a,h
        add a,a
        add a,a
        or b
        ld (wb_home_hi),a
        call asr3
        ld d,h
        ld e,l
        add hl,hl
        add hl,de                       ; * 3
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl                       ; * 48
        push hl
        ld hl,(h_x)
        ld de,(wv_cx)
        or a
        sbc hl,de
        call asr3
        pop de
        add hl,de
        ld de,101
        add hl,de
        ld de,0
        call .one
        ld de,3
        call .one
        ld de,288
        call .one
        ld de,291
.one:   push hl
        add hl,de
        bit 7,h
        jr nz,.no
        ld de,1600
        or a
        sbc hl,de
        jr nc,.no
        add hl,de
        ld a,h
        or $e0
        ld h,a
        ld (hl),$fd
.no:    pop hl
        ret

; ---- small helpers -------------------------------------------------------------------------------------------------

; HL clamped to [-C, C] (C = 0..127)
clamp_c:
        bit 7,h
        jr nz,.neg
        ld a,h
        or a
        jr nz,.hi
        ld a,l
        cp c
        ret c
        ret z
.hi:    ld l,c
        ld h,0
        ret
.neg:   ld a,h
        inc a
        jr nz,.lo
        ld a,l
        neg                             ; A = -HL (1..128 when L > 0)
        jr z,.lo                        ; L = 0: -256
        cp c
        ret c
        ret z
.lo:    ld a,c
        neg
        ld l,a
        ld h,$ff
        ld a,c
        or a
        ret nz
        ld h,a                          ; C = 0
        ret

; HL = HL asr 3
asr3:   sra h
        rr l
        sra h
        rr l
        sra h
        rr l
        ret

; score for a wave kill: ((descriptor HP >> 1) + 1) * 100
wv_score:
        ld a,(iy + RD + D_HP)
        srl a
        inc a
        jp score_add_hundreds

; ---- the visible-item list: up to 20 x (screen x, screen y, type) --------------------------------------------------
; Copied on first use each pass from the items module's list (page 13 + $0700: count, then 20 x (world x, world y,
; type), the collectable items on the game's screen, rebuilt each pass before the hero). A type 45 potion makes it the
; only entry (vis_pot).

WV_ITEMVIS    equ $e700                   ; (page 13 in MMU7)

vis_get:
        ld a,(vis_ok)
        or a
        ret nz
        inc a
        ld (vis_ok),a
        xor a
        ld (vis_pot),a
        nextreg $57,WV_ITEMPG
        ld a,(WV_ITEMVIS)
        cp 21
        jr c,.n
        ld a,20
.n:     ld (vis_n),a
        or a
        ret z
        ld b,a
        ld hl,WV_ITEMVIS + 1
        ld de,vis_list
.i:     push bc
        ld c,(hl)                       ; x - cam x
        inc hl
        ld b,(hl)
        inc hl
        push hl
        ld hl,(wv_cx)
        ex de,hl
        push hl
        ld h,b
        ld l,c
        or a
        sbc hl,de
        ld b,h
        ld c,l
        pop de
        ld a,c
        ld (de),a
        inc de
        ld a,b
        ld (de),a
        inc de
        pop hl
        ld c,(hl)                       ; y - cam y
        inc hl
        ld b,(hl)
        inc hl
        push hl
        ld hl,(wv_cy)
        ex de,hl
        push hl
        ld h,b
        ld l,c
        or a
        sbc hl,de
        ld b,h
        ld c,l
        pop de
        ld a,c
        ld (de),a
        inc de
        ld a,b
        ld (de),a
        inc de
        pop hl
        ld a,(hl)                       ; type
        inc hl
        ld (de),a
        inc de
        xor a
        ld (de),a
        inc de
        pop bc
        djnz .i
        ld hl,vis_list + 4              ; a potion on screen: the only entry
        ld a,(vis_n)
        ld b,a
.p:     ld a,(hl)
        cp 45
        jr z,.pot
        ld a,6
        add hl,a
        djnz .p
        ret
.pot:   dec hl
        dec hl
        dec hl
        dec hl
        ld de,vis_list
        ld bc,6
        ldir
        ld a,1
        ld (vis_n),a
        ld (vis_pot),a
        ret

; A = type, HL = world x, DE = world y: find that item (active, same type and position) in the item list, from the
; end, and take it (type $FF, inactive). Carry if taken.
vis_take:
        ld c,a
        ld (vt_x),hl
        ld (vt_y),de
        nextreg $57,WV_ITEMPG
        ld hl,$e000 + 199 * 8
        ld b,200
.f:     push hl
        ld de,4
        add hl,de
        ld a,(hl)
        cp c
        jr nz,.n
        cp $ff
        jr z,.n
        inc hl
        ld a,(hl)
        or a
        jr z,.n
        pop hl
        push hl
        ld e,(hl)
        inc hl
        ld d,(hl)
        inc hl
        ld a,(vt_x)
        cp e
        jr nz,.n
        ld a,(vt_x + 1)
        cp d
        jr nz,.n
        ld e,(hl)
        inc hl
        ld d,(hl)
        inc hl
        ld a,(vt_y)
        cp e
        jr nz,.n
        ld a,(vt_y + 1)
        cp d
        jr nz,.n
        ld (hl),$ff                     ; taken
        inc hl
        ld (hl),0
        pop hl
        scf
        ret
.n:     pop hl
        ld de,-8
        add hl,de
        djnz .f
        or a
        ret

; IX = slot, A = item type in the visible entry at HL (screen x, y): carry class for this wave (flags bits 0-1 for
; types < 192, bits 2-3 for weapons) -> A, Z if 0
item_cls:
        cp 192
        ld a,(iy + RD + D_FLL)
        jr c,.lo
        rrca
        rrca
.lo:    and 3
        ret

; IX = slot: try to pick up a visible item whose centre is within 48 px above-left of (x-8, y-8).
; A = 1: wave A (type 69 never taken). Carry slot +16 = type, +20/+22 (A) or +32/+34 (B) = its position (set by caller
; from vt_x/vt_y). Carry if taken.
try_pick:
        ld (tp_a),a
        call vis_get
        ld a,(vis_n)
        or a
        ret z
        ld b,a
        ld hl,vis_list
.e:     push bc
        push hl
        ld e,(hl)
        inc hl
        ld d,(hl)
        inc hl
        ld (tp_sx),de
        ld e,(hl)
        inc hl
        ld d,(hl)
        inc hl
        ld (tp_sy),de
        ld a,(hl)
        ld (tp_t),a
        call item_cls
        jp z,.n
        ld a,(tp_a)
        or a
        jr z,.b
        ld a,(tp_t)
        cp 69
        jr z,.n
.b:     ld hl,(tp_sx)                   ; item centre ix = x + 8 (world)
        ld de,(wv_cx)
        add hl,de
        ld (tp_wx),hl
        ld de,8
        add hl,de
        ld (tp_ix),hl
        ld hl,(tp_sy)
        ld de,(wv_cy)
        add hl,de
        ld (tp_wy),hl
        ld de,8
        add hl,de
        ld (tp_iy),hl
        ld l,(ix + 0)                   ; mx = x - 8: ix - 48 <= mx <= ix
        ld h,(ix + 1)
        ld de,-8
        add hl,de
        ex de,hl
        ld hl,(tp_ix)
        call cmp_signed
        jr c,.n
        ld bc,-48
        add hl,bc
        call cmp_signed
        jr z,.x
        jr nc,.n
.x:     ld l,(ix + 2)
        ld h,(ix + 3)
        ld de,-8
        add hl,de
        ex de,hl
        ld hl,(tp_iy)
        call cmp_signed
        jr c,.n
        ld bc,-48
        add hl,bc
        call cmp_signed
        jr z,.y
        jr nc,.n
.y:     pop hl                          ; this one (stops here whether or not it is found)
        pop bc
        ld a,(tp_t)
        ld hl,(tp_wx)
        ld de,(tp_wy)
        call vis_take
        ret nc
        ld a,(tp_t)
        ld (ix + 16),a
        ld (ix + 17),0
        scf
        ret
.n:     pop hl
        ld de,6
        add hl,de
        pop bc
        dec b
        jp nz,.e
        or a
        ret

; ---- the shared hit test (the monsters module's mon_hit) ------------------------------------------------------------
; HL = world x, DE = world y, B = box w, C = box h, wv_hp = hit points -> wv_hp = new hit points, negative = killed.
wv_hit:
        push af
        ld a,(w_isA)                    ; wave B: g_ksnd = 1 (its kill sounds)
        xor 1
        ld (g_ksnd),a
        pop af
        push ix
        ld ix,(wv_hp)
        call x_mon_hit
        ld (wv_hp),ix
        pop ix
        xor a
        ld (g_ksnd),a
        nextreg $56,WD_PAGE
        ret

; ---- monster shooting (waves A and B) ----------------------------------------------------------------------------------
; IX = slot (+14 reload), IY = record. Shots are the monsters module's (x_mon_shot_straight / _aimed / _hero).

wv_fire:
        ld a,(iy + RD + D_SHOT)
        ld c,a
        and 15
        ret z
        ld b,a
        ld l,(ix + 14)
        ld h,(ix + 15)
        dec hl
        ld (ix + 14),l
        ld (ix + 15),h
        ld a,h
        or l
        ret nz
        ld a,16
        sub b
        add a,a
        add a,a
        ld (ix + 14),a
        ld (ix + 15),0
        ld a,c
        swapnib
        and 15
        ld (f_spd),a
        ld a,(iy + RD + D_FLL)
        rrca
        rrca
        rrca
        rrca
        and 3
        jr nz,.aim
        ld a,(w_isA)
        or a
        jr nz,.adir
        ld a,(ix + 18)                  ; B: the sign of vx, none when 0
        or (ix + 19)
        ret z
        bit 7,(ix + 19)
        jr nz,.left
        jr .right
.adir:  ld a,(ix + 10)                  ; A: types 0, 2, 4 face left
        cp 6
        jr nc,.right
        and 1
        jr nz,.right
.left:  ld l,(ix + 0)
        ld h,(ix + 1)
        ld de,-8
        add hl,de
        ld a,(f_spd)
        neg
        jr .st
.right: ld l,(ix + 0)
        ld h,(ix + 1)
        ld de,32
        add hl,de
        ld a,(f_spd)
.st:    ld e,(ix + 2)
        ld d,(ix + 3)
        call x_mon_shot_straight
        nextreg $56,WD_PAGE
        ret
.aim:   ld hl,(h_x)
        ld de,8
        add hl,de
        ld (f_tx),hl
        ld hl,(h_y)
        ld de,6
        add hl,de
        ld (f_ty),hl
        cp 1
        jr nz,.exact
        call .jit                       ; kind 1: +-31 px on each axis
        ld hl,(f_tx)
        add hl,de
        ld (f_tx),hl
        call .jit
        ld hl,(f_ty)
        add hl,de
        ld (f_ty),hl
        ld l,(ix + 0)
        ld h,(ix + 1)
        ld de,16
        add hl,de
        ld e,(ix + 2)
        ld d,(ix + 3)
        ld bc,(f_tx)
        push ix
        ld ix,(f_ty)
        ld a,(f_spd)
        call x_mon_shot_aimed
        pop ix
        nextreg $56,WD_PAGE
        ret
.exact: ld l,(ix + 0)                   ; kinds 2, 3: at the hero's (x + 8, y + 6)
        ld h,(ix + 1)
        ld de,16
        add hl,de
        ld e,(ix + 2)
        ld d,(ix + 3)
        ld a,(f_spd)
        call x_mon_shot_hero
        nextreg $56,WD_PAGE
        ret
.jit:   call rand16                     ; DE = (rand & 63) - 31
        ld a,l
        and 63
        ld e,a
        ld d,0
        ld hl,-31
        add hl,de
        ex de,hl
        ret

; ---- appear: sound (15, 4) and a sparkle (x_mon_sparkle), 5 passes before the member is active ---------------
appear:
        ld l,(ix + 0)
        ld h,(ix + 1)
        ld e,(ix + 2)
        ld d,(ix + 3)
        call x_mon_sparkle
        push af
        nextreg $56,WD_PAGE
        pop af
        ld a,5
        jr nc,.w
        ld a,1                          ; (list full: the member appears at once)
.w:     ld (ix + 6),a
        ld (ix + 7),0
        ld (ix + 8),-3
        ld (ix + 9),-1
        ret

wait_states:
        ld a,(ix + 8)
        cp -2
        jr z,.m2
        cp -3
        ret nz
        call dec_t6
        jr nz,.z
        ld a,(iy + RD + D_HP)           ; active: HP (x2 for B's special member), then the move delay (A)
        ld l,a
        ld h,0
        ld a,(w_isA)
        or a
        jr nz,.a
        ld a,(w_c)
        cp (iy + RB_SPC)
        jr nz,.st
        add hl,hl
        jr .st
.a:     ld a,10
        sub (iy + RD + D_SPD)
        ld (ix + 6),a
        rla
        sbc a,a
        ld (ix + 7),a
.st:    ld (ix + 8),l
        ld (ix + 9),h
.z:     xor a
        ret
.m2:    call dec_t6
        call z,appear
        xor a
        ret

; ======== wave A ==============================================================================================

wa_update:
        ld a,1
        ld (w_isA),a
        ld iy,WA_REC
        ld ix,WA_SLOT
        ld b,WA_N
.w:     push bc
        push ix
        ld a,(iy + 0)
        or a
        jr z,.n
        cp 2
        jr nz,.r
        call wa_spawn
        jr .n
.r:     call wa_run
.n:     pop ix
        ld de,240
        add ix,de
        ld de,WREC_A
        add iy,de
        pop bc
        djnz .w
        ret

; members' count from the descriptor (at most 10) -> A, w_n
wv_count:
        ld a,(iy + RD + D_N)
        cp 11
        jr c,.ok
        ld a,10
.ok:    ld (w_n),a
        ret

wa_spawn:
        call wv_count
        or a
        ret z                           ; (count 0: stays requested)
        ld b,a
        ld hl,0
        ld (w_d),hl
.m:     push bc
        call spawn_xy
        ld (ix + 4),0
        ld (ix + 5),0
        ld (ix + 8),-2
        ld (ix + 9),-1
        ld hl,(w_d)
        ld (ix + 6),l
        ld (ix + 7),h
        ld a,h
        or l
        call z,appear
        call spawn_reload
        ld a,(iy + RD + D_FLH)          ; type = facing (flags bit 9) + 2 when there is no floor under it
        rrca
        and 1
        ld c,a
        push bc
        call slot_cell
        pop bc
        inc h
        ld a,(hl)
        cp 1
        jr z,.fl
        inc c
        inc c
.fl:    ld (ix + 10),c
        ld (ix + 11),0
        ld (ix + 18),2
        ld (ix + 19),0
        ld a,$ff
        ld (ix + 12),a
        ld (ix + 13),a
        ld (ix + 16),a
        ld (ix + 17),a
        call spawn_next
        ld de,24
        add ix,de
        pop bc
        djnz .m
        ld (iy + 0),1
        ld (iy + 1),0
        ret

; IX = slot: x = column * 32, y = row * 16 from the descriptor
spawn_xy:
        ld a,(iy + RD + D_COL)
        ld e,a
        ld d,0
        ld b,5
        bsla de,b
        ld (ix + 0),e
        ld (ix + 1),d
        ld a,(iy + RD + D_ROW)
        ld e,a
        ld d,0
        ld b,4
        bsla de,b
        ld (ix + 2),e
        ld (ix + 3),d
        ret

; IX = slot: reload = (16 - rate) * 4 when the rate is not 0
spawn_reload:
        ld a,(iy + RD + D_SHOT)
        and 15
        ret z
        neg
        add a,16
        add a,a
        add a,a
        ld (ix + 14),a
        ld (ix + 15),0
        ret

; w_d += descriptor spawn gap
spawn_next:
        ld a,(iy + RD + D_GAP)
        ld hl,(w_d)
        add hl,a
        ld (w_d),hl
        ret

wa_run:
        xor a
        ld (w_dead),a
        ld (w_dying),a
        call wv_count
        ld b,a
.m:     push bc
        ld a,(ix + 9)
        or a
        jp m,.neg
        or (ix + 8)
        jr nz,.al
        ld hl,w_dead
        inc (hl)
        jr .nx
.al:    call wa_mon
        jr .nx
.neg:   call wait_states
        call nz,wa_dying
.nx:    ld de,24
        add ix,de
        pop bc
        djnz .m
        jp wave_end

; wave end bookkeeping (both kinds): the bonus drop once every member is dead or dying, the record freed when all are
; dead. A: at (last x + 8, last y); B: (+8, +8).
wave_end:
        ld a,(w_dead)
        ld hl,w_dying
        add a,(hl)
        ld hl,w_n
        cp (hl)
        jr nz,.nb
        ld hl,(last_y)                  ; (threshold = the last kill's y + 8 for the next wave: wb_home)
        ld de,8
        add hl,de
        ld a,h
        ld (wb_home_hi),a
        ld a,(iy + 1)
        or a
        jr nz,.nb
        ld (iy + 1),1
        ld a,(iy + RD + D_DROPH)
        or a
        jr nz,.nb                       ; < 0: none
        ld hl,(last_x)
        ld de,8
        add hl,de
        ld de,(last_y)
        ld a,(w_isA)
        or a
        jr nz,.d
        ld a,8
        add de,a
.d:     ld a,(iy + RD + D_DROPL)
        call x_item_drop
        nextreg $56,WD_PAGE
.nb:    ld a,(w_dead)
        ld hl,w_n
        cp (hl)
        ret c
        ld (iy + 0),0
        ret

; IX = slot: carry code of the carried type (type < 192: type + 11, else type - 192) -> A
carry_code:
        ld a,(ix + 16)
        cp 192
        jr nc,.w
        add a,11
        ret
.w:     sub 192
        ret

; dying member: the explosion, frames 108..114
wa_dying:
        ld hl,w_dying
        inc (hl)
        bit 7,(ix + 5)
        jr z,.n
        ld l,(ix + 0)
        ld h,(ix + 1)
        ld (last_x),hl
        ld l,(ix + 2)
        ld h,(ix + 3)
        ld (last_y),hl
        bit 7,(ix + 17)
        jr nz,.n
        call carry_code
        ld l,(ix + 0)
        ld h,(ix + 1)
        ld de,8
        add hl,de
        ld e,(ix + 2)
        ld d,(ix + 3)
        call x_item_drop
        nextreg $56,WD_PAGE
.n:     ld a,(ix + 4)
        inc a
        ld (ix + 4),a
        ld (ix + 5),0
        cp 7
        jr c,.dr
        xor a
        ld (ix + 8),a
        ld (ix + 9),a
        ld (ix + 6),a
        ld (ix + 7),a
        ret
.dr:    add a,108
        ld c,a
        ld b,0
draw_slot:
        ld l,(ix + 0)
        ld h,(ix + 1)
        ld e,(ix + 2)
        ld d,(ix + 3)
        jp spr_add

; one live member
wa_mon:
        ld hl,(g_freeze)
        ld a,h
        or l
        jr nz,.fz
        call wv_fire
        call x_wa_move                  ; walk / fall / jump and the path search (pages 95, 15)
        nextreg $56,WD_PAGE
        jr .pk
.fz:    call wa_frame
.pk:    ld a,(pf_mode)                  ; pick up: only when the last path search chose items
        cp 2
        jr nz,.hit
        bit 7,(ix + 17)
        jr z,.hit
        ld a,1
        call try_pick
        jr nc,.hit
        ld hl,(vt_x)
        ld (ix + 20),l
        ld (ix + 21),h
        ld hl,(vt_y)
        ld (ix + 22),l
        ld (ix + 23),h
.hit:   ld l,(ix + 8)
        ld h,(ix + 9)
        ld (wv_hp),hl
        xor a
        ld l,(ix + 0)
        ld h,(ix + 1)
        ld e,(ix + 2)
        ld d,(ix + 3)
        ld bc,$2020
        call wv_hit
        ld hl,(wv_hp)
        ld (ix + 8),l
        ld (ix + 9),h
        bit 7,h
        jr z,.dr
        ld a,$ff
        ld (ix + 4),a
        ld (ix + 5),a
        xor a
        ld (ix + 6),a
        ld (ix + 7),a
        call wv_score
.dr:    ld bc,(wv_frame)
        call draw_slot
        bit 7,(ix + 17)
        ret nz
        ; carrying: drawn at an offset that follows the frame
        ld a,(g_level)
        sub 2
        jr nc,.w
        xor a                           ; (world 1: none; world 2's table here)
.w:     and 3
        ld e,a
        ld d,40
        mul d,e
        ld hl,carry_off
        add hl,de
        ld a,(w_foff)
        add a,a
        add hl,a
        ld a,(hl)
        ld (cr_dx),a
        inc hl
        ld a,(hl)
        ld (cr_dy),a
        ld l,(ix + 0)
        ld h,(ix + 1)
        ld a,(cr_dx)
        call add_sbyte
        ld (ix + 20),l
        ld (ix + 21),h
        ld l,(ix + 2)
        ld h,(ix + 3)
        ld a,(cr_dy)
        call add_sbyte
        ld (ix + 22),l
        ld (ix + 23),h
        call carry_frame
        ld l,(ix + 20)
        ld h,(ix + 21)
        ld e,(ix + 22)
        ld d,(ix + 23)
        call spr_add
        call carry_drop_now
        ret nc
        ld l,(ix + 0)                   ; placed at (x + 8, y), no bounce
        ld h,(ix + 1)
        ld de,8
        add hl,de
        ld e,(ix + 2)
        ld d,(ix + 3)
carry_place:
        ld a,(ix + 16)
        call x_item_spawn
        nextreg $56,WD_PAGE
        ld (ix + 16),$ff
        ld (ix + 17),$ff
        ret

; IX = slot: BC = the carried item's frame (170 + type, or 302 + weapon)
carry_frame:
        ld a,(ix + 16)
        cp 192
        ld bc,170
        jr c,.o
        ld bc,302 - 192
.o:     add a,c
        ld c,a
        ret nc
        inc b
        ret

; IX = slot: carry if the carried item is dropped now: class 0 always, 2 never, 1/3 one chance in 128
carry_drop_now:
        ld a,(ix + 16)
        call item_cls
        scf
        ret z
        cp 2
        ret z                           ; (Z with carry clear: or a below)
        call rnd127
        or a
        scf
        ret z
        or a
        ret

; carried-item offsets, 40 a world from world 2, indexed by the frame's offset 0..17 from its base
carry_off:  db 20,25, 17,25, 12,24, 8,21, 5,21, 8,21, 12,24, 17,25, 20,23, -3,25, 0,25, 5,24, 9,21, 12,21, 9,21
            db 5,24, 0,25, -3,23, 0,0, 0,0
            db 20,27, 17,27, 12,26, 8,23, 5,23, 8,23, 12,26, 17,27, 20,25, -3,27, 0,27, 5,26, 9,23, 12,23, 9,23
            db 5,26, 0,27, -3,25, 0,0, 0,0
            db 21,9, 21,10, 21,11, 21,10, 21,9, 21,10, 21,11, 21,10, 21,14, -4,9, -4,10, -4,11, -4,10, -4,9
            db -4,10, -4,11, -4,10, -4,14, 0,0, 0,0

; ======== wave B ==============================================================================================

wb_update:
        xor a
        ld (w_isA),a
        ld iy,WB_REC
        ld ix,WB_SLOT
        ld hl,WB_TRAILS
        ld (w_trail),hl
        ld b,WB_N
.w:     push bc
        push ix
        ld (w_slot0),ix
        ld a,(iy + 0)
        or a
        jr z,.n
        cp 2
        jr nz,.r
        call wb_spawn
        jr .n
.r:     call wb_run
.n:     pop ix
        ld de,400
        add ix,de
        ld hl,(w_trail)
        add hl,de
        ld (w_trail),hl
        ld de,WREC_B
        add iy,de
        pop bc
        djnz .w
        ret

wb_spawn:
        call wv_count
        or a
        ret z
        ld b,a
        ld hl,0
        ld (w_d),hl
.m:     push bc
        call spawn_xy
        ld a,(ix + 0)                   ; target = (x, x) (sic: ty = x, as the original)
        ld (ix + 28),a
        ld (ix + 30),a
        ld a,(ix + 1)
        ld (ix + 29),a
        ld (ix + 31),a
        call wb_zone
        ld (ix + 26),a
        xor a
        ld (ix + 4),a
        ld (ix + 5),a
        ld (ix + 38),2
        ld (ix + 39),a
        ld (ix + 8),-2
        ld (ix + 9),-1
        ld hl,(w_d)
        ld (ix + 6),l
        ld (ix + 7),h
        ld a,h
        or l
        call z,appear
        call spawn_reload
        xor a
        ld (ix + 10),a
        ld (ix + 11),a
        ld (ix + 18),a
        ld (ix + 19),a
        ld (ix + 20),a
        ld (ix + 21),a
        ld (ix + 24),a
        ld (ix + 25),a
        ld (ix + 37),a
        ld (ix + 23),a
        ld (ix + 36),$ff
        ld (ix + 27),1
        ld (ix + 22),2
        ld a,$ff
        ld (ix + 12),a
        ld (ix + 13),a
        ld (ix + 16),a
        ld (ix + 17),a
        call spawn_next
        ld de,40
        add ix,de
        pop bc
        dec b
        jp nz,.m
        ld (iy + 0),1
        ld (iy + 1),0
        ld (iy + RB_SPC),$ff
        xor a                           ; (threshold 8, or 65535 / n below: wb_home)
        ld (wb_home_hi),a
        ld a,(iy + RD + D_FLH)          ; flags bit 8: one special member (double HP, markers)
        rrca
        jr nc,.ns
        call rnd_member
        ld (iy + RB_SPC),a
        ld a,(rm_q + 1)
        ld (wb_home_hi),a
.ns:    xor a
        ld (iy + RB_CLEN),a
        ld (iy + RB_MASK),a
        ld (iy + RB_MASK + 1),a
        ld (iy + RB_ANG),a
        ret

; A = a random member index 0..n-1: q = 65535 / n, the index = how many sums q, 2q ... the random word
; reaches (at most n - 1)
rnd_member:
        call rand16
        ex de,hl                        ; DE = word
        ld a,(w_n)
        ld c,a
        ld hl,$ffff                     ; HL = 65535 / n (shift and subtract)
        ld b,16
        xor a
.dv:    add hl,hl
        rla
        cp c
        jr c,.dn
        sub c
        inc l
.dn:    djnz .dv
        ld (rm_q),hl                    ; HL = the running sum, B = 0
.k:     ld a,e
        sub l
        ld a,d
        sbc a,h
        jr c,.o                         ; word < sum
        inc b
        ld a,b
        inc a
        cp c
        jr nc,.o
        push de
        ld de,(rm_q)
        add hl,de
        pop de
        jr .k
.o:     ld a,b
        ret

wb_run:
        xor a
        ld (w_dead),a
        ld (w_dying),a
        ld (w_i),a
        call wv_count
        ld b,a
.m:     push bc
        dec b
        ld a,b
        ld (w_c),a                      ; n - 1 - i
        ld a,(ix + 9)
        or a
        jp m,.neg
        or (ix + 8)
        jr nz,.al
        ld hl,w_dead
        inc (hl)
        jr .nx
.al:    call wb_slot
        xor a                           ; (its draw's threshold: not modelled, the plain compare: wb_home)
        ld (wb_home_hi),a
        jr .nx
.neg:   call wait_states
        call nz,wb_dying
.nx:    ld hl,w_i
        inc (hl)
        ld de,40
        add ix,de
        pop bc
        djnz .m
        ld a,(w_dead)                   ; alive = n - dead - dying
        ld hl,w_dying
        add a,(hl)
        ld c,a
        ld a,(w_n)
        sub c
        ld (iy + RB_ALIVE),a
        call chain_start
        jp wave_end

; IX = slot: its screen zone 1..7 (first overlapped), 0 off screen
wb_zone:
        ld l,(ix + 0)
        ld h,(ix + 1)
        ld de,(wv_cx)
        or a
        sbc hl,de
        ld (zb_x),hl
        ld l,(ix + 2)
        ld h,(ix + 3)
        ld de,(wv_cy)
        or a
        sbc hl,de
        ld (zb_y),hl
        ld a,32
        ld (zb_h),a
        call zone_hits
        ld b,7
        ld c,1
.f:     rrca
        jr c,.got
        inc c
        djnz .f
        xor a
        ret
.got:   ld a,c
        ret

; zb_x, zb_y, box 32 x zb_h -> A = bit z-1 set for each zone z (1..7) the box overlaps (bx+32 >= x1, by+h >= y1,
; bx <= x2, by <= y2). IX kept.
zone_hits:
        ld hl,zones
        ld b,7
        ld c,0
.z:     push bc
        ld (zh_p),hl
        ld e,(hl)
        inc hl
        ld d,(hl)
        inc hl
        push hl
        ld hl,(zb_x)
        ld bc,32
        add hl,bc
        call cmp_signed
        pop hl
        jr c,.no
        ld e,(hl)
        inc hl
        ld d,(hl)
        inc hl
        push hl
        ld hl,(zb_y)
        ld a,(zb_h)
        add hl,a
        call cmp_signed
        pop hl
        jr c,.no
        ld e,(hl)
        inc hl
        ld d,(hl)
        inc hl
        push hl
        ex de,hl
        ld de,(zb_x)
        call cmp_signed                 ; x2 < bx: no
        pop hl
        jr c,.no
        ld e,(hl)
        inc hl
        ld d,(hl)
        ex de,hl
        ld de,(zb_y)
        call cmp_signed
        jr c,.no
        pop bc
        scf
        jr .s
.no:    pop bc
        or a
.s:     rr c
        ld hl,(zh_p)
        ld de,8
        add hl,de
        djnz .z
        ld a,c
        rrca                            ; zone 1 in bit 0
        ret

zones:      dw 0, 0, 160, 60,   160, 0, 319, 60,   210, 60, 319, 136,   160, 136, 319, 191
            dw 0, 136, 160, 191,   0, 60, 110, 136,   110, 60, 210, 136
zw_list:    db 3, 4, 4,   5, 6, 5,   1, 6, 5,   1, 6, 1,   2, 3, 2,   2, 3, 4

; the hero's zone weights: weight[z] = how many of zone z's three listed zones the hero (32 x 48) overlaps
zone_weights:
        ld hl,(h_x)
        ld de,(c_x)
        or a
        sbc hl,de
        ld (zb_x),hl
        ld hl,(h_y)
        ld de,(c_y)
        or a
        sbc hl,de
        ld (zb_y),hl
        ld a,48
        ld (zb_h),a
        call zone_hits
        ld (zw_hits),a
        ld hl,zw_list
        ld de,zone_w + 1
        ld b,6
.z:     push bc
        ld c,0
        ld b,3
.e:     push bc
        ld b,(hl)
        inc hl
        ld a,(zw_hits)
.sh:    rrca
        djnz .sh
        pop bc
        jr nc,.n
        inc c
.n:     djnz .e
        ld a,c
        ld (de),a
        inc de
        pop bc
        djnz .z
        ret

; one live member
wb_slot:
        ld l,(ix + 0)
        ld h,(ix + 1)
        ld (wb_ox),hl
        ld a,(ix + 22)                  ; acc = max(acc - 1, 1)
        dec a
        jr z,.a1
        jp p,.a2
.a1:    ld a,1
.a2:    ld (ix + 22),a
        ld (ix + 23),0
        call wb_select
        ld l,(ix + 18)
        ld h,(ix + 19)
        ld (wb_svx),hl
        ld l,(ix + 20)
        ld h,(ix + 21)
        ld (wb_svy),hl
        call wb_steer
        call wb_dodge
        call wb_clamp
        call wb_move
        call wv_fire
        ld a,(ix + 25)                  ; the chain leader records its trail
        cp 1
        jr nz,.face
        ld l,(iy + RB_TLEN)
        ld h,(iy + RB_TLEN + 1)
        inc hl
        ld a,l
        cp 101
        jr c,.tl
        ld l,100
.tl:    ld (iy + RB_TLEN),l
        ld (iy + RB_TLEN + 1),0
        ld l,(iy + RB_TOFF)
        ld h,(iy + RB_TOFF + 1)
        push hl
        ld de,(w_trail)
        add hl,de
        nextreg $57,WB_TRPG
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
        pop hl
        ld de,4
        add hl,de
        ld de,TRAIL
        or a
        sbc hl,de
        jr nc,.tw
        add hl,de
.tw:    ld (iy + RB_TOFF),l
        ld (iy + RB_TOFF + 1),h
.face:  ld hl,(wb_ox)                   ; facing: left when it moved 2 or more px left
        ld e,(ix + 0)
        ld d,(ix + 1)
        or a
        sbc hl,de
        jr z,.fr
        jp m,.fm
        ld a,h
        or a
        jr nz,.fl
        ld a,l
        cp 2
        jr c,.fr
.fl:    ld (ix + 39),1
        jr .fr
.fm:    ld de,-1
        call cmp_signed
        jr nc,.fr
        ld (ix + 39),0
.fr:    call wb_frame
        ld l,(ix + 8)
        ld h,(ix + 9)
        ld (wv_hp),hl
        ld a,1
        xor a
        ld l,(ix + 0)
        ld h,(ix + 1)
        ld e,(ix + 2)
        ld d,(ix + 3)
        ld bc,$2020
        call wv_hit
        ld hl,(wv_hp)
        ld (ix + 8),l
        ld (ix + 9),h
        bit 7,h
        jr z,.dr
        ld a,$ff
        ld (ix + 4),a
        ld (ix + 5),a
        xor a
        ld (ix + 6),a
        ld (ix + 7),a
        call wv_score
.dr:    ld bc,(wv_frame)
        call draw_slot
        ld a,(w_i)                      ; the special member's markers (frames 131 above, 132 below)
        cp (iy + RB_SPC)
        jr nz,.cr
        ld l,(ix + 0)
        ld h,(ix + 1)
        ld de,8
        add hl,de
        push hl
        ld e,(ix + 2)
        ld d,(ix + 3)
        ex de,hl
        ld bc,-10
        add hl,bc
        ex de,hl
        ld bc,131
        call spr_add
        pop hl
        ld e,(ix + 2)
        ld d,(ix + 3)
        ex de,hl
        ld bc,23
        add hl,bc
        ex de,hl
        ld bc,132
        call spr_add
.cr:    bit 7,(ix + 17)
        ret nz
; carrying: the item trails half way to (x + 8, y + 24) each pass
        ld l,(ix + 0)
        ld h,(ix + 1)
        ld de,8
        add hl,de
        ld e,(ix + 32)
        ld d,(ix + 33)
        or a
        sbc hl,de
        sra h
        rr l
        add hl,de
        ld (ix + 32),l
        ld (ix + 33),h
        ld l,(ix + 2)
        ld h,(ix + 3)
        ld de,24
        add hl,de
        ld e,(ix + 34)
        ld d,(ix + 35)
        or a
        sbc hl,de
        sra h
        rr l
        add hl,de
        ld (ix + 34),l
        ld (ix + 35),h
        call carry_frame
        ld l,(ix + 32)
        ld h,(ix + 33)
        ld e,(ix + 34)
        ld d,(ix + 35)
        call spr_add
        call carry_drop_now
        ret nc
        ld l,(ix + 32)
        ld h,(ix + 33)
        ld e,(ix + 34)
        ld d,(ix + 35)
        jp carry_place

; animation: base from the flyer type table; 494: 8 steps, 484: 6, else 4 steps [0,1,2,1] (+3 facing right)
; in world 1, step (+4 right) in worlds 2-4. A new step every (10 - acc) / 4 + 1 passes.
wb_frame:
        ld a,(g_level)
        dec a
        and 3
        add a,a
        add a,a
        add a,a                         ; 8 bytes a world
        ld hl,wb_bases
        add hl,a
        ld a,(iy + RD + D_TYPE)
        and 3
        add a,a
        add hl,a
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        ld (wv_frame),hl
        ld a,(ix + 38)
        dec a
        ld (ix + 38),a
        jp p,.same
        ld a,10
        sub (ix + 22)
        sra a
        sra a
        ld (ix + 38),a
        ld c,(ix + 4)
        inc c
        ld de,494
        or a
        sbc hl,de
        add hl,de
        jr nz,.b1
        ld a,c
        and 7
        jr .st
.b1:    ld de,484
        or a
        sbc hl,de
        add hl,de
        jr nz,.b2
        ld a,c
        cp 6
        jr c,.st
        xor a
        jr .st
.b2:    ld a,c
        and 3
.st:    ld (ix + 4),a
        ld (ix + 5),0
.same:  ld hl,(wv_frame)
        ld de,494
        or a
        sbc hl,de
        add hl,de
        jr z,.plain
        ld de,484
        or a
        sbc hl,de
        add hl,de
        jr z,.plain
        ld a,(g_level)
        cp 2
        jr nc,.w24
        ld a,(ix + 4)
        and 3
        cp 3
        jr nz,.q
        ld a,1                          ; [0, 1, 2, 1]
.q:     add hl,a
        ld a,(ix + 39)
        or a
        jr nz,.out
        ld a,3
        add hl,a
        jr .out
.w24:   ld a,(ix + 4)
        add hl,a
        ld a,(ix + 39)
        or a
        jr nz,.out
        ld a,4
        add hl,a
        jr .out
.plain: ld a,(ix + 4)
        add hl,a
.out:   ld (wv_frame),hl
        ret

wb_bases:   dw 448, 514, 454, 448       ; frame bases, world 1 (type 3 none)
            dw 502, 510, 502, 502
            dw 484, 521, 484, 484
            dw 494, 522, 502, 529

; ---- behaviour ----
wb_select:
        xor a
        ld (wb_bnc),a
        ld a,(ix + 36)
        bit 7,a
        jr nz,.free
        ld d,a
        ld e,a
        jp wb_disp
.free:  ld a,(iy + RB_CLEN)             ; join a chain?
        or a
        jr z,.pq
        ld a,(w_i)
        call mask_bit
        jr nz,.pq
        call rnd127
        ld c,(iy + RD + D_P10)
        call cpsb
        jr nc,.pq
        ld a,(iy + RB_CLEN)             ; (threshold = chainlen * 10: wb_home)
        rla
        sbc a,a
        ld (wb_home_hi),a
        ld a,(iy + RB_CLEN)             ; chainlen * 8 <= trail entries
        add a,a
        add a,a
        add a,a
        ld l,a
        ld h,0
        ld e,(iy + RB_TLEN)
        ld d,(iy + RB_TLEN + 1)
        call cmp_signed
        jr z,.join
        jr nc,.pq
.join:  ld a,(iy + RB_CLEN)
        inc a
        ld (iy + RB_CLEN),a
        ld (ix + 25),a
        ld a,(w_i)
        call mask_set
        ld (ix + 36),4
        jp wb_follow
.pq:    ld a,(iy + RD + D_MODE)
        ld d,a
        and 15
        ld e,a
        ld a,d
        swapnib
        and 15
        ld d,e
        ld e,a                          ; D = P, E = Q
        push de
        call rnd127
        ld c,(iy + RD + D_PROB)
        pop de
        call cpsb
        jr z,wb_disp
        jr c,wb_disp
wb_other:
        ld a,d
        ld d,e
        ld e,a
wb_disp:
        ld a,d
        ld (wb_P),a
        ld a,e
        ld (wb_Q),a
        ld hl,wb_bnc
        inc (hl)
        ld a,(hl)
        cp 4
        ld a,d
        jr c,.d
        xor a                           ; (guard against endless swaps)
.d:     or a
        jp z,wb_home
        dec a
        jp z,wb_zone_t
        dec a
        jp z,wb_thief
        dec a
        jp z,chain_start
        dec a
        jp z,wb_follow
        jp wb_home

; A = slot index: Z if its chain mask bit is clear
mask_bit:
        ld l,(iy + RB_MASK)
        ld h,(iy + RB_MASK + 1)
        and 15
        jr z,.t
        ld b,a
.s:     srl h
        rr l
        djnz .s
.t:     bit 0,l
        ret

; A = bit number: set it in the chain mask
mask_set:
        and 15
        ld de,1
        ld b,a
        bsla de,b
        ld a,(iy + RB_MASK)
        or e
        ld (iy + RB_MASK),a
        ld a,(iy + RB_MASK + 1)
        or d
        ld (iy + RB_MASK + 1),a
        ret

; P = 0: home on the hero. A member that is not the chain's leader keeps homing when rand & 127 > a threshold:
; desc[10], with wb_home_hi as its high byte. As in the original game, that depends on what happened last: 0 compares
; desc[10] alone, $01-$7F always takes the other mode, $80-$FF never. Set by the wave's start (hero_mark), a spawn or
; the random member (65535 / n), a join (chainlen * 10), an explosion (hi_expl), the last kill (wave_end); a live
; member's draw makes it 0.
wb_home:
        ld a,(ix + 36)
        or (ix + 37)
        jr z,.lock
        ld a,(iy + RD + D_P10)
        or a
        jr z,.lock
        ld c,a
        ld a,(ix + 25)
        cp 1
        jr nz,.rnd
        ld a,(iy + RB_ALIVE)            ; leader: (chainlen * 128 / alive) < desc[10]: the other mode
        or a
        jr z,.lock
        ld b,a
        ld a,(iy + RB_CLEN)
        ld h,a
        ld l,0
        srl h
        rr l                            ; * 128
        ld de,0
.dv:    ld a,l
        sub b
        ld l,a
        ld a,h
        sbc a,0
        ld h,a
        jr c,.dd
        inc de
        jr .dv
.dd:    ex de,hl
        ld e,c
        ld d,0
        call cmp_signed
        jr c,.oth
        jr .lock
.rnd:   call rnd127                     ; rand <= threshold (word): the other mode
        ld b,a
        ld a,(wb_home_hi)
        or a
        jr nz,.hb
        ld a,b                          ; high byte 0: desc[10] unsigned
        cp c
        jr z,.oth
        jr nc,.lock
        jr .oth
.hb:    jp m,.lock                      ; $80-$FF: never; $01-$7F: always
.oth:   ld a,(wb_P)
        ld d,a
        ld a,(wb_Q)
        ld e,a
        jp wb_other
.lock:  ld (ix + 36),0
        ld hl,(h_x)
        ld (ix + 28),l
        ld (ix + 29),h
        ld hl,(h_y)
        ld de,8
        add hl,de
        ld (ix + 30),l
        ld (ix + 31),h
        ret


; wb_home_hi after explosion frame C (91..107) is drawn at slot IX: from the last row's plane-1 words L:R rotated left by
; 16 - (sx & 15), its high half, or its low half masked (-31 <= sx <= -17) / as it is (304 <= sx <= 319); sy off
; screen (sx <= -32 or >= 320) and sy << 7 when no row is on screen. A draw clipped at the bottom uses the frame's
; last row. BC, DE, HL lost
hi_expl:
        ld a,c
        sub 91
        ld c,a
        add a,a
        add a,a
        add a,c
        ld hl,expl_rows
        add hl,a
        push hl                         ; the frame's entry
        ld l,(ix + 2)
        ld h,(ix + 3)
        ld de,(wv_cy)
        or a
        sbc hl,de
        ex de,hl                        ; DE = sy
        ld l,(ix + 0)
        ld h,(ix + 1)
        ld bc,(wv_cx)
        or a
        sbc hl,bc                       ; HL = sx
        push hl
        ld bc,31
        add hl,bc
        ld bc,351
        or a
        sbc hl,bc                       ; carry: -31 <= sx <= 319, drawn
        pop hl
        pop bc                          ; BC = the entry
        ld a,d
        jr nc,.set                      ; (threshold = sy)
        bit 7,d
        jr z,.down
        push hl                         ; above: rows h - 1 + sy < 0 -> none on screen
        ld a,(bc)
        ld l,a
        ld h,0
        add hl,de
        ld a,h
        pop hl
        rlca
        jr c,.none
        jr .rot
.down:  or a                            ; below: sy > 191 -> none
        jr nz,.none
        ld a,e
        cp 192
        jr c,.rot
.none:  ld a,d                          ; threshold = sy << 7
        rra
        ld a,e
        rra
        jr .set
.rot:   ld a,l
        and 15
        neg
        add a,16                        ; 16 - (sx & 15): 1..16
        push hl
        ld h,b
        ld l,c
        inc hl
        ld b,(hl)
        inc hl
        ld c,(hl)
        inc hl
        ld d,(hl)
        inc hl
        ld e,(hl)                       ; BCDE = L:R
.r:     sla e
        rl d
        rl c
        rl b
        jr nc,.rn
        set 0,e
.rn:    dec a
        jr nz,.r
        pop hl                          ; HL = sx (-31..319): H = $FF, 0 or 1
        ld a,h
        inc a
        jr z,.left
        dec a
        jr z,.hi
        ld a,l
        cp 304 - 256
        jr c,.hi
        ld a,d                          ; 304..319: the low half
        jr .set
.left:  ld a,l
        cp $f0
        jr nc,.hi                       ; -16..-1: as on screen
        and 15                          ; -31..-17: the low half without its low 16 - (sx & 15) bits
        sub 8
        jr nc,.lo
        neg
        ld b,a
        ld a,$ff
.m:     add a,a
        djnz .m
        and d
        jr .set
.lo:    ld a,d
        jr .set
.hi:    ld a,b
.set:   ld (wb_home_hi),a
        ret

; explosion frames 91..107: height - 1, the last row's plane-1 words L, R (big-endian), from the sprite table
; (the same in every level)
expl_rows:     db 23, $00, $08, $40, $00
            db 25, $00, $1c, $38, $00
            db 27, $00, $0e, $70, $00
            db 29, $00, $19, $98, $00
            db 31, $00, $05, $a0, $00
            db 31, $03, $05, $a0, $c0
            db 31, $03, $00, $00, $c0
            db 25, $00, $05, $a0, $00
            db 25, $00, $05, $a0, $00
            db 27, $00, $80, $01, $00
            db 31, $0c, $00, $00, $30
            db 31, $00, $06, $60, $00
            db 31, $00, $06, $60, $00
            db 31, $00, $06, $60, $00
            db 31, $00, $05, $a0, $00
            db 31, $03, $05, $a0, $c0
            db 31, $03, $00, $00, $c0

; P = 1: screen zones: pick a zone (the best-weighted one, i.e. away from the hero, with chance desc[13]/128,
; else a random one), step one zone round the ring towards it, aim at a random point of that zone
wb_zone_t:
        ld (ix + 36),$ff
        call rnd127
        ld c,(iy + RD + D_BUD)          ; desc[13]: smartness
        call cpsb
        jr z,.best
        jr c,.best
.rz:    call rand16
        ld a,l
        and 7
        jr z,.rz
        ld (zt_tz),a
        jr .cz
.best:  ld hl,zone_w + 1
        ld bc,$0601
        xor a
        ld e,1                          ; (all 0: zone 1)
.b:     cp (hl)
        jr nc,.bn
        ld a,(hl)
        ld e,c
.bn:    inc hl
        inc c
        djnz .b
        ld a,e
        ld (zt_tz),a
.cz:    call wb_zone
        ld (zt_cz),a
        ld b,a
        ld a,(zt_tz)
        cp b
        ld a,b
        jr z,.nz
        call zone_cw                    ; D = steps going up (-1: a zone of weight 0 in the way)
        call zone_ccw                   ; E = going down
        ld a,(zt_cz)
        bit 7,d
        jr nz,.cwneg
        bit 7,e
        jr nz,.up
        ld b,a
        ld a,e
        cp d
        ld a,b
        jr z,.tie
        jr nc,.down                     ; (sic) the longer way round
.up:    inc a
        cp 7
        jr c,.nz
        ld a,1
        jr .nz
.cwneg: bit 7,e
        jr nz,.nz                       ; both blocked: stay
.down:  dec a
        jr nz,.nz
        ld a,6
        jr .nz
.tie:   ld c,a                          ; the heavier side wins, a coin on a tie
        dec c
        jr nz,.t1
        ld c,6
.t1:    ld b,a
        inc b
        ld a,b
        cp 7
        jr c,.t2
        ld b,1
.t2:    ld hl,zone_w
        ld a,c
        add hl,a
        ld c,(hl)
        ld hl,zone_w
        ld a,b
        add hl,a
        ld a,c
        cp (hl)
        ld a,(zt_cz)
        jr z,.coin
        jr c,.up
        jr .down
.coin:  push af
        call rand16
        pop af
        bit 0,l
        jr z,.down
        jr .up
.nz:    or a                            ; (0, off screen: the centre)
        jr nz,.n1
        ld a,7
.n1:    cp (ix + 26)
        jr nz,.set
        ld b,a
        ld a,(ix + 27)
        or a
        ret z
        ld a,b
.set:   ld (ix + 26),a
        dec a
        add a,a
        add a,a
        add a,a
        ld hl,zones
        add hl,a
        ld (zh_p),hl
        ld e,(hl)                       ; x1 .. x2
        inc hl
        ld d,(hl)
        inc hl
        inc hl
        inc hl
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        call zt_rand
        ld de,(wv_cx)
        add hl,de
        ld (ix + 28),l
        ld (ix + 29),h
        ld hl,(zh_p)                    ; y1 .. y2
        inc hl
        inc hl
        ld e,(hl)
        inc hl
        ld d,(hl)
        inc hl
        inc hl
        inc hl
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        call zt_rand
        ld de,(wv_cy)
        add hl,de
        ld (ix + 30),l
        ld (ix + 31),h
        ld (ix + 27),0
        ret

; DE = lo, HL = hi -> HL = lo + ((rand & 127) * (hi - lo)) >> 7 - 16
zt_rand:
        or a
        sbc hl,de
        push de
        ld e,l
        call rnd127
        ld d,a
        mul d,e
        ld b,7
        bsrl de,b
        pop hl
        add hl,de
        ld de,-16
        add hl,de
        ret

; zt_cz -> D = steps up the ring 1..6 to zt_tz, -1 if a zone of weight 0 comes first
zone_cw:
        ld a,(zt_cz)
        ld c,a
        ld d,0
        ld b,7
.l:     inc d
        inc c
        ld a,c
        cp 7
        jr c,.k
        ld c,1
.k:     ld a,(zt_tz)
        cp c
        ret z
        ld hl,zone_w
        ld a,c
        add hl,a
        ld a,(hl)
        or a
        jr z,.bl
        djnz .l
.bl:    ld d,$ff                        ; (also: target 7 never met on the ring)
        ret

; -> E = steps down the ring
zone_ccw:
        ld a,(zt_cz)
        or a
        jr z,.bl                        ; (off screen)
        ld c,a
        ld e,0
        ld b,7
.l:     inc e
        dec c
        jr nz,.k
        ld c,6
.k:     ld a,(zt_tz)
        cp c
        ret z
        ld hl,zone_w
        ld a,c
        add hl,a
        ld a,(hl)
        or a
        jr z,.bl
        djnz .l
.bl:    ld e,$ff
        ret

; P = 2: item thief: fly at the first visible item and pick up what it passes
wb_thief:
        bit 7,(ix + 17)
        jr z,.fb                        ; already carrying
        call vis_get
        ld a,(vis_n)
        or a
        jr z,.fb
        ld hl,(vis_list)
        ld de,(wv_cx)
        add hl,de
        ld de,-8
        add hl,de
        ld (ix + 28),l
        ld (ix + 29),h
        ld hl,(vis_list + 2)
        ld de,(wv_cy)
        add hl,de
        ld de,-8
        add hl,de
        ld (ix + 30),l
        ld (ix + 31),h
        ld a,(vis_list + 4)
        call item_cls
        jr nz,.c
        call .jit                       ; not a class it takes: wander round it
        ld l,(ix + 28)
        ld h,(ix + 29)
        add hl,de
        ld (ix + 28),l
        ld (ix + 29),h
        call .jit
        ld l,(ix + 30)
        ld h,(ix + 31)
        add hl,de
        ld (ix + 30),l
        ld (ix + 31),h
.c:     ld (ix + 27),0
        xor a
        call try_pick
        ret nc
        ld hl,(vt_x)
        ld (ix + 32),l
        ld (ix + 33),h
        ld hl,(vt_y)
        ld (ix + 34),l
        ld (ix + 35),h
        ret
.fb:    ld a,(wb_P)                     ; P == Q: zones, else the other mode
        ld hl,wb_Q
        cp (hl)
        jp z,wb_zone_t
        ld d,a
        ld e,(hl)
        jp wb_other
.jit:   call rand16                     ; DE = (rand & 15) - 8
        ld a,l
        and 15
        sub 8
        ld e,a
        rla
        sbc a,a
        ld d,a
        ret

; P = 3 and once a pass per wave: a chain leader may be picked (the special member if any)
chain_start:
        ld a,(iy + RB_CLEN)
        or a
        jr z,.st
        ld a,(iy + RB_ANG)
        inc a
        and 127
        ld (iy + RB_ANG),a
        ret
.st:    call rnd127
        ld c,(iy + RD + D_P10)
        call cpsb
        ret nc
        ld a,(iy + RB_SPC)
        bit 7,a
        jr z,.l
        call rnd_member
        ld c,a
        ld a,(rm_q + 1)                 ; (threshold = 65535 / n: wb_home)
        ld (wb_home_hi),a
        ld a,c
.l:     ld c,a
        ld e,a
        ld d,40
        mul d,e
        ld hl,(w_slot0)
        add hl,de
        ld de,9
        add hl,de
        ld a,(hl)                       ; alive: state > 0
        dec hl
        bit 7,a
        ret nz
        or (hl)
        ret z
        ld de,25 - 8
        add hl,de
        ld (hl),1
        ld (iy + RB_CLEN),1
        xor a
        ld (iy + RB_MASK),a
        ld (iy + RB_MASK + 1),a
        ld (iy + RB_TLEN),a
        ld (iy + RB_TLEN + 1),a
        ld (iy + RB_TOFF),a
        ld (iy + RB_TOFF + 1),a
        ld a,c
        jp mask_set

; HL = trail offset, any value: into 0..399
wrap400:
        bit 7,h
        jr z,.p
        ld de,TRAIL
        add hl,de
        ret
.p:     ld de,TRAIL
        or a
        sbc hl,de
        ret nc
        add hl,de
        ret

; HL = trail offset -> DE = x, HL = y of that entry (page 1 left in MMU7)
trail_at:
        ld de,(w_trail)
        add hl,de
        nextreg $57,WB_TRPG
        ld e,(hl)
        inc hl
        ld d,(hl)
        inc hl
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        ret

; P = 4: chain follower: a point of the leader's trail, 16 entries back per place in the chain; formation $80
; orbits the leader's newest point (radius 32), $40/$C0 turn the trail offset by 0 or 45 degrees
wb_follow:
        ld a,(ix + 22)
        cp 2
        jr nc,.a
        ld (ix + 22),2
        ld (ix + 23),0
.a:     ld a,(ix + 25)
        dec a
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        ld de,-8
        add hl,de
        ex de,hl
        ld l,(iy + RB_TOFF)
        ld h,(iy + RB_TOFF + 1)
        or a
        sbc hl,de
        call wrap400
        call trail_at
        ld (fc_px),de
        ld (fc_py),hl
        ld a,(iy + RD + D_FLL)
        and $c0
        jr nz,.form
        jp .tgt
.form:
        IF WAV_EXTRA
        ld (fc_f),a
        ld l,(iy + RB_TOFF)             ; base = the newest point
        ld h,(iy + RB_TOFF + 1)
        ld de,-4
        add hl,de
        call wrap400
        call trail_at
        ld (fc_bx),de
        ld (fc_by),hl
        ld a,(fc_f)
        cp $80
        jr z,.orbit
        ld hl,32767                     ; follower 2, 4, ...: 0 degrees; 3, 5, ...: 45
        ld de,0
        ld a,(ix + 25)
        sub 2
        and 1
        jr z,.r0
        ld hl,23170
        ld d,h
        ld e,l
.r0:    ld (fc_c),hl
        ld (fc_s),de
        ld hl,(fc_px)
        ld de,(fc_bx)
        or a
        sbc hl,de
        ld (fc_dx),hl
        ld hl,(fc_py)
        ld de,(fc_by)
        or a
        sbc hl,de
        ld (fc_dy),hl
        ld hl,(fc_dx)                   ; tx = bx + dx*c + dy*s
        ld de,(fc_c)
        call m15
        push hl
        ld hl,(fc_dy)
        ld de,(fc_s)
        call m15
        pop de
        add hl,de
        ld de,(fc_bx)
        add hl,de
        ld (fc_px),hl
        ld hl,(fc_dy)                   ; ty = by + dy*c - dx*s
        ld de,(fc_c)
        call m15
        push hl
        ld hl,(fc_dx)
        ld de,(fc_s)
        call m15
        ex de,hl
        pop hl
        or a
        sbc hl,de
        ld de,(fc_by)
        add hl,de
        ld de,(fc_px)
        jr .tgt
.orbit: ld a,(iy + RB_CLEN)
        sub 2
        jr nc,.o1
        xor a
.o1:    cp 9
        jr c,.o2
        ld a,8
.o2:    ld e,a
        ld d,10
        mul d,e
        ld a,(ix + 25)
        sub 2
        jr nc,.o3
        xor a
.o3:    cp 10
        jr c,.o4
        ld a,9
.o4:    add de,a
        ld hl,orbit
        add hl,de
        ld a,(hl)
        add a,(iy + RB_ANG)
        and 127
        ld c,a
        ld hl,sinb
        add hl,a
        ld a,(hl)
        ld hl,(fc_bx)
        call add_sbyte
        push hl
        ld a,c
        add a,32
        and 127
        ld hl,sinb
        add hl,a
        ld a,(hl)
        ld hl,(fc_by)
        call add_sbyte
        pop de
        ELSE
        jr .tgt                         ; (formations need WAV_EXTRA: the plain trail point)
        ENDIF
.tgt:   ld (ix + 28),e                  ; DE = x, HL = y
        ld (ix + 29),d
        ld (ix + 30),l
        ld (ix + 31),h
        ret

        IF WAV_EXTRA
; HL = a (signed), DE = b (0..32767): HL = floor(a * b / 32768)
m15:
        ld a,d
        or e
        jr nz,.go
        ld hl,0
        ret
.go:    ld a,h
        ld (m_neg),a
        bit 7,h
        jr z,.p
        xor a
        sub l
        ld l,a
        sbc a,a
        sub h
        ld h,a
.p:     ld (m_a),hl
        ld (m_b),de
        ld a,(m_a)
        ld e,a
        ld a,(m_b)
        ld d,a
        mul d,e
        ld (m_p),de
        ld a,(m_a + 1)
        ld e,a
        ld a,(m_b + 1)
        ld d,a
        mul d,e
        ld (m_p + 2),de
        ld a,(m_a)
        ld e,a
        ld a,(m_b + 1)
        ld d,a
        mul d,e
        push de
        ld a,(m_a + 1)
        ld e,a
        ld a,(m_b)
        ld d,a
        mul d,e
        pop hl
        add hl,de
        ld a,0
        adc a,0
        ld c,a
        ld a,(m_p + 1)
        add a,l
        ld (m_p + 1),a
        ld a,(m_p + 2)
        adc a,h
        ld (m_p + 2),a
        ld a,(m_p + 3)
        adc a,c
        ld (m_p + 3),a
        ld a,(m_neg)
        bit 7,a
        jr z,.sh
        ld hl,(m_p)                     ; negative: -ceil(P / 32768)
        ld de,32767
        add hl,de
        ld (m_p),hl
        ld hl,(m_p + 2)
        ld de,0
        adc hl,de
        ld (m_p + 2),hl
.sh:    ld hl,(m_p + 2)
        add hl,hl
        ld a,(m_p + 1)
        rlca
        and 1
        or l
        ld l,a
        ld a,(m_neg)
        bit 7,a
        ret z
        xor a
        sub l
        ld l,a
        sbc a,a
        sub h
        ld h,a
        ret

        ENDIF
; HL, DE; A = round-up, C = mask: Z if (HL + A) & mask == (DE + A) & mask (low byte masked)
same_cell:
        add hl,a
        ex de,hl
        add hl,a
        ld a,l
        and c
        ld l,a
        ld a,e
        and c
        ld e,a
        or a
        sbc hl,de
        ret

; steering: outside the target's 32 x 32 cell accelerate towards it ((t - p) / 8, at most L = min(acc,
; desc[12]) a pass); inside it brake by L, ask for a new target, and a follower near its point snaps to it
wb_steer:
        ld a,(ix + 22)
        cp (iy + RD + D_JMP)
        jr c,.l
        ld a,(iy + RD + D_JMP)
.l:     ld (st_L),a
        ld l,(ix + 0)
        ld h,(ix + 1)
        ld e,(ix + 28)
        ld d,(ix + 29)
        ld a,16
        ld c,$e0
        call same_cell
        jr nz,.go
        ld l,(ix + 2)
        ld h,(ix + 3)
        ld e,(ix + 30)
        ld d,(ix + 31)
        ld a,16
        ld c,$e0
        call same_cell
        jr z,.arr
.go:    ld l,(ix + 28)
        ld h,(ix + 29)
        ld e,(ix + 0)
        ld d,(ix + 1)
        or a
        sbc hl,de
        call asr3
        ld a,(st_L)
        ld c,a
        call clamp_c
        ld e,(ix + 18)
        ld d,(ix + 19)
        add hl,de
        ld (ix + 18),l
        ld (ix + 19),h
        ld l,(ix + 30)
        ld h,(ix + 31)
        ld e,(ix + 2)
        ld d,(ix + 3)
        or a
        sbc hl,de
        call asr3
        ld a,(st_L)
        ld c,a
        call clamp_c
        ld e,(ix + 20)
        ld d,(ix + 21)
        add hl,de
        ld (ix + 20),l
        ld (ix + 21),h
        ret
.arr:   ld l,(ix + 18)
        ld h,(ix + 19)
        call .brake
        ld (ix + 18),l
        ld (ix + 19),h
        ld l,(ix + 20)
        ld h,(ix + 21)
        call .brake
        ld (ix + 20),l
        ld (ix + 21),h
        ld (ix + 27),1
        ld a,(ix + 25)
        or a
        ret z
        cp 1
        ret z
        ld l,(ix + 0)
        ld h,(ix + 1)
        ld e,(ix + 28)
        ld d,(ix + 29)
        ld a,4
        ld c,$f8
        call same_cell
        ret nz
        ld l,(ix + 2)
        ld h,(ix + 3)
        ld e,(ix + 30)
        ld d,(ix + 31)
        ld a,4
        ld c,$f8
        call same_cell
        ret nz
        ld (ix + 37),1
        ret
.brake: ld a,(st_L)                     ; HL toward 0 by L, not past it
        bit 7,h
        jr nz,.bn
        ld e,a
        ld d,0
        or a
        sbc hl,de
        ret p
        ld hl,0
        ret
.bn:    add hl,a
        bit 7,h
        ret nz
        ld hl,0
        ret

; dodging: when hero shots are near, push away (twice the probe vector, at most desc[12]) instead of steering
wb_dodge:
        IF WAV_EXTRA
        ld a,(iy + RD + D_DODGE)
        or a
        ret z
        call probe
        ld a,(pr_x)
        ld hl,pr_y
        or (hl)
        ret z
        ld (ix + 22),10
        ld (ix + 23),0
        ld (ix + 37),0
        ld a,(pr_x)
        ld hl,(wb_svx)
        call .add
        ld (ix + 18),l
        ld (ix + 19),h
        ld a,(pr_y)
        ld hl,(wb_svy)
        call .add
        ld (ix + 20),l
        ld (ix + 21),h
        ret
.add:   push hl                         ; HL + clamp(2 * A, desc[12])
        ld l,a
        rla
        sbc a,a
        ld h,a
        add hl,hl
        ld c,(iy + RD + D_JMP)
        call clamp_c
        pop de
        add hl,de
        ret

        ENDIF
        ret

        IF WAV_EXTRA
; the shot-map probe: pr_x, pr_y = the sum of the first two hit probes' vectors (0 off screen)
probe:
        xor a
        ld (pr_x),a
        ld (pr_y),a
        ld (pr_cnt),a
        ld l,(ix + 0)
        ld h,(ix + 1)
        ld de,(wv_cx)
        or a
        sbc hl,de
        ld (pr_sx),hl
        ld de,320
        call cmp_signed
        ret nc
        ld de,-31
        call cmp_signed
        ret c
        ld l,(ix + 2)
        ld h,(ix + 3)
        ld de,(wv_cy)
        or a
        sbc hl,de
        ld de,192
        call cmp_signed
        ret nc
        ld de,-15
        call cmp_signed
        ret c
        call asr3                       ; base = 100 + (sy asr 3) * 48 + (sx asr 3) + (sx & 4 ? 1 : 0)
        ld d,h
        ld e,l
        add hl,hl
        add hl,de
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        ex de,hl
        ld hl,(pr_sx)
        ld a,l
        and 4
        push af
        call asr3
        add hl,de
        ld de,100
        add hl,de
        pop af
        jr z,.nb
        inc hl
.nb:    ld (pr_base),hl
        ld a,(iy + RD + D_DODGE)        ; step = (16 - desc[15]) & 15
        neg
        add a,16
        and 15
        jr nz,.st
        inc a
.st:    ld (pr_step),a
        ld a,(ix + 10)                  ; strict: every non-zero cell (after a chain broke, not homing)
        or (ix + 11)
        jr z,.ns
        ld a,(ix + 36)
        or a
        jr z,.ns
        ld a,1
.ns:    ld (pr_strict),a
        nextreg $57,SHOT_PAGE
        ld hl,probe_offs
        ld (pr_op),hl
        ld hl,probe_vec
        ld (pr_vp),hl
        ld a,47
        ld (pr_left),a
.l:     ld hl,(pr_op)
        ld e,(hl)
        inc hl
        ld d,(hl)
        inc hl
        ld (pr_op),hl
        ld hl,(pr_base)
        add hl,de
        bit 7,h                         ; (above the grid a probe always counts,
        jr nz,.ct                       ; so near the top a dodger is pushed down)
        ld de,1600
        or a
        sbc hl,de
        jr nc,.nx
        add hl,de
        ld a,h
        or $e0
        ld h,a
        ld a,(hl)
        or a
        jr z,.nx
        ld c,a
        ld a,(pr_strict)
        or a
        jr nz,.ct
        ld a,c
        cp $fd
        jr z,.nx
.ct:    ld a,(pr_cnt)
        cp 2
        jr nc,.nx
        inc a
        ld (pr_cnt),a
        ld hl,(pr_vp)
        ld a,(pr_x)
        add a,(hl)
        ld (pr_x),a
        inc hl
        ld a,(pr_y)
        add a,(hl)
        ld (pr_y),a
.nx:    ld a,(pr_step)
        add a,a
        ld hl,(pr_vp)
        add hl,a
        ld (pr_vp),hl
        ld a,(pr_step)
        ld c,a
        ld a,(pr_left)
        sub c
        ld (pr_left),a
        jp p,.l
        ret

        ENDIF

; velocity limit
wb_clamp:
        ld c,(iy + RD + D_SPD)
        ld l,(ix + 18)
        ld h,(ix + 19)
        call clamp_c
        ld (ix + 18),l
        ld (ix + 19),h
        ld c,(iy + RD + D_SPD)
        ld l,(ix + 20)
        ld h,(ix + 21)
        call clamp_c
        ld (ix + 20),l
        ld (ix + 21),h
        ret

; move: not while frozen; a snapping follower jumps onto its target
wb_move:
        ld hl,(g_freeze)
        ld a,h
        or l
        ret nz
        ld a,(ix + 37)
        or a
        jr z,.v
        ld a,(ix + 28)
        ld (ix + 0),a
        ld a,(ix + 29)
        ld (ix + 1),a
        ld a,(ix + 30)
        ld (ix + 2),a
        ld a,(ix + 31)
        ld (ix + 3),a
        ret
.v:     ld l,(ix + 0)
        ld h,(ix + 1)
        ld e,(ix + 18)
        ld d,(ix + 19)
        add hl,de
        ld (ix + 0),l
        ld (ix + 1),h
        ld l,(ix + 2)
        ld h,(ix + 3)
        ld e,(ix + 20)
        ld d,(ix + 21)
        add hl,de
        ld (ix + 2),l
        ld (ix + 3),h
        ret

; dying member: drops what it carried, leaves its chain, explosion frames 91..107
wb_dying:
        ld hl,w_dying
        inc (hl)
        bit 7,(ix + 5)
        jr z,.n
        ld l,(ix + 0)
        ld h,(ix + 1)
        ld (last_x),hl
        ld l,(ix + 2)
        ld h,(ix + 3)
        ld (last_y),hl
        bit 7,(ix + 17)
        jr nz,.k
        call carry_code
        ld l,(ix + 32)
        ld h,(ix + 33)
        ld e,(ix + 34)
        ld d,(ix + 35)
        call x_item_drop
        nextreg $56,WD_PAGE
.k:     ld a,(ix + 25)
        or a
        jr z,.n
        cp 1
        jr nz,.f
        call dissolve
        jr .n
.f:     dec (iy + RB_CLEN)
        push af
        ld de,1                         ; (sic) clears mask bit k, not the slot's bit
        and 15
        ld b,a
        bsla de,b
        ld a,e
        cpl
        and (iy + RB_MASK)
        ld (iy + RB_MASK),a
        ld a,d
        cpl
        and (iy + RB_MASK + 1)
        ld (iy + RB_MASK + 1),a
        pop af
        call remove_chain
.n:     ld a,(ix + 4)
        inc a
        ld (ix + 4),a
        ld (ix + 5),0
        cp 17
        jr c,.dr
        xor a
        ld (ix + 8),a
        ld (ix + 9),a
        ld (ix + 6),a
        ld (ix + 7),a
        ret
.dr:    add a,91
        ld c,a
        push bc
        call hi_expl
        pop bc
        ld b,0
        jp draw_slot

; the leader died: no chain
dissolve:
        xor a
        ld (iy + RB_CLEN),a
        ld (iy + RB_MASK),a
        ld (iy + RB_MASK + 1),a
        push ix
        ld ix,(w_slot0)
        ld a,(w_n)
        ld b,a
        ld de,40
.s:     ld (ix + 25),0
        ld (ix + 37),0
        ld (ix + 10),1
        ld (ix + 11),0
        ld (ix + 36),$ff
        add ix,de
        djnz .s
        pop ix
        ret

; A = the dead follower's place: the ones behind it move up
remove_chain:
        ld c,a
        ld a,(iy + RB_CLEN)
        cp 2
        ret c
        bit 7,a
        ret nz
        push ix
        ld ix,(w_slot0)
        ld l,(iy + RB_MASK)
        ld h,(iy + RB_MASK + 1)
        ld a,(w_n)
        ld b,a
.s:     srl h
        rr l
        jr nc,.n
        ld a,(ix + 25)
        push bc
        call cpsb                       ; k > dead k: one place up
        pop bc
        jr z,.n
        jr c,.n
        dec (ix + 25)
        ld (ix + 37),0
.n:     ld de,40
        add ix,de
        djnz .s
        pop ix
        ret

        IF WAV_EXTRA
; SIN[a * 4] >> 10 from the level's Q15 table (alfils + 8062, 512 a turn), a = 0..127: the orbit's 32 px radius
sinb:
            db 0, 1, 3, 4, 6, 7, 9, 10, 12, 13, 15, 16, 17, 19, 20, 21
            db 22, 23, 24, 25, 26, 27, 28, 28, 29, 30, 30, 31, 31, 31, 31, 31
            db 31, 31, 31, 31, 31, 31, 30, 30, 29, 28, 28, 27, 26, 25, 24, 23
            db 22, 21, 20, 19, 17, 16, 15, 13, 12, 10, 9, 7, 6, 4, 3, 1
            db 0, -2, -4, -5, -7, -8, -10, -11, -13, -14, -16, -17, -18, -20, -21, -22
            db -23, -24, -25, -26, -27, -28, -29, -29, -30, -31, -31, -32, -32, -32, -32, -32
            db -32, -32, -32, -32, -32, -32, -31, -31, -30, -29, -29, -28, -27, -26, -25, -24
            db -23, -22, -21, -20, -18, -17, -16, -14, -13, -11, -10, -8, -7, -5, -4, -2
; dodge probes: offsets into the shot map, then push vectors (dx, dy)
probe_offs:
            dw -49, -48, -47, -46, -45, -44, -1, 47, 95, 143, 4, 52, 100, 148, 191, 192
            dw 193, 194, 195, 196, -98, -97, -96, -95, -94, -93, -92, -91, -50, -2, 46, 94
            dw 142, 190, -43, 5, 53, 101, 149, 197, 238, 239, 240, 241, 242, 243, 244, 245
probe_vec:
            db 4, 4, 3, 4, 2, 4, -2, 4, -3, 4, -4, 4, 4, 3, 4, 2
            db 4, -2, 4, -3, -4, 3, -4, 2, -4, -2, -4, -3, 4, -4, 3, -4
            db 2, -4, -2, -4, -3, -4, -4, -4, 3, 3, 2, 3, 2, 3, 1, 3
            db -1, 3, -2, 3, -2, 3, -3, 3, 3, 2, 3, 2, 3, 1, 3, -1
            db 3, -2, 3, -2, -3, 2, -3, 2, -3, 1, -3, -1, -3, -2, -3, -2
            db 3, -3, 2, -3, 2, -3, 1, -3, -1, -3, -2, -3, -2, -3, -3, -3
; ORBIT: angle of follower k (column k-2) in a chain of length L (row L-2), 1/128 turns
orbit:
            db 0, 0, 0, 0, 0, 0, 0, 0, 0, 0
            db 0, 64, 0, 0, 0, 0, 0, 0, 0, 0
            db 0, 42, 85, 0, 0, 0, 0, 0, 0, 0
            db 0, 32, 64, 96, 0, 0, 0, 0, 0, 0
            db 0, 26, 51, 77, 102, 0, 0, 0, 0, 0
            db 0, 21, 43, 64, 85, 107, 0, 0, 0, 0
            db 0, 18, 37, 55, 73, 91, 110, 0, 0, 0
            db 0, 16, 32, 48, 64, 80, 96, 112, 0, 0
            db 0, 13, 26, 38, 51, 64, 77, 90, 102, 0

        ENDIF

; ---- variables (this page's RAM) --------------------------------------------------------------------------------------
w_isA:      db 0                        ; 1 while wave A runs (shot direction rule)
w_n:        db 0                        ; members in this wave
w_c:        db 0                        ; n - 1 - member index (B)
w_i:        db 0                        ; member index
w_dead:     db 0
w_dying:    db 0
w_d:        dw 0
w_slot0:    dw 0
w_trail:    dw 0
rm_q:       dw 0                        ; this wave's trail (page 1 in MMU7)
last_x:     dw 0                        ; last kill position
last_y:     dw 0
f_spd:      db 0
f_tx:       dw 0
f_ty:       dw 0
wv_hp:      dw 0
cr_dx:      db 0
cr_dy:      db 0
vis_ok:     db 0
vt_x:       dw 0
vt_y:       dw 0
tp_a:       db 0
tp_t:       db 0
tp_sx:      dw 0
tp_sy:      dw 0
tp_wx:      dw 0
tp_wy:      dw 0
tp_ix:      dw 0
tp_iy:      dw 0
zone_w:     ds 8                        ; weights of zones 1..6
zw_hits:    db 0
zb_x:       dw 0
zb_y:       dw 0
zb_h:       db 0
zh_p:       dw 0
zt_tz:      db 0
zt_cz:      db 0
wb_ox:      dw 0
wb_svx:     dw 0
wb_svy:     dw 0
wb_P:       db 0
wb_Q:       db 0
wb_bnc:     db 0
wb_home_hi:     db 0                        ; high byte of wave B's Home threshold: see wb_home
st_L:       db 0
fc_f:       db 0
fc_px:      dw 0
fc_py:      dw 0
fc_bx:      dw 0
fc_by:      dw 0
fc_dx:      dw 0
fc_dy:      dw 0
fc_c:       dw 0
fc_s:       dw 0
m_neg:      db 0
m_a:        dw 0
m_b:        dw 0
m_p:        ds 4
pr_x:       db 0
pr_y:       db 0
pr_cnt:     db 0
pr_sx:      dw 0
pr_base:    dw 0
pr_step:    db 0
pr_strict:  db 0
pr_op:      dw 0
pr_vp:      dw 0
pr_left:    db 0
