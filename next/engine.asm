; Shared game state and the small APIs every module uses (engine.md). Fixed memory, so any page can read it.

SHOT_PAGE   equ 12                      ; the weapons' shot map (engine.md)
ITEM_PAGE   equ 13                      ; the item list (items.asm)
LT_ALF      equ 0                       ; level tables (engine.md): calfils pages 0-1
LT_TAIL     equ 2                       ; map tail: placements, messages, events
LT_OBJ      equ 3                       ; objects.00N
LT_WPN      equ 6                       ; weapons.00N
LT_PAT      equ 7                       ; god0N.pat
PG_LOGIC    equ 79
PG_ITEMS    equ 81
PG_WEAPONS  equ 82
PG_MON      equ 83
PG_WAVES    equ 84
PG_WAVES2   equ 95                      ; waves: wave A movement, item- and map-spawned monsters
PG_GUARD    equ 85
PG_FRONT2   equ 62                      ; tally, shop, passwords, high scores, game over
PG_HUD      equ 8                       ; the HUD (hud.asm); its graphics in page 9

; ---- state ---------------------------------------------------------------------------------------------------
g_energy:   db 24
g_energy_shown: db 24                   ; the hero dies when it reaches 0
g_lives:    db 2
g_score:    dd 0                        ; binary
g_gold:     dd 0
g_inv:      db $ff, $ff, $ff, $ff       ; four slots, $FF empty
g_inv_sel:  db 3                        ; the selected slot
g_weapon:   db $ff, $ff, $ff            ; weapon numbers, one a bank
g_power:    db 0, 0, 0                  ; their power levels
g_freeze:   dw 0
g_invuln:   db 0
g_ksnd:     db 0                        ; != 0: a kill sounds (49,15) then (4,14), an already-dying one (49,15)
                                        ; (wave B, nest flyers: waves; shot_hit plays them)
