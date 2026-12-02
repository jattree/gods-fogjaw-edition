; Screens around the game (page 62): tally, shop (shop.asm), passwords, high scores, game over.
; Drawing, keys and files: frlib.asm. Entry points, called through far.asm stubs x_<name> (engine.md has the
; conventions); each keeps the music going and needs interrupts on. The in-game overlays (tally, password, game over)
; draw into the game buffer on screen (picture line 0 at screen line 32, as the HUD) with the font loaded into the hidden
; buffer, so the caller must redraw the playfield afterwards (game_screen: after_pass does). None of them touches
; pages 63-70 (the sound effects) except hiscore_check's name entry (the font into 69-70; the front end follows).
;
;   tally_show: HL = the record's title (0-terminated, in fixed memory or in the logic page's records), centred at
;       line 18. Over the frozen playfield: COMPLETED, lives x 2000, energy x 80, 1 x gold/8 with their
;       icons, the bonus counted into the score in steps of 90/10/1 a frame (x_hud_pass after each), 50 frames' wait.
;       g_halfdmg cleared. Jingle 34 for a WORLD title, 33 otherwise.
;   password_show: action bit 10. On levels 2-4 the first time that level's password is reached on this SD card: 3
;       random letters, LEVEL n PASSWORD over the playfield, fire to continue, /gods/hiscore.dat saved.
;   password_entry: ENTER PASSWORD from the menu (page 80's menu_loop) -> A = level 2-4, or 0 if no password
;       matched. Leaves the screen black.
;   password_start: the game start after a password (g_password_start, viewer.asm start): 80,000 gold, difficulty 1
;       on level 4, the password shop, flag cleared, the playfield redrawn.
;   hiscore_check: game over: if the score makes the TOP TEN, the name entry (ENTER YOUR NAME HERO); the table is saved
;       to /gods/hiscore.dat either way. The screen may be left black (backscr) or untouched.
;   gameover_show: GAME OVER over the frozen playfield, 150 frames, then up to 350 more or fire. The caller then runs
;       hiscore_check and goes back to the front end (after_pass: jp boot).
;   topten_show: after a game over, the TOP TEN screen on its own (the menu follows).
;   topten_draw: the menu's TOP TEN keyframe has just been built in buffer 1 (intro.asm's key hook): the table's
;       names and scores and the known passwords drawn into it in smlfnt (the menu's screen has an empty table), the
;       score column first cleared from backscr.gsc. Uses page 67 (front end only).
;
; /gods/hiscore.dat has the ST disk's hiscores.bin layout (216 bytes): 10 x (16 name codes, 4-byte BCD score
; big-endian), then the passwords XOR "Magi", "cPoc", "kets", "Coke". Missing: an empty table, no passwords.

        INCLUDE "frlib.asm"
        INCLUDE "shop.asm"

; ---- tally ---------------------------------------------------------------------------------------------------

tally_show:
        ld de,t_tbuf                    ; the title, from fixed memory or the logic page (its records)
        ld b,23
        ld a,h
        sub $60
        cp $20
        jr nc,.cp
        nextreg $56,PG_LOGIC
        ld a,h
        add a,$c0 - $60
        ld h,a
.cp:    ld a,(hl)
        ld (de),a
        or a
        jr z,.cpd
        inc hl
        inc de
        djnz .cp
        xor a
        ld (de),a
.cpd:   ld a,(t_tbuf)                   ; jingle: 34 for WORLD ..., 33 for the level and game ends (priority 121)
        cp 'W'
        ld a,34
        jr z,.s
        dec a
.s:     ld c,121
        call sfx
        xor a
        ld (g_halfdmg),a
        ld hl,t_bonus
        ld b,4
.z:     ld (hl),a
        inc hl
        djnz .z
        call ov_dest
        call fl_freeze                  ; (the sprites stay in the picture, under the text)
        ld hl,t_tbuf
        ld a,18
        call fl_textc
        ld hl,s_completed
        ld de,88
        ld a,38
        call fl_text
        ld hl,s_bonus
        ld de,48
        ld a,136
        call fl_text
        call t_savebg                   ; the counter's background, to redraw it on
        call t_counter
        call fl_wait
        ; lives x 2000
        ld a,(g_lives)
        ld de,44
        ld b,64
        call t_num
        ld bc,119                       ; slot box, helmet
        ld hl,48
        ld a,59
        call fl_blit
        ld bc,212
        ld hl,52
        ld a,63
        call fl_blit
        ld hl,s_x2000
        ld de,154
        ld a,64
        call fl_text
        call fl_wait
        ld a,(g_lives)
        ld b,a
        ld hl,2000
        call t_row
        ; energy x 80
        ld a,(g_energy)
        bit 7,a
        jr z,.e
        xor a
