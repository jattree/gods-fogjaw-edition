; Smooth movement, the matching (smooth.asm has the rest; page 79 after logic.asm and walls.asm: spr_show calls it
; through x_sm_match once a pass, so it doesn't need fixed memory). Reads and writes only fixed memory (the lists).

; spr_show, when a pass's list is ready, before it is copied: match its entries (spr_list) with last pass's (spr_live).
; Both are in drawing order, so a cursor walks last pass's list: an entry that disappeared is skipped, one
; that appeared matches nothing and the cursor stays. (Entries are 16-byte aligned: inc l / inc e within one.)
sm_match:
        IFDEF SMPROF
        call smp_ms
        call sm_match0
        jp smp_me
sm_match0:
        ENDIF
        ld a,(opt_smooth)
        or a
        ret z
        ld a,(sm_snap)                  ; a new screen since: this list and the next snap (the one built
        or a                            ; before the screen and the first after it)
        jr z,.go
        dec a
        ld (sm_snap),a
        ret
.go:    ld a,(spr_shown)
        or a
        ret z
        ld (sm_rem),a
        ld a,(spr_n)
        or a
        ret z
        ld b,a
        xor a
        ld (sm_lok),a
        ld (sm_pend),a
        ld hl,spr_list
        ld de,spr_live
.e:     push bc
        xor a
        ld (sm_pnew),a
        ld a,l                          ; (not drawn: nothing to glide)
        or 7
        ld l,a
        ld a,(hl)
        ld c,a
        ld a,l
        and $f0
        ld l,a
        ld a,c
        or a
        call nz,sm_one
        call sm_pending
        ld bc,SPR_ES
        add hl,bc
        pop bc
        djnz .e
        ret

; after sm_one: a part waiting for this one (sm_pend, sm_pp: the first of a pair in another layout) glides with it
; when this one was matched and has the same caller's IX; then this one waits if sm_one said so (sm_pnew). HL kept
sm_pending:
        ld a,(sm_pend)
        or a
        jr z,.new
        push de
        ld de,(sm_pp)
        ld a,l
        or 14
        ld l,a
        ld a,(hl)                       ; matched?
        dec a
        jr nz,.no
        ld a,e
        or 10
        ld e,a
        ld a,l
        and $f0
        or 10
        ld l,a
        ld a,(de)
        cp (hl)
        jr nz,.no
        inc e
        inc l
        ld a,(de)
        cp (hl)
        jr nz,.no
        inc e
        inc l
        ld a,(hl)                       ; its way back
        ld (de),a
        inc e
        inc l
        ld a,(hl)
        ld (de),a
        inc e
        ld a,1
        ld (de),a
.no:    ld a,l
        and $f0
        ld l,a
        pop de
.new:   ld a,(sm_pnew)
        ld (sm_pend),a
        or a
        ret z
        ld (sm_pp),hl
        xor a                           ; (nothing glides with it in turn)
        ld (sm_lok),a
        ret

; HL -> a new entry, DE = the cursor in spr_live, sm_rem entries from it: its match -> +12, +13 = the way back, +14 = 1,
; the cursor past it. The cursor's entry is taken at once when it is the same object (same call site, cell layout
; and caller's IX, within SM_LIM) and the next one isn't from the same site and IX too; else the best of the next
; SM_WIN (the caller's IX the same, then the nearest). A part that is the same object in a frame of another layout or
; jumped over SM_LIM (up to 2 * SM_LIM: its top-left jump is the frame's offset, not a move) glides with the part
; drawn just before it when that one was matched and has the same caller's IX (a guardian's wing with its body), or
; else with the one just after it (sm_pending), else snaps. HL kept, BC lost
sm_one: xor a
        ld (sm_lay),a
        ld a,(sm_rem)
        or a
        jp z,.none
        call sm_score
        jr c,.slow
        cp 64
        jr nc,.slow
        ld a,(sm_rem)
        cp 2
        jp c,.take
        push de                         ; the next one from the same site and IX too: look closer
        push hl
        ex de,hl
        ld bc,SPR_ES + 8
        add hl,bc
        ex de,hl
        ld a,l
        or 8
        ld l,a
        ld b,4
.amb:   ld a,(de)
        cp (hl)
        jr nz,.unamb
        inc e
        inc l
        djnz .amb
        pop hl
        pop de
        jr .slow
.unamb: pop hl
        pop de
        jp .take
.slow:  ld a,$ff
        ld (sm_best),a
        push de
        ld a,(sm_rem)
        cp SM_WIN + 1
        jr c,.w
        ld a,SM_WIN
.w:     ld b,a
        ld c,0
.wl:    push bc
        call sm_score
        pop bc
        jr c,.wlay
        push hl
        ld hl,sm_best
        cp (hl)
        jr nc,.wn0                      ; (equal: the earlier stays)
        ld (hl),a
        ld a,c
        ld (sm_bk),a
        ld a,(sm_tdx)
        ld (sm_bdx),a
        ld a,(sm_tdy)
        ld (sm_bdy),a
.wn0:   pop hl
        jr .wn
.wlay:  ld a,(sm_lay)                   ; (the first same object in another layout: where it is)
        dec a
        jr nz,.wn
        ld a,c
        ld (sm_lk),a
        ld a,2
        ld (sm_lay),a
.wn:    ex de,hl
        push bc
        ld bc,SPR_ES
        add hl,bc
        pop bc
        ex de,hl
        inc c
        djnz .wl
        pop de
        ld a,(sm_best)
        inc a
        jr nz,.adv0
        ld a,(sm_lay)                   ; none: another layout of the same object after a matched part with
        cp 2                            ; the same IX? it glides with that part
        jp nz,.none
        ld a,(sm_lok)
        or a
        jr z,.pend
        push hl
        ld a,l
        or 10
        ld l,a
        ld a,(sm_lix)
        cp (hl)
        jr nz,.nix
        inc l
        ld a,(sm_lix + 1)
        cp (hl)
.nix:   pop hl
        jr z,.inh
.pend:  ld a,1                          ; no part before it to glide with: wait for the one after (sm_pending),
        ld (sm_pnew),a                  ; drawn where it is meanwhile
        xor a
        ld (sm_lvx),a
        ld (sm_lvy),a
.inh:   ld a,(sm_lk)
        ld (sm_bk),a
        ld a,(sm_lvx)
        ld (sm_bdx),a
        ld a,(sm_lvy)
        ld (sm_bdy),a
.adv0:  ld a,(sm_bk)                    ; the cursor to it (the ones before it are gone)
        or a
        jr z,.tk
        ld b,a
        ld a,(sm_rem)
        sub b
        ld (sm_rem),a
        ex de,hl
        push de
        ld de,SPR_ES
.adv:   add hl,de
        djnz .adv
        pop de
        ex de,hl
.tk:    ld a,(sm_bdx)
        ld (sm_tdx),a
        ld a,(sm_bdy)
        ld (sm_tdy),a
.take:  ld a,l
        or 10
        ld l,a
        ld a,(hl)                       ; (for a part after it: its IX and way back)
        ld (sm_lix),a
        inc l
        ld a,(hl)
        ld (sm_lix + 1),a
        inc l
        ld a,(sm_tdx)
        ld (hl),a
        ld (sm_lvx),a
        inc l
        ld a,(sm_tdy)
        ld (hl),a
        ld (sm_lvy),a
        inc l
        ld (hl),1
        ld a,1
        ld (sm_lok),a
        ld a,l
        and $f0
        ld l,a
        ex de,hl                        ; the cursor on
        ld bc,SPR_ES
        add hl,bc
        ex de,hl
        ld a,(sm_rem)
        dec a
        ld (sm_rem),a
        ret
.none:  xor a                           ; snaps (drawn where it is), the cursor stays
        ld (sm_lok),a
        ret

; HL -> a new entry, DE -> an old one: carry if it can't be the same thing (another call site or cell layout, or moved
; over SM_LIM either way; the same site and IX, in another layout or over SM_LIM, within 2 * SM_LIM sets sm_lay if 0);
; else
; A = |dx| + |dy|, + 64 if the caller's IX differs, and sm_tdx, sm_tdy = old - new. HL, DE kept, BC lost
sm_score:
        ld a,l
        or 8
        ld l,a
        ld a,e
        or 8
        ld e,a
        ld a,(de)                       ; +8, +9 call site
        cp (hl)
        jp nz,.no
        inc l
        inc e
        ld a,(de)
        cp (hl)
        jp nz,.no
        inc l
        inc e
        ld b,64                         ; +10, +11 the caller's IX: the same, 0, else 64
        ld a,(de)
        cp (hl)
        jr nz,.ix
        inc l
        inc e
        ld a,(de)
        cp (hl)
        jr nz,.ix
        ld b,0
.ix:    ld a,b
        ld (sm_pen),a
        ld a,l
        and $f0
        or 7
        ld l,a
        ld a,e
        and $f0
        or 7
        ld e,a
        ld a,(de)                       ; +7 cells: another layout?
        cp (hl)
        jr nz,.lay
        ld a,l
        and $f0
        ld l,a
        ld a,e
        and $f0
        ld e,a
        ld a,(de)                       ; x: old - new
        sub (hl)
        ld c,a
        inc l
        inc e
        ld a,(de)
        sbc a,(hl)
        jr z,.xp
        inc a
        jr nz,.far
        ld a,c
        cp 256 - SM_LIM
        jr c,.far
        neg
        jr .xd
.xp:    ld a,c
        cp SM_LIM + 1
        jr nc,.far
.xd:    add a,b
        ld b,a
        ld a,c
        ld (sm_tdx),a
        inc l
        inc e
        ld a,(de)                       ; y
        sub (hl)
        ld c,a
        inc l
        inc e
        ld a,(de)
        sbc a,(hl)
        jr z,.yp
        inc a
        jr nz,.far
        ld a,c
        cp 256 - SM_LIM
        jr c,.far
        neg
        jr .yd
.yp:    ld a,c
        cp SM_LIM + 1
        jr nc,.far
.yd:    add a,b
        ld b,a
        ld a,c
        ld (sm_tdy),a
        ld a,l
        and $f0
        ld l,a
        ld a,e
        and $f0
        ld e,a
        ld a,b                          ; A = the score
        or a                            ; (NC)
        ret
.far:                                   ; (too far, or) ...
.lay:   ld a,(sm_pen)                   ; ... another layout: the same IX, within 2 * SM_LIM (a part's jump is its
        or a                            ; frame's offset as well as the move)? sm_lay = 1 if 0
        jr nz,.no
        ld a,l
        and $f0
        ld l,a
        ld a,e
        and $f0
        ld e,a
        ld a,(de)
        sub (hl)
        ld c,a
        inc l
        inc e
        ld a,(de)
        sbc a,(hl)
        call .near
        jr c,.no
        inc l
        inc e
        ld a,(de)
        sub (hl)
        ld c,a
        inc l
        inc e
        ld a,(de)
        sbc a,(hl)
        call .near
        jr c,.no
        ld a,(sm_lay)
        or a
        jr nz,.no
        inc a
        ld (sm_lay),a
.no:    ld a,l
        and $f0
        ld l,a
        ld a,e
        and $f0
        ld e,a
        scf
        ret
.near:  or a                            ; A = high, C = low byte of a move: carry if over 2 * SM_LIM either way
        jr z,.np
        inc a
        scf
        ret nz
        ld a,c
        cp 256 - 2 * SM_LIM
        ret
.np:    ld a,c
        cp 2 * SM_LIM + 1
        ccf
        ret

sm_rem:     db 0                        ; (sm_match) last pass's entries from the cursor on
sm_best:    db 0
sm_bk:      db 0
sm_bdx:     db 0
sm_bdy:     db 0
sm_tdx:     db 0
sm_tdy:     db 0
sm_lay:     db 0                        ; 1/2: a candidate was this object in another layout (2: at sm_lk)
sm_lk:      db 0
sm_pen:     db 0                        ; (sm_score) 64 if the caller's IX differs
sm_pnew:    db 0                        ; (sm_one) this entry waits for the next one's glide
sm_pend:    db 0                        ; the entry before waits (at sm_pp)
sm_pp:      dw 0
sm_lok:     db 0                        ; the entry before was matched: its IX and way back
sm_lix:     dw 0
sm_lvx:     db 0
sm_lvy:     db 0