g_invuln_t: dw 0
g_difficulty: db 0
g_guardian: db 0                        ; half damage
g_level:    db 1                        ; 1-4
g_half:     db 0                        ; 0 a, 1 b
g_dying:    db 0                        ; non-zero while the death sequence runs
key_fire:   db 0                        ; fire held this pass
g_firelatch: db 0
shot_fill:  db 0                        ; the shot map's clear value: $FE while the level-exit walk runs
g_hud:      db $ff                      ; HUD parts to redraw (bit 0 score, 1 lives, 2 energy, 3 inventory, 4 message)
g_halfdmg:  db 0
g_time:     dw 0                        ; level time in frames / 3 (passes)
g_shop_req: db 0                        ; a shop potion was drunk
g_hold:     db 0                        ; the hero takes no input (the shopkeeper sequence)
g_grd_dead: db 0                        ; the guardian module: the guardian died
g_shake_dx: dw 0                        ; the guardian module: world 3's screen shake, added to the view only
g_grd_jar:  db 0                        ; the guardian module: world 1-4 while its sprites are in (the HUD's jar), else 0
g_grd_hp:   dw 0                        ; the guardian's hit points, for the HUD's jar
; the shop's work buffers (shop.asm; here to keep page 62's room)
sh_items:   ds 30
sh_prices:  ds 60
sh_msg:     ds 96
sh_vlevel:  db 0                        ; the shop (shop.asm): the level its visit count is for (0: a new game)
sh_visit:   db 0                        ; and that count (0, 1)
g_quit:     db 0                        ; QUIT GAME chosen on the options screen
g_payoff:   db 0                        ; the ending's gift collected: the payoff screen at the next level change
rnd_seed:   dw $1234
rnd_seed2:  dw $4321                    ; (rand16x's)
g_password_start: db 0                  ; the game was begun with a password (80,000 gold and the shop first)
g_topten:   db 0                        ; a game over: the front end starts at the TOP TEN screen, then the menu

; the familiar (familiar.asm, page PG_ITEMS)
fam_x:      dw 0                        ; top-left of its 32x24 frame (world)
fam_y:      dw 0
fam_vx:     db 0                        ; velocity (signed)
fam_vy:     db 0
fam_face:   db 1                        ; 1 right, -1 left
fam_anim:   db 0                        ; / 2: 0..5
fam_bank:   db $ff                      ; the bank whose volleys it fires, $FF none
fam_energy: dw -1                       ; < 0: no familiar
fam_dmg:    dw 0                        ; contact damage (power claws + 2)
fam_speed:  db 0                        ; magic wings
fam_dx:     dw 0                        ; drawn at (world)
fam_dy:     dw 0
fam_frame:  dw -1                       ; -1 = not drawn

; ---- APIs -----------------------------------------------------------------------------------------------------

; HL = a random word (16-bit xorshift 7,9,8)
rand16:
    IFDEF WVT_RNG
        jp x_wvt_rand                   ; (wave test builds: the recording's random table, waves.asm)
    ENDIF
        push de
        ld de,rnd_seed
        jr rnd_step
rand16x:                                ; (the same, for uses of our own: sound variants. Their
        push de                         ; own seed, so the game's sequence never depends on what the sound was doing: the
        ld de,rnd_seed2                 ; attract demo replays the same from a fixed rnd_seed at 50 or 60 Hz)
rnd_step:
        ex de,hl
        ld e,(hl)
        inc hl
        ld d,(hl)
        push hl
        ex de,hl                        ; HL = the seed
        ld a,h
        rra
        ld a,l
        rra
        xor h
        ld h,a
        ld a,l
        rra
        ld a,h
        rra
        xor l
        ld l,a
        xor h
        ld h,a
        ex de,hl
        pop hl
        ld (hl),d
        dec hl
        ld (hl),e
        ex de,hl
        pop de
        ret

; score += HL
score_add:
        push de
        push hl
        ld de,(g_score)
        add hl,de
        ld (g_score),hl
        jr nc,.hi
        ld hl,(g_score + 2)
        inc hl
        ld (g_score + 2),hl
.hi:    ld hl,g_hud
        set 0,(hl)
        pop hl
        pop de
        ret

; score += A * 100
score_add_hundreds:
        push hl
        push bc
        ld l,a
        ld h,0
        ld b,h
        ld c,l
        add hl,hl
        add hl,hl
        add hl,bc                       ; 5v
        add hl,hl                       ; 10v
        ld b,h
        ld c,l
        add hl,hl
        add hl,hl
        add hl,hl                       ; 80v
        add hl,bc
        add hl,bc                       ; 100v
        call score_add
        pop bc
        pop hl
        ret

; energy -= A (not while invulnerable); it may go below 0 (the shown energy then drains to the death)
hurt_hero:
        push bc
        ld b,a
        ld a,(g_invuln)
        or a
        jr nz,.no
        ld a,(g_energy)
        sub b
        jp po,.ok
        ld a,$80                        ; (overflow: as low as it goes)
.ok:    ld (g_energy),a
        ld a,(g_hud)
        or 4
        ld (g_hud),a
        ld bc,(sfx_left)                ; the Amiga's hurt grunt (101), when nothing else is playing (so a long
        ld a,b                          ; contact doesn't restart it every pass)
        or c
        jr nz,.no
        ld a,101
        ld c,2
        call sfx
.no:    pop bc
        ret

; energy += A, at most 24
heal_hero:
        push bc
        ld b,a
        ld a,(g_energy)
        add a,b
        jp m,.ok                        ; (still below 0: no cap, no overflow to the familiar)
        cp 25
        jr c,.ok
        call fam_heal
        ld a,24
.ok:    ld (g_energy),a
        pop bc
        ret

; A = the hero's energy + the heal (25..48): the part past 24, * 32, to a live familiar's energy
fam_heal:
        cp 49
        ret nc
        push hl
        push de
        sub 24
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        ex de,hl
        ld hl,(fam_energy)
        bit 7,h
        jr nz,.no
        add hl,de
        ld (fam_energy),hl
.no:    pop de
        pop hl
        ret


; HL = text, A = priority: show it in the message bar (if not beaten by a higher priority one)
msg_post:
        push bc
        ld b,a
        ld a,(msg_prio)
        cp b
        jr z,.ok
        jr nc,.no
.ok:    ld a,b
        ld (msg_prio),a
        push de                         ; the text copied now (it may be in a banked page or a data window that
        push hl                         ; won't be mapped when the HUD draws it), 255 characters at most
        ld de,msg_big
        ld b,255
.cp:    ld a,(hl)
        ld (de),a
        or a
        jr z,.cpd
        inc hl
        inc de
        djnz .cp
        xor a
        ld (de),a
.cpd:   call msg_hist
        pop hl
        pop de
        ld bc,msg_big
        ld (msg_text),bc
        ld a,(g_hud)
        or 16
        ld (g_hud),a
.no:    pop bc
        ret

; the text just taken (msg_big) into the history the pause shows (pause.asm): a ring of HIST_N slots of 256 bytes
; in HIST_PAGE, newest at hist_top; the same text again (a hint re-posted) is not a new entry. MMU7 kept
HIST_PAGE   equ ITEM_PAGE                   ; +$0800-$0FFF (the items' page is free from +$0768; suspend.asm saves it)
HIST_BASE   equ $e8                         ; slot k at (HIST_BASE + k) * 256 with HIST_PAGE in MMU7
HIST_N      equ 8
msg_hist:
        ld a,(msg_big)                  ; (an empty text clears the bar: not one to keep)
        or a
        ret z
        ld a,$57
        call rdreg
        push af
        nextreg $57,HIST_PAGE
        ld a,(hist_top)
        ld hl,hist_cnt
        inc (hl)
        dec (hl)
        jr z,.new
        add a,HIST_BASE
        ld h,a
        ld l,0
        ld de,msg_big
.cmp:   ld a,(de)
        cp (hl)
        jr nz,.nw
        inc de
        inc l
        or a
        jr nz,.cmp
        jr .done                        ; (the newest again)
.nw:    ld a,(hist_top)
        inc a
        and HIST_N - 1
.new:   ld (hist_top),a
        add a,HIST_BASE
        ld d,a
        ld e,0
        ld hl,msg_big
        ld bc,256
        ldir
        ld hl,hist_cnt
        ld a,(hl)
        cp HIST_N
        jr nc,.done
        inc (hl)
.done:  pop af
        nextreg $57,a
        ret
hist_cnt:   db 0                        ; entries in the history (0..HIST_N)
hist_top:   db 0                        ; the newest one's slot
msg_big:    ds 256
msg_text:   dw 0
msg_prio:   db 0
msg_buf:    ds 96                       ; a place for texts built from the level's tables

; HL = x, DE = y (level pixels) -> A = collision value there (COLL_PAGE in MMU7); HL, DE kept
coll_at:
        push hl
        push de
        ld a,d                          ; y < 0 or >= 1024: solid (outside the level)
        and $fc
        jr nz,.out
        ld a,h                          ; x < 0 or >= 4096
        and $f0
        jr nz,.out
        ld a,e                          ; row * 128 = (y >> 4) << 7 = (y & $3F0) << 3
        and $f0
        ld e,a
        ex de,hl
        add hl,hl
        add hl,hl
        add hl,hl
        ex de,hl                        ; DE = row * 128
        add hl,hl
        add hl,hl
        add hl,hl                       ; H = x >> 5
        ld l,h
        ld h,0
        add hl,de
        ld a,h
        or $e0
        ld h,a
        nextreg $57,COLL_PAGE
        ld a,(hl)
        pop de
        pop hl
        ret
.out:   ld a,1
        pop de
        pop hl
        ret

; ---- the hero's trigger cells: every pass after the hero update -------------------------------------------------
; column cc = (x+16) >> 5, rows r..r+2 (r = y >> 4); also column cc-1 when (x & 31) >= 16
trig_scan:
        ld a,(g_dying)
        or a
        ret nz
        ld hl,(h_x)
        ld de,16
        add hl,de
        ld de,(h_y)
        call trig_col
        ld a,(h_x)
        and 31
        cp 16
        ret c
        ld hl,(h_x)
        ld de,(h_y)
        ; fall through: column of x itself

; HL = x, DE = y: rows y, y+16, y+32 in the column of x
trig_col:
        ld b,3
.r:     push bc
        call coll_at
        cp 3
        jr c,.n
        push hl
        push de
        call x_trig_cell                ; A = the collision value (3..255)
        pop de
        pop hl
.n:     ex de,hl
        ld bc,16
        add hl,bc
        ex de,hl
        pop bc
        djnz .r
        ret

; ---- demo input (test builds and the attract demo): pairs of (passes, keys 000FUDLR) in DEMO_PAGE -----------------
DEMO_PAGE   equ 13                      ; from $F000 (the items page's spare upper half: test builds' script, or the
                                        ; attract demo's, attract.asm)

; C = the keys for this display frame -> C replaced while a script plays (it advances once per pass: every frame
; here, a pass reads the value then)
demo_keys:
        ld a,(demoflag)
        or a
        ret z
        ld a,(nr05)                     ; only on frames that run a pass, as hero_tick decides it: tick + 6 (5 at
        and 4                           ; 60 Hz) for each frame since the last time reaches 18 (a late frame runs
        ld a,6                          ; its pass too, and the script must not slip)
        jr z,.hz50
        dec a
.hz50:  ld b,a
        ld a,(elapsed)
        ld e,a
        xor a
.mul:   add a,b
        dec e
        jr nz,.mul
        ld hl,tick
        add a,(hl)
        cp 18
        jr nc,.pass
        ld a,(demo_cur)
        ld c,a
        ret
.pass:
    IFDEF DEMOLOG
        call demo_log
    ENDIF
        ld a,(demo_left)
        or a
        jr nz,.cur
        nextreg $57,DEMO_PAGE
        ld hl,(demo_ptr)
        ld a,(hl)
        or a
        jr nz,.rec
        xor a                           ; end of the script: no input from now on
        ld (demoflag),a
        ld c,a
        ret
.rec:   ld (demo_left),a
        inc hl
        ld a,(hl)
        ld (demo_cur),a
        inc hl
        ld (demo_ptr),hl
.cur:   ld hl,demo_left
        dec (hl)
        ld a,(demo_cur)
        ld c,a
        ret

    IFDEF DEMOLOG
; (test builds, ASMDEFS=-DDEMOLOG: each pass of a script, the hero's x, y / 4 and energy into page 1 + $0D70 on)
demo_log:
        ld hl,(dl_ptr)
        ld a,h
        cp $e0
        ret c
        nextreg $57,LT_ALF + 1
        ld de,(h_x)
        ld (hl),e
        inc hl
        ld (hl),d
        inc hl
        ld de,(h_y)
        srl d
        rr e
        srl d
        rr e
        ld (hl),e
        inc hl
        ld a,(g_energy)
        ld (hl),a
        inc hl
        ld (dl_ptr),hl
        ret
dl_ptr:     dw $ed70
    ENDIF
demo_ptr:   dw $f000
demo_left:  db 0
demo_cur:   db 0

; ---- map changes (gates, trapdoors): the cell now, its columns redrawn after the pass --------------------------
; HL = x, DE = y (level pixels), A = block: map cell = A (MAP_PAGE in MMU7), and queue a redraw of its column
map_set:
        push hl
        push de
        push af
        nextreg $57,MAP_PAGE
        call cell_addr
        pop af
        ld (hl),a
        pop de
        pop hl
        push af
        push hl
        ld a,l                          ; the cell's 32 columns (x & ~31)
        and $e0
        ld l,a
        call redraw_queue
        pop hl
        pop af
        ret

; HL = x, DE = y, A = collision value
coll_set:
        push hl
        push de
        push af
        nextreg $57,COLL_PAGE
        call cell_addr
        pop af
        ld (hl),a
        pop de
        pop hl
        ret

; HL = x, DE = y -> HL = $E000 + (y >> 4) * 128 + (x >> 5)
cell_addr:
        ld a,e
        and $f0
        ld e,a
        ld a,d
        and 3
        ld d,a
        ex de,hl
        add hl,hl
        add hl,hl
        add hl,hl
        ex de,hl
        add hl,hl
        add hl,hl
        add hl,hl
        ld l,h
        ld h,0
        add hl,de
        ld a,h
        or $e0
        ld h,a
        ret

; HL = column x (multiple of 32): redraw it in both buffers after this pass (8 at most)
redraw_queue:
        ld a,(g_redraw_n)
        cp 8
        ret nc
        push de
        ld e,a
        inc a
        ld (g_redraw_n),a
        ld d,0
        push hl
        ld hl,g_redraw
        add hl,de
        add hl,de
        pop de
        ld (hl),e
        inc hl
        ld (hl),d
        pop de
        ret

; ---- after each pass: what the modules requested (fixed code, MMU3 = the map) ---------------------------------
REQ_TALLY   equ 1
REQ_HALFB   equ 2
REQ_NEXT    equ 4
REQ_PASSWORD equ 8
REQ_SCREEN  equ 16
REQ_CENTRE  equ 32
REQ_SHOP    equ 64
REQ_GAMEOVER equ 128

after_pass:
        ld a,(g_redraw_n)               ; changed map cells: their columns in both buffers
        or a
        call nz,redraw_cols
        ld a,(g_req)
        or a
        ret z
        ld b,a
        xor a
        ld (g_req),a
        ld a,(attract)                  ; the attract demo: a screen (tally, password, shop, game over, a new map)
        or a                            ; ends it, before anything is shown or saved (attract.asm)
        jr z,.play
        ld a,b
        and ~(REQ_SCREEN | REQ_CENTRE)
        jp nz,att_end
.play:  ld a,b                          ; any screen: the sky's copper off (they set palettes; game_screen restarts it)
        and REQ_TALLY | REQ_PASSWORD | REQ_SHOP | REQ_GAMEOVER | REQ_NEXT | REQ_HALFB
        call nz,sky_stop
        bit 7,b                         ; game over: the screen, the high scores, back to the front end
        jr z,.ngo
        call x_gameover_show
        call x_hiscore_check
        ld a,1                          ; the TOP TEN, then the menu
        ld (g_topten),a
        jp boot
.ngo:   ld a,b                          ; a screen over the playfield: sprites off until game_screen
        and REQ_TALLY | REQ_PASSWORD | REQ_SHOP
        jr z,.ns
        nextreg $15,%00010010
.ns:    ld a,b
        ld (ap_req),a
        bit 0,b                         ; the tally (over the frozen playfield)
        jr z,.nt
        ld hl,(g_tally_title)
        call x_tally_show
        xor a                           ; the tally's bonus: extra lives yes, gems no
        call sc_check
.nt:    ld a,(g_payoff)                 ; the ending: the payoff screen, then the quest again from level 1
        or a
        call nz,payoff
        ld a,(ap_req)                   ; a password in the same level: now, over this map, before a b-half load
        and REQ_PASSWORD | REQ_NEXT     ; (a record's actions run from bit 10 down: the password before
        cp REQ_PASSWORD                 ; action 9's monster reset and action 0's map)
        call z,ap_password
        ld a,(ap_req)                   ; the next level or the b half (loaded; drawn below)
        bit 2,a
        call nz,next_level
        ld a,(ap_req)
        and REQ_NEXT | REQ_HALFB
        cp REQ_HALFB
        call z,half_b
        ld a,(ap_req)                   ; a new map: drawn now, so the password shows over it
        and REQ_NEXT | REQ_HALFB
        jr z,.pw
        ld a,(ap_req)
        and REQ_CENTRE | REQ_NEXT
        call nz,camera_centre
        call game_screen_live
        ld a,(ap_req)
        and REQ_PASSWORD | REQ_SHOP
        ret z
        nextreg $15,%00010010           ; (sprites off again for the screens)
.pw:    ld a,(ap_req)                   ; the password screen (a new level's, so after the load) and the shop
        bit 3,a
        call nz,x_password_show
        ld a,(ap_req)
        bit 6,a
        call nz,x_shop_run
        ld a,(ap_req)
        and REQ_TALLY | REQ_PASSWORD | REQ_SHOP | REQ_SCREEN
        ret z
        ld a,(ap_req)
        and REQ_CENTRE
        call nz,camera_centre
        jp game_screen_live

; ---- extra lives and bonus gems from the score ------------------------------------------------------------------
; thresholds in thousands: lives 50, 160, 300, 500, gems 100, 250, 400, 600, then +200 each; a game started on
; level N starts at entry N-1 of each. sc_check after a score change: A = 0 in the tally (no gems)

sc_init:
        ld a,(cur_level)                ; level - 1 = cur_level / 2
        srl a
        ld (sc_life_i),a
        ld (sc_gem_i),a
        add a,a
        ld e,a
        ld d,0
        ld hl,sc_life_tab
        add hl,de
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        ld (sc_life_k),hl
        ld hl,sc_gem_tab
        add hl,de
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        ld (sc_gem_k),hl
        ld hl,0
        ld (sc_last),hl
        ld (sc_last + 2),hl
        ret

; each pass (logic_pass): only when the score has changed since
sc_pass:
        ld hl,(g_score)
        ld de,(sc_last)
        or a
        sbc hl,de
        jr nz,.ch
        ld hl,(g_score + 2)
        ld de,(sc_last + 2)
        sbc hl,de
        ret z
.ch:    ld a,1
        ; fall through

sc_check:
        ld (sc_gems),a
        ld hl,(g_score)
        ld (sc_last),hl
        ld hl,(g_score + 2)
        ld (sc_last + 2),hl
        ld hl,(g_score + 2)             ; the score in thousands (to 65535)
        ld de,(g_score)
        call sc_k
        ld (sc_now),hl
        ld de,(sc_life_k)               ; a life?
        or a
        sbc hl,de
        jr c,.gem
        ld hl,sc_life_i
        ld de,sc_life_tab
        ld bc,sc_life_k
        call sc_next
        ld hl,g_lives
        inc (hl)
        ld hl,g_hud
        set 1,(hl)
        ld a,27
        ld c,55
        call sfx
        ld hl,sc_t_life
        ld a,50
        call sc_msg
.gem:   ld a,(sc_gems)
        or a
        ret z
        ld hl,(sc_now)
        ld de,(sc_gem_k)
        or a
        sbc hl,de
        ret c
        ld hl,sc_gem_i
        ld de,sc_gem_tab
        ld bc,sc_gem_k
        call sc_next
        ld hl,(h_x)                     ; a gem (item 18) at the hero (x + 8, y - 4)
        ld de,8
        add hl,de
        push hl
        ld hl,(h_y)
        ld de,-4
        add hl,de
        ex de,hl
        pop hl
        ld a,18
        call x_item_spawn
        ld a,41
        ld c,30
        call sfx
        ld hl,sc_t_gem
        ld a,49
        ; fall through

; HL = "EXTRA LIFE FOR " / "BONUS GEM FOR ", A = priority: the message with sc_old thousands
sc_msg:
        push af
        ld de,msg_buf
.c:     ld a,(hl)
        or a
        jr z,.n
        ld (de),a
        inc hl
        inc de
        jr .c
.n:     ld hl,(sc_old)                  ; NNN,000 POINTS
        call sc_dec
        ld hl,sc_t_pts
.c2:    ld a,(hl)
        ld (de),a
        inc hl
        inc de
        or a
        jr nz,.c2
        pop af
        ld hl,msg_buf
        jp msg_post

; HL -> index, DE = table (4 words), BC -> the current threshold: sc_old = it, then the next (+200 past the table)
sc_next:
        push hl
        ld h,b
        ld l,c
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        ld (sc_old),hl
        pop hl
        inc (hl)
        ld a,(hl)
        cp 4
        jr nc,.add
        add a,a
        add a,e
        ld e,a
        adc a,d
        sub e
        ld d,a
        ex de,hl
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        jr .set
.add:   ld hl,(sc_old)
        ld de,200
        add hl,de
.set:   ld a,l
        ld (bc),a
        inc bc
        ld a,h
        ld (bc),a
        ret

; HL:DE = a 32-bit value -> HL = it / 1000 (the low 16 bits: scores below 65,536,000)
sc_k:
        ld (sc_tmp),de
        ld (sc_tmp + 2),hl
        ld hl,0                         ; remainder
        ld b,32
.l:     push hl                         ; the dividend left one bit, its top bit into the remainder
        ld hl,sc_tmp
        sla (hl)
        inc hl
        rl (hl)
        inc hl
        rl (hl)
        inc hl
        rl (hl)
        pop hl
        adc hl,hl
        ld de,1000
        or a
        sbc hl,de
        jr nc,.one
        add hl,de
        jr .nx
.one:   ld a,(sc_tmp)
        or 1
        ld (sc_tmp),a
.nx:    djnz .l
        ld hl,(sc_tmp)
        ret

; HL = 0-65535 -> its decimal digits at DE (no leading zeros), DE advanced
sc_dec:
        ld b,0                          ; (a digit written yet)
        ld ix,sc_pow
.p:     ld c,'0' - 1
        push de
        ld e,(ix + 0)
        ld d,(ix + 1)
.s:     inc c
        or a
        sbc hl,de
        jr nc,.s
        add hl,de
        pop de
        ld a,(ix + 0)
        dec a
        or (ix + 1)                     ; (the units: always)
        jr z,.w
        ld a,c
        cp '0'
        jr nz,.w
        ld a,b
        or a
        jr z,.nx
.w:     ld a,c
        ld (de),a
        inc de
        ld b,1
.nx:    inc ix
        inc ix
        ld a,(ix + 0)
        or (ix + 1)
        jr nz,.p
        ret

sc_pow:     dw 10000, 1000, 100, 10, 1, 0
sc_life_tab: dw 50, 160, 300, 500
sc_gem_tab: dw 100, 250, 400, 600
sc_t_life:  db "EXTRA LIFE FOR ", 0
sc_t_gem:   db "BONUS GEM FOR ", 0
sc_t_pts:   db ",000 POINTS", 0
sc_life_i:  db 0
sc_gem_i:   db 0
sc_life_k:  dw 50
sc_gem_k:   dw 100
sc_old:     dw 0
sc_now:     dw 0
sc_last:    ds 4
sc_tmp:     ds 4
sc_gems:    db 0

ap_req:     db 0

; the password screen before any load: after a tally the playfield back first (not
; the password over the tally's text); the request done
ap_password:
        ld a,(ap_req)
        bit 0,a
        jr z,.p
        call game_screen_live
        call sky_stop
        nextreg $15,%00010010
.p:     call x_password_show
        ld hl,ap_req
        res 3,(hl)
        ret
; the payoff screen's messages (ending.asm; here so page 62 keeps its room)
t_pay1:     db " The way to mount olympus lies open...  You may now claim your place among the gods...  Enjoy your "
            db "life, it will last forever. ", 0
t_pay2:     db " So what will you do with this gift?     journey again to the city if you dare... this time your "
            db "task will be harder. ", 0

; the ending's payoff screen, then the quest again: difficulty + 1 (at least 2, at most 4), no gold,
; an empty inventory, no weapons, level 1 (next_level wraps from 4); lives and score stay
payoff:
        xor a
        ld (g_payoff),a
        call x_payoff_show
        ld a,(g_difficulty)
        inc a
        cp 2
        jr nc,.lo
        ld a,2
.lo:    cp 5
        jr c,.hi
        ld a,4
.hi:    ld (g_difficulty),a
        ld a,4
        ld (g_level),a
        ld hl,0
        ld (g_gold),hl
        ld (g_gold + 2),hl
        ld hl,g_inv
        ld b,4
.inv:   ld (hl),$ff
        inc hl
        djnz .inv
        ld a,3
        ld (g_inv_sel),a
        call x_wpn_clear                ; no weapons, normal spread
        ld hl,$ffff                     ; no familiar (without its starburst)
        ld (fam_energy),hl
        ld (fam_frame),hl
        ld a,l
        ld (fam_bank),a
        ld a,(g_hud)
        or 9                            ; score panel and inventory redrawn
        ld (g_hud),a
        ret

; the level's b half: map, blocks and tables reloaded; the hero, camera, score and monsters' sheets stay
half_b:
        ld a,(cur_level)
        or 1
        ld (cur_level),a
        call x_load_level
        jp c,load_failed
        ld a,(cur_level)
        call x_load_tables
        jp c,load_failed
        ld a,1
        call x_logic_init
        call x_items_init
        call x_mon_init
        call x_wav_init
        jp x_grd_init                   ; (its camera lock and state start again with the new map)

; a level's files missing or unreadable in the middle of a game: back to the front end (not a level made of two)
load_failed:
        call sky_stop
        jp boot

; the next level (after level 4: level 1 again, harder)
next_level:
        ld a,(g_level)                  ; (action 1: level + 1, 5 -> 1; the difficulty is the payoff's)
        cp 4
        jr c,.n
        xor a
.n:     add a,a                         ; cur_level = level * 2 (the next level's a half)
        ld (cur_level),a
        call x_load_sprites
        jp c,load_failed
        ld a,(cur_level)
        call x_load_level
        jp c,load_failed
        ld a,(cur_level)
        call x_load_tables
        jp c,load_failed
        call level_init
        ld a,(cur_level)                ; its music
        srl a
        add a,a
        ld e,a
        ld d,0
        ld hl,role_worlds
        add hl,de
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        ld (mus_role),hl
        ld a,(mus_set)
        jp music_set

; the game's display again (after a screen drawn over it, a teleport, a respawn, a new map), with interrupts on: the
; sample interrupt keeps the music going through the ~120 ms of drawing (the ring holds 260 ms)
game_screen_live:
        call sfx_quiet
        jp game_screen

; the queued columns, in both buffers where they are in view
redraw_cols:
        ld a,(g_redraw_n)
        ld (redraw_cnt),a
        xor a
        ld (g_redraw_n),a
        ld a,(buf)
        push af
        ld b,2
.buf:   push bc
        ld a,b
        dec a
        ld (buf),a
        call use_buffer
        ld hl,g_redraw
        ld a,(redraw_cnt)
        ld c,a
.col:   ld a,c
        or a
        jr z,.done
        push bc
        ld e,(hl)
        inc hl
        ld d,(hl)
        inc hl
        push hl
        ld b,32
.x:     push bc
        push de
        ld hl,(camx)                    ; in this buffer's view: camx <= x < camx + 320
        ex de,hl
        or a
        sbc hl,de
        jr c,.skip
        ld de,320
        or a
        sbc hl,de
        jr nc,.skip
        pop hl
        push hl
        call draw_col
.skip:  pop de
        inc de
        pop bc
        djnz .x
        pop hl
        pop bc
        dec c
        jr .col
.done:  call save_buffer
        pop bc
        djnz .buf
        pop af
        ld (buf),a
        ret

g_req:      db 0
g_tally_title: dw 0
g_redraw_n: db 0
g_redraw:   ds 16
redraw_cnt: db 0

; a new game: lives, energy, score, gold, inventory, weapons
new_game:
        call sc_init
        ld a,2
        ld (g_lives),a
        ld a,24
        ld (g_energy),a
        ld (g_energy_shown),a
        ld hl,0
        ld (g_score),hl
        ld (g_score + 2),hl
        ld (g_gold),hl
        ld (g_gold + 2),hl
        ld hl,$ffff
        ld (g_inv),hl
        ld (g_inv + 2),hl
        ld (g_weapon),hl
        ld (g_weapon + 1),hl
        ld (fam_energy),hl              ; no familiar (without its starburst)
        ld (fam_frame),hl
        ld a,l
        ld (fam_bank),a
        xor a
        ld (g_power),a
        ld (g_power + 1),a
        ld (g_power + 2),a
        ld (g_difficulty),a
        ld (sh_vlevel),a                ; (the shop's visits start again)
        ld (g_invuln),a
        ld (g_dying),a
        ld (g_req),a
        ld (g_redraw_n),a
        ld (hist_cnt),a                 ; (no messages in the pause's history yet)
        ld a,3
        ld (g_inv_sel),a
        ld a,$ff
        ld (g_hud),a
        ret

; ---- waves (waves3.asm's path search, mode 3): each world's target points, map cells (column, row), $FF ends;
; worlds 3 and 4 share one ----------------------------------------------------------------------------------
pf_plist:   dw pf_pw1, pf_pw2, pf_pw3, pf_pw3
pf_pw1:     db 8,25, 6,31, 36,51, 43,58, 72,38, 83,19, 91,25, 99,11, 99,5, $ff
pf_pw2:     db 121,6, 125,17, 125,55, 86,58, 100,56, 36,43, 35,52, 45,59, 50,59, 52,59, 55,59, 55,25, 73,36
            db 72,49, 75,49, 73,59, 68,59, 85,12, 40,4, $ff
pf_pw3:     db 4,23, 12,23, 15,23, 6,42, 10,60, 17,60, 22,60, 24,49, 32,49, 30,16, 38,16, 36,10, 39,27, $ff
