; Fixed-memory parts of the pause (pause.asm, page PG_HUD) and the attract demo (attract.asm, page PG_FRONT): the
; pause keys, the main loop's checks and the way back to the menu from the demo.

; the pause keys, in this one routine so other input code can find and change them: A = 1 (NZ) while one is held,
; else 0 (Z). ENTER (unless a control key has been redefined to it) or BREAK (CAPS SHIFT + SPACE). (A Mega Drive
; pad's START is the options screen's, with H: viewer.asm.) HL, B lost
pause_key:
        ld a,$fe                        ; CAPS SHIFT ...
        in a,($fe)
        rra
        jr c,.ent
        ld a,$7f                        ; ... + SPACE
        in a,($fe)
        rra
        jr nc,.yes
.ent:   ld a,$bf                        ; ENTER
        in a,($fe)
        rra
        jr c,.no
        ld hl,key_tab                   ; (not when it is one of the control keys)
        ld b,5
.k:     ld a,(hl)
        inc hl
        cp $bf
        jr nz,.kn
        bit 0,(hl)
        jr nz,.no
.kn:    inc hl
        djnz .k
.yes:   ld a,1
        or a
        ret
.no:    xor a
        ret

; the main loop, each frame: a new press of a pause key pauses (pause.asm)
pause_check:
        call pause_key
        ld hl,pzprev
        cp (hl)
        ld (hl),a
        ret z
        or a
        ret z
        jp x_pause

; the main loop, each frame of the attract demo: a key, a joystick, or the script's end -> the menu
att_frame:
        xor a                           ; (every keyboard row)
        in a,($fe)
        cpl
        and $1f
        jr nz,att_end
        in a,($1f)
        call att_joy
        in a,($37)
        call att_joy
        ld a,(demoflag)                 ; (demo_keys clears it at the script's end)
        or a
        ret nz
; the attract demo over (also engine.asm after_pass, on a screen the game would show): the settings back, to the menu
att_end:
        call sfx_quiet
        call sky_stop
        call x_att_stop
        jp boot
att_joy:
        cp $ff
        ret z
        or a
        ret z
        pop af
        jr att_end

pzprev:     db 1                        ; a pause key held last frame (hud_init sets it: a key held into play is no press)
pz_on:      db 0                        ; paused: the copper's list leaves the layer order alone (sky.asm bar_list)
attract:    db 0                        ; the attract demo is playing (attract.asm)
att_save:   ds 4                        ; the settings it plays without (cheats, start level), put back after