.e:     ld (t_en),a
        ld de,44
        ld b,88
        call t_num
        call t_jar
        ld hl,s_x80
        ld de,154
        ld a,88
        call fl_text
        call fl_wait
        ld a,(t_en)
        ld b,a
        ld hl,80
        call t_row
        ; 1 x gold / 8
        ld hl,g_gold
        ld de,t_val
        ld bc,4
        ldir
        ld b,3
.sh:    ld hl,t_val + 3
        srl (hl)
        dec hl
        rr (hl)
        dec hl
        rr (hl)
        dec hl
        rr (hl)
        djnz .sh
        ld hl,t_val
        call fl_decimal
        ld a,6
        call fl_blank
        ld de,172
        ld a,112
        call fl_text
        ld hl,s_1x
        ld de,122
        ld a,112
        call fl_text
        ld bc,119
        ld hl,48
        ld a,108
        call fl_blit
        ld bc,175                       ; the bag
        ld hl,52
        ld a,112
        call fl_blit
        call fl_wait
        ld hl,(t_val)
        ld a,h
        or l
        ld hl,(t_val + 2)
        or h
        or l
        jr nz,.addm
        call t_wait30
        jr .count
.addm:  ld hl,t_val
        call t_add32
        call t_rowdone
.count:
        ; count the bonus into the score: steps of 90, then 10, then 1, a frame each
        ld hl,90
        ld (t_step),hl
        xor a
        ld (t_n3),a
.cnt:   ld hl,(t_bonus)
        ld a,h
        or l
        ld hl,(t_bonus + 2)
        or h
        or l
        jr z,.done
        ld hl,(t_bonus)                 ; bonus - step
        ld de,(t_step)
        or a
        sbc hl,de
        ld b,h
        ld c,l
        ld hl,(t_bonus + 2)
        ld de,0
        sbc hl,de
        jr nc,.take
        ld hl,(t_step)                  ; too big: a smaller step
        ld de,1
        ld a,l
        cp 90
        jr z,.ten
        ld (t_step),de
        jr .cnt
.ten:   ld e,10
        ld (t_step),de
        jr .cnt
.take:  ld (t_bonus + 2),hl
        ld (t_bonus),bc
        ld hl,(t_step)
        call score_add
        call t_counter
        call t_hud
        ld hl,t_n3                      ; sound every third step
        inc (hl)
        ld a,(hl)
        cp 3
        jr c,.w
        ld (hl),0
        ld a,8
        ld c,5
        call sfx
.w:     call fl_wait
        jr .cnt
.done:  ld b,50
        jp fl_waitn

; A = number, DE = x, B = y: a 6-digit field, leading zeros blank
t_num:
        ld l,a
        ld h,0
        ld (t_val),hl
        ld hl,0
        ld (t_val + 2),hl
        push bc
        push de
        ld hl,t_val
        call fl_decimal
        ld a,6
        call fl_blank
        pop de
        pop af
        jp fl_text

; B = count, HL = points each: the row's bonus (if any), counter, sound, then 30 frames
t_row:
        ld a,b
        or a
        jr z,t_wait30
.add:   push bc
        push hl
        ld (t_val),hl
        ld hl,0
        ld (t_val + 2),hl
        ld hl,t_val
        call t_add32
        pop hl
        pop bc
        djnz .add
t_rowdone:
        call t_counter
        ld a,37
        ld c,5
        call sfx
        call t_hud
        call fl_wait
t_wait30:
        ld b,30
        jp fl_waitn

; t_bonus += the 32-bit value at HL
t_add32:
        ld de,t_bonus
        ld b,4
        or a
.a:     ld a,(de)
        adc a,(hl)
        ld (de),a
        inc hl
        inc de
        djnz .a
        ret

