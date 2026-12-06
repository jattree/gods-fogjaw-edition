; Options and cheats (Gods always uses the extended view: no view option), in the menu's style: options.gin (backdrop and logo, picker_make.py) with the lines drawn at run
; time in godfont (/gods/data/font.gfn, 40 cells of 16x16, column-major, the menu palette's colour numbers). The
; selected line is gold, the others in the backdrop's stone greys. Up/down choose, left/right or fire change a value,
; fire on SOUND / CHEATS / BACK / DONE acts. Reached from the menu's OPTIONS line and with H in the game; saved to
; gods.cfg. Pages (opt_page): 0 the options, 1 CHEATS, 2 SOUND (the music, its volume, the effects, theirs).
;
; The text goes into buffer 0 (where the screen is built); buffer 1 keeps a clean copy to restore lines from.

FONT_PAGE   equ 69                      ; font.gfn: pages 69-70
OPT_TOP     equ 87                      ; title line; items from OPT_FIRST, OPT_PITCH apart
OPT_FIRST   equ 107
OPT_PITCH   equ 18

; the options screen from the game (H): the same, with QUIT GAME and SAVE AND QUIT (g_quit = their action, 2 / 4)
options_game:
        xor a
        ld (g_quit),a
        ld a,(g_guardian)               ; (not in a guardian fight)
        or a
        jr nz,.q
        ld a,(g_hold)                   ; SAVE AND QUIT (suspend.asm) too, unless the shopkeeper is walking in
        or a
        ld a,2
        jr z,.q
        dec a
.q:     ld (opt_ingame),a
        ld a,2                          ; (a quick fade back to the game)
        ld (in_fade_w),a
        call options_run
        ld a,6
        ld (in_fade_w),a
        xor a
        ld (opt_ingame),a
        ret

; the options screen: returns when DONE is chosen (music, refresh etc. already applied)
options_run:
        call load_font                  ; (in play pages 69-70 hold the sound effects; the caller reloads them)
        call load_fesfx
        xor a
        ld (opt_page),a
        ld (opt_sel),a
        ld a,$ff
        ld (menu_prev),a
        ld hl,opt_first
        ld (in_hook),hl
        ld hl,(mus_role)                ; keep whatever music is playing
        ld ix,options_path
        ld de,opt_input
        call gin_play_keep
        call in_fadeout
        jp cfg_save_all

; first frame: keep a clean copy of the screen in buffer 1, then draw the lines
opt_first:
        ld b,10
        ld c,0
.p:     ld a,c
        add a,L2_BANK0 * 2
        nextreg $56,a
        ld a,c
        add a,L2_BANK1 * 2
        nextreg $57,a
        ld hl,$c000
        ld de,$e000
        push bc
        ld bc,$2000
        ldir
        pop bc
        call mus_feed                   ; (80 KB copied: the music fed between pages)
        inc c
        djnz .p
        jp opt_draw

; each frame: NZ to leave
opt_input:
        ld a,(rd_step)
        or a
        jp nz,opt_redefine
        ld a,(opt_sel)
        ld (opt_old),a
        call menu_edges                 ; C = new presses: up, down, fire, right (bit 3), left (bit 4)
        ld c,a
        push bc
        call opt_leftright
        pop bc
        or c
        ld c,a
        or a
        ret z
        bit 0,c                         ; up
        jr z,.dn
        ld a,(opt_sel)
        or a
        jr z,.dn
        dec a
        ld (opt_sel),a
.dn:    bit 1,c                         ; down
        jr z,.val
        call opt_items
        ld a,(opt_sel)
        inc a
        cp b
        jr nc,.val
        ld (opt_sel),a
.val:   ld a,c
        and %00011100                   ; fire, right, left
        jp z,opt_moved                  ; only moved: the two lines
        call opt_item                   ; IX -> the selected item
        ld a,(ix + 2)                   ; its variable (0: an action)
        or (ix + 3)
        jr z,.act
        ld l,(ix + 2)
        ld h,(ix + 3)
        ld a,(hl)
        bit 4,c                         ; left: back a value; right or fire: on a value (both wrap)
        jr z,.up
        or a
        jr nz,.dec
        ld a,(ix + 4)
.dec:   dec a
        jr .set
.up:    inc a
        cp (ix + 4)
        jr c,.set
        xor a
.set:   ld (hl),a
        push af
        ld a,29                         ; (the menu's choose sound)
        ld c,2
        call sfx
        pop af
        call opt_apply
        ld a,(opt_sel)                  ; that line only
        call opt_line
        xor a
        ret
.act:   bit 2,c                         ; actions only on fire
        jp z,opt_draw
        ld a,(ix + 5)
        cp 3                            ; 3: redefine the keys (opt_redefine runs from the next frame)
        jr nz,.nk
        ld a,1
        ld (rd_step),a
        ld (rd_wait),a
        jp opt_draw
.nk:    cp 2                            ; 2: quit the game (to the menu, no high score)
        jr z,.quit
        cp 4                            ; 4: save it first (suspend.asm, from the main loop)
        jr nz,.nq
.quit:  ld (g_quit),a
        jr .leave
.nq:    or a                            ; 0: done / back
        jr nz,.cheats
        ld a,(opt_page)
        or a
        jr z,.leave
        dec a                           ; back to the first page, on the line that led here: CHEATS or SOUND
        ld a,OPT_L_CHEATS
        jr z,.bk
        ld a,OPT_L_SOUND
.bk:    ld (opt_sel),a
        xor a
        ld (opt_page),a
        jp opt_draw
.leave: inc a                           ; NZ
        ret
.cheats:
        cp 5                            ; 1: CHEATS, 5: SOUND (page 2)
        ld a,1
        jr nz,.pg
        inc a
.pg:    ld (opt_page),a
        xor a
        ld (opt_sel),a
        jp opt_draw

; redefining the keys, each frame: wait for every key up, then take the next one pressed as left, right, up, down,
; fire in turn (key_tab: its row and bit). H (the options key in the game) is left out. Z: stay on the screen
opt_redefine:
        call rd_scan
        ld a,(rd_wait)
        or a
        jr z,.take
        ld a,c                          ; waiting for all keys up
        or a
        jr nz,.stay
        ld (rd_wait),a
.stay:  xor a
        ret
.take:  ld a,c
        or a
        jr z,.stay
        ld a,(rd_step)
        cp 6
        jr z,.back
        ld a,(rd_step)                  ; key_tab + rd_slot[step - 1] * 2 = row, bit
        dec a
        ld e,a
        ld d,0
        ld hl,rd_slot
        add hl,de
        ld a,(hl)
        add a,a
        ld e,a
        ld d,0
        ld hl,key_tab
        add hl,de
        ld (hl),b
        inc hl
        ld (hl),c
        ld a,1
        ld (rd_wait),a
        ld a,(rd_step)
        inc a                           ; (6: all five set, the page stays until a key)
        ld (rd_step),a
        call opt_draw
        xor a
        ret
.back:  xor a                           ; a key on the finished page: the options again
        ld (rd_step),a
        ld a,$ff                        ; (that press is not a fire on the options)
        ld (menu_prev),a
        call opt_draw
        xor a
        ret

; -> B = the row of the first key down, C = its bit (0: none). CAPS SHIFT and SYMBOL SHIFT count only when no other
; key is down (a cursor key is CAPS SHIFT + 5 / 6 / 7 / 8: the digit is taken)
rd_scan:
        ld hl,rd_rows
        ld e,8
.r:     ld a,(hl)
        inc hl
        ld b,a
        in a,($fe)
        cpl
        and $1f
        ld c,a
        ld a,b
        cp $bf                          ; (not H)
        jr nz,.nh
        res 4,c
.nh:    cp $fe                          ; (not the shifts, this time round)
        jr nz,.ncs
        res 0,c
.ncs:   cp $7f
        jr nz,.nss
        res 1,c
.nss:   ld a,c
        or a
        jr nz,.got
        dec e
        jr nz,.r
        ld a,$fe                        ; nothing else: CAPS SHIFT alone?
        in a,($fe)
        rra
        ld bc,$fe01
        ret nc
        ld a,$7f                        ; SYMBOL SHIFT alone?
        in a,($fe)
        and 2
        ld bc,$7f02
        ret z
        ld c,0
        ret
.got:   ld a,1                          ; its lowest bit
.b:     rrc c
        jr c,.bit
        add a,a
        jr .b
.bit:   ld c,a
        ret

rd_rows:    db $fe, $fd, $fb, $f7, $ef, $df, $bf, $7f
rd_step:    db 0
rd_wait:    db 0

; A = menu_prev -> A |= bit 3 (right) / bit 4 (left) for new presses of P/8 and O/5 (cleared after use)
opt_leftright:
        ld e,0
        ld a,$df                        ; O (bit 1) and P (bit 0)
        in a,($fe)
        cpl
        ld b,a
        bit 0,b
        jr z,.o
        set 3,e
.o:     bit 1,b
        jr z,.k
        set 4,e
.k:     ld a,$ef                        ; 8 (bit 2) right
        in a,($fe)
        cpl
        bit 2,a
        jr z,.k5
        set 3,e
.k5:    ld a,$f7                        ; 5 (bit 4) left
        in a,($fe)
        cpl
        bit 4,a
        jr z,.kj
        set 4,e
.kj:    in a,($1f)                      ; Kempston right (bit 0) / left (bit 1)
        ld b,a
        and $e0
        jr nz,.edge
        bit 0,b
        jr z,.kl
        set 3,e
.kl:    bit 1,b
        jr z,.edge
        set 4,e
.edge:  ld a,(opt_lr)                   ; newly pressed only
        cpl
        and e
        ld b,a
        ld a,e
        ld (opt_lr),a
        ld a,b
        ret

; side effects of a changed value
opt_apply:
        ld a,(opt_page)
        cp 2
        jr z,.snd
        or a
        ret nz
        ld a,(opt_sel)
        cp OPT_L_REFRESH
        ret nz
        ld a,$05                        ; refresh
        call rdreg
        and %11111011
        ld b,a
        ld a,(opt_hz)
        add a,a
        add a,a
        or b
        nextreg $05,a
        ld (nr05),a
        ret
.snd:   ld a,(opt_sel)                  ; SOUND: the music switches now; the volumes' tables (music.asm)
        or a
        jp nz,vol_set
        jp mus_opt                      ; (past soundtracks not on the card)

; B = number of items on this page, HL -> its table
opt_items:
        ld a,(opt_ingame)               ; (QUIT GAME, SAVE AND QUIT only in the game)
        add a,OPT_N_MAIN
        ld b,a
        ld a,(opt_page)
        or a
        ld hl,opt_main
        ret z
        ld b,5
        dec a
        ld hl,opt_cheats
        ret z
        ld hl,opt_sound
        ret

; IX -> the selected item (8 bytes: label, variable, count, action, values)
opt_item:
        call opt_items
        ld a,(opt_sel)
        add a,a
        add a,a
        add a,a
        ld e,a
        ld d,0
        add hl,de
        push hl
        pop ix
        ret

; A = item -> A = its line, B = the pitch: OPT_PITCH apart from OPT_FIRST; 17 apart with 8 items or more (in the
; game, with QUIT GAME and SAVE AND QUIT), from 105 for 8, from the title's line for 9 (no title), so the last line
; ends by line 240, inside what a 60 Hz display shows. DE, HL lost
opt_ypos:
        ld c,a
        call opt_items
        ld a,b
        cp 8
        ld d,OPT_PITCH
        ld a,OPT_FIRST
        jr c,.p
        ld d,17
        ld a,OPT_FIRST - 2
        jr z,.p
        ld a,OPT_TOP
.p:     ld b,d
        ld e,c
        mul d,e
        add a,e
        ret

; restore the text area from the clean copy, then draw the title and every item
opt_draw:
        ld a,OPT_TOP                    ; rows OPT_TOP .. 255 (the title and the lines), from buffer 1
        ld b,256 - OPT_TOP
        call opt_restore
        ld hl,txt_gold                  ; title
        ld (txt_map),hl
        ld a,(opt_page)
        or a
        ld hl,s_options
        jr z,.t
        dec a
        ld hl,s_cheats
        jr z,.t
        ld hl,s_sound
.t:     ld a,(rd_step)                  ; redefining: its own page
        or a
        jr z,.t1
        ld hl,s_keys
        jr .t2
.t1:    push hl                         ; (9 lines, the game's: no room for the title)
        call opt_items
        pop hl
        ld a,b
        cp 9
        jr nc,.t3
.t2:    ld a,OPT_TOP
        call draw_text
.t3:    ld a,(rd_step)
        or a
        jp nz,opt_draw_keys
        call opt_items
        xor a
.it:    push af
        push bc
        call opt_one
        pop bc
        pop af
        inc a
        djnz .it
        xor a                           ; Z: stay
        ret

; the selection moved: the old line grey, the new one gold. Z: stay
opt_moved:
        ld a,(opt_sel)
        ld b,a
        ld a,(opt_old)
        cp b
        jr z,.s
        push af
        ld a,19                         ; (the menu's move sound)
        ld c,1
        call sfx
        pop af
        call opt_line
        ld a,(opt_sel)
        call opt_line
.s:     xor a
        ret

; A = item: only its line again (a move or a new value: the rest of the screen stays as it is)
opt_line:
        push af
        call opt_ypos
        call opt_restore
        pop af
        ; fall through

; A = item: draw it on its line, gold if selected
opt_one:
        ld b,a
        push bc
        call opt_ypos
        ld (opt_y),a
        call opt_items
        pop bc
        ld a,b
        add a,a
        add a,a
        add a,a
        ld e,a
        ld d,0
        add hl,de                       ; HL -> the item's 8 bytes
        ld a,(opt_sel)                  ; colour: gold if selected
        cp b
        ld de,txt_grey
        jr nz,.c
        ld de,txt_gold
.c:     ld (txt_map),de
        ld e,(hl)                       ; build "LABEL VALUE" in txt_buf
        inc hl
        ld d,(hl)
        inc hl
        push hl
        ex de,hl
        ld de,txt_buf
        call str_copy
        pop hl
        ld c,(hl)                       ; variable
        inc hl
        ld b,(hl)
        inc hl
        ld a,b
        or c
        jr z,.nov
        ld a,' '
        ld (de),a
        inc de
        inc hl                          ; skip count, action
        inc hl
        ld a,(hl)                       ; values table
        inc hl
        ld h,(hl)
        ld l,a
        ld a,(bc)                       ; value number
        add a,a
        push de
        ld e,a
        ld d,0
        add hl,de
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        pop de
        call str_copy
.nov:   xor a
        ld (de),a
        ld hl,txt_buf
        ld a,(opt_y)
        jp draw_text

; A = first line, B = lines: those lines of every column from the clean copy (buffer 1) into buffer 0
opt_restore:
        ld (txt_y),a
        ld (opt_rl),a
        ld a,b
        ld (opt_rn),a
        ld c,0
.pg:    ld a,c
        add a,L2_BANK1 * 2
        nextreg $56,a
        ld a,c
        add a,L2_BANK0 * 2
        nextreg $57,a
        ld b,32
        ld h,$c0
        ld d,$e0
.col:   push bc
        push hl                         ; (the column's start kept: a copy to row 255 leaves HL and DE in the next
        push de                         ; column already)
        ld a,(opt_rl)
        ld l,a
        ld e,a
        ld a,(opt_rn)
        ld c,a
        ld b,0
        ldir
        pop de
        pop hl
        pop bc
        inc h
        inc d
        djnz .col
        inc c
        ld a,c
        cp 10
        jr nz,.pg
        ret

opt_rl:     db 0
opt_rn:     db 0
opt_old:    db 0

; the keys page: RIGHT .. FIRE with their keys, the one being set in gold with PRESS A KEY; after the fifth, all
; five and PRESS A KEY to go back
opt_draw_keys:
        ld a,OPT_FIRST
        ld (opt_y),a
        ld b,0
.k:     push bc
        ld a,(rd_step)
        dec a
        cp b
        ld de,txt_grey
        jr nz,.c
        ld de,txt_gold
.c:     ld (txt_map),de
        ld a,b
        ld hl,rd_names
        call rd_word
        ld de,txt_buf
        call str_copy
        ld a,' '
        ld (de),a
        inc de
        pop bc
        push bc
        ld a,(rd_step)
        dec a
        cp b
        ld hl,s_press
        jr z,.cp
        ld a,b                          ; the key's name: key_tab[rd_slot[b]] = row, bit
        push de
        ld e,a
        ld d,0
        ld hl,rd_slot
        add hl,de
        ld a,(hl)
        pop de
        add a,a
        ld l,a
        ld h,0
        push de
        ld de,key_tab
        add hl,de
        call key_name
        pop de
.cp:    call str_copy
        xor a
        ld (de),a
        ld hl,txt_buf
        ld a,(opt_y)
        call draw_text
        ld a,(opt_y)
        add a,OPT_PITCH
        ld (opt_y),a
        pop bc
        inc b
        ld a,b
        cp 5
        jr c,.k
        ld a,(rd_step)                  ; all set: say how to go back
        cp 6
        jr nz,.e
        ld hl,txt_gold
        ld (txt_map),hl
        ld hl,s_press
        ld a,(opt_y)
        call draw_text
.e:     xor a
        ret

; HL -> a key's (row, bit) -> HL = its name
key_name:
        ld a,(hl)                       ; row -> 0-7
        inc hl
        ld c,(hl)
        ld hl,rd_rows
        ld b,0
.r:     cp (hl)
        jr z,.rf
        inc hl
        inc b
        bit 3,b                         ; (all 8 rows: not a key)
        jr z,.r
        ld hl,s_nokey
        ret
.rf:    ld a,b                          ; index = row * 5 + bit number
        add a,a
        add a,a
        add a,b
        ld b,a
.bt:    srl c
        jr c,.bf
        inc b
        jr .bt
.bf:    ld a,b
        ld hl,key_names
        jp rd_word

; A = index, HL -> word table -> HL = the word
rd_word:
        add a,a
        ld e,a
        ld d,0
        add hl,de
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        ret

; copy the string at HL to DE (DE left on the terminator's place)
str_copy:
        ld a,(hl)
        or a
        ret z
        ld (de),a
        inc hl
        inc de
        jr str_copy

; HL = string, A = top line: draw it centred in godfont into buffer 0, colours through txt_map
draw_text:
        ld (txt_y),a
        push hl
        ld b,0                          ; x = (320 - 16 * length) / 2
.len:   ld a,(hl)
        or a
        jr z,.got
        inc b
        inc hl
        jr .len
.got:   pop hl
        ld a,20
        sub b
        ld e,a
        ld d,0
        ex de,hl
        add hl,hl
        add hl,hl
        add hl,hl                       ; (20 - n) * 8
        ex de,hl
        ld (txt_x),de
.ch:    ld a,(hl)
        or a
        ret z
        inc hl
        push hl
        call draw_char
        pop hl
        ld de,(txt_x)
        ex de,hl
        ld bc,16
        add hl,bc
        ex de,hl
        ld (txt_x),de
        jr .ch

; A = character at (txt_x, txt_y): A-Z, 0-9, '.', anything else a space
draw_char:
        cp 'A'
        jr c,.dig
        cp 'Z' + 1
        ret nc
        sub 'A'
        jr .cell
.dig:   cp '.'
        jr nz,.d
        ld a,26
        jr .cell
.d:     sub '0'
        ret c
        cp 10
        ret nc
        add a,28
.cell:  ld l,a                          ; cell n: page FONT_PAGE + n / 32, $C000 + (n % 32) * 256
        rrca
        rrca
        rrca
        rrca
        rrca
        and 7
        add a,FONT_PAGE
        nextreg $56,a
        ld a,l
        and 31
        or $c0
        ld h,a
        ld l,0
        ld de,(txt_x)
        ld b,16                         ; columns
.colm:  push bc
        push hl
        ld a,e                          ; page = buffer 0 + x / 32
        rlca
        rlca
        rlca
        and 7
        ld c,a
        ld a,d
        add a,a
        add a,a
        add a,a
        or c
        add a,L2_BANK0 * 2
        nextreg $57,a
        ld a,e
        and 31
        or $e0
        ld b,a
        ld a,(txt_y)
        ld c,a                          ; BC -> the column's first line
        ld a,16
.px:    ex af,af'
        ld a,(hl)
        or a
        jr z,.skip
        push hl
        ld hl,(txt_map)
        add a,l
        ld l,a
        ld a,(hl)
        pop hl
        ld (bc),a
.skip:  inc hl
        inc c
        ex af,af'
        dec a
        jr nz,.px
        pop hl
        ld bc,16
        add hl,bc
        inc de
        pop bc
        djnz .colm
        ret

; colour maps for the font's numbers (aligned so txt_map + n stays in one page)
        ALIGN 16
txt_gold:   db 0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15
txt_grey:   db 0, 1, 2, 3, 4, 5, 6, 7, 3, 4, 5, 6, 6, 13, 7, 15

; items: label, variable (0: action), value count, action (0 done/back, 1 cheats, 2 quit, 3 keys, 4 save and quit,
; 5 sound), values table
OPT_L_SOUND equ 0                       ; (the lines BACK returns to, and REFRESH's)
OPT_L_REFRESH equ 1
OPT_L_CHEATS equ 4
OPT_N_MAIN  equ 7                       ; (+ QUIT GAME, SAVE AND QUIT in the game)
opt_main:
        dw s_sound, 0
        db 0, 5
        dw 0
        dw s_refresh, opt_hz
        db 2, 0
        dw v_hz
        dw s_smooth, opt_smooth         ; (smooth movement: smooth.asm)
        db 2, 0
        dw v_offon
        dw s_flash, opt_noflash         ; (the frame's flashes in play: frame.asm; the value is 1 for OFF)
        db 2, 0
        dw v_onoff
        dw s_cheats, 0
        db 0, 1
        dw 0
        dw s_keys, 0
        db 0, 3
        dw 0
        dw s_done, 0
        db 0, 0
        dw 0
        dw s_quit, 0
        db 0, 2
        dw 0
        dw s_susquit, 0
        db 0, 4
        dw 0
opt_cheats:
        dw s_energy, cheat_energy
        db 2, 0
        dw v_infinite
        dw s_lives, cheat_lives
        db 2, 0
        dw v_infinite
        dw s_weapons, cheat_weapons
        db 2, 0
        dw v_weapons
        dw s_level, cur_level
        db 8, 0
        dw v_level
        dw s_back, 0
        db 0, 0
        dw 0
opt_sound:
        dw s_music, mus_set
        db MUS_SETS, 0
        dw v_music
        dw s_mvol, opt_mvol
        db 9, 0
        dw v_vol
        dw s_sfx, opt_sfx
        db 2, 0
        dw v_offon
        dw s_svol, opt_svol
        db 9, 0
        dw v_vol
        dw s_back, 0
        db 0, 0
        dw 0

v_vol:      dw s_off, k_1, k_2, k_3, k_4, k_5, k_6, k_7, s_max
v_music:    dw s_off, s_amiga, s_roland, s_snes, s_md
v_offon:    dw s_off, s_on
v_onoff:    dw s_on, s_off
v_hz:       dw s_50, s_60
v_infinite: dw s_normal, s_inf
v_weapons:  dw s_normal, s_all
v_level:    dw s_1a, s_1b, s_2a, s_2b, s_3a, s_3b, s_4a, s_4b
s_options:  db "OPTIONS", 0
s_cheats:   db "CHEATS", 0
s_music:    db "MUSIC", 0
s_sound:    db "SOUND", 0
s_mvol:     db "MUSIC VOLUME", 0
s_svol:     db "SFX VOLUME", 0
s_max:      db "MAX", 0
s_sfx:      db "SOUND FX", 0
s_refresh:  db "REFRESH", 0
s_smooth:   db "SMOOTH", 0
s_flash:    db "BORDER FLASH", 0
s_done:     db "DONE", 0
s_energy:   db "ENERGY", 0
s_lives:    db "LIVES", 0
s_weapons:  db "WEAPONS", 0
s_level:    db "START", 0
s_back:     db "BACK", 0
s_quit:     db "QUIT GAME", 0
s_susquit:  db "SAVE AND QUIT", 0
s_keys:     db "REDEFINE KEYS", 0
rd_names:   dw s_kl, s_kr, s_ku, s_kd, s_kf    ; the order asked: left, right, up, down, fire
rd_slot:    db 1, 0, 3, 2, 4                   ; their places in key_tab (right, left, down, up, fire)
s_kr:       db "RIGHT", 0
s_kl:       db "LEFT", 0
s_kd:       db "DOWN", 0
s_ku:       db "UP", 0
s_kf:       db "FIRE", 0
s_press:    db "PRESS A KEY", 0
s_nokey:    db ".", 0
key_names:  dw k_cs, k_z, k_x, k_c, k_v,  k_a, k_s, k_d, k_f, k_g,  k_q, k_w, k_e, k_r, k_t
            dw k_1, k_2, k_3, k_4, k_5,  k_0, k_9, k_8, k_7, k_6,  k_p, k_o, k_i, k_u, k_y
            dw k_en, k_l, k_k, k_j, k_h,  k_sp, k_ss, k_m, k_n, k_b
k_cs:       db "CAPS SHIFT", 0
k_ss:       db "SYMBOL SHIFT", 0
k_en:       db "ENTER", 0
k_sp:       db "SPACE", 0
k_z:        db "Z", 0
k_x:        db "X", 0
k_c:        db "C", 0
k_v:        db "V", 0
k_a:        db "A", 0
k_s:        db "S", 0
k_d:        db "D", 0
k_f:        db "F", 0
k_g:        db "G", 0
k_q:        db "Q", 0
k_w:        db "W", 0
k_e:        db "E", 0
k_r:        db "R", 0
k_t:        db "T", 0
k_1:        db "1", 0
k_2:        db "2", 0
k_3:        db "3", 0
k_4:        db "4", 0
k_5:        db "5", 0
k_0:        db "0", 0
k_9:        db "9", 0
k_8:        db "8", 0
k_7:        db "7", 0
k_6:        db "6", 0
k_p:        db "P", 0
k_o:        db "O", 0
k_i:        db "I", 0
k_u:        db "U", 0
k_y:        db "Y", 0
k_l:        db "L", 0
k_k:        db "K", 0
k_j:        db "J", 0
k_h:        db "H", 0
k_m:        db "M", 0
k_n:        db "N", 0
k_b:        db "B", 0
s_off:      db "OFF", 0
s_on:       db "ON", 0
s_amiga:    db "AMIGA", 0
s_roland:   db "ROLAND", 0
s_snes:     db "SNES", 0
s_md:       db "MEGA DRIVE", 0
s_50:       db "50 HZ", 0
s_60:       db "60 HZ", 0
s_normal:   db "NORMAL", 0
s_inf:      db "INFINITE", 0
s_all:      db "ALL", 0
s_1a:       db "WORLD 1A", 0
s_1b:       db "WORLD 1B", 0
s_2a:       db "WORLD 2A", 0
s_2b:       db "WORLD 2B", 0
s_3a:       db "WORLD 3A", 0
s_3b:       db "WORLD 3B", 0
s_4a:       db "WORLD 4A", 0
s_4b:       db "WORLD 4B", 0
options_path: db "options.gin", 0
opt_page:   db 0
opt_sel:    db 0
opt_y:      db 0
opt_lr:     db 0
txt_x:      dw 0
txt_y:      db 0
txt_map:    dw txt_gold
txt_buf:    ds 24
; (the settings themselves are in fixed memory, viewer.asm, as the game reads them)
opt_ingame: db 0
