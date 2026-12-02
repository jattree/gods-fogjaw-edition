; The ending's payoff screen (page 62, with front2.asm's library frlib.asm). Entry point through a far.asm stub:
; x_payoff_show. It needs interrupts on, keeps the music going and leaves the playfield to be redrawn (game_screen)
; by the caller. (No LOADING LEVEL n screen: the SD card loads a level at once.)

; the payoff: payoff.pi1 faded in, "The way to mount olympus lies open ..." through the message bar, then
; "So what will you do with this gift? ..." until fire; faded out
payoff_show:
        ld ix,p_payoff
        call fl_screen
        ret c
        xor a
        call fl_fade
        call x_hud_bar                  ; the HUD's message bar alone, over the picture
        ld hl,t_pay1
        call .msg
.m1:    call .pass
        ld a,(msg_prio)                 ; until it has scrolled off
        or a
        jr nz,.m1
        ld hl,t_pay2
        call .msg
        call fl_sync
.m2:    call .pass
        call fl_edges
        and 16
        jr z,.m2
        ld a,1
        jp fl_fade
.msg:   xor a
        ld (msg_prio),a
        dec a
        jp msg_post
.pass:  ld b,3                          ; a pass: 3 frames (the bar's scroll on each), then the bar
.f:     push bc
        ld b,1
        call fl_waitn
        call x_hud_frame
        pop bc
        djnz .f
        jp x_hud_msg

p_payoff:   db "data/payoff.gsc", 0