t_hud:
        jp x_hud_pass

; the energy jar at (48, 84), as the HUD draws it: the empty jar's top rows, the full jar below
t_jar:
        xor a
        ld (b_skip),a
        ld (b_sx),a
        ld a,24                         ; the left 24 columns of the 32x24 frames
        ld (b_w),a
        ld bc,126
        ld hl,48
        ld a,84
        call fl_blitx
        ld a,(t_en)
        ld b,a
        ld a,24
        sub b
        srl a
        add a,6
        ld (b_skip),a
        ld bc,122
        ld hl,48
        ld a,84
        jp fl_blitx

; save the counter's background (columns 172-267, rows 136-151) in the scratch page
t_savebg:
        ld hl,172
        ld a,136
        call fl_pos
        ld a,(ov_hidden)
        add a,2
        nextreg $56,a
        ld de,$c000
        ld b,96
.c:     call fl_col
        push bc
        ld bc,16
        call t_ldi_wrap
        pop bc
        djnz .c
        ret

; copy BC bytes from HL (a screen column, rows wrapping) to DE
t_ldi_wrap:
        ld a,(hl)
        ld (de),a
        inc l
        inc de
        dec c
        jr nz,t_ldi_wrap
        ret

; the BONUS counter: background back, then 6 digits with zeros at (172, 136)
t_counter:
        ld hl,172
        ld a,136
        call fl_pos
        ld a,(ov_hidden)
        add a,2
        nextreg $56,a
        ld de,$c000
        ld b,96
.c:     call fl_col
        ld c,16
.r:     ld a,(de)
        ld (hl),a
        inc l
        inc de
        dec c
        jr nz,.r
        djnz .c
        ld hl,t_bonus
        call fl_decimal
        ld hl,fl_dec + 2
        ld de,172
        ld a,136
        jp fl_text

; the overlay destination: the game buffer on screen, picture pixel (0, 0) at screen (0, 32) (the extended view's 32 lines
; above, as the HUD lays itself out); the font into the hidden buffer
ov_dest:
        ld a,$12
        call rdreg
        cp L2_BANK0
        ld a,L2_BANK0 * 2
        ld b,L2_BANK1 * 2
        jr z,.b
        ld a,L2_BANK1 * 2
        ld b,L2_BANK0 * 2
.b:     ld (d_page),a
        ld a,b
        ld (ov_hidden),a
        call fl_font                    ; the font into the hidden buffer
        ld hl,(shownx)
        call mod320
        ld (d_x0),hl
        ld a,(showny)                   ; picture line 0 at screen line 32, where the HUD puts it too
        add a,32
        ld (d_y0),a
        ret

; ---- game over -----------------------------------------------------------------------------------------------

gameover_show:
        call go_quiet                   ; (the sound played out first)
        call ov_dest
        call fl_freeze
        nextreg $15,%00010010           ; (the sprites are in the picture now)
        ld hl,s_gameover
        ld a,70
        call fl_textc
        call go_quiet
        ld b,150
        call fl_waitn
        call fl_sync
        ld bc,350
.w:     push bc
        call fl_wait
        call fl_edges
        pop bc
        and 16
        jr nz,.go
        dec bc
        ld a,b
        or c
        jr nz,.w
.go:    ret

; wait while a sound effect plays (1000 frames at most)
go_quiet:
        ld bc,1000
.q:     ld hl,(sfx_left)
        ld a,h
        or l
        ret z
        push bc
        call fl_wait
        pop bc
        dec bc
        ld a,b
        or c
        jr nz,.q
        ret

; ---- high scores ---------------------------------------------------------------------------------------------

hiscore_check:
        call hs_load
        ld hl,g_score                   ; the score as 4 BCD bytes, big-endian
        call fl_decimal
        ld hl,fl_dec
        ld de,hs_new
        ld b,4
.pk:    ld a,(hl)
        inc hl
        sub '0'
        add a,a
        add a,a
        add a,a
        add a,a
        ld c,a
        ld a,(hl)
        inc hl
        sub '0'
        or c
        ld (de),a
        inc de
        djnz .pk
        ld ix,hs_img + 16               ; first entry it beats (strictly)
        ld b,0
