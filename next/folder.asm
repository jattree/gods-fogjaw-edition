; The game's folder. Every file is opened by a path relative to the current folder ("data/lev1a.gld", "music/...";
; where other comments say /gods/... they mean this folder). The Browser starts gods.nex in its own folder, so the game
; can sit anywhere (/games/Next/gods ...). gods_find, once at start: if the current folder doesn't hold the game's
; data, /gods is tried (an autoexec's ".nexload /gods/gods.nex", the JNEXT test images); with neither, a message on
; the ULA screen in the ROM's font and the game stops (dev builds carry on at /gods).

F_CHDIR     equ $a9

gods_find:
        call .try
        ret nc
        ld ix,gods_root
        ld a,'*'
        rst $08
        db F_CHDIR
        call .try
        ret nc
        ld a,(devflag)
        or a
        ret nz
        jp gods_missing
.try:   ld ix,gods_probe                ; NC if data/lev1a.gld opens
        ld a,'*'
        ld b,FA_READ
        rst $08
        db F_OPEN
        ret c
        rst $08
        db F_CLOSE
        or a
        ret

; the files aren't there: say so on the ULA screen and stop
gods_missing:
        di
        ld sp,$c000                     ; (STACK_TOP is the attributes' end: into the IM2 table, not needed from here)
        nextreg $52,10                  ; bank 5 at $4000 (the ULA screen)
        nextreg $53,11
        nextreg $50,$ff                 ; the ROM at $0000, the 48K BASIC one (its font at $3D00)
        nextreg $51,$ff
        ld bc,$1ffd
        ld a,4
        out (c),a
        ld bc,$7ffd
        ld a,$10
        out (c),a
        nextreg $68,0                   ; the ULA on, the tilemap, sprites and Layer 2 off
        nextreg $6b,0
        nextreg $15,0
        ld bc,$123b
        xor a
        out (c),a
        out ($fe),a                     ; a black border
        ld hl,$4000
        ld de,$4001
        ld bc,$1800
        ld (hl),a
        ldir
        ld (hl),$47                     ; bright white on black
        ld bc,$02ff
        ldir
        ld hl,gm_text
.line:  ld a,(hl)                       ; row, column, text, 0; $FF ends
        cp $ff
        jr z,.stop
        inc hl
        ld d,a                          ; DE = the screen address of the row's first character
        and $18
        or $40
        ld b,a
        ld a,d
        and 7
        rrca
        rrca
        rrca
        or (hl)
        inc hl
        ld e,a
        ld d,b
.ch:    ld a,(hl)
        inc hl
        or a
        jr z,.line
        push hl
        push de
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        ld bc,$3d00 - 32 * 8
        add hl,bc
        ld b,8
.px:    ld a,(hl)
        ld (de),a
        inc hl
        inc d
        djnz .px
        pop de
        pop hl
        inc e
        jr .ch
.stop:  jr .stop

gods_root:  db "/gods", 0
gods_probe: db "data/lev1a.gld", 0
gm_text:    db 2, 1, "Gods - Fogjaw Edition", 0
            db 5, 1, "The game's files are not here.", 0
            db 7, 1, "Keep the gods folder whole", 0
            db 8, 1, "(gods.nex with data, music and", 0
            db 9, 1, "the .gin files beside it) and", 0
            db 10, 1, "start gods.nex in it from the", 0
            db 11, 1, "Browser, or copy the folder to", 0
            db 12, 1, "the SD card as /gods.", 0
            db 15, 1, "Reset the Next to leave.", 0
            db $ff
