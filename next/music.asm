; Music: a soundtrack streamed from the SD card, /gods/music/<set>/<role>.gms
; (sdstream.asm). Sets: 1 Amiga (its intro song; the rest from Roland), 2 Roland (LAPC-I), 3 SNES, 4 Mega Drive;
; 0 = off. A track a set does not have is taken from the Roland set. Every set uses the same role names
; (title, menu, world1-4, shop, boss, jingles), so the game asks for a role and the set picks the folder.
; M cycles the sets. (The Roland set is rendered on an emulated LAPC-I, which the music was written for; an MT-32
; drops five of its drum sounds.)
;
; Samples: 8-bit unsigned at 15625 Hz. CTC channel 0 interrupts at 28 MHz / 16 / 112 = 15625 Hz (hardware IM2, the
; vector table in viewer.asm) and ctc_isr writes the next byte of RING (4 KB at $4000, bank 5, always mapped), at the
; music volume (MVOL_TAB), plus the sound effect's byte, to the four DACs; each frame the main loop refills the ring behind
; the ISR's read pointer (but for a frame that finishes a pass begun the frame before: the next frame's read covers
; both). (A DMA version with the prescaler stalled on JNEXT 0.98.34: the address read-back returned $FF
; and no bytes moved.)
;
; Stereo: DACs A and B sum to the left speaker, C and D to the right. The music goes to all four (centred, as loud as
; before: both DACs of a side, +6 dB). The effect is panned (sfx.asm sfx_pan, by where its source is in the view, when
; it starts) by which DACs get music + effect and which the music alone: 2 + 2 centred, 2 + 1 / 1 + 2 to a side, 2 + 0 /
; 0 + 2 hard to a side. ctc_pan jumps to the output for the pan (no multiply; centred is the old two OUTs). The
; per-DAC ports are Soundrive mode 1's ($1F A, $0F B, $4F C, $5F D: NR $84 bit 1), which music_init makes sure are on,
; with SpecDrum $DF (A+D) and GS Covox $B3 (B+C).

RING        equ $4000                   ; bank 5's ULA screen (the ULA is off)
RING_MASK   equ $0fff
CTC0        equ $183b
CTC_TC      equ 112                 ; 28 MHz / 16 / 112 = 15625 Hz
DAC_PORT    equ $df                 ; DACs A (left) and D (right)
DAC_PORT2   equ $b3                 ; DACs B (left) and C (right): each side sums two DACs, so write both (+6 dB)
DAC_A       equ $1f                 ; one DAC each (Soundrive mode 1): A, B left; C, D right
DAC_B       equ $0f
DAC_C       equ $4f
DAC_D       equ $5f
MVOL_TAB    equ $5100               ; the music at its volume: 256 bytes, unsigned -> signed (bank 5, far under the stack)
SVOL_TAB    equ $5200               ; the effects at theirs: signed -> signed (sfx_frame applies it)
MUS_SETS    equ 5                   ; 0 off + four soundtracks
MUS_ROLAND  equ 2

music_init:
        ld a,$08
        call rdreg
        or %00001010                    ; TurboSound and the 8-bit DACs on
        nextreg $08,a
        ld a,$84                        ; their ports: SpecDrum $DF (bit 7), GS Covox $B3 (6), Soundrive 1 (1) (all on
        call rdreg                      ; after a reset; made sure of)
        or %11000010
        nextreg $84,a
        call vol_set
        call ay_silence
        ld hl,SFX_RING                  ; no effect
        ld de,SFX_RING + 1
        ld bc,255
        ld (hl),0
        ldir
        call stream_stop                ; silence in the ring, and the sample interrupt running from now on
        ld hl,RING
        ld (ring_w),hl
        ld (ring_r),hl
        call ctc_start
        call mus_probe
        ld a,(music_default)
        ; fall through

; A = soundtrack (0 off): stop what is playing, then start the current role from that set's folder
music_set:
        ld (mus_set),a
        ld (mus_was),a
        call sd_stop
        ld a,(mus_set)
        or a
        ret z
        call mus_open
        ret nc
        ld a,MUS_ROLAND                 ; not in this set: the Roland one
        ; fall through

; A = set: open /gods/music/<set>/<role>.gms and start it (carry if it is not there)
mus_open:
        call mus_name
        jp sd_play

; A = set -> HL = mus_path, "music/" + the set's folder + "/" + role + ".gms"
mus_name:
        add a,a                         ; DE = the set's folder name
        ld e,a
        ld d,0
        ld hl,set_dirs - 2
        add hl,de
        ld e,(hl)
        inc hl
        ld d,(hl)
        ld hl,mus_path                  ; "music/" + folder + "/" + role + ".gms"
        ld bc,music_root
        call str_cat
        ld b,d
        ld c,e
        call str_cat
        ld (hl),'/'
        inc hl
        ld bc,(mus_role)
        call str_cat
        ld bc,gms_ext
        call str_cat
        ld (hl),0
        ld hl,mus_path
        ret