.f:     push ix
        pop de
        ld hl,hs_new
        push bc
        ld b,4
.cmp:   ld a,(de)
        cp (hl)
        jr nz,.ne
        inc hl
        inc de
        djnz .cmp
        or a                            ; equal: not greater
.ne:    pop bc
        jr c,.ins                       ; entry < new
        ld de,20
        add ix,de
        inc b
        ld a,b
        cp 10
        jr c,.f
        jp hs_save
.ins:   ld a,b                          ; entry B: shift B..8 down a place
        ld (hs_i),a
        ld a,9
        sub b
        jr z,.set
        ld b,a                          ; (9 - i) * 20 bytes, from the end
        ld hl,0
        ld de,20
.mul:   add hl,de
        djnz .mul
        ld b,h
        ld c,l
        ld hl,hs_img + 179
        ld de,hs_img + 199
        lddr
.set:   ld a,(hs_i)                     ; HL -> entry i
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        ld d,h
        ld e,l
        add hl,hl
        add hl,hl
        add hl,de
        ld de,hs_img
        add hl,de
        push hl
        ld de,16
        add hl,de
        ex de,hl
        ld hl,hs_new
        ld bc,4
        ldir
        ld a,FONT_PAGE                  ; (in play these pages hold the sound effects: the front end reloads them)
        call fl_font
        ld hl,s_name
        ld de,0
        call ge_run
        pop de
        ld hl,ge_buf
        ld bc,16
        ldir
        call hs_save
        ld a,1
        jp fl_fade

; read /gods/hiscore.dat once (an empty table without it) and decode the passwords
hs_load:
        ld a,(hs_ok)
        or a
        ret nz
        inc a
        ld (hs_ok),a
        ld hl,hs_img
        ld b,216
.z:     ld (hl),0
        inc hl
        djnz .z
        ld ix,hs_path
        ld b,FA_READ
        call fl_open
        jr c,.dec
        ld ix,hs_img
        ld bc,216
        call fl_read
        call fl_close
.dec:   ld hl,hs_img + 200              ; level 2, 3, 4
        ld de,pw_slots
        ld ix,s_magi
        call hs_xor
        ld hl,hs_img + 208
        ld ix,s_kets
        call hs_xor
        ld hl,hs_img + 212
        ld ix,s_coke
        ; fall through

; copy the 4 bytes at HL to DE, XOR the key at IX unless all zero (DE moves on)
hs_xor:
        ld a,(hl)
        inc hl
        or (hl)
        inc hl
        or (hl)
        inc hl
        or (hl)
        dec hl
        dec hl
        dec hl
        ld c,a
        ld b,4
.x:     ld a,c
        or a
        ld a,(hl)
        jr z,.p
        xor (ix + 0)
.p:     ld (de),a
        inc hl
        inc de
        inc ix
        djnz .x
        ret

; encode the passwords and write /gods/hiscore.dat
hs_save:
        ld hl,pw_slots
        ld de,hs_img + 200
        ld ix,s_magi
        call hs_xor
        ld hl,pw_slots
        ld ix,s_cpoc
        call hs_xor
        ld ix,s_kets
        call hs_xor
        ld ix,s_coke
        call hs_xor
        ld ix,hs_path
        ld b,FA_WRITE | FA_CREATE_AL
        call fl_open
        ret c
        ld ix,hs_img
        ld bc,216
        ld a,(fl_h)
        rst $08
        db F_WRITE
        jp fl_close

; ---- passwords -----------------------------------------------------------------------------------------------

; action bit 10: the level's password, the first time
password_show:
        ld a,(g_level)
        cp 2
        ret c
        cp 5
        ret nc
        call hs_load
        call pw_slot                    ; HL -> this level's slot
        ld a,(hl)
        or a
        ret nz                          ; already made on this card: nothing shown
        push hl
        call pw_gen
        pop de
        ld hl,pw_new
        ld bc,4
        ldir
        call ov_dest
        call fl_freeze                  ; (the sprites are in the picture)
        ld a,(g_level)
        add a,'0'
        ld (s_levpass + 6),a
        ld hl,s_levpass
        ld a,20
        call fl_textc
        ld hl,pw_new                    ; the letters
        ld de,pw_txt
        ld b,3
