; The front end: the soundtrack picker (drawn from the menu's own art, scripts/picker_make.py), then the intro
; and menu, drawn frame by frame from ST disk 1's data (scripts/frontend.py, intro_pack.py), all played from
; /gods/*.gin while the chosen soundtrack's title and menu tracks stream. Picker: up/down (Q/A, 7/6, joystick) move
; the arrows and play that soundtrack's title, fire chooses (saved in /gods/gods.cfg, preselected next time; the
; first at first). It lists the soundtracks on the card (music.asm's mus_probe; none: no picker, no music). A new
; press of SPACE, ENTER or fire skips the intro. Menu: up/down, fire on BEGIN QUEST starts the game, ENTER PASSWORD
; runs the password screen (front2.asm; a good one starts the game on that level with g_password_start set), OPTIONS
; the options. The TOP TEN screen of the menu's attract loop gets the real table drawn into it when its keyframe is
; built (in_keyhook -> x_topten_draw). The picker and menu fade out as the original's screens do when left.
;
; Two Layer 2 buffers take turns: keyframe k is built in the hidden one while k-1 shows (a copy of the shown buffer
; and/or column spans read from the SD card, one 8 KB chunk or one page copy a frame), then shown on its first frame.
; Pixels are colour numbers 0-15; NR $70's palette offset makes buffer 0 use palette entries 0-15 and buffer 1
; entries 16-31, so the flip changes picture and colours at once. The palette stream (read whole into pages
; IN_PAL_PAGE+) gives each 50 Hz frame's colour changes; at 60 Hz five of those frames play per six. A file may loop
; (the menu: from the second pass of its loop, whose keys need no data) and carry the menu's arrow spans.

IN_PAL_PAGE equ 64                      ; palette stream, up to 24 KB (pages 64-66)
IN_STAGE    equ 67                      ; a chunk read from the SD card (MMU6)
IN_ARROWS   equ 68                      ; the menu's arrow spans (MMU6)
IN_MAXKEYS  equ 128                     ; (the ident has 107)

MENU_OPT_Y  equ 174                     ; BEGIN QUEST's line + 64

front_end:
        call load_font
        call load_fesfx                 ; the menus' two sound effects
        call cfg_load                   ; the settings; the picker, on the saved soundtrack
        call apply_hz
        ld a,(ident_done)               ; the Fogjaw ident, once after power-on (fire skips it)
        or a
        jr nz,.noid
        inc a
        ld (ident_done),a
        ld hl,ident_snd
        ld (in_music),hl
        ld hl,role_title
        ld ix,ident_path
        ld de,in_skipkey
        call gin_play
        ld hl,0                         ; (not on the card: the picker mustn't take its sound)
        ld (in_music),hl
        ld a,$ff                        ; (the press that skipped it doesn't count in the picker)
        ld (menu_prev),a
.noid:
        ld hl,sus_tomenu                ; after SAVE AND QUIT: the menu (suspend.asm)
        ld a,(hl)
        ld (hl),0
        or a
        jr nz,menu_loop
        ld a,(g_topten)                 ; after a game over: the TOP TEN, then the menu
        or a
        jr z,.pick
        xor a
        ld (g_topten),a
        call x_topten_show
        jr menu_loop
.pick:
        call mus_first                  ; the saved soundtrack's row (or the first installed one's)
        jr c,.nopick                    ; (none on the card: no picker, no music)
        ld (menu_go),a
        xor a
        ld (menu_sel),a
        ld a,$0f                        ; any option chooses
        ld (menu_fire),a
        ld a,1
        ld (menu_preview),a
        ld hl,role_title
        ld ix,picker_path
        call menu_play
        ld a,(menu_sel)
        call mus_of_row
        ld (mus_set),a
        call cfg_save_all
.nopick:
        ld a,$ff                        ; the press that chose does not skip the intro
        ld (menu_prev),a
        ld hl,role_title
        ld ix,intro_path
        ld de,in_skipkey
        call gin_play
menu_loop:
        call sus_check                  ; a suspended game (suspend.asm): CONTINUE QUEST on the third line
        xor a                           ; the menu: BEGIN QUEST / ENTER PASSWORD / [CONTINUE QUEST] / OPTIONS
        ld (menu_sel),a
        ld (menu_go),a
        ld (menu_preview),a
        ld a,(sus_ok)
        add a,a
        add a,a
        add a,a
        or %111                         ; every line chooses
        ld (menu_fire),a
        ld hl,menu_hook
        ld (in_hook),hl
        ld hl,menu_keyhook
        ld (in_keyhook),hl
        ld ix,menu_path
        ld hl,0                         ; (left alone: the attract demo, attract.asm)
        ld (att_cnt),hl
        ld a,1
        ld (att_menu),a
        ld hl,role_menu
        call menu_play
        xor a
        ld (att_menu),a
        ld (sus_cfail),a                ; (CONTINUE FAILED: said until the menu is left)
        ld hl,0
        ld (in_keyhook),hl
        ld a,(menu_sel)
        inc a
        jr nz,.sel
        call att_start                  ; the demo (NC: boot plays it), or no script: the menu again
        ret nc
        jr menu_loop
.sel:   dec a
        jr nz,.pw
        ld (g_password_start),a         ; BEGIN QUEST: the start level as set (cur_level)
        ret
.pw:    cp 1
        jr nz,.opt
        call x_password_entry           ; ENTER PASSWORD: A = level 2-4, or 0
        or a
        jr z,menu_loop
        dec a
        add a,a
        ld (cur_level),a                ; that level's map a
        ld a,1
        ld (g_password_start),a
        ret
.opt:   ld b,a
        ld a,(sus_ok)
        or a
        jr z,.opts
        dec b                           ; (3: OPTIONS)
        dec b
        jr nz,.opts
        call sus_continue               ; CONTINUE QUEST: the file checked (NC: sus_go set, boot resumes it)
        ret nc
        jp menu_loop
.opts:  call options_run
        jp menu_loop

; a menu keyframe is built: key 1 is the TOP TEN screen (in buffer 1)
menu_keyhook:
        cp 1
        ret nz
        jp x_topten_draw

; the menu's third line and the edition, drawn on the menu at run time
menu_hook:
        ld a,(sus_ok)
        or a
        jp nz,sus_menu_hook
        ld hl,txt_gold
        ld (txt_map),hl
        ld hl,s_options
        ld a,MENU_OPT_Y
        call draw_text
        ld hl,txt_grey
        ld (txt_map),hl
        ld hl,s_edition
        ld a,MENU_OPT_Y + 32
        jp draw_text

s_edition:  db "FOGJAW EDITION ", VER_NUM, 0            ; (version.asm; 20 characters at most: draw_text)
        ASSERT $ - s_edition <= 21      ; (a longer line would be drawn outside the screen's memory)

menu_play:
        ld a,$ff
        ld (menu_prev),a
        ld de,menu_input
        call gin_play
        jp in_fadeout

; the same, leaving the music as it is
gin_play_keep:
        ld a,1
        ld (in_keepmus),a
        ; fall through

; IX = file, DE = input routine run each frame (NZ: stop), HL = the music role started on frame 0. in_hook, if set,
; runs once when the first screen is built (then cleared).
gin_play:
        ld (in_role),hl
        ld (in_cb),de
        ld a,'*'
        ld b,FA_READ
        rst $08
        db F_OPEN
        ret c                           ; not on the card: straight on
        ld (in_handle),a
        ld ix,in_hdr                    ; header (intro_pack.py)
        ld bc,26
        call in_read
        jp c,in_close
        ld a,(in_hdr)
        cp 'G'
        jp nz,in_close
        ld a,(in_hdr + 4)
        cp IN_MAXKEYS + 1
        jp nc,in_close
        ld hl,(in_hdr + 8)              ; the palette stream into pages IN_PAL_PAGE+ (HL = bytes left)
        ld a,IN_PAL_PAGE
        ld (in_page),a
.pal:   ld a,h
        or l
        jr z,.paldone
        ld bc,$2000
        or a
        sbc hl,bc                       ; a whole page left?
        jr nc,.rd
        add hl,bc                       ; no: read the rest
        ld b,h
        ld c,l
        ld hl,0
.rd:    push hl
        ld a,(in_page)
        nextreg $56,a
        inc a
        ld (in_page),a
        ld ix,$c000
        call in_read
        pop hl
        jp c,in_close
        jr .pal
.paldone:
        ld a,(in_hdr + 4)               ; the key table: 4 bytes a key
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        ld b,h
        ld c,l
        ld ix,in_keys
        call in_read
        jp c,in_close
        ld bc,(in_hdr + 24)             ; the arrows, if any
        ld a,b
        or c
        jr z,.screen
        nextreg $56,IN_ARROWS
        ld ix,$c000
        call in_read
        jp c,in_close

.screen:
        ld a,$68                        ; Layer 2 320x256 only, unscrolled, black
        call rdreg
        or $80                          ; ULA off
        nextreg $68,a
        nextreg $15,0                   ; no sprites
        nextreg $6b,0                   ; no tilemap (the game's HUD)
        nextreg $14,$e2                 ; (no front-end picture has $E2 or $E3)
        nextreg $4a,0                   ; black round the picture
        nextreg $70,%00010000
        nextreg $16,0
        nextreg $71,0
        nextreg $17,0
        nextreg $1c,1
        nextreg $18,0
        nextreg $18,159
        nextreg $18,0
        nextreg $18,255
        nextreg $43,%00010000           ; first Layer 2 palette, entries 0-31 black
        nextreg $40,0
        ld b,64
.blk:   nextreg $44,0
        djnz .blk
        ld a,L2_BANK0 * 2               ; both buffers colour 0
        call in_clear
        ld a,L2_BANK1 * 2
        call in_clear
        nextreg $12,L2_BANK0
        ld bc,$123b
        ld a,2
        out (c),a
        ld a,$05
        call rdreg
        ld (nr05),a

        xor a                           ; build key 0 before the first frame
        ld (in_acc),a
        call in_prepare_a
.k0:    call in_work
        ld a,(in_state)
        or a
        jr nz,.k0
        ld a,$ff
        ld (in_cur),a                   ; nothing shown yet: frame 0 shows key 0
        ld hl,0
        ld (in_frame),hl
        ld hl,$c000
        ld (in_pptr),hl
        ld a,IN_PAL_PAGE
        ld (in_ppage),a
        ld hl,(in_hook)                 ; text on the screen, if wanted
        ld a,h
        or l
        call nz,.cb
        ld hl,0
        ld (in_hook),hl
        ld a,(in_keepmus)
        or a
        jr nz,.frame
        ld hl,(in_music)                ; a sound file of its own (the ident's), from frame 0
        ld a,h
        or l
        jr z,.role
        ld de,0
        ld (in_music),de
        call sd_play
        jr .frame
.role:  ld hl,(in_role)                 ; the music from the top, on frame 0
        ld (mus_role),hl
        ld a,(mus_set)
        call music_set

.frame: ei                              ; (interrupts on: an esxDOS call can leave them off)
        halt
        ld a,(frame_flag)
        or a
        jr z,.frame
        xor a
        ld (frame_flag),a
        ld hl,(in_cb)
        call .cb
        jr nz,in_close
        ld a,(nr05)                     ; 50 Hz: one picture frame a frame; 60 Hz: five per six
        and 4
        ld a,6
        jr z,.hz
        dec a
.hz:    ld hl,in_acc
        add a,(hl)
        ld (hl),a
.st:    ld a,(in_acc)
        cp 6
        jr c,.wk
        sub 6
        ld (in_acc),a
        call in_step
        jr c,in_close
        jr .st
.wk:    call in_work
        call music_frame
        jr .frame
.cb:    jp (hl)

in_close:
        xor a
        ld (in_keepmus),a
        ld a,(in_handle)
        rst $08
        db F_CLOSE
        ret

; one picture frame: show the next key if it starts now, then this frame's colour changes. Carry: the file is over.
in_step:
        ld a,(in_cur)                   ; does key in_cur + 1 start on this frame?
        inc a
        ld hl,in_hdr + 4
        cp (hl)
        jr nc,.pal                      ; no more keys
        call in_key_entry               ; HL -> its table entry
        ld e,(hl)
        inc hl
        ld d,(hl)
        ld hl,(in_frame)
        or a
        sbc hl,de
        jr nz,.pal
.ready: ld a,(in_state)                 ; it must be built: finish it now if not
        or a
        jr z,.go
        call in_work
        jr .ready
.go:    ld hl,in_cur
        inc (hl)
        call .pal                       ; its colours (into its half of the palette), then show it
        push af
        ld a,(in_cur)
        and 1
        ld a,L2_BANK0
        jr z,.b0
        ld a,L2_BANK1
.b0:    nextreg $12,a
        ld a,(in_cur)
        and 1
        or %00010000
        nextreg $70,a
        ld a,(in_cur)                   ; and start building the one after
        inc a
        ld hl,in_hdr + 4
        cp (hl)
        call c,in_prepare_a
        pop af
        ret
.pal:   ld a,(in_ppage)                 ; n, then n x (entry, two bytes)
        nextreg $56,a
        ld hl,(in_pptr)
        call in_pget
        ld b,a
        or a
        jr z,.pe
.pn:    call in_pget
        ld c,a
        ld a,(in_cur)
        and 1
        rrca
        rrca
        rrca
        rrca                            ; 16 x buffer
        or c
        nextreg $40,a
        push hl                         ; DE -> its copy in in_palram (for the fade out)
        ld l,a
        ld h,0
        add hl,hl
        ld de,in_palram
        add hl,de
        ex de,hl
        pop hl
        call in_pget
        nextreg $44,a
        ld (de),a
        inc de
        call in_pget
        nextreg $44,a
        ld (de),a
        djnz .pn
.pe:    ld (in_pptr),hl
        ld hl,(in_frame)
        inc hl
        ld (in_frame),hl
        ld de,(in_hdr + 6)
        or a
        sbc hl,de
        ccf
        ret nz                          ; frames left: NC
        ld hl,(in_hdr + 12)             ; the last frame: loop, or carry (over)
        inc hl
        ld a,h
        or l
        scf
        ret z
        dec hl
        ld (in_frame),hl
        ld hl,(in_hdr + 16)             ; palette stream position: page + offset (under 24 KB)
        ld a,h
        rlca
        rlca
        rlca
        and 7
        add a,IN_PAL_PAGE
        ld (in_ppage),a
        ld a,h
        and $1f
        or $c0
        ld h,a
        ld (in_pptr),hl
        ld a,(in_handle)                ; the loop key's data
        ld de,(in_hdr + 20)
        ld bc,(in_hdr + 22)
        ld ix,0
        ld l,0
        rst $08
        db F_SEEK
        ld a,(in_hdr + 14)
        dec a
        ld (in_cur),a
        inc a
        ld hl,in_hdr + 4
        cp (hl)
        call c,in_prepare_a             ; (a loop on the last key, a held screen: nothing to build)
        or a
        ret

; A = next palette stream byte (MMU6 = in_ppage, HL in $C000-$DFFF), crossing pages
in_pget:
        ld a,(hl)
        inc hl
        bit 5,h                         ; $E000: next page
        ret z
        ld h,$c0
        push af
        ld a,(in_ppage)
        inc a
        ld (in_ppage),a
        nextreg $56,a
        pop af
        ret

; HL -> key A's table entry
in_key_entry:
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        ld de,in_keys
        add hl,de
        ret

; start building key A
in_prepare_a:
        ld (in_bkey),a
        call in_key_entry
        inc hl
        inc hl
        ld a,(hl)                       ; base: 1 = copy the shown buffer first
        inc hl
        ld c,(hl)                       ; chunks
        ld b,0
        ld (in_chunks),bc
        ld hl,in_state
        ld (hl),1
        or a
        jr nz,.copy
        ld (hl),2
        ld a,c
        or a
        ret nz
        ld (hl),0
        ret
.copy:  xor a
        ld (in_cpage),a
        ret

; one unit of building: a page of the copy, or a chunk
in_work:
        ld a,(in_state)
        dec a
        jr z,.copy
        dec a
        ret nz
        ld ix,in_len                    ; a chunk: length, then its spans into the staging page
        ld bc,2
        call in_read
        ret c
        ld hl,(in_len)                  ; (at most 8 KB: a bad file stops here, not past the page)
        ld de,$2001
        or a
        sbc hl,de
        ccf
        ret c
        nextreg $56,IN_STAGE
        ld ix,$c000
        ld bc,(in_len)
        call in_read
        ret c
        ld hl,$c000
        ld de,(in_len)
        add hl,de
        ld (in_end),hl
        call in_bpage                   ; B = first page of the target buffer
        ld hl,$c000
        call in_spans
        ld hl,in_chunks
        dec (hl)
        ret nz
        xor a
        ld (in_state),a
        jr in_keydone
.copy:  call in_bpage                   ; page in_cpage of the shown buffer to the hidden one
        ld a,(in_cpage)
        add a,b
        nextreg $57,a
        ld a,b
        xor (L2_BANK0 * 2) ^ (L2_BANK1 * 2)
        ld b,a
        ld a,(in_cpage)
        add a,b
        nextreg $56,a
        ld hl,$c000
        ld de,$e000
        ld bc,$2000
        ldir
        ld hl,in_cpage
        inc (hl)
        ld a,(hl)
        cp 10
        ret c
        ld a,2                          ; then the chunks, if any
        ld (in_state),a
        ld a,(in_chunks)
        or a
        ret nz
        xor a
        ld (in_state),a
        ; fall through

; a key has been built: in_keyhook, if set, runs with A = the key
in_keydone:
        ld hl,(in_keyhook)
        ld a,h
        or l
        ret z
        ld a,(in_bkey)
        jp (hl)

; write the column spans from HL (MMU6) up to in_end into the buffer starting at page B
in_spans:
        push hl                         ; done when HL reaches the end
        ld de,(in_end)
        or a
        sbc hl,de
        pop hl
        ret nc
        ld e,(hl)                       ; column
        inc hl
        ld d,(hl)
        inc hl
        push hl                         ; (0-319 only: a bad file stops here, not in the next pages)
        ld hl,319
        or a
        sbc hl,de
        pop hl
        ret c
        ld a,e                          ; page = buffer + column / 32
        rlca
        rlca
        rlca
        and 7
        sla d
        sla d
        sla d
        or d
        add a,b
        nextreg $57,a
        ld a,e
        and 31
        or $e0
        ld d,a                          ; DE = $E000 + (column % 32) * 256 + first line
        ld e,(hl)
        inc hl
        ld a,(hl)                       ; count (0 = 256)
        inc hl
        push bc
        ld c,a
        ld b,0
        or a
        jr nz,.n
        inc b
.n:     ldir
        pop bc
        jr in_spans

; B = first 8K page of the buffer key in_bkey is built in
in_bpage:
        ld a,(in_bkey)
        and 1
        ld b,L2_BANK0 * 2
        ret z
        ld b,L2_BANK1 * 2
        ret

; A = first page: fill a buffer (10 pages) with colour 0
in_clear:
        ld b,10
.p:     nextreg $57,a
        ld hl,$e000
        ld de,$e001
        ld (hl),0
        push bc
        ld bc,$1fff
        ldir
        pop bc
        inc a
        djnz .p
        ret

; IX = buffer, BC = length: read from the open file (carry on error)
in_read:
        call mus_feed                   ; (the music fed between a load's reads)
        ld a,(in_handle)
        rst $08
        db F_READ
        ret

; NZ on a new press of SPACE, ENTER or fire
in_skipkey:
        call menu_edges
        and 4
        ret

; A = keys newly down this frame (menu_raw's bits)
menu_edges:
        call menu_raw
        ld hl,menu_prev
        ld b,(hl)
        ld (hl),a
        ld c,a
        ld a,b
        cpl
        and c
        ret

; picker and menu, each frame: up/down move the arrows (and preview), NZ when fire chooses an allowed option
menu_input:
        call menu_edges
        ld c,a
        call att_idle                   ; (the menu left alone: the attract demo, attract.asm)
        ret nz
        nextreg $56,IN_ARROWS
        ld a,(menu_go)
        bit 0,c                         ; up
        jr z,.dn
        or a
        jr z,.dn
        dec a
.dn:    bit 1,c                         ; down
        jr z,.go
        inc a
        ld hl,$c000                     ; options
        cp (hl)
        jr c,.go
        dec a
.go:    ld (menu_go),a
        ld hl,menu_sel
        cp (hl)
        jr z,.fire
        push bc
        ld a,(hl)                       ; erase the arrows at the old option, draw them at the new
        ld c,0
        call arrow_spans
        ld a,(menu_go)
        ld (menu_sel),a
        ld c,1
        call arrow_spans
        ld a,19                         ; sound (19,1) on a move
        ld c,1
        call sfx
        ld a,(menu_preview)             ; the picker: hear that soundtrack
        or a
        jr z,.np
        ld a,(menu_sel)
        call mus_of_row
        call music_set
.np:    pop bc
.fire:  bit 2,c
        ret z
        ld a,(menu_sel)                 ; fire: is this option allowed to choose?
        ld b,a
        inc b
        ld a,(menu_fire)
.bit:   rrca
        djnz .bit
        sbc a,a                         ; carry (allowed) -> $FF (NZ), else 0 (Z)
        or a
        ret z
        ld a,29                         ; sound (29,2) on choosing
        ld c,2
        call sfx
        or $ff
        ret

; write option A's erase (C = 0) or draw (C = 1) spans into buffer 0 (where the picker's and menu's screens are)
arrow_spans:
        nextreg $56,IN_ARROWS
        add a,a
        add a,c
        ld b,a
        ld hl,$c002
        inc b
        jr .next
.skip:  ld e,(hl)
        inc hl
        ld d,(hl)
        inc hl
        add hl,de
.next:  djnz .skip
        ld e,(hl)
        inc hl
        ld d,(hl)
        inc hl
        push hl
        add hl,de
        ld (in_end),hl
        pop hl
        ld b,L2_BANK0 * 2
        jp in_spans

; fade to black as the original does: every component down a level each 6 frames (the music carries on)
in_fadeout:
        ld b,7
.step:  push bc
        ld hl,in_palram
        ld c,0
.e:     ld a,c
        nextreg $40,a
        ld d,(hl)                       ; RRRGGGBB
        ld a,d
        and $e0
        jr z,.r0
        ld a,d
        sub $20
        ld d,a
.r0:    ld a,d
        and $1c
        jr z,.g0
        ld a,d
        sub 4
        ld d,a
.g0:    inc hl
        ld a,d                          ; blue: (bits 1-0) * 2 + the low bit in the second byte
        and 3
        add a,a
        ld e,a
        ld a,(hl)
        and 1
        or e
        jr z,.b0
        dec a
.b0:    ld e,a
        and 1
        ld (hl),a
        ld a,e
        srl a
        ld e,a
        ld a,d
        and $fc
        or e
        dec hl
        ld (hl),a
        nextreg $44,a
        inc hl
        ld a,(hl)
        nextreg $44,a
        inc hl
        inc c
        ld a,c
        cp 32
        jr nz,.e
        ld a,(in_fade_w)                ; frames a step (6; 2 leaving the game's options)
        ld b,a
.w:     push bc
.h:     ei
        halt
        ld a,(frame_flag)
        or a
        jr z,.h
        xor a
        ld (frame_flag),a
        call music_frame
        pop bc
        djnz .w
        pop bc
        djnz .step
        ret

; the settings from gods.cfg (8 bytes: soundtrack, sound fx, refresh, border flash off, energy, lives, weapons, start
; level; then 10 bytes of keys; then byte 18: smooth movement; then 19, 20: the music and effects volumes, 0-8); without it
; (or a bad one) the defaults stay: Amiga, the rest as initialised. An 8-, 18- or 19-byte file (older versions) leaves
; what it lacks as it is (SMOOTH on, the volumes full).
cfg_load:
        ld ix,cfg_path
        ld a,'*'
        ld b,FA_READ
        rst $08
        db F_OPEN
        ret c
        ld (in_handle),a
        ld ix,cfg_buf
        ld bc,CFG_LEN
        call in_read
        push af
        push bc                         ; (F_CLOSE doesn't keep BC)
        ld a,(in_handle)
        rst $08
        db F_CLOSE
        pop bc
        pop af
        ret c
        ld a,b                          ; read 8 (an older file) or 18 (with the keys)?
        or a
        ret nz
        call cfg_vol                    ; (21: the volumes too; then as 19)
        call cfg_smooth                 ; (19: SMOOTH too; then as 18)
        ld a,c
        cp 18
        call z,cfg_keys
        ld a,c
        cp 8
        jr z,.ok
        cp 18
        ret nz
.ok:
        ld a,(cfg_buf)
        cp MUS_SETS
        ret nc
        ld hl,cfg_buf + 1               ; the six settings each 0 or 1 (else the file is ignored: nothing applied)
        ld b,6
.v:     ld a,(hl)
        cp 2
        ret nc
        inc hl
        djnz .v
        ld a,(hl)                       ; and the start level 0-7
        cp 8
        ret nc
        ld a,(cfg_buf)
        ld (mus_set),a
        ld hl,cfg_buf + 1
        ld de,opt_sfx
        ld bc,6
        ldir
        ld a,(hl)
        cp 8
        ret nc
        ld (cur_level),a
        ret

; the keys from cfg_buf + 8, if each is a keyboard row and a single key bit
cfg_keys:
        ld hl,cfg_buf + 8
        ld b,5
.v:     ld a,(hl)                       ; rows $FE .. $7F: exactly one bit clear
        cpl
        ld d,a
        dec a
        and d
        ret nz
        ld a,d
        or a
        ret z
        inc hl
        ld a,(hl)                       ; bit: one of 1, 2, 4, 8, 16
        or a
        ret z
        ld d,a
        dec a
        and d
        ret nz
        ld a,d
        cp $20
        ret nc
        inc hl
        djnz .v
        ld hl,cfg_buf + 8
        ld de,key_tab
        ld bc,10
        ldir
        ld c,18
        ret

; C = bytes read: 21 -> bytes 19, 20 are the music and effects volumes (0-8, else ignored), C = 19 for the rest
cfg_vol:
        ld a,c
        cp CFG_LEN
        ret nz
        ld c,19
        ld hl,(cfg_buf + 19)
        ld a,l
        cp 9
        ret nc
        ld a,h
        cp 9
        ret nc
        ld (opt_mvol),hl                ; (opt_svol follows it)
        jp vol_set

; C = bytes read: 19 -> byte 18 is SMOOTH (0 / 1, else ignored), C = 18 for the rest
cfg_smooth:
        ld a,c
        cp 19
        ret nz
        ld c,18
        ld a,(cfg_buf + 18)
        cp 2
        ret nc
        ld (opt_smooth),a
        ret

cfg_save_all:
        ld a,(mus_set)
        ld (cfg_buf),a
        ld hl,opt_sfx
        ld de,cfg_buf + 1
        ld bc,6
        ldir
        ld a,(cur_level)
        ld (de),a
        inc de
        ld hl,key_tab                   ; then the keys (10 bytes)
        ld bc,10
        ldir
        ld a,(opt_smooth)               ; then SMOOTH
        ld (de),a
        ld hl,(opt_mvol)                ; then the volumes
        ld (cfg_buf + 19),hl
        ld ix,cfg_path
        ld a,'*'
        ld b,FA_WRITE | FA_CREATE_AL
        rst $08
        db F_OPEN
        ret c
        ld (in_handle),a
        ld ix,cfg_buf
        ld bc,CFG_LEN
        rst $08
        db F_WRITE
        ld a,(in_handle)
        rst $08
        db F_CLOSE
        ret

; godfont for the text routine
load_font:
        ld ix,font_path
        call lv_open
        ret c
        ld a,FONT_PAGE
        ld b,2
        jp lv_pages

; A = 00000FDU: up (Q, 7, joystick), down (A, 6, joystick), fire (SPACE, ENTER, joystick)
menu_raw:
        ld e,0
        ld a,$fb                        ; Q
        in a,($fe)
        rra
        jr c,.a
        set 0,e
.a:     ld a,$fd                        ; A
        in a,($fe)
        rra
        jr c,.k76
        set 1,e
.k76:   ld a,$ef                        ; 7 up, 6 down
        in a,($fe)
        bit 3,a
        jr nz,.k6
        set 0,e
.k6:    bit 4,a
        jr nz,.sp
        set 1,e
.sp:    ld a,$7f                        ; SPACE
        in a,($fe)
        rra
        jr c,.en
        set 2,e
.en:    ld a,$bf                        ; ENTER
        in a,($fe)
        rra
        jr c,.kj
        set 2,e
.kj:    in a,($1f)                      ; Kempston: 000FUDLR
        ld c,a
        and $e0
        jr nz,.done                     ; nothing plugged in
        bit 3,c
        jr z,.kd
        set 0,e
.kd:    bit 2,c
        jr z,.kf
        set 1,e
.kf:    bit 4,c
        jr z,.done
        set 2,e
.done:  ld a,e
        ret

picker_path: db "picker.gin", 0
intro_path: db "intro.gin", 0
ident_path: db "ident.gin", 0
ident_snd:  db "ident.gms", 0
ident_done: db 0
in_music:   dw 0
cfg_path:   db "gods.cfg", 0
font_path:  db "data/font.gfn", 0
CFG_LEN     equ 21                      ; gods.cfg's length now (8, 18 and 19 still read)
cfg_buf:    ds CFG_LEN
in_hook:    dw 0
in_fade_w:  db 6
in_keyhook: dw 0
in_keepmus: db 0
menu_path:  db "menu.gin", 0
in_handle:  db 0
in_hdr:     ds 26
in_keys:    ds IN_MAXKEYS * 4
in_role:    dw 0
in_cb:      dw 0
in_page:    db 0
in_frame:   dw 0
in_cur:     db 0
in_bkey:    db 0
in_acc:     db 0
in_state:   db 0                        ; 0 ready, 1 copying, 2 reading chunks
in_cpage:   db 0
in_chunks:  dw 0
in_len:     dw 0
in_end:     dw 0
in_pptr:    dw 0
in_ppage:   db 0
menu_sel:   db 0                        ; the option the arrows are drawn at
menu_go:    db 0                        ; the option they should move to
menu_fire:  db 0                        ; bit n: fire on option n chooses
menu_preview: db 0                      ; 1: moving plays that soundtrack's title (the picker)
menu_prev:  db 0
in_palram:  ds 64                       ; the 32 palette entries as written (for the fade out)