; Which soundtracks are on the card (the patcher route installs only those the player has the originals for):
; mus_have bit n is set when set n's title.gms opens (bit 0, music off, always). The picker lists the installed
; ones in order (scripts/picker_make.py draws the same list), and the options' MUSIC and the M key step over the rest.
mus_probe:
        ld hl,(mus_role)
        push hl
        ld hl,role_title
        ld (mus_role),hl
        ld a,1
        ld (mus_have),a
        ld a,MUS_SETS - 1
.set:   push af
        call mus_name
        push hl
        pop ix
        ld a,'*'
        ld b,FA_READ
        rst $08
        db F_OPEN
        jr c,.no
        rst $08
        db F_CLOSE
        pop af
        push af
        ld b,a
        ld a,1
.bit:   add a,a
        djnz .bit
        ld hl,mus_have
        or (hl)
        ld (hl),a
.no:    pop af
        dec a
        jr nz,.set
        pop hl
        ld (mus_role),hl
        ret

; A = set -> carry if it is installed (A, BC, DE, HL kept)
mus_has:
        push bc
        ld c,a
        ld b,a
        inc b
        ld a,(mus_have)
.r:     rrca
        djnz .r
        ld a,c
        pop bc
        ret

; A = picker row -> A = the soundtrack on it (the row-th installed one), 0 if there is none
mus_of_row:
        ld c,a
        inc c
        xor a
.s:     inc a
        cp MUS_SETS
        jr nc,.none
        call mus_has
        jr nc,.s
        dec c
        jr nz,.s
        ret
.none:  xor a
        ret

; the picker's first row -> A: the saved soundtrack's if it is installed, else the first installed one (mus_set set
; to it); carry (and mus_set 0) when none is
mus_first:
        ld a,(mus_set)
        or a
        jr z,.first
        call mus_has
        jr nc,.first
        ld b,a                          ; its row: the installed sets below it
        ld c,0
.c:     dec b
        jr z,.r
        ld a,b
        call mus_has
        jr nc,.c
        inc c
        jr .c
.r:     ld a,c
        or a
        ret
.first: xor a
        call mus_of_row
        ld (mus_set),a
        cp 1
        ld a,0
        ret

; the options' MUSIC line has moved mus_set one on or back from mus_was: on past the soundtracks that aren't
; installed, the same way, and play it
mus_opt:
        ld a,(mus_was)
        ld hl,mus_set
        sub (hl)                        ; old - new: 1 (mod 5) when it went back
        jr nc,.m
        add a,MUS_SETS
.m:     ld c,1
        cp c
        jr nz,.t0
        ld c,-1
.t0:    ld a,(hl)
.t:     call mus_has
        jr c,.ok
        add a,c
        cp MUS_SETS
        jr c,.t
        xor a                           ; past the last: off; before off: the last
        bit 7,c
        jr z,.t
        ld a,MUS_SETS - 1
        jr .t
.ok:    ld (hl),a
        jp music_set

; copy the zero-terminated string at BC to HL (HL left after it, no terminator written)
str_cat:
        ld a,(bc)
        or a
        ret z
        ld (hl),a
        inc hl
        inc bc
        jr str_cat