.l:     ld a,(hl)
        add a,'A' - 1
        ld (de),a
        inc hl
        inc de
        djnz .l
        ld hl,pw_txt
        ld a,52
        call fl_textc
        ld hl,s_fire
        ld a,150
        call fl_textc
        call fl_sync
.w:     call fl_wait
        call fl_edges
        and 16
        jr z,.w
        jp hs_save

; HL -> the password slot of g_level (2-4)
pw_slot:
        ld a,(g_level)
        sub 2
        add a,a
        add a,a
        ld l,a
        ld h,0
        ld de,pw_slots
        add hl,de
        ret

; pw_new = 3 random letters (1-26) and 0, different from every slot
pw_gen:
        ld b,100
.try:   push bc
        ld ix,pw_new
        ld b,3
.l:     push bc
        call rand16
        ld d,h
        ld e,26
        mul d,e
        inc d
        ld (ix + 0),d
        inc ix
        pop bc
        djnz .l
        ld (ix + 0),0
        ld hl,pw_slots
        ld c,3
.s:     ld de,pw_new
        ld b,4
        push hl
.c:     ld a,(de)
        cp (hl)
        jr nz,.ne
        inc hl
        inc de
        djnz .c
        pop hl
        pop bc                          ; the same as a slot: again
        djnz .try
        ld a,(g_level)                  ; (100 tries: a fixed one)
        add a,3
        ld hl,pw_new
        ld (hl),1
        inc hl
        ld (hl),2
        inc hl
        ld (hl),a
        ret
.ne:    pop hl
        inc hl
        inc hl
        inc hl
        inc hl
        dec c
        jr nz,.s
        pop bc
        ret

; ENTER PASSWORD -> A = level 2-4, or 0
password_entry:
        call hs_load
        ld hl,s_enterpw
        ld de,32
        call ge_run
        ld a,1
        call fl_fade
        ld a,(ge_len)                   ; the buffer must be exactly a slot's 3 letters
        cp 3
        jr nz,.no
        ld hl,pw_slots
        ld c,2
.s:     ld a,(hl)
        or a
        jr z,.nx
        push hl
        ld de,ge_buf
        ld b,3
.c:     ld a,(de)
        cp (hl)
        jr nz,.ne
        inc hl
        inc de
        djnz .c
        pop hl
        ld a,c
        ret
.ne:    pop hl
.nx:    inc hl
        inc hl
        inc hl
        inc hl
        inc c
        ld a,c
        cp 5
        jr c,.s
.no:    xor a
        ret

; the start of a game begun with a password: gold 80000, the shop first
password_start:
        ld hl,80000 & $ffff
        ld (g_gold),hl
        ld hl,80000 >> 16
        ld (g_gold + 2),hl
        ld a,(cur_level)                ; level 4 (cur_level 6): difficulty 1
        cp 6
        jr c,.d
        ld a,1
        ld (g_difficulty),a
.d:     call shop_run
        xor a
        ld (g_password_start),a
        jp redraw_play

; ---- the letter grid: password and name entry ----------------------------------------------------------------

; HL = prompt, DE = its x: the grid over backscr until END; ge_buf = the codes (1-38, 0-terminated), ge_len
ge_run:
        push de
        push hl
        call need_fix                   ; the cursor sparkle is a sprite frame
        ld ix,p_backscr
        call fl_screen
        pop hl
        pop de
        ld a,8
        call fl_text
        xor a                           ; the 40 cells
.g:     push af
        call ge_cellxy
        call fl_pos
        pop af
        push af
        call fl_cell
        pop af
        inc a
        cp 40
        jr c,.g
        xor a
        ld (ge_len),a
        ld (ge_cur),a
        ld (ge_ph),a
        ld hl,ge_buf
        ld b,17
.z:     ld (hl),a
        inc hl
        djnz .z
        call ge_typed
        call ge_curs
        xor a
        call fl_fade
        call fl_tsync                   ; (keys and fire still held from before wait for a release)
        call fl_joy
        ld (ge_jprev),a
        ld a,4
        ld (ge_rep),a
.loop:  call fl_wait
        ld hl,ge_tick                   ; the sparkle turns every 4 frames
        inc (hl)
        ld a,(hl)
        and 3
        jr nz,.in
        ld a,(ge_ph)
        inc a
        and 3
        ld (ge_ph),a
        call ge_curs
