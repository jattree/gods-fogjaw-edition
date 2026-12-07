; Gods for the ZX Spectrum Next: boot, the main loop, interrupts, and every module's include.
;
; Layer 2 320x256x8 holds the world wrapped at 320 x 256: world pixel (x, y) lives at layer
; column x mod 320, row y mod 256, and the hardware scroll registers follow the camera. Only
; the pixel columns and rows that scroll into view are drawn. In 320 mode Layer 2 is
; column-major (256 bytes per column, 32 columns per 8K page), and the blocks are stored
; column-major too, so a new column is one LDIR per block.
;
; Double buffered: each frame draws into the hidden buffer, bringing it from the camera it was
; last shown at to the new one, then on the frame interrupt shows it (NR $12) and sets the
; scroll. Only register writes happen in the blank, so the drawing can take the whole frame and
; nothing on screen is ever half-updated.
;
; build.py supplies the data: map (128x64 block numbers, page MAP_PAGE), blocks (32x16 bytes,
; column-major, 16 per 8K page from BLK_PAGE), and patches pal/startx/starty below.
;
; Controls: QAOP or Kempston to move, SPACE or joystick fire to fire, H the options screen; ENTER or BREAK the pause
; with the last messages (pause.asm); a Mega Drive pad: C or A jump, START the options (joy_bits). The test viewer
; (build.py, devflag) also has T (a scripted tour), M (next soundtrack) and 5 / 6 (50 / 60 Hz).

        DEVICE ZXSPECTRUMNEXT
        INCLUDE "version.asm"
        IFDEF FPROF                     ; (test builds: per-frame timings to JNEXT's magic port, smooth.asm; SMPROF's clock)
        DEFINE SMPROF
        ENDIF
PG_FRONT    equ 80              ; banked code pages (MMU3, $6000): the front end, options, level loading

L2_BANK0    equ 8               ; buffer 0: 16K banks 8-12 (8K pages 16-25)
L2_BANK1    equ 18              ; buffer 1: 16K banks 18-22 (8K pages 36-45)
MAP_PAGE    equ 26              ; map: MAP_BASE + row * 128 + column (MMU3)
MAP_BASE    equ $6000
STACK_TOP   equ $5b00               ; bank 5 under NextZXOS's system variables (the ULA is off; music ring at $4000)
BLK_PAGE    equ 28              ; block n: page BLK_PAGE + n / 16, $E000 + (n % 16) * 512 (MMU7)
HERO_PAGE   equ 48              ; hero frame f: page HERO_PAGE + f / 8, $E000 + (f % 8) * 1024 (MMU7)
MAXX        equ 4096 - 320
MAXY        equ 1024 - 256

        ORG $8000
        jp start

; patched by build.py (offsets checked there)
pal:    ds 32                   ; 16 colours: RRRGGGBB, 0000000B
startx: dw 0
starty: dw MAXY
testflag: db 0                  ; build.py --test: replay a trace through the hero and log it, then stop
music_default: db 0             ; soundtrack without an SD picker: 0 off, 1 Amiga, 2 Roland, 3 SNES, 4 Mega Drive
demoflag: db 0                  ; make_bundle.py --demo: the game plays the input script in page DEMO_PAGE
devflag: db 0                   ; build.py (the test viewer): T tour, M music, 5 / 6 refresh keys
        ds 2                    ; (spare)

start:  di
        ld sp,STACK_TOP
        nextreg $07,3                   ; 28 MHz
        nextreg $4a,0                   ; black where no layer draws (the HDMI frame round the picture; default magenta)
    IFDEF HEROTEST
        ld a,(testflag)
        or a
        jp nz,run_test
    ENDIF
        ld a,im2_table >> 8             ; hardware IM2 from the start: the frame interrupt, CTC 0 for the music
        ld i,a
        nextreg $c0,%00000001
        nextreg $c4,%00000001
        im 2
        call gods_find                  ; the game's folder (folder.asm): the current one, else /gods
        ld hl,role_title                ; the intro and menu (intro.asm), over the title and menu music
        ld (mus_role),hl
        call music_init
