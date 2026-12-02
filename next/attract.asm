; The attract demo (page PG_FRONT, after suspend.asm). The original has no demo: its attract loop is the menu and
; the TOP TEN. Here the menu left
; alone for ATT_SECS seconds plays level 1a from a recorded input script, /gods/data/attract.gdm ((passes, keys
; 000FUDLR) pairs, then 0: make_bundle.py makes it from next/attract.txt), through the test builds' script player
; (engine.asm demo_keys), from a fixed random seed, with DEMO on the message bar (the level's messages are kept
; off it: priority 255). A key, a joystick, the script's end, or any screen the game would show (a tally, password,
; shop, game over or new map: engine.asm after_pass) ends it and goes back to the menu (pausefx.asm att_end).
; Nothing is saved: the cheats and start level it plays without are put back, no high score, no suspend file, no
; gods.cfg write.

ATT_SECS    equ 30
ATT_SEED    equ $1234                   ; rnd_seed at the start (the game's other state is new_game's and level 1a's)

        ASSERT cheat_energy + 3 == cur_level

; each frame of the menu (menu_input; C kept): NZ (menu_sel = $FF) when it has been left alone long enough. Any
; key the menu reads starts the count again
att_idle:
        ld a,(att_menu)
        or a
        ret z
        ld a,(menu_prev)                ; (held: menu_edges)
        or a
        ld hl,(att_cnt)
        jr z,.n
        ld hl,0
.n:     inc hl
        ld (att_cnt),hl
        ld de,ATT_SECS * 50
        ld a,(nr05)
        and 4
        jr z,.c
        ld de,ATT_SECS * 60
.c:     or a
        sbc hl,de
        jr nc,.go
        xor a
        ret
.go:    ld a,$ff
        ld (menu_sel),a
        or a
        ret

; the menu's idle time: the demo. NC: it is set up (front_end returns, boot starts the game); carry: no script on
; the card, stay on the menu
att_start:
        ld ix,att_path
        call lv_open
        ret c
        nextreg $56,ITEM_PAGE           ; the script to the items page + $1000 (demo_keys' $F000 in MMU7)
        ld ix,$d000
        ld bc,$1000 - 2
        call lv_read
        call lv_close
        ret c
        ld hl,0                         ; (it ends there at the latest)
        ld ($dffe),hl
        ld hl,cheat_energy              ; no cheats, level 1a; the settings kept for att_stop
        ld de,att_save
        ld bc,4
        ldir
        xor a
        ld hl,cheat_energy
        ld b,4
.z:     ld (hl),a
        inc hl
        djnz .z
        ld (g_password_start),a
        ld (demo_left),a                ; the script from its start, the passes from a fixed phase
        ld (demo_cur),a
        ld (tick),a
        ld (h_half),a
        ld (h_half + 1),a
        ld (h_alt),a
        ld (h_hijump),a
        ld hl,$f000
        ld (demo_ptr),hl
        ld hl,1
        ld (h_lastdir),hl
        ld hl,ATT_SEED
        ld (rnd_seed),hl
    IFDEF DEMOLOG
        ld hl,$ed70                     ; (test builds: this demo's log from the start)
        ld (dl_ptr),hl
    ENDIF
        ld a,1
        ld (demoflag),a
        ld (attract),a
        ld hl,s_demo                    ; DEMO on the bar, over everything the level posts
        ld a,255
        call msg_post
        or a
        ret

; the demo over (pausefx.asm att_end): the settings back, the front end straight to the menu
att_stop:
        ld hl,att_save
        ld de,cheat_energy
        ld bc,4
        ldir
        xor a
        ld (attract),a
        ld (demoflag),a
        ld (msg_prio),a
        inc a
        ld (sus_tomenu),a
        ret

att_path:   db "data/attract.gdm", 0
s_demo:     db "DEMO", 0
att_menu:   db 0                        ; the menu is up (not the picker or another screen)
att_cnt:    dw 0                        ; its frames with nothing pressed