.in:    call fl_typed                   ; a key typed: the cursor jumps to its cell, then as fire there
        or a
        jr z,.joy
        cp 13
        ret z                           ; ENTER: done
        ld hl,ge_chars
        ld bc,39
        cpir
        jr nz,.loop
        ld a,38
        sub c
        call ge_goto
        jr .act
.joy:   call fl_joy                     ; the joystick: fire (once a press), else the directions, every 4 frames
        ld c,a                          ; while held (one move every 4.5 frames or so)
        ld hl,ge_jprev
        ld b,(hl)
        ld (hl),c
        bit 4,c
        jr z,.dir
        bit 4,b
        jr nz,.loop
        jr .act
.dir:   ld a,c
        and $0f
        jr z,.loop
        ld a,b                          ; a new direction moves at once
        cpl
        and c
        and $0f
        jr nz,.go
        ld hl,ge_rep
        dec (hl)
        jr nz,.loop
.go:    ld a,4
        ld (ge_rep),a
        ld a,(ge_cur)
        bit 3,c                         ; right
        jr z,.l
        cp 39
        jr nc,.l
        inc a
.l:     bit 2,c
        jr z,.u
        or a
        jr z,.u
        dec a
.u:     bit 0,c
        jr z,.d
        cp 8
        jr c,.d
        sub 8
.d:     bit 1,c
        jr z,.mv
        cp 32
        jr nc,.mv
        add a,8
.mv:    call ge_goto
        jp .loop
.act:
        ld a,(ge_cur)
        cp 39
        ret z                           ; END
        cp 38
        jr z,.del
        ld e,a
        ld a,(ge_len)
        cp 16
        jp nc,.loop
        ld l,a
        ld h,0
        ld bc,ge_buf
        add hl,bc
        inc e
        ld (hl),e
        inc a
        ld (ge_len),a
        call ge_typed
        jp .loop
.del:   ld a,(ge_len)
        or a
        jp z,.loop
        dec a
        ld (ge_len),a
        ld l,a
        ld h,0
        ld bc,ge_buf
        add hl,bc
        ld (hl),0
        call ge_typed
        jp .loop

; A = cell: the cursor there (the old cell plain again)
ge_goto:
        ld hl,ge_cur
        cp (hl)
        ret z
        push af
        push hl
        ld a,19                         ; sound (19,1) per move
        ld c,1
        call sfx
        pop hl
        ld a,(hl)
        call ge_plain
        pop af
        ld (ge_cur),a
        jp ge_curs

; the keys of cells 0-38 (38 = the delete arrow: DELETE)
ge_chars:   db "abcdefghijklmnopqrstuvwxyz. 0123456789", 8

; A = cell -> HL = x, A = y
ge_cellxy:
        ld c,a
        and 7
        add a,a
        add a,a                         ; x = (4 c + 5) * 8 = 40 + 32 c
        add a,5
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        ld a,c
        rrca
        rrca
        rrca
        and 7
        ld b,a                          ; y = 40 + 24 r
        add a,a
        add a,b
        add a,a
        add a,a
        add a,a
        add a,40
        ret

; A = cell: its box back from the clean copy and the glyph redrawn
ge_plain:
        push af
        call ge_cellxy
        ld bc,$1010
        push af
        push hl
        call fl_restore
        pop hl
        pop af
        call fl_pos
        pop af
        jp fl_cell

; the cursor cell: plain, then the sparkle (sprite 87-90) over it
ge_curs:
        ld a,(ge_cur)
        call ge_plain
        ld a,(ge_cur)
        call ge_cellxy
        push af
        ld a,(ge_ph)
        add a,87
        ld c,a
        ld b,0
        pop af
        jp fl_blit

; the typed line at y 176: 16 places from x 32, an empty one a small dot
ge_typed:
        ld hl,32
        ld a,176
        ld bc,$0010
        call fl_restore                 ; (B = 0: 256 columns)
        ld hl,ge_buf
        ld de,32
        ld b,16
.c:     push bc
        push hl
        push de
        ld a,(hl)
        dec a
        jp p,.k
        ld a,27
