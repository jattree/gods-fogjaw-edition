; Drawing, input, screen and file helpers for the screens around the game (page 62: front2.asm, shop.asm).
;
; Drawing goes to a "destination": d_page (the first 8K page of a Layer 2 buffer), d_x0 / d_y0 (the buffer column and
; row of picture pixel (0, 0)). Full screens use buffer 0 unscrolled with the 320 x 200 picture from line 28
; (fl_full); the in-game overlays use the shown game buffer at the game camera (front2.asm ov_dest). Coordinates passed
; in are picture coordinates (x 0-319, y 0-199); columns wrap at 320 and rows at 256 like the game's buffers.

FL_SCRATCH  equ 67                      ; a scratch page (MMU6) in the front end only: the intro's staging page, free
                                        ; between the menu's keyframe builds (in play it holds sound effects)
FL_TOP      equ 28                      ; the picture's first line on a full screen
FL_HEAD     equ 128                     ; a .gsc file's header ("GC", version, colours n, n palette pairs)

; ---- frames and keys --------------------------------------------------------------------------------------

; wait for the next frame interrupt, then keep the music going
fl_wait:
        ld a,(opt_hz)                   ; at 60 Hz every fifth call waits a frame more: these screens tick at 50 a
        or a                            ; second at either rate
        jr z,fl_frame
        ld hl,fl_c60
        inc (hl)
        ld a,(hl)
        cp 5
        jr c,fl_frame
        ld (hl),0
        call fl_frame
fl_frame:
.h:     ei                              ; (interrupts on: an esxDOS call can leave them off)
        halt
        ld a,(frame_flag)
        or a
        jr z,.h
        xor a
        ld (frame_flag),a
        jp music_frame

; B = frames to wait
fl_waitn:
        push bc
        call fl_wait
        pop bc
        djnz fl_waitn
        ret

; A = keys held: bit 0 up (Q, 7, joystick), 1 down (A, 6), 2 left (O, 5), 3 right (P, 8), 4 fire (SPACE, ENTER, 0)
fl_keys:
        ld e,0
        ld a,$fb                        ; Q
        in a,($fe)
        rra
        jr c,.a
        set 0,e
.a:     ld a,$fd                        ; A
        in a,($fe)
        rra
        jr c,.op
        set 1,e
.op:    ld a,$df                        ; P (bit 0), O (bit 1)
        in a,($fe)
        rra
        jr c,.o
        set 3,e
.o:     rra
        jr c,.k6
        set 2,e
.k6:    ld a,$ef                        ; 0 (bit 0) fire, 8 (bit 2) right, 7 (bit 3) up, 6 (bit 4) down
        in a,($fe)
        cpl
        bit 0,a
        jr z,.k8
        set 4,e
.k8:    bit 2,a
        jr z,.k7
        set 3,e
.k7:    bit 3,a
        jr z,.k6b
        set 0,e
.k6b:   bit 4,a
        jr z,.k5
        set 1,e
.k5:    ld a,$f7                        ; 5 (bit 4) left
        in a,($fe)
        bit 4,a
        jr nz,.sp
        set 2,e
.sp:    ld a,$7f                        ; SPACE
        in a,($fe)
        rra
        jr c,.en
        set 4,e
.en:    ld a,$bf                        ; ENTER
        in a,($fe)
        rra
        jr c,.kj
        set 4,e
.kj:    in a,($1f)                      ; Kempston: 000FUDLR
        ld c,a
        and $e0
        jr nz,.done                     ; nothing plugged in
        bit 0,c
        jr z,.kl
        set 3,e
.kl:    bit 1,c
        jr z,.kd
        set 2,e
.kd:    bit 2,c
        jr z,.ku
        set 1,e
.ku:    bit 3,c
        jr z,.kf
        set 0,e
.kf:    bit 4,c
        jr z,.done
        set 4,e
.done:  ld a,e
        ret