; before each read from the SD card in a load (intro.asm in_read, levels.asm lv_read, frlib.asm fl_read): both
; rings topped up, so a load of many reads with no frames between them doesn't run the music dry. Every register and
; MMU7 kept
mus_feed:
        push af
        xor a
        ld (mus_fed),a
        push bc
        push de
        push hl
        push ix
        ld a,$57
        call rdreg
        push af
        call sfx_frame                  ; (maps the effects' page in MMU7)
        pop af
        nextreg $57,a
        ld a,(mus_on)
        or a
        call nz,sd_frame
        pop ix
        pop hl
        pop de
        pop bc
        pop af
        ret

; From the frame interrupt (viewer.asm frame_isr): frames since the rings were last fed (music_frame, mus_feed). A
; job that goes on longer than the music's ring lasts (0.26 s, 13 frames) without feeding it would have the sample
; interrupt play the ring's old samples again (heard as a stutter): at 12 frames both rings are made silent instead,
; once, and the music comes back when feeding does. (A check in the sample interrupt itself cost 4% of a frame.)
ring_watch:
        ld a,(mus_fed)
        inc a
        ret z                           ; (255: silenced already)
        ld (mus_fed),a
        cp 12
        ret nz
        push hl
        push de
        push bc
        ld hl,RING
        ld de,RING + 1
        ld bc,RING_MASK
        ld (hl),$80
        ldir
        ld hl,SFX_RING
        ld de,SFX_RING + 1
        ld bc,255
        ld (hl),0
        ldir
        xor a                           ; (and the effect byte the sample interrupt holds)
        ld (ctc_fx + 1),a
        IFDEF RINGTEST
        ld hl,(ring_under)
        inc hl
        ld (ring_under),hl
        ENDIF
        pop bc
        pop de
        pop hl
        ld a,$fe                        ; (counts on to 255 and stops)
        ld (mus_fed),a
        ret

; once per frame: the sound effect's ring, and the music's from the SD card while a track plays
music_frame:
        ld a,(pass_pre)                 ; a pass's own frame (game.asm pass_early) leaves the card alone: the ring
        or a                            ; holds 13 frames and the next frame reads for both. mus_fed counts on
        jr nz,.fx                       ; then; any other frame: fed, the frame interrupt's count back to 0
        ld (mus_fed),a                  ; (ring_watch), before the effects' ring is written
.fx:    call fx_frame                   ; (the frame's flash fading: frame.asm)
        call sfx_frame
        ld a,(pass_pre)
        or a
        ret nz
        ld a,(mus_on)
        or a
        ret z
        jp sd_frame

; next soundtrack (the M key)
music_next:
        ld a,(mus_set)
.n:     inc a
        cp MUS_SETS
        jr c,.ok
        xor a
.ok:    call mus_has
        jr nc,.n
        jp music_set

ay_silence:
        ld a,$ff
.chip:  ld bc,$fffd
        out (c),a
        ld e,a
        ld a,7                          ; mixer: everything off
        out (c),a
        ld b,$bf
        ld a,$3f
        out (c),a
        ld d,8                          ; volumes 0
.v:     ld b,$ff
        out (c),d
        ld b,$bf
        xor a
        out (c),a
        inc d
        ld a,d
        cp 11
        jr nz,.v
        ld a,e
        dec a
        cp $fc
        jr nz,.chip
        ret

; ---- sample output ---------------------------------------------------------------------------------

ctc_start:
        ld bc,CTC0
        ld a,%10000111                  ; interrupt, timer, prescaler 16, time constant follows, reset
        out (c),a
        ld a,CTC_TC
        out (c),a
        nextreg $c5,%00000001           ; CTC channel 0 interrupt on
        ret

; the music stops: the ring holds silence (the CTC keeps running, for the sound effects)
stream_stop:
        push hl
        push de
        push bc
        ld hl,RING
        ld de,RING + 1
        ld bc,RING_MASK
        ld (hl),$80
        ldir
        pop bc
        pop de
        pop hl
        ret

; one sample to the DACs (CTC 0, IM2): the music byte at its volume plus the sound effect's (sfx.asm, a byte every
; third tick), panned. The effect's byte is the ADD's operand: fetched from its ring once, on the tick it changes
; (after the output: the fetch delays no sample; a clamped sum still goes out 4 instructions later than one that
; fits). sfx_quiet and ring_watch clear the operand with the ring. A CONTINUE leaves the operand and ctc_pan's
; target alone (suspend.asm sus_skip: it copies fixed memory back a byte at a time with this interrupt running, and
; a target half written would be a jump to nowhere).
ctc_isr:
        push af
        push hl
        IFDEF SMPROF
        ld hl,(smp_tick)                ; (test builds: a 64 us clock for smooth.asm's work measure)
        inc hl
        ld (smp_tick),hl
        ENDIF
        ld hl,(ring_r)
        ld a,(hl)                       ; music (unsigned)
        inc hl
        res 4,h                         ; $5000 -> $4000
        ld (ring_r),hl
        ld h,MVOL_TAB >> 8              ; at its volume (signed): H keeps it for the pans
        ld l,a
        ld h,(hl)
        ld a,h
ctc_fx: add a,0                         ; + the effect (signed, at its volume)
        jp po,.in                       ; (signed overflow: clamped, the way the effect pushed it)
        ld a,(ctc_fx + 1)
        add a,a
        ld a,$7f
        adc a,0
.in:    xor $80                         ; unsigned for the DACs
ctc_pan:
        jp ctc_c                        ; A = music + effect, H = music (signed): the effect's pan (sfx_pan sets the target)
ctc_c:  out (DAC_PORT),a                ; centred: all four
        out (DAC_PORT2),a
ctc_out:
        ld hl,sfx_div                   ; the effect's ring: on to its next byte every third tick
        dec (hl)
        jr z,.next
        pop hl
        pop af
        ei
        reti
.next:  ld (hl),3
        dec hl                          ; (sfx_r)
        inc (hl)
        ld l,(hl)
        ld h,SFX_RING >> 8
        ld a,(hl)
        ld (ctc_fx + 1),a
        pop hl
        pop af
        ei
        reti
        ASSERT sfx_div == sfx_r + 1
ctc_l1: out (DAC_PORT2),a               ; left: A, B (left) and C; D the music alone
        out (DAC_A),a
        ld a,h
        xor $80
        out (DAC_D),a
        jr ctc_out
ctc_l2: out (DAC_A),a                   ; hard left: A, B; C, D the music alone
        out (DAC_B),a
        ld a,h
        xor $80
        out (DAC_C),a
        out (DAC_D),a
        jr ctc_out
ctc_r1: out (DAC_PORT2),a               ; right: B, C, D; A the music alone
        out (DAC_D),a
        ld a,h
        xor $80
        out (DAC_A),a
        jr ctc_out
ctc_r2: out (DAC_C),a                   ; hard right: C, D; A, B the music alone
        out (DAC_D),a
        ld a,h
        xor $80
        out (DAC_A),a
        out (DAC_B),a
        jr ctc_out
ctc_isr_end:

; the volume tables from opt_mvol / opt_svol (0 off, 1-7, 8 full = as loud as before; about 3 dB a step): MVOL_TAB
; (the music: unsigned around 128 in, signed out, for the ISR's signed add), SVOL_TAB (the effects, signed). Every
; register kept but AF
vol_set:
        push bc
        push de
        push hl
        ld a,(opt_mvol)
        ld hl,MVOL_TAB
        ld c,$80
        call vol_tab
        ld a,(opt_svol)
        ld hl,SVOL_TAB
        ld c,0
        call vol_tab
        pop hl
        pop de
        pop bc
        ret

; A = volume, HL = the table (page-aligned), C = the input's silence ($80 unsigned, 0 signed): byte n -> (n - C) * gain,
; signed
vol_tab:
        cp 8
        jr c,.lo
        ld a,8
.lo:    or a
        jr nz,.on
.off:   ld (hl),0                       ; 0: silence
        inc l
        jr nz,.off
        ret
.on:    ld e,a
        ld d,0
        push hl
        ld hl,vol_gain
        add hl,de
        ld b,(hl)                       ; gain / 256 (0: whole)
        pop hl
.n:     ld a,l                          ; n - C: the signed sample
        sub c
        push af
        jp p,.p
        neg
.p:     ld e,a                          ; |s| (128 for -128)
        ld a,b
        or a
        jr z,.w
        ld d,b
        mul d,e                         ; |s| * gain / 256, rounded
        ld a,e
        add a,$80
        ld a,d
        adc a,0
        ld e,a
.w:     pop af                          ; (the sign)
        ld a,e
        jp p,.q
        neg
.q:     ld (hl),a
        inc l
        jr nz,.n
        ret

vol_gain:   db 0, 23, 32, 45, 64, 91, 128, 181, 0  ; 256 * 2^((v - 8) / 2); 8: whole

        INCLUDE "sdstream.asm"

; ---- state ---------------------------------------------------------------------------------------

music_root: db "music/", 0
gms_ext:    db ".gms", 0
set_dirs:   dw dir_amiga, dir_lapc1, dir_snes, dir_md
dir_amiga:  db "amiga", 0
dir_lapc1:  db "lapc1", 0
dir_snes:   db "snes", 0
dir_md:     db "md", 0
role_world1: db "world1", 0
role_world2: db "world2", 0
role_world3: db "world3", 0
role_world4: db "world4", 0
role_boss:  db "boss", 0
role_worlds: dw role_world1, role_world2, role_world3, role_world4
role_title: db "title", 0
role_menu:  db "menu", 0
mus_role:   dw role_world1          ; what the game wants playing (level music for now)
mus_path:   ds 40
mus_fed:    db 0                    ; frames since the rings were fed (ring_watch)
    IFDEF RINGTEST
ring_under: dw 0                    ; (test builds: times ring_watch silenced the rings)
    ENDIF
mus_have:   db 1                    ; bit n: soundtrack n is on the card (mus_probe)
mus_set:    db 0
mus_was:    db 0                    ; the soundtrack music_set was last given
mus_on:     db 0
mprev:      db 0
opt_mvol:   db 8                    ; the volumes (gods.cfg bytes 19, 20; options' SOUND page): 0 off .. 8 full
opt_svol:   db 8                    ; (here, in suspend.asm's skipped music range: a resume keeps the menu's)
            ASSERT opt_svol == opt_mvol + 1    ; (gods.cfg's code moves them as a word)
ring_w:     dw 0
ring_r:     dw 0