.k:     push af
        ex de,hl
        ld a,176
        call fl_pos
        pop af
        call fl_cell
        pop de
        ld hl,16
        add hl,de
        ex de,hl
        pop hl
        inc hl
        pop bc
        djnz .c
        ret

; the fixed sprite bank (pages 46-61) if it is not loaded yet (the menu runs before the game loads it)
need_fix:
        nextreg $56,SPR_FIX_PAGE
        ld hl,($c000)
        ld de,'G' | 'S' << 8
        or a
        sbc hl,de
        ret z
        ld ix,p_sprfix
        ld b,FA_READ
        call fl_open
        ret c
        ld a,SPR_FIX_PAGE
        ld b,16
        jp fl_pages

; ---- TOP TEN, into the menu's screen in buffer 1 --------------------------------------------------------------

topten_draw:
        call hs_load
        ld a,1
        call fl_full
        ld ix,p_backscr                 ; the score column (x 216-311, lines 40-179) from the clean backdrop
        ld b,FA_READ
        call fl_open
        ret c
        ld a,(fl_h)
        ld de,FL_HEAD + 216 * 256
        ld bc,0
        ld ix,0
        ld l,0
        rst $08
        db F_SEEK
        ld hl,216
        ld (tt_x),hl
        ld b,3
.ch:    push bc
        nextreg $56,FL_SCRATCH
        ld ix,$c000
        ld bc,$2000
        call fl_read
        ld hl,(tt_x)
        ld a,40
        call fl_pos
        ld de,$c000 + FL_TOP + 40
        ld b,32
.col:   call fl_col
        push bc
        push de
        ex de,hl
        ld bc,140
        ldir
        pop de
        pop bc
        inc d
        djnz .col
        ld hl,(tt_x)
        ld de,32
        add hl,de
        ld (tt_x),hl
        pop bc
        djnz .ch
        call fl_close
tt_table:
        ld ix,p_smlfnt                  ; the small font into the scratch page
        ld b,FA_READ
        call fl_open
        ret c
        ld a,FL_SCRATCH
        ld b,1
        call fl_pages
        ld ix,hs_img
        ld a,40
        ld (tt_y),a
        ld b,10
.row:   push bc
        ld hl,tt_line                   ; the name: codes -> text (0 ends it)
        ld b,16
        push ix
.nm:    ld a,(ix + 0)
        or a
        jr z,.ne
        call tt_char
        ld (hl),a
        inc hl
        inc ix
        djnz .nm
.ne:    ld (hl),0
        pop ix
        ld hl,tt_line
        ld de,20
        ld a,(tt_y)
        call tt_text
        ld hl,tt_line                   ; the score: 8 BCD digits
        ld b,4
        push ix
.sc:    ld a,(ix + 16)
        rrca
        rrca
        rrca
        rrca
        and 15
        add a,'0'
        ld (hl),a
        inc hl
        ld a,(ix + 16)
        and 15
        add a,'0'
        ld (hl),a
        inc hl
        inc ix
        djnz .sc
        ld (hl),0
        pop ix
        ld hl,tt_line
        ld de,220
        ld a,(tt_y)
        call tt_text
        ld de,20
        add ix,de
        ld a,(tt_y)
        add a,13
        ld (tt_y),a
        pop bc
        djnz .row
        ld a,8                          ; (8 px a character)
        ld (tt_step),a
        ld ix,pw_slots                  ; PASS n :XYZ at x 10, 110, 210
        ld c,'2'
        ld de,10
.pw:    ld a,(ix + 0)
        or a
        jr z,.pn
        ld a,c
        ld (s_pass + 5),a
        ld a,(ix + 0)
        add a,'A' - 1
        ld (s_pass + 8),a
        ld a,(ix + 1)
        add a,'A' - 1
        ld (s_pass + 9),a
        ld a,(ix + 2)
        add a,'A' - 1
        ld (s_pass + 10),a
        push bc
        push de
        ld hl,s_pass
        ld a,182
        call tt_text
        pop de
        pop bc
.pn:    ld hl,100
        add hl,de
        ex de,hl
        inc ix
        inc ix
        inc ix
        inc ix
        inc c
        ld a,c
        cp '5'
        jr c,.pw
        ld a,10
        ld (tt_step),a
        ret

