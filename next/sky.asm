; The copper's list: the sky gradient and the message bar's colours. This is the fixed part (what the main loop, the
; HUD, the pause and the screens call, and the state they read); the list itself is built and patched by skyb.asm in
; page 79 (PG_LOGIC), through far stubs.
;
; The sky: a raster on colour 1, as the original's. Colour 1 is the sky (no
; sprite uses it), and each level's .map header has a ramp for it (n colours, h lines a band: world 1 black to blue to
; white, world 2 greens, world 3 black to blue to cyan to white, world 4 reds). When the sky is on and no guardian fight
; runs, colour 1 steps down the ramp: ramp 0 from the top to line 2h - 1, ramp k from line h(k+1) (k = 1 .. n-2),
; ramp n-1 on line 191 only (then the original's HUD). Otherwise ramp 0 for the whole frame. Actions 11/12 switch it
; (sky_on), and it is on at each level start. make_bundle.py puts the ramp in page 1 at +$0300 (n, h, then n
; NR $44 pairs).
;
; The message bar: the original's bar is 8 lines of its 8x8 font (one colour) on one background colour, and both
; change on each line (ST colours): text $320 $532 $754 $765 $754 $532 $320, background $010 $021 $030 $041
; $030 $021 $010, a copper tube, the text faded in and out over 10 steps (scaling the table's text half). Here
; the bar's text is the HUD tilemap's colour 14 and its background 13; on the bar's lines only the bar is on the
; tilemap, so the copper sets both on each line and puts 14 (the HUD's graphics use it) back after the last.
; Next additions: a glint (a band of light down the 8 lines every GLINT_T frames, the text and the tube both lit), and
; a long text scrolls a pixel a frame by the tilemap's X scroll on the bar's lines only (hud.asm hud_frame).
;
; The list's shape (its topology: the sky on or off, the ramp, the bar's line) changes rarely; its values (the bar's
; fade and glint, its scroll) change every frame or two. So the list is built only when the shape changes, and the
; values are written into the running list: the copper keeps running when NR $62 is written with the mode it has
; (skyb.asm sb_patch, sky_sx below). A build stops the copper, so it is done only while the copper has nothing left
; to do this frame and can be restarted before its first change; when the main loop is late (an overrun frame) the
; build waits, and the old list, complete, shows another frame (skyb.asm sb_build).

SKY_RAMP    equ $c300                   ; (page LT_ALF + 1 in MMU6)
GLINT_T     equ 100                     ; the bar's glint: a band of light down its 8 lines every 100 frames

; each pass, and from game_screen and the pause: the list again if the sky or the bar's place changed
sky_pass:
        ld a,(g_guardian)
        or a
        ld a,0
        jr nz,.g
        ld a,(sky_on)
.g:     ld (cop_want),a
        ld hl,cop_want                  ; (cop_want, g_bar_line: 3 bytes, as cop_shown)
        ld de,cop_shown
        ld b,3
.cmp:   ld a,(de)
        cp (hl)
        jr nz,.new
        inc hl
        inc de
        djnz .cmp
        ret
.new:   ld a,1                          ; (built by sky_apply just after a frame interrupt)
        ld (cop_dirty),a
        ret

; just after the frame interrupt (the main loop; the pause; game_screen): the glint's frame, then the list built
; again if its shape changed (or the copper is stopped), else the bar's colours written into it if they changed
sky_apply:
        ld a,(bar_live)                 ; a message up: the glint's frame
        or a
        jr z,.d
        ld hl,bar_ph
        ld a,(hl)
        inc a
        cp GLINT_T
        jr c,.p
        xor a
.p:     ld (hl),a
.d:     ld a,(bar_ph)                   ; the glint's key: 0-9 while the band (line key - 1) lights a bar line,
        cp 24                           ; $FF when it lights none (bar_ph 0-1 and 22-99)
        jr nc,.none
        srl a
        dec a
        cp 10
        jr c,.k
.none:  ld a,$ff
.k:     ld (cop_key),a
        ld a,(cop_shown)
        inc a
        jp z,x_sky_build                ; (the copper stopped)
        ld a,(cop_dirty)
        or a
        jp nz,x_sky_build
        ld hl,(bar_sx)                  ; the bar's scroll set back (hud.asm hud_sx0, the pause) without sky_sx
        ld de,(cop_sxv)
        or a
        sbc hl,de
        call nz,sky_sx
        ld hl,cop_vs                    ; the fade and key the list has
        ld a,(msg_fade)
        cp (hl)
        jp nz,x_sky_patch
        inc hl
        ld a,(cop_key)
        cp (hl)
        jp nz,x_sky_patch
        ret

; each frame a long message scrolls (hud.asm hud_frame): the bar's X scroll written into the running list (the
; same mode written to NR $62 doesn't restart the copper), not the whole list again: rebuilding stops the copper,
; and late in a frame that left the sky on one band's colour
sky_sx:
        ld a,(cop_shown)                ; (the copper stopped: nothing)
        inc a
        ret z
        ld hl,(cop_sxa)
        ld a,h
        inc a
        ret z
        ld a,l
        nextreg $61,a
        ld a,h
        or %11000000
        nextreg $62,a
        ld hl,(bar_sx)
        ld (cop_sxv),hl
        ld a,h
        nextreg $60,a
        nextreg $60,$30
        ld a,l
        nextreg $60,a
        ret

; before anything else writes palettes (screens, options): the copper off; game_screen starts it again
sky_stop:
        nextreg $62,0
        ld a,$ff
        ld (cop_shown),a
        push hl                         ; it may have stopped part way down a frame: colour 1 back to the ramp's
        nextreg $43,%00010000           ; first (the sky's top) and the tilemap's colour 14 to the palette's
        nextreg $40,1
        ld hl,(cop_r0)
        ld a,l
        nextreg $44,a
        ld a,h
        nextreg $44,a
        nextreg $43,%00110000
        nextreg $40,14
        ld hl,pal + 28
        ld a,(hl)
        nextreg $44,a
        inc hl
        ld a,(hl)
        nextreg $44,a
        pop hl
        ret

sky_on:     db 1
cop_want:   db 0                        ; the list's shape wanted: sky (1/0), then the bar's line (g_bar_line)
g_bar_line: dw 194                      ; the bar's top, copper line (hud.asm sets it)
cop_shown:  db $ff, 0, 0                ; the shape the copper shows ($FF: stopped, to be built)
msg_fade:   db 10                       ; the bar's text 0-10 (hud.asm)
cop_key:    db $ff                      ; the glint's key now (sky_apply)
cop_vs:     ds 2                        ; the fade and glint key the running list has
cop_sxa:    dw $ffff                    ; the copper address of the bar's NR $2F value ($FFFF: none)
cop_sxv:    dw 0                        ; and the value there
cop_dirty:  db 0                        ; the shape changed: build (skyb.asm, when it is safe)
bar_live:   db 0                        ; a message on the bar (hud.asm)
bar_ph:     db 0                        ; the glint's frame, 0 .. GLINT_T - 1
bar_sx:     dw 0                        ; the bar's X scroll 0-319 (hud.asm hud_frame)
cop_r0:     dw 0                        ; colour 1 at the frame's top (the ramp's first)

    IFDEF LATETEST
; test builds (-DLATETEST): the main loop made late on the frames whose count & lt_mask is 0 (lt_mask 0: every
; frame; $FF: none), held until the raster reaches line lt_line (the sky's bands), with a build wanted (lt_dirty): it
; must wait for a safe frame, and the old list show meanwhile. sky_pass each frame (the tour runs no passes)
late_test:
        call sky_pass
        ld a,(lt_mask)
        cp $ff
        ret z
        ld hl,frames
        and (hl)
        ret nz
        ld a,(lt_dirty)
        ld (cop_dirty),a
.w:     ld a,$1e
        call rdreg
        ld h,a
        ld a,$1f
        call rdreg
        ld l,a
        ld de,(lt_line)
        or a
        sbc hl,de
        jr c,.w
        ld de,8                         ; (not past it by more than 8: a frame's lines go round)
        sbc hl,de
        jr nc,.w
        ret
lt_mask:    db 31
lt_dirty:   db 1                        ; 1: a build wanted on those frames (0: only late)
lt_line:    dw 100
    ENDIF