boot:   di                              ; (game over comes back here)
        ld sp,STACK_TOP
        ld hl,far_stack
        ld (far_sp),hl
        xor a                           ; (no pass half run: game.asm pass_early)
        ld (pass_pre),a
        inc a                           ; (and no pause or options press kept for a pass that will not come: main,
        ld (pprev),a                    ; pausefx.asm pause_check)
        ld (pzprev),a
        ei
        ld a,(devflag)                  ; (the test viewer: straight into the level, with gods.cfg's settings)
        or a
        call z,x_front_end
        ld a,(sus_go)                   ; CONTINUE QUEST: the suspended game instead (suspend.asm)
        or a
        jp nz,resume
        ld a,(devflag)
        or a
        call nz,x_cfg_load
        call new_game
        call x_load_hud                 ; the game's data from the SD card (absent: what the .nex embeds)
        call x_load_sfx
        ld a,(cur_level)
        call x_load_sprites
        ld a,(cur_level)
        call x_load_level
        ld a,(cur_level)
        call x_load_tables
        call level_init
        di
        ld hl,role_world1
        ld (mus_role),hl
        call apply_hz                   ; 50 or 60 Hz, as set
        call camera_centre              ; the game camera on the hero
        call game_screen
        ld a,(mus_set)                  ; the level music, same soundtrack
        call music_set
        ld a,im2_table >> 8             ; hardware IM2: the frame interrupt for HALT, CTC 0 for the sample stream
        ld i,a
        nextreg $c0,%00000001           ; vector base 0, hardware IM2 mode
        nextreg $c4,%00000001           ; ULA frame interrupt on
        im 2
        ei
        ld a,(g_password_start)         ; begun with a password: 80,000 gold and the shop first
        or a
        call nz,x_password_start

main:   ld a,(attract)                  ; the attract demo: a key or its end -> the menu (attract.asm)
        or a
        call nz,att_frame
        call pause_check                ; ENTER or BREAK: the pause, the last messages shown (pause.asm)
        ld a,$bf                        ; H (hold) or a pad's START: the options screen (a pause), then back
        in a,($fe)
        cpl
        and $10
        ld hl,joy_start
        or (hl)
        ld hl,pprev
        ld b,(hl)
        ld (hl),a
        bit 7,b
        jr nz,.opt                      ; (a press kept from the frame before, below)
        or a
        jr z,.nop
        inc b
        dec b
        jr nz,.nop                      ; still held (held last frame: also as the options close)
.opt:   ld a,(pass_pre)                 ; half a pass run (game.asm pass_early): the options, like the pause, the
        or a                            ; next frame, when the pass is whole. The press is kept ($80) even if the
        jr z,.open                      ; key is up again by then
        ld (hl),$80
        jr .nop
.open:  ld (hl),1                       ; (held, also when a kept press's key is up: H held as the options close, or
        call sky_stop                   ; into a CONTINUE of the save they make, is no new press)
        call sfx_quiet                  ; (the options load from the SD card with no frames: no stale effect looped)
        call x_options_game
        ld a,(g_quit)                   ; QUIT GAME: back to the front end, no high score
        cp 4                            ; SAVE AND QUIT: the game to the SD card first (A = 0 if that failed: play on)
        call z,x_sus_save
        or a
        jp nz,boot
        call x_load_sfx                 ; (the options screen used the effects' pages)
        call game_screen_live
.nop:        call keys                       ; A = 000FUDLR (also T, 5, 6, M)
        push af
        call music_frame
        pop af
        ld c,a
        ld a,(touring)
        or a
        jr z,.hero
        call tour_step                  ; tour: the camera moves on its own
        call target
        jr .draw
.hero:  call hero_tick                  ; the hero at 16.7 Hz, camera after it
        call hero_view                  ; tx, ty from the game camera
.draw:
        ld a,(buf)
        call use_buffer                 ; camx, camy = where this buffer was left
        ld hl,(tx)
        call move_x
        ld hl,(ty)
        call move_y
        call save_buffer
        call pass_early                 ; (the next frame's pass, if it runs one: what comes before the hero, now)
        call work_lines
.wait:  di                              ; the frame interrupt's count first: work that ran past the interrupt goes
        ld a,(frame_flag)               ; straight on. Read with interrupts off, and EI lets none in before HALT, so
        or a                            ; the frame interrupt can't come between the test and the HALT (it did: that
        jr nz,.got                      ; frame was shown a line late, at the next sample interrupt)
        ei                              ; (EI also for an esxDOS call that came back with interrupts off)
        halt                            ; any interrupt wakes HALT (the CTC sample one 15625 times a second)
        jr .wait
.got:   ld (elapsed),a                  ; frames since the last time here: 1, or more if the work overran
        xor a
        ld (frame_flag),a
        ei
        ld a,(elapsed)
        dec a
        jr z,.ontime
        ld hl,(lost)                    ; (frames the display missed, for tests)
        ld e,a
        ld d,0
        add hl,de
        ld (lost),hl
.ontime:
        ld a,$1f
        call rdreg
        ld (line0),a
        IFDEF SMPROF
        call smp_start
        ENDIF
        ld a,(buf)
        or a
        ld a,L2_BANK0
        jr z,.show
        ld a,L2_BANK1
.show:  nextreg $12,a
        call set_scroll
        ld hl,(tx)                      ; what is on screen from now on
        ld (shownx),hl
        ld hl,(ty)
        ld (showny),hl
        IFDEF LATETEST
        call late_test                  ; (test builds: a late frame now and then, sky.asm)
        ENDIF
        call x_hud_frame                ; (then the message bar's scroll, a pixel a frame, and a changed copper
        call sky_apply                  ; list, in the top border before the copper's first change; after the
        call spr_show                   ; display's registers, which line 0 latches) every sprite at the shown
        ld a,(buf)                      ; camera, from the newest pattern set
        xor 1
        ld (buf),a
        ld hl,(frames)
        inc hl
        ld (frames),hl
        jp main

; CONTINUE QUEST (suspend.asm): the saved game over the level's files, then on as after the options screen
resume: xor a
        ld (sus_go),a
        call x_sus_load                 ; (the HUD's graphics too; carry: the menu, CONTINUE FAILED)
        jp c,boot
        call x_load_sfx
        call spr_commit                 ; the sprites of the saved pass, shown on the first frame
        di
        call apply_hz
        call game_screen
        ld a,(mus_set)                  ; the music it had (mus_role), from where it was (sd_resume)
        call music_set
        ld a,im2_table >> 8
        ld i,a
        nextreg $c0,%00000001
        nextreg $c4,%00000001
        im 2
        ei
        call keys                       ; (joy_start as the pad is now, not the save's: main looks at it before its
        jp main                         ; own call of keys, and START down through the CONTINUE is no new press;
                                        ; pprev is never 0 in a save, the options set it)

; lines since the interrupt that this frame's work took (max kept in worklines)
work_lines:
        call spr_idle                   ; (spare time: the shown sprites' patterns into the other half, sprites.asm)
        IFDEF SMPROF
        call smp_end
        ENDIF
        ld a,$1f
        call rdreg
        ld hl,line0
        sub (hl)
        ld hl,worklines
        cp (hl)
        ret c
        ld (hl),a
        ret

; A = register -> A = value
rdreg:  ld bc,$243b
        out (c),a
        inc b
        in a,(c)
        ret

set_scroll:
        ld hl,(tx)
        call mod320
        ld a,l
        nextreg $16,a
        ld a,h
        and 1
        nextreg $71,a
        ld a,(ty)
        nextreg $17,a
        ret

; HL -> HL mod 320 (HL < 4416); uses DE
mod320: ld de,320
.sub:   or a
        sbc hl,de
        jr nc,.sub
        add hl,de
        ret

; A = buffer: select it for drawing (l2page) and load its camera into camx, camy
use_buffer:
        or a
        ld b,L2_BANK0 * 2
        ld hl,bufcam
        jr z,.b0
        ld b,L2_BANK1 * 2
        ld hl,bufcam + 4
.b0:    ld a,b
        ld (l2page),a
        ld e,(hl)
        inc hl
        ld d,(hl)
        inc hl
        ld (camx),de
        ld e,(hl)
        inc hl
        ld d,(hl)
        ld (camy),de
        ret

save_buffer:
        ld a,(buf)
        or a
        ld hl,bufcam
        jr z,.b0
        ld hl,bufcam + 4
.b0:    ld de,(camx)
        ld (hl),e
        inc hl
        ld (hl),d
        inc hl
        ld de,(camy)
        ld (hl),e
        inc hl
        ld (hl),d
        ret

; A = buffer: draw all of it at (tx, ty)
fill_buffer:
        ld (buf),a
        call use_buffer
        ld hl,(tx)
        ld (camx),hl
        ld hl,(ty)
        ld (camy),hl
        call draw_all
        jp save_buffer

draw_all:
        ld hl,(camx)
        ld bc,320
.a:     push bc
        push hl
        call draw_col
        pop hl
        inc hl
        pop bc
        dec bc
        ld a,b
        or c
        jr nz,.a
        ret

; ---- hero test (build.py --test; assembled with -DHEROTEST: test_hero.py) ------------------------------------
    IFDEF HEROTEST

TEST_PAGE   equ 56              ; script: 28 bytes of hero variables, word count, camera x, y, 0, then
                                ; (inp, half, alt, 0) per update from $C024
LOG_PAGE    equ 58              ; log: 32 bytes per update (the 14 hero variables, camera x, y), 256 per 8K page

run_test:
        nextreg $56,TEST_PAGE
        ld hl,$c000
        ld de,h_vars
        ld bc,H_VARS_SIZE
        ldir
        ld e,(hl)
        inc hl
        ld d,(hl)
        inc hl
        ld (t_count),de
        ld de,c_x
        ld bc,4
        ldir
        ld a,1
        ld (h_test),a
        ld hl,$c024
        ld (t_rec),hl
        ld a,LOG_PAGE
        ld (t_page),a
        ld hl,$c000
        ld (t_log),hl
.next:  ld hl,(t_count)
        ld a,h
        or l
        jr z,.done
        dec hl
        ld (t_count),hl
        nextreg $56,TEST_PAGE
        ld hl,(t_rec)
        ld a,(hl)
        ld b,a
        and 15
        push hl
        push bc
        push af                         ; the jump buffer as in play, a pass (18 ticks) at a time
        ld b,18
        call jb_frame
        pop af
        call jb_apply
        pop bc
        pop hl
        ld (h_in),a
        ld a,b                          ; bit 4: fire (the latch clears while it is up, as game_pass does)
        and $10
        ld (key_fire),a
        jr nz,.fire
        ld (g_firelatch),a
.fire:
        inc hl
        ld a,(hl)
        ld (h_half),a
        ld (h_half + 1),a
        inc hl
        ld a,(hl)
        ld (h_alt),a
        inc hl
        inc hl
        ld (t_rec),hl
        call x_wpn_test                 ; bank 0: a knife, nothing in flight (so fire always arms)
        call hero_update
        call jb_after
        call camera_follow
        ld a,(t_page)
        nextreg $56,a
        ld hl,h_vars
        ld de,(t_log)
        ld bc,H_VARS_SIZE
        ldir
        ld hl,c_x
        ld bc,4
        ldir
        ld hl,(t_log)
        ld de,32
        add hl,de
        ld a,h
        cp $e0
        jr c,.same
        ld hl,t_page
        inc (hl)
        ld hl,$c000
.same:  ld (t_log),hl
        jp .next
.done:  ld a,1
        ld (t_done),a
.stop:  jr .stop
    ENDIF

        INCLUDE "hero.asm"
        INCLUDE "music.asm"
        INCLUDE "far.asm"
        INCLUDE "sprites.asm"
        INCLUDE "smooth.asm"
        INCLUDE "engine.asm"
        INCLUDE "sfx.asm"
        INCLUDE "game.asm"
        INCLUDE "sky.asm"
        INCLUDE "pausefx.asm"
        INCLUDE "folder.asm"
        INCLUDE "frame.asm"

; ---- hero in play --------------------------------------------------------------------------------

; C = keys (000FUDLR): run the hero pass(es) due this frame. One pass per 3 frames at 50 Hz (16.7 Hz):
; add 6 a frame at 50 Hz and 5 at 60 Hz, one pass per 18.
hero_tick:
        call demo_keys                  ; (a test build's input script replaces C)
        ld a,c
        and $10
        ld (key_fire),a
        ld a,c                          ; to h_in's bits (0 up, 1 down, 2 left, 3 right): reverse the nibble
        ld b,0
        rra                             ; right out first, so it ends in bit 3
        rl b
        rra
        rl b
        rra
        rl b
        rra
        rl b
        ld a,b
        bit 5,c                         ; a pad's jump button (joy_bits): up, and the way last walked unless left
        call nz,jump_button             ; or right is held
        ld (keys_st),a
        ld a,(nr05)                     ; 6 a frame at 50 Hz, 5 at 60, for each frame since the last time (a
        and 4                           ; display frame that ran late doesn't slow the game)
        ld a,6
        jr z,.hz50
        dec a
.hz50:  ld b,a
        ld a,(elapsed)
        ld c,a
        xor a
.mul:   add a,b
        dec c
        jr nz,.mul
        push af                         ; (the jump buffer counts in the same ticks: hero.asm jb_frame)
        ld b,a
        ld a,(keys_st)
        call jb_frame
        pop af
        ld hl,tick
        add a,(hl)
        cp 36                           ; at most one pass a frame: a backlog beyond that is dropped (the game
        jr c,.add                       ; slows the same way when a pass overruns)
        ld a,18
.add:   ld (hl),a
        cp 18
        ret c
        sub 18
        ld (hl),a
        ld a,(g_hold)                   ; (held: no input)
        or a
        ld a,0
        jr z,.free
        ld (key_fire),a
        jr .held
.free:  ld a,(keys_st)
        call jb_apply                   ; (a jump pressed a little early counts now: hero.asm)
.held:  ld (h_in),a
        bit 3,a                         ; the last way walked, for fire alone on a ladder (hero.asm ladder_fire)
        jr z,.nr
        ld hl,1
        ld (h_lastdir),hl
.nr:    bit 2,a
        jr z,.nl
        ld hl,-1
        ld (h_lastdir),hl
.nl:    call game_pass
        call jb_after
        jp sm_pass                      ; (the camera's move this pass, for the smooth movement)

; A = the keys as h_in -> + up, and left / right as last walked (h_lastdir) if neither is held
jump_button:
        or UP
        ld b,a
        and LEFT | RIGHT
        ld a,b
        ret nz
        ld a,(h_lastdir + 1)
        rla
        ld a,b
        jr c,.l
        or RIGHT
        ret
.l:     or LEFT
        ret

; tx = game camera x; ty = game camera y - 32 (the extended view shows 32 more lines above and below), 0..768
hero_view:
        call sm_view                    ; HL = the camera x shown: c_x, or part way from last pass's (smooth.asm)
        ld de,(g_shake_dx)              ; (+ the guardian's screen shake, the other way at the map's edges)
        add hl,de
        bit 7,h
        jr nz,.flip
        push hl
        ld de,3777
        call cmp_signed
        pop hl
        jr c,.sx
.flip:  ld hl,(sm_vx)
        ld de,(g_shake_dx)
        or a
        sbc hl,de
.sx:    ld (tx),hl
        ld hl,(sm_vy)
        ld de,-32
        add hl,de
        bit 7,h
        jr z,.pos
        ld hl,0
.pos:   push hl
        ld de,MAXY + 1
        call cmp_signed
        pop hl
        jr c,.st
        ld hl,MAXY
.st:    ld (ty),hl
        ret

; ---- input -------------------------------------------------------------------------------

; -> A = 00JFUDLR from QAOP/SPACE and the joysticks (J: a pad's jump button), joy_start; handles T (tour), 5/6 (refresh)
keys:   ld hl,key_tab                   ; right, left, down, up, fire: the keys in key_tab (redefinable)
        ld e,0
        ld bc,$0501
.kk:    ld a,(hl)                       ; the key's row
        inc hl
        in a,($fe)
        cpl
        and (hl)                        ; its bit
        inc hl
        jr z,.kn
        ld a,e
        or c
        ld e,a
.kn:    sla c
        djnz .kk
        ld a,$fb                        ; (the T row, for the test viewer below)
        in a,($fe)
        ld d,a
.k3:    xor a
        ld (joy_start),a
        in a,($1f)                      ; joystick 1 and 2 (Kempston, or a Mega Drive pad: B fire, C and A jump)
        call joy_bits
        in a,($37)
        call joy_bits
.k4:
        IFNDEF FPROF                    ; (a timing build, smooth.asm fp_*, needs these bytes of fixed memory for its
                                        ; records, and its runs press none of these keys)
        ld a,(devflag)                  ; the rest only in the test viewer
        or a
        jp z,.k7
        ld a,(pass_pre)                 ; (and not with half a pass run, game.asm pass_early: the tour would leave it
        or a                            ; so, a new refresh rate would not finish it this frame. A frame later: T's
        jp nz,.k7                       ; press is kept, tprev as it was)
        ld a,d
        cpl
        and $10                         ; T held
        ld b,a
        ld hl,tprev
        ld a,(hl)
        ld (hl),b
        cpl
        and b
        jr z,.k5
        ld a,(touring)                  ; T pressed: toggle the tour, from the start
        xor 1
        ld (touring),a
        ld hl,tour
        ld (tourp),hl
        ld hl,0
        ld (tourn),hl
        or a                            ; the tour shows Layer 2 alone (test.py compares it with the map)
        jr z,.tof
        nextreg $15,%00010010           ; sprites off
        nextreg $6b,0                   ; tilemap (the HUD) off
        xor a                           ; and the sky gradient (colour 1 as the map's palette has it)
        ld (sky_on),a
        call sky_pass
        call sky_apply
        jr .k5
.tof:   nextreg $15,%00010011
        nextreg $6b,%10100001
.k5:    ld a,$7f                        ; M: next music mode
        in a,($fe)
        cpl
        and 4
        ld b,a
        ld hl,mprev
        ld a,(hl)
        ld (hl),b
        cpl
        and b
        jr z,.k5b
        push de
        call music_next
        pop de
.k5b:   ld a,$f7
        in a,($fe)
        and $10
        jr nz,.k6
        ld a,$05                        ; 5: 50 Hz
        call rdreg
        and %11111011
        nextreg $05,a
.k6:    ld a,$ef
        in a,($fe)
        and $10
        jr nz,.k7
        ld a,$05                        ; 6: 60 Hz
        call rdreg
        or %00000100
        nextreg $05,a
        ENDIF
.k7:    ld a,$05                        ; keep a copy (bit 2 = 60 Hz) for tests
        call rdreg
        ld (nr05),a
        ld a,e
        ret

; the tour: entries of (frames, dx, dy), frames 0 = start again
tour_step:
        ld hl,(tourn)
        ld a,h
        or l
        jr nz,.run
        ld hl,(tourp)
        ld e,(hl)
        inc hl
        ld d,(hl)
        ld a,d
        or e
        jr nz,.load
        ld hl,tour
        ld (tourp),hl
        jr tour_step
.load:  ld (tourn),de
.run:   ld hl,(tourn)
        dec hl
        ld (tourn),hl
        ld ix,(tourp)
        ld d,(ix+2)
        ld e,(ix+3)
        ld a,h
        or l
        ret nz
        ld hl,(tourp)
        ld bc,4
        add hl,bc
        ld (tourp),hl
        ret

tour:   dw 944 : db 4, 0                ; along the bottom to the right-hand end
        dw 96  : db 0, -4               ; up 384
        dw 944 : db -4, 0               ; back to the left
        dw 96  : db 0, -4               ; up to the top
        dw 472 : db 4, 2                ; diagonals
        dw 472 : db 4, -2
        dw 192 : db 0, 4                ; down to the bottom
        dw 944 : db -4, 0
        dw 0

; ---- camera ------------------------------------------------------------------------------

; D = dx, E = dy -> tx, ty moved and clamped to the level
target: push de
        ld e,d
        ld hl,(tx)
        ld bc,MAXX
        call clamp_add
        ld (tx),hl
        pop de
        ld hl,(ty)
        ld bc,MAXY
        call clamp_add
        ld (ty),hl
        ret

; HL += sign-extended E, clamped to 0 .. BC
clamp_add:
        ld a,e
        ld e,a
        rla
        sbc a,a
        ld d,a
        add hl,de
        bit 7,h
        jr z,.pos
        ld hl,0
        ret
.pos:   push hl
        or a
        sbc hl,bc
        pop hl
        ret c
        ld h,b
        ld l,c
        ret

; HL = target x: bring this buffer's columns from camx to it
move_x: ld de,(camx)
        or a
        sbc hl,de                       ; HL = target - camx
        ret z
        ld b,h
        ld c,l
        jr nc,.right
        xor a                           ; BC = camx - target
        sub c
        ld c,a
        sbc a,a
        sub b
        ld b,a
        call too_far
        jr nc,.all
        ld hl,(camx)                    ; left: target .. camx-1
        or a
        sbc hl,bc
        ld (camx),hl
        jr .cols
.right: call too_far
        jr nc,.all
        ld hl,(camx)                    ; right: camx+320 .. target+319
        push hl
        add hl,bc
        ld (camx),hl
        pop hl
        ld de,320
        add hl,de
.cols:  push bc
        push hl
        call draw_col
        pop hl
        inc hl
        pop bc
        dec bc
        ld a,b
        or c
        jr nz,.cols
        ret
.all:   ld hl,(tx)
        ld (camx),hl
        jp draw_all

; BC = column count -> carry set if under 320 (else redrawing it all is cheaper)
too_far:
        ld h,b
        ld l,c
        ld de,320
        or a
        sbc hl,de
        ret

; HL = target y: bring this buffer's rows from camy to it (after move_x, so they use camx)
move_y: ld de,(camy)
        or a
        sbc hl,de
        ret z
        jr c,.up
        ld a,h                          ; 256 or more: redraw it all
        or a
        jr nz,.all
        ld b,h
        ld c,l
        add hl,de
        ld (camy),hl
        ex de,hl
        inc h                           ; camy+256 .. target+255
        jr .rows
.up:    ld a,h                          ; -256 or less: redraw it all
        inc a
        jr nz,.all
        ld a,l
        or a
        jr z,.all
        add hl,de
        ld (camy),hl
        ex de,hl
        or a
        sbc hl,de
        ld b,h
        ld c,l
        ex de,hl                        ; target .. old-1
.rows:  push bc
        push hl
        call draw_row
        pop hl
        inc hl
        pop bc
        dec bc
        ld a,b
        or c
        jr nz,.rows
        ret
.all:   ld hl,(ty)
        ld (camy),hl
        jp draw_all

; ---- drawing -----------------------------------------------------------------------------

; HL = block number's map cell address -> MMU7 = its page, HL = $E000 + (n % 16) * 512 + c * 16 + r
; for c = (bcol), r = (rr)
block_src:
        ld a,(hl)
        ld b,a
        rrca
        rrca
        rrca
        rrca
        and 15
        add a,BLK_PAGE
        nextreg $57,a
        ld a,b
        and 15
        add a,a
        add a,$e0
        ld h,a
        ld a,(bcol)                     ; 000c4c3c2c1c0 -> c3c2c1c0 000c4
        rrca
        rrca
        rrca
        rrca
        ld e,a
        and $f0
        ld l,a
        ld a,e
        and 1
        add a,h
        ld h,a
        ld a,(rr)
        or l
        ld l,a
        ret

; HL = layer column (0-319) -> MMU6 = its page, A = $C0 + column % 32
l2_col: ld a,l
        rlca
        rlca
        rlca
        and 7
        ld b,a
        ld a,h
        add a,a
        add a,a
        add a,a
        add a,b
        ld b,a
        ld a,(l2page)
        add a,b
        nextreg $56,a
        ld a,l
        and 31
        add a,$c0
        ret

; HL = world x: draw world rows camy .. camy+255 of that column
draw_col:
        push hl
        call mod320
        call l2_col
        ld (dhi),a
        pop hl
        ld a,l
        and 31
        ld (bcol),a
        add hl,hl                       ; H = x / 32
        add hl,hl
        add hl,hl
        ld a,h
        ld (mcol),a
        ld hl,(camy)
        ld (wy),hl
        ld hl,256
        ld (rem),hl
.cell:  ld a,(wy)                       ; n = min(16 - y % 16, rem)
        and 15
        ld (rr),a
        ld b,a
        ld a,16
        sub b
        ld c,a
        ld hl,(rem)
        ld a,h
        or a
        jr nz,.nok
        ld a,l
        cp c
        jr nc,.nok
        ld c,a
.nok:   ld hl,(wy)                      ; map cell: MAP_BASE + (y & ~15) * 8 + x / 32
        ld a,l
        and $f0
        ld l,a
        add hl,hl
        add hl,hl
        add hl,hl
        ld a,(mcol)
        add a,l
        ld l,a
        ld a,h
        add a,MAP_BASE >> 8
        ld h,a
        call block_src
        ld a,(dhi)
        ld d,a
        ld a,(wy)
        ld e,a
        ld b,0
        push bc
        ldir
        pop bc
        ld hl,(wy)
        add hl,bc
        ld (wy),hl
        ld hl,(rem)
        or a
        sbc hl,bc
        ld (rem),hl
        ld a,h
        or l
        jr nz,.cell
        ret

; HL = world y: draw world columns camx .. camx+319 of that row
draw_row:
        ld (wy),hl
        ld a,l
        ld (dlo),a
        and 15
        ld (rr),a
        ld a,l
        and $f0
        ld l,a
        add hl,hl
        add hl,hl
        add hl,hl
        ld a,h
        add a,MAP_BASE >> 8
        ld h,a
        ld (mrow),hl
        ld hl,(camx)
        ld (wx),hl
        call mod320
        ld (lcol),hl
        ld hl,320
        ld (rem),hl
.seg:   ld a,(wx)                       ; n = min(32 - x % 32, rem)
        and 31
        ld (bcol),a
        ld b,a
        ld a,32
        sub b
        ld c,a
        ld hl,(rem)
        ld a,h
        or a
        jr nz,.nok
        ld a,l
        cp c
        jr nc,.nok
        ld c,a
.nok:   ld hl,(wx)
        add hl,hl
        add hl,hl
        add hl,hl
        ld a,h                          ; x / 32
        ld hl,(mrow)
        add a,l
        ld l,a
        push bc
        call block_src
        push hl
        ld hl,(lcol)
        call l2_col
        ld d,a
        ld a,(dlo)
        ld e,a
        pop hl
        pop bc
        ld b,c
.px:    ld a,(hl)
        ld (de),a
        inc d
        add hl,16
        djnz .px
        ld b,0
        ld hl,(wx)
        add hl,bc
        ld (wx),hl
        ld hl,(lcol)
        add hl,bc
        ld de,320
        or a
        sbc hl,de
        jr nc,.wrap
        add hl,de
.wrap:  ld (lcol),hl
        ld hl,(rem)
        or a
        sbc hl,bc
        ld (rem),hl
        ld a,h
        or l
        jr nz,.seg
        ret

; ---- state -------------------------------------------------------------------------------

camx:   dw 0                    ; camera of the buffer being drawn
camy:   dw 0
tx:     dw 0                    ; camera wanted this frame
ty:     dw 0
shownx: dw 0                    ; camera of the buffer on screen
showny: dw 0
bufcam: dw 0, 0, 0, 0           ; camera each buffer was last drawn at
buf:    db 0                    ; buffer to draw next
l2page: db 0                    ; its first 8K page
frames: dw 0
line0:  db 0
    IFDEF HEROTEST
t_count: dw 0
t_rec:  dw 0
t_log:  dw 0
t_page: db 0
t_done: db 0
    ENDIF
tick:   db 0                    ; hero pass accumulator (18 per pass)
keys_st: db 0
herof:  db 9                    ; frame (state table value)
nr05:   db 0
worklines: db 0
touring: db 0
tprev:  db 0
tourp:  dw tour
tourn:  dw 0
wx:     dw 0
wy:     dw 0
lcol:   dw 0
rem:    dw 0
mrow:   dw 0
mcol:   db 0
bcol:   db 0
rr:     db 0
dhi:    db 0
dlo:    db 0

; the game's display: layers, palettes, both buffers drawn at the current view, Layer 2 on (also after the
; options screen, which uses the same buffers)
game_screen:
        call sky_stop                   ; (the copper writes palette entries: off while these are set)
        ld a,MAP_PAGE                   ; the map in MMU3 (stubs restore it after banked calls)
        call set_p3
        nextreg $70,%00010000           ; Layer 2 320x256x8
        nextreg $1c,1                   ; reset the Layer 2 clip index
        nextreg $18,0                   ; clip x1, x2 (halved in 320 mode), y1, y2
        nextreg $18,159
        nextreg $18,0
        nextreg $18,255
        nextreg $14,$e2                 ; global transparency: $E2, no level's colour (ST colour $707, the sky ramps' top, is $E3)
        nextreg $4a,0                   ; the fallback (the HDMI frame round the picture) black; sfx.asm's flashes light it
        ld a,$68
        call rdreg
        or $80                          ; ULA off
        nextreg $68,a
        nextreg $15,%00010010           ; sprites and the HUD off, Layer 2 black while both buffers are redrawn
        nextreg $6b,0                   ; (so a level change never shows a half-drawn screen)
        nextreg $43,%00010000
        nextreg $40,0
        ld b,32
.blk:   nextreg $44,0
        djnz .blk
        call sm_reset                   ; (smooth movement: nothing glides onto a new screen)
        call hero_view                  ; the view from the camera
        call hero_frame
        ld (herof),a
        xor a
        call fill_buffer
        ld bc,$0a00                     ; buffer 1: a copy of buffer 0 (3 frames, not the 13 of drawing it)
.cp:    ld a,c
        add a,L2_BANK0 * 2
        nextreg $56,a
        ld a,c
        add a,L2_BANK1 * 2
        nextreg $57,a
        push bc
        ld hl,$c000
        ld de,$e000
        ld bc,$2000
        ldir
        pop bc
        inc c
        djnz .cp
        ld hl,(bufcam)
        ld (bufcam + 4),hl
        ld hl,(bufcam + 2)
        ld (bufcam + 6),hl
        nextreg $43,%00010000           ; edit the first Layer 2 palette, auto-increment
        nextreg $40,0
        ld hl,pal
        ld b,32
.pal:   ld a,(hl)
        inc hl
        nextreg $44,a
        djnz .pal
        nextreg $43,%00100000           ; the same 16 colours for the sprites
        nextreg $40,0
        ld hl,pal
        ld b,32
.spal:  ld a,(hl)
        inc hl
        nextreg $44,a
        djnz .spal
        nextreg $4b,0                   ; sprite colour 0 is transparent
        nextreg $15,%00010011           ; sprites on, over the border too; layers U (the HUD), S, L2: the HUD in front of
                                        ; everything (the order is per line, not per sprite: a moving block over the
                                        ; score too, with sprites in front)
        nextreg $12,L2_BANK0
        call set_scroll
        ld hl,(tx)                      ; what is on screen now (the overlays draw relative to it)
        ld (shownx),hl
        ld hl,(ty)
        ld (showny),hl
        ld bc,$123b
        ld a,2                          ; Layer 2 visible
        out (c),a
        call x_hud_init                 ; the HUD on the tilemap
        call sky_pass                   ; the sky gradient's copper list (built now: the display is being set up)
        call sky_apply
        ld a,1                          ; draw into buffer 1 next
        ld (buf),a
        ret

pprev:  db 1


; A = a joystick port (000FUDLR, bit 4 = B on a Mega Drive pad; bit 5 C, a Kempston's second button; MD mode
; only: bit 6 A, 7 START): directions and fire into E's bits, C or A as bit 5 (jump), START into joy_start ($10);
; $FF = nothing there
joy_bits:
        cp $ff
        ret z
        ld c,a
        and $1f
        or e
        ld e,a
        ld a,c
        and $60
        jr z,.st
        set 5,e
.st:    bit 7,c
        ret z
        ld a,$10
        ld (joy_start),a
        ret

joy_start: db 0                     ; $10: a pad's START held (the main loop opens the options, as H)

; IM2 vectors (NR $C0 base 0): index 3 = CTC 0, 11 = ULA frame; the rest just return
frame_isr:
        push af
        ld a,(frame_flag)
        inc a
        ld (frame_flag),a
        call ring_watch                 ; (a job too long without feeding the music: music.asm)
        IFDEF FPROF
        push hl
        ld hl,(smp_tick)
        ld (fp_irq),hl
        pop hl
        ENDIF
        pop af
        ei
        reti

other_isr:
        ei
        reti

frame_flag: db 0                    ; frame interrupts since the main loop last looked
elapsed:    db 1
lost:       dw 0
nex_h:      db $ff                  ; the .nex, left open by the loader (build.py: its V1.2 file handle; suspend.asm)

; settings (gods.cfg: mus_set, then these 6, then cur_level), read by the game in any page
opt_sfx:    db 1
opt_hz:     db 0
opt_noflash: db 0                   ; 1: the frame round the picture never flashes (BORDER FLASH OFF; frame.asm)
cheat_energy: db 0
cheat_lives: db 0
cheat_weapons: db 0
cur_level:  db 0
sus_go:     db 0                    ; the front end chose CONTINUE QUEST (suspend.asm)
key_tab:    db $df, 1, $df, 2, $fd, 1, $fb, 1, $7f, 1     ; (row, bit) for right, left, down, up, fire: P O A Q SPACE

        ASSERT $ <= $bf00
        DS $bf00 - $, 0                 ; pad to the table (ORG would not pad the output)
im2_table:
        dw other_isr, other_isr, other_isr, ctc_isr, other_isr, other_isr, other_isr, other_isr
        dw other_isr, other_isr, other_isr, frame_isr, other_isr, other_isr, other_isr, other_isr

        ASSERT $ <= $c000

        SAVEBIN "build/viewer.bin", $8000, $4000

; ---- banked code (MMU3 at $6000; far.asm has the stubs the fixed code calls) ------------------------------
        MMU 3, PG_FRONT, $6000
        INCLUDE "intro.asm"
        INCLUDE "levels.asm"
        INCLUDE "keeper.asm"
        INCLUDE "options.asm"
        INCLUDE "suspend.asm"
        INCLUDE "attract.asm"
        ASSERT $ <= $8000
        SAVEDEV "build/page80.bin", PG_FRONT, 0, $2000

        MMU 3, PG_LOGIC, $6000
        INCLUDE "logic.asm"
        INCLUDE "walls.asm"
        INCLUDE "smmatch.asm"
        INCLUDE "skyb.asm"
        ASSERT $ <= $8000
        SAVEDEV "build/page79.bin", PG_LOGIC, 0, $2000

        MMU 3, PG_ITEMS, $6000
        INCLUDE "items.asm"
        INCLUDE "familiar.asm"
        INCLUDE "pzfx.asm"
        ASSERT $ <= $8000
        SAVEDEV "build/page81.bin", PG_ITEMS, 0, $2000

        MMU 3, PG_WEAPONS, $6000
        INCLUDE "weapons.asm"
        ASSERT $ <= $8000
        SAVEDEV "build/page82.bin", PG_WEAPONS, 0, $2000

        MMU 3, PG_MON, $6000
        INCLUDE "monsters.asm"
        INCLUDE "sprcache.asm"
        ASSERT $ <= $8000
        SAVEDEV "build/page83.bin", PG_MON, 0, $2000

        MMU 3, PG_WAVES, $6000
        INCLUDE "waves.asm"
        INCLUDE "sprtrace.asm"
        INCLUDE "snake.asm"
        ASSERT $ <= $8000
        SAVEDEV "build/page84.bin", PG_WAVES, 0, $2000

        MMU 3, PG_WAVES2, $6000
        INCLUDE "waves2.asm"
ver_text:   db "Gods - Fogjaw Edition ", VER_FULL, 0    ; (not read by the game: which build a gods.nex is)
        ASSERT $ <= $8000
        SAVEDEV "build/page95.bin", PG_WAVES2, 0, $2000

        MMU 6, WD_PAGE, $c000                   ; page 15: the waves' state, shared helpers and path search (MMU6)
        INCLUDE "waves3.asm"
        ASSERT $ <= $e000
        SAVEDEV "build/page15.bin", WD_PAGE, 0, $2000

        MMU 3, PG_GUARD, $6000
        INCLUDE "guardian.asm"
        ASSERT $ <= $8000
        SAVEDEV "build/page85.bin", PG_GUARD, 0, $2000

        MMU 3, PG_FRONT2, $6000
        INCLUDE "front2.asm"
        INCLUDE "ending.asm"
        ASSERT $ <= $8000
        SAVEDEV "build/page62.bin", PG_FRONT2, 0, $2000

        MMU 3, PG_HUD, $6000
        INCLUDE "hud.asm"
        INCLUDE "guardian2.asm"
        INCLUDE "pause.asm"
        ASSERT $ <= $8000
        SAVEDEV "build/page8.bin", PG_HUD, 0, $2000