; after a game over: the TOP TEN screen of its own (backscr, TOP TEN GODS, the table), until 750
; frames pass or a key or fire is pressed; the menu follows (intro.asm front_end, g_topten)
topten_show:
        call hs_load
        ld ix,p_backscr
        call fl_screen
        ld a,FONT_PAGE
        call fl_font
        ld hl,s_topten
        ld de,64
        ld a,8
        call fl_text
        call tt_table
        xor a
        call fl_fade
        call fl_sync
        call fl_tsync
        ld bc,750
.w:     push bc
        call fl_wait
        call fl_typed
        ld b,a
        call fl_edges
        and 16
        or b
        pop bc
        jr nz,.go
        dec bc
        ld a,b
        or c
        jr nz,.w
.go:    ld a,1
        jp fl_fade

; A = name code (5.2) -> ASCII
tt_char:
        cp 27
        jr nc,.o
        add a,'A' - 1
        ret
.o:     ld c,'.'
        jr z,.c
        cp 28
        ld c,' '
        jr z,.c
        add a,'0' - 29
        ret
.c:     ld a,c
        ret

; HL = text, DE = x, A = y: smlfnt (smlfnt.gfn in the scratch page: ASCII 32-95, 10 x 10, column-major), 10 px a char
tt_text:
        ld (t_y),a
.ch:    ld a,(hl)
        or a
        ret z
        inc hl
        push hl
        push de
        sub 32
        jr c,.sp
        cp 64
        jr nc,.sp
        ld l,a                          ; glyph at $C000 + 100 * n
        ld h,0
        add hl,hl
        add hl,hl
        push hl
        add hl,hl
        add hl,hl
        add hl,hl
        push hl
        add hl,hl
        pop bc
        add hl,bc
        pop bc
        add hl,bc                       ; 4n + 32n + 64n
        ld bc,$c000
        add hl,bc
        push hl
        ex de,hl
        ld a,(t_y)
        call fl_pos
        pop de
        nextreg $56,FL_SCRATCH
        ld b,10
.col:   call fl_col
        ld c,10
.px:    ld a,(de)
        or a
        jr z,.s
        ld (hl),a
.s:     inc de
        inc l
        dec c
        jr nz,.px
        djnz .col
.sp:    pop de
        ld a,(tt_step)
        ld l,a
        ld h,0
        add hl,de
        ex de,hl
        pop hl
        jr .ch

; ---- texts and state ---------------------------------------------------------------------------------------------
s_completed: db "COMPLETED", 0
s_bonus:    db "BONUS", 0
s_x2000:    db "X  2000", 0
s_x80:      db "X    80", 0
s_1x:       db "1 X", 0
s_gameover: db "GAME  OVER", 0
s_levpass:  db "LEVEL n PASSWORD", 0
s_fire:     db "FIRE TO CONTINUE", 0
s_enterpw:  db "ENTER A PASSWORD", 0
s_name:     db "ENTER YOUR NAME HERO", 0
s_topten:   db "TOP TEN GODS", 0
s_pass:     db "PASS n :XYZ", 0
s_magi:     db "Magi"
s_cpoc:     db "cPoc"
s_kets:     db "kets"
s_coke:     db "Coke"
hs_path:    db "hiscore.dat", 0
p_backscr:  db "data/backscr.gsc", 0
p_smlfnt:   db "data/smlfnt.gfn", 0
p_sprfix:   db "data/sprfix.gsp", 0
t_tbuf:     ds 24
ov_hidden:  db 0
t_bonus:    ds 4
t_val:      ds 4
t_step:     dw 0
t_n3:       db 0
t_en:       db 0
tt_x:       dw 0
tt_y:       db 0
tt_step:    db 10
tt_line:    ds 20
pw_txt:     ds 4
pw_new:     ds 4
pw_slots:   ds 12                       ; levels 2, 3, 4: 3 letter codes (1-26) and 0; 0 = none yet
hs_ok:      db 0
hs_i:       db 0
hs_new:     ds 4
hs_img:     ds 216
ge_buf:     ds 17
ge_len:     db 0
ge_cur:     db 0
ge_ph:      db 0
ge_tick:    db 0
ge_jprev:   db 0
ge_rep:     db 0