; A = keys newly pressed since the last call (fl_keys' bits); directions held repeat (after 14 calls, then every 4)
fl_edges:
        call fl_keys
        ld c,a
        ld hl,fl_prev
        ld a,(hl)
        ld (hl),c
        cpl
        and c
        ld b,a                          ; B = new presses
        and $0f
        jr z,.held
        xor a
        ld (fl_held),a
.held:  ld a,c
        and $0f
        jr z,.none
        ld hl,fl_held
        inc (hl)
        ld a,(hl)
        cp 14
        jr c,.ret
        ld (hl),10
        ld a,c
        and $0f
        or b
        ld b,a
        jr .ret
.none:  xor a
        ld (fl_held),a
.ret:   ld a,b
        ret

; the letter grid's joystick: A = fl_keys' bits from the Kempston joystick and the cursor keys (caps shift + 5-8;
; the letter keys type there, so Q A O P, 5-8 and SPACE are not directions or fire)
fl_joy:
        ld e,0
        ld a,$fe                        ; caps shift held?
        in a,($fe)
        rra
        jr c,.kj
        ld a,$f7                        ; 5 left
        in a,($fe)
        bit 4,a
        jr nz,.c6
        set 2,e
.c6:    ld a,$ef                        ; 6 down, 7 up, 8 right
        in a,($fe)
        cpl
        bit 4,a
        jr z,.c7
        set 1,e
.c7:    bit 3,a
        jr z,.c8
        set 0,e
.c8:    bit 2,a
        jr z,.kj
        set 3,e
.kj:    in a,($1f)                      ; Kempston: 000FUDLR
        ld c,a
        and $e0
        jr nz,.done
        ld a,c
        rra
        jr nc,.kl
        set 3,e
.kl:    rra
        jr nc,.kd
        set 2,e
.kd:    rra
        jr nc,.ku
        set 1,e
.ku:    rra
        jr nc,.kf
        set 0,e
.kf:    rra
        jr nc,.done
        set 4,e
.done:  ld a,e
        ret

; the key typed (a press at once, held: again after 13 frames, then every 4): A = 'a'-'z',
; '0'-'9', ' ', '.' (symbol shift + M), 8 (DELETE: caps shift + 0), 13 (ENTER), or 0. fl_tsync first: a key still
; held from before does not count until it is let go
fl_typed:
        call fl_char
        ld hl,fl_klast
        or a
        jr z,.none
        cp (hl)
        jr z,.same
        ld (hl),a
        ld b,a
        ld a,13
        ld (fl_kcnt),a
        ld a,b
        ret
.same:  ld hl,fl_kcnt
        ld a,(hl)
        inc a
        ret z                           ; (held from before: A = 0)
        dec (hl)
        ld a,0
        ret nz
        ld (hl),4
        ld a,(fl_klast)
        ret
.none:  ld (hl),a
        ret

fl_tsync:
        call fl_char
        ld (fl_klast),a
        ld a,$ff
        ld (fl_kcnt),a
        ret

; A = the character of the first key down (fl_typed's codes), 0 for none, the shifts alone or other combinations
fl_char:
        ld a,$fe
        in a,($fe)
        cpl
        and 1
        ld d,a                          ; D = caps shift
        ld a,$7f
        in a,($fe)
        cpl
        and 2
        ld e,a                          ; E = symbol shift
        ld hl,fl_ktab
        ld c,$fe
.row:   ld a,c
        in a,($fe)
        cpl
        ld b,5
.bit:   rra
        jr nc,.nx
        push af
        ld a,(hl)
        or a
        jr nz,.got
        pop af
.nx:    inc hl
        djnz .bit
        rlc c
        jr c,.row
        xor a
        ret
.got:   pop bc
        ld c,a
        ld a,e
        or a
        jr z,.ncs
        ld a,c                          ; symbol shift: only M (.)
        cp 'm'
        ld a,'.'
        ret z
        xor a
        ret
.ncs:   ld a,d
        or a
        ld a,c
        ret z
        cp '0'                          ; caps shift: 0 = DELETE, letters and ENTER as they are, the rest nothing
        ld a,8
        ret z
        ld a,c
        cp 'a'
        ret nc
        cp 13
        ret z
        xor a
        ret

fl_ktab:    db 0, "zxcv", "asdfg", "qwert", "12345", "09876", "poiuy", 13, "lkjh", " ", 0, "mnb"
fl_klast:   db 0
fl_kcnt:    db 0

; forget what is held now (so a press that is still down does not count as new)
fl_sync:
        call fl_keys
        ld (fl_prev),a
        xor a
        ld (fl_held),a
        ret

; ---- destination ------------------------------------------------------------------------------------------

; full screen: buffer A (0 or 1), unscrolled, the picture from line FL_TOP
fl_full:
        or a
        ld a,L2_BANK0 * 2
        jr z,.b
        ld a,L2_BANK1 * 2
.b:     ld (d_page),a
        ld hl,0
        ld (d_x0),hl
        ld a,FL_TOP
        ld (d_y0),a
        ret

; HL = x, A = y (picture): the drawing position (p_col, p_row)
fl_pos:
        push de
        ld e,a
        ld a,(d_y0)
        add a,e
        ld (p_row),a
        ld de,(d_x0)
        add hl,de
        ld de,320
        or a
        sbc hl,de
        jr nc,.w
        add hl,de
.w:     ld (p_col),hl
        pop de
        ret

; map column p_col into MMU7 -> HL = its byte at row p_row; p_col moves to the next column (wrapping). BC, DE kept
fl_col:
        push de
        ld hl,(p_col)
        ld a,l
        and 31
        or $e0
        ld d,a
        ld a,l
        rlca
        rlca
        rlca
        and 7
        ld e,a
        ld a,h
        add a,a
        add a,a
        add a,a
        or e
        ld e,a
        ld a,(d_page)
        add a,e
        nextreg $57,a
        inc hl
        ld a,h
        dec a
        jr nz,.ok
        ld a,l
        cp $40
        jr nz,.ok
        ld hl,0
.ok:    ld (p_col),hl
        ld h,d
        ld a,(p_row)
        ld l,a
        pop de
        ret

; ---- godfont (font.gfn: 40 cells of 16x16, column-major, in pages fl_fontpg and fl_fontpg + 1) -----------------

; the font into the two pages from A (in play pages 63-70 are the sound effects', so the overlays put it in the hidden
; game buffer, which the caller redraws afterwards)
fl_font:
        ld (fl_fontpg),a
        ld ix,p_font
        ld b,FA_READ
        call fl_open
        ret c
        ld a,(fl_fontpg)
        ld b,2
        jp fl_pages

; A = cell (0-25 A-Z, 26 '.', 27 small dot, 28-37 0-9, 38 back arrow, 39 END) at p_col, p_row
fl_cell:
        ld c,a
        rrca
        rrca
        rrca
        rrca
        rrca
        and 7
        ld hl,fl_fontpg
        add a,(hl)
        nextreg $56,a
        ld a,c
        and 31
        or $c0
        ld d,a
        ld e,0
        ld b,16
.col:   call fl_col
        ld c,16
.px:    ld a,(de)
        or a
        jr z,.s
        ld (hl),a
.s:     inc de
        inc l
        dec c
        jr nz,.px
        djnz .col
        ret

; A = character -> A = godfont cell, carry if none (a space)
fl_cellof:
        ld c,26
        cp '.'
        jr z,.c
        inc c
        cp '_'
        jr z,.c
        ld c,38
        cp '<'
        jr z,.c
        inc c
        cp '>'
        jr z,.c
        sub '0'
        ret c
        cp 10
        jr nc,.al
        add a,28
        ret
.al:    sub 'A' - '0'
        ret c
        cp 26
        ccf
        ret
.c:     ld a,c
        or a
        ret

; HL = text (0-terminated; A-Z . 0-9, '_' small dot, '<' '>' the arrow and END, others a gap), DE = x, A = y
fl_text:
        ld (t_y),a
.ch:    ld a,(hl)
        or a
        ret z
        inc hl
        push hl
        push de
        call fl_cellof
        jr c,.sp
        push af
        ex de,hl
        ld a,(t_y)
        call fl_pos
        pop af
        call fl_cell
.sp:    pop de
        ld hl,16
        add hl,de
        ex de,hl
        pop hl
        jr .ch

; HL = text, A = y: centred (x = 160 - 8 * length)
fl_textc:
        ld (t_yc),a
        push hl
        ld b,0
.n:     ld a,(hl)
        or a
        jr z,.got
        inc b
        inc hl
        jr .n
.got:   pop hl
        ld a,20
        sub b
        ld e,a
        ld d,0
        ex de,hl
        add hl,hl
        add hl,hl
        add hl,hl
        ex de,hl
        ld a,(t_yc)
        jr fl_text

; ---- sprite frames (any bank, as sprites.asm's spr_frame finds them) ---------------------------------------------

; the sprites on screen into the shown game buffer, so they stay in the frozen picture under the overlays
; (spr_live at the shown camera, clipped to the 320 x 256 view); after ov_dest
fl_freeze:
        ld a,(spr_shown)
        or a
        ret z
        ld b,a
        ld ix,spr_live
.e:     push bc
        ld a,(ix + 7)
        or a
        call nz,fz_one
        ld bc,SPR_ES
        add ix,bc
        pop bc
        djnz .e
        xor a
        ld (b_h),a
        ret

fz_one:
        xor a
        ld (b_sx),a
        ld (b_w),a
        ld (b_skip),a
        ld (b_h),a
        ld a,(ix + 7)                   ; width (columns x 16)
        and 15
        add a,a
        add a,a
        add a,a
        add a,a
        ld c,a
        ld l,(ix + 0)                   ; view x = world - shown camera
        ld h,(ix + 1)
        ld de,(shownx)
        or a
        sbc hl,de
        bit 7,h
        jr z,.xr
        ld a,h
        inc a
        ret nz
        ld a,l                          ; left of the view: columns -x on
        neg
        cp c
        ret nc
        ld (b_sx),a
        ld b,a
        ld a,c
        sub b
        ld (b_w),a
        ld hl,0
        jr .y
.xr:    ld de,320
        or a
        sbc hl,de
        ret nc                          ; right of it
        add hl,de
        push hl
        ld b,0                          ; x + w past 320: 320 - x columns
        add hl,bc
        or a
        sbc hl,de
        pop hl
        jr c,.y
        jr z,.y
        ex de,hl
        or a
        sbc hl,de
        ld a,l
        ld (b_w),a
        ex de,hl
        ld de,320
.y:     push hl                         ; (x)
        ld a,(ix + 7)                   ; height
        and $f0
        ld c,a
        ld l,(ix + 2)
        ld h,(ix + 3)
        ld de,(showny)
        or a
        sbc hl,de
        bit 7,h
        jr z,.yb
        ld a,h
        inc a
        jr nz,.no
        ld a,l                          ; above the view: rows -y on
        neg
        cp c
        jr nc,.no
        ld (b_skip),a
        xor a
        jr .go
.yb:    ld a,h
        or a
        jr nz,.no                       ; below it
        ld a,l                          ; y + h past 256: 256 - y rows
        add a,c
        jr nc,.yo
        jr z,.yo
        ld a,l
        neg
        ld (b_h),a
.yo:    ld a,l
.go:    sub 32                          ; (picture line 0 at view line 32)
        pop hl
        ld c,(ix + 4)
        ld b,(ix + 5)
        jp fl_blitx
.no:    pop hl
        ret

; BC = frame, HL = x, A = y: draw it, colour 0 clear
fl_blit:
        push af
        xor a
        ld (b_h),a
        ld (b_skip),a
        ld (b_sx),a
        ld (b_w),a
        pop af
; the same with b_skip (rows left out at the top), b_sx (first column), b_w (columns, 0 = all) and b_h (rows at
; most, 0 = all) as set
fl_blitx:
        call fl_pos
        call spr_frame                  ; HL -> the frame's table entry, spr_page its file's first page
        ret c
        ld a,(spr_page)
        ld (b_tab),a
        ld a,(hl)                       ; columns of 16
        or a
        ret z                           ; no such frame
        ld (b_cols),a
        inc hl
        ld a,(hl)
        ld (b_rows),a
        inc hl
        ld e,(hl)
        inc hl
        ld d,(hl)
        ld (b_pat),de
        ld a,(b_w)                      ; width
        or a
        jr nz,.wd
        ld a,(b_cols)
        add a,a
        add a,a
        add a,a
        add a,a
.wd:    ld b,a
        ld a,(b_sx)
        ld (b_x),a
.col:   push bc
        call fl_col                     ; HL -> the screen column
        ld a,(b_skip)
        ld (b_sk),a
        ld a,(b_h)                      ; (0: all)
        or a
        jr nz,.hl
        dec a
.hl:    ld (b_hl),a
        ld de,(b_pat)                   ; pattern of row 0 in this column: first + x / 16
        ld a,(b_x)
        rrca
        rrca
        rrca
        rrca
        and 15
        add a,e
        ld e,a
        adc a,d
        sub e
        ld d,a
        ld a,(b_rows)
        ld b,a
.prow:  push bc
        push de
        ld a,d                          ; page = table + q / 64 (.gsp version 2: q counts 128-byte units
        ld c,e                          ; from the file's start)
        sla c
        rla
        sla c
        rla
        ld c,a
        ld a,(b_tab)
        add a,c
        nextreg $56,a
        ld a,e                          ; DE = $C000 + (p % 64) * 128 + (x % 16) / 2
        and 63
        rrca
        ld d,a
        and $80
        ld e,a
        ld a,d
        and $3f
        or $c0
        ld d,a
        ld a,(b_x)
        and 15
        rrca
        and 7
        or e
        ld e,a
        ld a,(b_x)
        rrca
        ld c,16
        jr c,.lo
.hi:    ld a,(b_sk)
        or a
        jr nz,.hs
        ld a,(b_hl)
        or a
        jr z,.hn
        dec a
        ld (b_hl),a
        ld a,(de)
        rrca
        rrca
        rrca
        rrca
        and 15
        jr z,.hn
        ld (hl),a
        jr .hn
.hs:    dec a
        ld (b_sk),a
.hn:    inc l
        ld a,e
        add a,8
        ld e,a
        dec c
        jr nz,.hi
        jr .rowdone
.lo:    ld a,(b_sk)
        or a
        jr nz,.ls
        ld a,(b_hl)
        or a
        jr z,.ln
        dec a
        ld (b_hl),a
        ld a,(de)
        and 15
        jr z,.ln
        ld (hl),a
        jr .ln
.ls:    dec a
        ld (b_sk),a
.ln:    inc l
        ld a,e
        add a,8
        ld e,a
        dec c
        jr nz,.lo
.rowdone:
        pop de                          ; next pattern row: + columns
        ld a,(b_cols)
        add a,e
        ld e,a
        adc a,d
        sub e
        ld d,a
        pop bc
        dec b
        jp nz,.prow
        ld hl,b_x
        inc (hl)
        pop bc
        dec b
        jp nz,.col
        ret

; ---- full screens -----------------------------------------------------------------------------------------

; IX = .gsc file: into buffer 0 and (a clean copy) buffer 1, shown from buffer 0 in black (fl_fade to bring it in);
; Layer 2 only, unscrolled. Carry if the file is missing (the screen stays black)
fl_screen:
        push ix
        nextreg $43,%00010000           ; Layer 2 palette 0, all black
        nextreg $40,0
        ld b,64
.blk:   nextreg $44,0
        djnz .blk
        ld a,$68
        call rdreg
        or $80                          ; ULA off
        nextreg $68,a
        nextreg $15,0                   ; no sprites
        nextreg $6b,0                   ; no tilemap (the HUD)
        nextreg $14,$e2                 ; (no level palette has $E2: the shop uses one)
        nextreg $4a,0
        nextreg $70,%00010000           ; 320x256, palette offset 0
        nextreg $16,0
        nextreg $71,0
        nextreg $17,0
        nextreg $1c,1
        nextreg $18,0
        nextreg $18,159
        nextreg $18,0
        nextreg $18,255
        nextreg $12,L2_BANK0
        ld bc,$123b
        ld a,2
        out (c),a
        pop ix
        ld b,FA_READ
        call fl_open
        ret c
        ld ix,fl_hdr
        ld bc,FL_HEAD
        call fl_read
        jp c,fl_close
        ld a,L2_BANK0 * 2
        ld b,10
        call fl_pages
        ld c,0                          ; the clean copy
.cp:    ld a,c
        add a,L2_BANK0 * 2
        nextreg $56,a
        add a,(L2_BANK1 - L2_BANK0) * 2
        nextreg $57,a
        ld hl,$c000
        ld de,$e000
        push bc
        ld bc,$2000
        ldir
        pop bc
        inc c
        ld a,c
        cp 10
        jr nz,.cp
        xor a
        call fl_full
        or a
        ret

; fade the screen's palette (fl_hdr + 4, fl_hdr + 3 colours) in (A = 0) or out (A = 1), as the original: 8 levels, 4
; frames each
fl_fade:
        ld b,8
        ld c,0
        or a
        jr z,.go
        ld c,7
.go:    ld (fl_fdir),a
.step:  push bc
        ld a,c
        call fl_level
        ld b,4
        call fl_waitn
        pop bc
        ld a,(fl_fdir)
        or a
        jr nz,.dn
        inc c
        jr .nx
.dn:    dec c
.nx:    djnz .step
        ret

; A = level 0-7: the palette's first entries = the screen's colours with every component at most A
fl_level:
        ld (fl_lv),a
        nextreg $43,%00010000
        nextreg $40,0
        ld hl,fl_hdr + 4
        ld a,(fl_hdr + 3)
        ld b,a
.e:     push bc
        ld a,(hl)                       ; RRRGGGBB
        inc hl
        ld d,a
        rlca
        rlca
        rlca
        and 7
        call .min
        rrca
        rrca
        rrca
        ld e,a                          ; R in bits 7-5
        ld a,d
        rrca
        rrca
        and 7
        call .min
        add a,a
        add a,a
        or e
        ld e,a                          ; + G
        ld a,d
        and 3
        add a,a
        ld d,a
        ld a,(hl)
        inc hl
        and 1
        or d                            ; blue 0-7
        call .min
        ld d,a
        rrca
        and 3
        or e
        nextreg $44,a
        ld a,d
        and 1
        nextreg $44,a
        pop bc
        djnz .e
        ret
.min:   ld c,a
        ld a,(fl_lv)
        cp c
        ret c                           ; level below: the level
        ld a,c
        ret

; HL = x, A = y (picture), B = width, C = height: copy that box from buffer 1 (the clean copy) into buffer 0
fl_restore:
        add a,FL_TOP
        ld (fl_ry),a
.col:   push bc
        push hl
        ld a,l
        rlca
        rlca
        rlca
        and 7
        ld e,a
        ld a,h
        add a,a
        add a,a
        add a,a
        or e
        add a,L2_BANK1 * 2
        nextreg $56,a
        sub (L2_BANK1 - L2_BANK0) * 2
        nextreg $57,a
        ld a,l
        and 31
        ld d,a
        or $c0
        ld h,a
        ld a,d
        or $e0
        ld d,a
        ld a,(fl_ry)
        ld l,a
        ld e,a
        ld b,0
        ldir
        pop hl
        inc hl
        pop bc
        djnz .col
        ret

; ---- numbers ----------------------------------------------------------------------------------------------

; HL -> a 32-bit value (little-endian): fl_dec = its 8 decimal digits (ASCII), most significant first
fl_decimal:
        ld de,fl_n
        ld bc,4
        ldir
        ld ix,fl_pow
        ld hl,fl_dec
        ld b,8
.dig:   ld c,'0'
.sub:   push hl
        ld hl,(fl_n)
        ld e,(ix + 0)
        ld d,(ix + 1)
        or a
        sbc hl,de
        push hl
        ld hl,(fl_n + 2)
        ld e,(ix + 2)
        ld d,(ix + 3)
        sbc hl,de
        jr c,.no
        ld (fl_n + 2),hl
        pop hl
        ld (fl_n),hl
        pop hl
        inc c
        jr .sub
.no:    pop hl
        pop hl
        ld (hl),c
        inc hl
        ld de,4
        add ix,de
        djnz .dig
        ret

; fl_dec + 8 - A: its last A digits with leading zeros blanked (the last one always shown) -> HL
fl_blank:
        ld hl,fl_dec + 8
        ld e,a
        ld d,0
        or a
        sbc hl,de
        push hl
        dec a
        ld b,a
.z:     ld a,(hl)
        cp '0'
        jr nz,.d
        ld (hl),' '
        inc hl
        djnz .z
.d:     pop hl
        ret

; ---- files (esxDOS) ---------------------------------------------------------------------------------------

; IX = path, B = mode: open it (carry on error)
fl_open:
        ld a,'*'
        rst $08
        db F_OPEN
        ret c
        ld (fl_h),a
        ret

; IX = buffer, BC = length -> BC = bytes read (carry on error)
fl_read:
        call mus_feed                   ; (the music fed between a load's reads)
        ld a,(fl_h)
        rst $08
        db F_READ
        ret

fl_close:
        push af
        ld a,(fl_h)
        rst $08
        db F_CLOSE
        pop af
        ret

; A = first page, B = pages: read whole 8K pages through MMU6 until the file ends, then close it
fl_pages:
        push bc
        push af
        nextreg $56,a
        ld ix,$c000
        ld bc,$2000
        call fl_read
        pop de
        pop hl
        jr c,fl_close
        ld a,b
        cp $20
        jr c,fl_close
        ld a,d
        inc a
        ld b,h
        djnz fl_pages
        jr fl_close

; ---- state ------------------------------------------------------------------------------------------------
d_page:     db L2_BANK0 * 2
d_x0:       dw 0
d_y0:       db FL_TOP
p_col:      dw 0
p_row:      db 0
t_y:        db 0
t_yc:       db 0
b_skip:     db 0
b_h:        db 0
b_hl:       db 0
b_sx:       db 0
b_w:        db 0
b_tab:      db 0
b_cols:     db 0
b_rows:     db 0
b_pat:      dw 0
b_x:        db 0
b_sk:       db 0
fl_prev:    db $ff
fl_c60:     db 0
fl_held:    db 0
fl_h:       db 0
fl_fdir:    db 0
fl_lv:      db 0
fl_ry:      db 0
fl_n:       ds 4
fl_dec:     ds 9
fl_pow:     dd 10000000, 1000000, 100000, 10000, 1000, 100, 10, 1
fl_hdr:     ds FL_HEAD
fl_fontpg:  db FONT_PAGE
p_font:     db "data/font.gfn", 0
