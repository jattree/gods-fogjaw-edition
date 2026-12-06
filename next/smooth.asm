; Smooth movement (option SMOOTH, opt_smooth): display only. The game still moves everything once a pass (16.7 Hz);
; each display frame draws every sprite, and the camera, part way between last pass's place and this pass's, so
; things glide at 50 / 60 Hz instead of stepping every third frame. No game state is touched: the hero, monsters,
; collisions and the camera (c_x, c_y) are as before; only what spr_show and hero_view put on screen moves.
;
; Identity: the draw list is rebuilt every pass, so sm_match finds each entry's last-pass entry. spr_add keeps who
; added it: the call site (return address, the low byte xor the code page in MMU3) and the caller's IX (most drawing
; loops hold the object's record in IX). A candidate must have the same call site and the same cell layout (columns,
; rows: a different kind of frame snaps) and be within SM_LIM px both ways. Both lists are in drawing order,
; so a cursor walks last pass's list (sm_one): the entry there if it is plainly the same object, else the best of the
; next SM_WIN (the caller's IX the same, then the nearest). No candidate: the entry snaps (drawn where it is).
;
; Timing: tick (viewer.asm) is how far the display is toward the next pass (18 a pass). This frame shows
; s / 18 of the way from last pass's place to this pass's, s = tick + 6 at 50 Hz (passes every 3 frames: 1/3, 2/3,
; 3/3) and tick + 1 at 60 Hz (tick takes every value 0-17 there: steps of 5/18, never past this pass's place).
; Drawn = this pass's place + back(v), v = last pass's place - this pass's (+12, +13 of an entry; sm_cdx, sm_cdy for
; the camera), back(v) = round(v * (18 - s) / 18) (sm_tab, rebuilt when s changes).
;
; Snaps: a new screen (game_screen: level start, the b half, teleports, respawns, the options or a shop, tally ...)
; zeroes every glide and the next two lists match nothing (sm_reset); a move over SM_LIM px (camera SM_CLIM); an entry
; new this pass, or of another cell layout (unless it glides with the part before it, sm_one); the option off (opt_smooth 0: spr_add's zero moves, hero_view the camera
; as before: exactly the old display).

SM_LIM      equ 24                      ; a sprite moving further than this in a pass snaps
SM_CLIM     equ 32                      ; the camera (the hero falls 14 a pass at most; the camera follows)
SM_WIN      equ 4                       ; entries looked at from the cursor
; (the matching itself, once a pass, is banked: smmatch.asm in page 79, x_sm_match)

; A = a way back (signed, not 0, |A| <= SM_CLIM) -> HL += back(A), this frame's part of it. DE lost
sm_add: bit 7,a
        jr nz,.neg
        ld de,sm_tab
        add de,a
        ld a,(de)
        add hl,a
        ret
.neg:   neg
        ld de,sm_tab
        add de,a
        ld a,(de)
        ld e,a
        ld d,0
        or a
        sbc hl,de
        ret

; each display frame in play, before the camera and sprites are placed: sm_tab for this frame's phase
sm_frame:
        ld a,(nr05)
        and 4
        ld a,6
        jr z,.h50
        ld a,1
.h50:   ld hl,tick
        add a,(hl)
        cp 18
        jr c,.s
        ld a,18
.s:     neg
        add a,18                        ; B = 18 - s: how far back, in 18ths of the way
        ld hl,sm_b
        cp (hl)
        ret z                           ; (the table is already for it)
        ld (hl),a
        ld b,a
        ld hl,sm_tab                    ; sm_tab[v] = (v * B + 9) / 18
        ld c,9
        ld e,0
        ld d,SM_CLIM + 1
.t:     ld (hl),e
        inc hl
        ld a,c
        add a,b
        cp 18
        jr c,.r
        sub 18
        inc e
.r:     ld c,a
        dec d
        jr nz,.t
        ret

; after each pass: the camera's way back to last pass's (0 = snap: over SM_CLIM)
sm_pass:
        IFDEF SMPROF
        ld a,1
        ld (smp_pf),a
        ENDIF
        ld de,(c_x)
        ld hl,(sm_px)
        ld (sm_px),de
        or a
        sbc hl,de
        call sm_cmove
        ld (sm_cdx),a
        ld de,(c_y)
        ld hl,(sm_py)
        ld (sm_py),de
        or a
        sbc hl,de
        call sm_cmove
        ld (sm_cdy),a
        ret

; HL = a camera move -> A = it as a signed byte, 0 if over SM_CLIM either way
sm_cmove:
        ld a,h
        or a
        jr nz,.n
        ld a,l
        cp SM_CLIM + 1
        ret c
        xor a
        ret
.n:     inc a
        jr nz,.z
        ld a,l
        cp 256 - SM_CLIM
        ret nc
.z:     xor a
        ret

; a new screen (game_screen): no glides now, and the next two lists match nothing
sm_reset:
        ld hl,(c_x)
        ld (sm_px),hl
        ld hl,(c_y)
        ld (sm_py),hl
        xor a
        ld (sm_cdx),a
        ld (sm_cdy),a
        ld a,2
        ld (sm_snap),a
        call spr_flush                  ; (sprcache.asm: the sprite data may have changed too)
        ld hl,spr_list + 12             ; both lists' ways back (spr_live follows spr_list)
        ld de,SPR_ES - 1
        ld b,SPR_MAX * 2
        xor a
.z:     ld (hl),a
        inc hl
        ld (hl),a
        add hl,de
        djnz .z
        ret

; hero_view: HL = the camera x shown this frame (c_x, or part way back to last pass's); sm_vy the same for c_y
sm_view:
        ld a,(opt_smooth)
        or a
        jr z,.raw
        call sm_frame
        ld hl,(c_x)
        ld a,(sm_cdx)
        or a
        call nz,sm_add
        ld (sm_vx),hl
        ld hl,(c_y)
        ld a,(sm_cdy)
        or a
        call nz,sm_add
        ld (sm_vy),hl
        ld hl,(sm_vx)
        ret
.raw:   ld hl,(c_y)
        ld (sm_vy),hl
        ld hl,(c_x)
        ld (sm_vx),hl
        ret

opt_smooth: db 1                        ; the option (gods.cfg byte 18)
sm_snap:    db 1
sm_b:       db $ff
sm_px:      dw 0                        ; the camera after the last pass
sm_py:      dw 0
sm_cdx:     db 0                        ; its way back to the one before
sm_cdy:     db 0
sm_vx:      dw 0                        ; the camera shown this frame (hero_view)
sm_vy:      dw 0
sm_tab:     ds SM_CLIM + 1

        IFDEF SMPROF
; test builds: each frame's work in raster lines (from just after the frame interrupt to the HALT), as histograms of
; 8-line buckets: frames that ran a pass (smp_hp) and the others (smp_hn), and the most of each (smp_mp, smp_mn)
smp_start:
        ld hl,(smp_tick)
        push hl
        ld de,(smp_l0)
        or a
        sbc hl,de
        ld (smp_per),hl                 ; (the last frame's length, a check on the clock)
        pop hl
        ld (smp_l0),hl
        IFDEF FPROF
        ld de,(fp_irq)                  ; (the frame interrupt this frame began with: how late the flip is)
        ld (fp_base),de
        or a
        sbc hl,de
        ld a,l                          ; (low byte)
        ld (fp_flip),a
        ld a,(elapsed)
        ld (fp_el),a
        ENDIF
        ret

smp_end:
        IFDEF FPROF
        jp fp_end                       ; (FPROF: the records instead of the histograms)
        ELSE
        ld hl,(smp_tick)                ; work = CTC ticks (64 us: a line at 50 Hz) since smp_start
        ld de,(smp_l0)
        or a
        sbc hl,de
        ld a,(smp_pf)
        or a
        ld de,smp_mp
        ld bc,smp_hp
        jr nz,.k
        ld de,smp_mn
        ld bc,smp_hn
.k:     xor a
        ld (smp_pf),a
        ex de,hl                        ; the most
        ld a,(hl)
        inc hl
        push hl
        ld h,(hl)
        ld l,a
        or a
        sbc hl,de
        pop hl
        jr nc,.m
        ld (hl),d
        dec hl
        ld (hl),e
.m:     ex de,hl                        ; HL = ticks -> bucket HL / 8 (max 47)
        srl h
        rr l
        srl h
        rr l
        srl h
        rr l
        ld a,h
        or a
        ld a,l
        jr nz,.top
        cp 48
        jr c,.b
.top:   ld a,47
.b:     add a,a
        ld l,a
        ld h,0
        add hl,bc
        inc (hl)
        ret nz
        inc hl
        inc (hl)
        ret
        ENDIF

; around sm_match: its time, most and total (CTC ticks)
smp_ms: ld hl,(smp_tick)
        ld (smp_m0),hl
        IFDEF FPROF
        ld hl,fp_fl
        set 1,(hl)
        ENDIF
        ret
smp_me: ld a,(spr_n)                    ; (the longest list too)
        ld hl,smp_nmax
        cp (hl)
        jr c,.n
        ld (hl),a
.n:     ld hl,(smp_tick)
        ld de,(smp_m0)
        or a
        sbc hl,de
        ex de,hl
        IFDEF FPROF
        ld a,e
        ld (fp_m),a
        ENDIF
        ld hl,(smp_msum)
        add hl,de
        ld (smp_msum),hl
        ld hl,(smp_mmax)
        or a
        sbc hl,de
        ret nc
        ld (smp_mmax),de
        ret

        IFDEF FPROF
; FPROF test builds: one record a frame to JNEXT's magic port FP_PORT (--magic-port 0x1236, hex), at the frame's work
; end (work_lines, before the HALT): $A5, flags (bit 0 a game pass ran, 1 sm_match ran in spr_show, 2 the work ended
; after the next frame interrupt: a late flip, 3 pass_early ran the next pass's first part), frames elapsed at this frame's start, the flip's lateness after its
; frame interrupt, the display part (flip to spr_show's end), the pass (game_pass, after_pass included: word), its
; spr_commit (word), the work's end after this frame's interrupt (word), sm_match, patterns uploaded, patterns
; sc_idle copied, sprcache rebuilds, the raster line at spr_show (word), draw list entries. Times in CTC ticks (64 us).
FP_PORT     equ $1236
fp_p0:  ld hl,fp_fl
        set 0,(hl)
        ld hl,(smp_tick)
        ld (fp_t0),hl
        ret
fp_p1:  ld hl,(smp_tick)                ; (hero_tick needs nothing kept)
        ld de,(fp_t0)
        or a
        sbc hl,de
        ld (fp_pass),hl
        ret
fp_c0:  ld hl,(smp_tick)
        ld (fp_t1),hl
        xor a
        ld (fp_up),a
        ret
fp_c1:  ld hl,(smp_tick)
        ld de,(fp_t1)
        or a
        sbc hl,de
        ld (fp_com),hl
        ret
fp_disp:
        ld hl,(smp_tick)
        ld de,(smp_l0)
        or a
        sbc hl,de
        ld a,l
        ld (fp_dsp),a
        ret
fp_end: ld hl,(smp_tick)
        ld de,(fp_base)
        or a
        sbc hl,de
        ld (fp_wend),hl
        ld a,(frame_flag)
        or a
        jr z,.ok
        ld hl,fp_fl
        set 2,(hl)
.ok:    ld bc,FP_PORT
        ld a,$a5
        out (c),a
        ld hl,fp_fl
        ld e,FP_LEN
.o:     ld a,(hl)
        out (c),a
        inc hl
        dec e
        jr nz,.o
        ld a,(spr_n)
        out (c),a
        ld hl,fp_fl                     ; (cleared for the next frame)
        ld b,FP_LEN
.z:     ld (hl),0
        inc hl
        djnz .z
        ret
        ENDIF
; (the measures' variables in bank 5 under the stack, $5300 on: fixed memory has no room for them; not cleared
; at the start, so the first frame's figures are junk)
SMPD        equ $5300
smp_tick    equ SMPD                    ; (the CTC interrupt's clock)
smp_m0      equ SMPD + 2
smp_msum    equ SMPD + 4
smp_mmax    equ SMPD + 6
smp_nmax    equ SMPD + 8
smp_l0      equ SMPD + 9
smp_pf      equ SMPD + 11
smp_per     equ SMPD + 12
smp_mp      equ SMPD + 14
smp_mn      equ SMPD + 16
smp_hp      equ SMPD + $20              ; 96 bytes
smp_hn      equ SMPD + $80              ; 96 bytes
        IFDEF FPROF
fp_irq      equ SMPD + $e0
fp_base     equ SMPD + $e2
fp_t0       equ SMPD + $e4
fp_t1       equ SMPD + $e6
fp_fl       equ SMPD + $f0              ; (the record, in output order)
fp_el       equ fp_fl + 1
fp_flip     equ fp_fl + 2
fp_dsp      equ fp_fl + 3
fp_pass     equ fp_fl + 4               ; word
fp_com      equ fp_fl + 6               ; word
fp_wend     equ fp_fl + 8               ; word
fp_m        equ fp_fl + 10
fp_up       equ fp_fl + 11
fp_pw       equ fp_fl + 12              ; patterns sc_idle copied this frame
fp_fb       equ fp_fl + 13              ; sprcache.asm's rebuilds (no gap)
fp_ln       equ fp_fl + 14              ; word: the raster line at spr_show
FP_LEN      equ 16
        ENDIF
        ENDIF

        IFDEF SMTRACE
SMT_PORT    equ $1235                   ; JNEXT --magic-port 0x1235 (hex mode: a byte a line on stderr)
; test builds, each frame from spr_show: $A5 $5A, shownx, showny, frames (words), the live count, then per entry:
; site low, frame low, matched, caller's IX (word), cells, displayed screen x, y (words)
smt_head:
        ld bc,SMT_PORT
        ld a,$a5
        out (c),a
        ld a,$5a
        out (c),a
        ld hl,(shownx)
        call smt_w
        ld hl,(showny)
        call smt_w
        ld hl,(frames)
        call smt_w
        ld a,(spr_shown)
        out (c),a
        ret
; IX = a live entry
smt_ent:
        push bc
        push de
        push hl
        ld bc,SMT_PORT
        ld a,(ix + 8)
        out (c),a
        ld a,(ix + 4)
        out (c),a
        ld a,(ix + 14)
        out (c),a
        ld a,(ix + 10)
        out (c),a
        ld a,(ix + 11)
        out (c),a
        ld a,(ix + 7)
        out (c),a
        ld l,(ix + 0)
        ld h,(ix + 1)
        ld a,(ix + 12)
        or a
        call nz,sm_add
        ld de,(shownx)
        or a
        sbc hl,de
        ld bc,SMT_PORT
        call smt_w
        ld l,(ix + 2)
        ld h,(ix + 3)
        ld a,(ix + 13)
        or a
        call nz,sm_add
        ld de,(showny)
        or a
        sbc hl,de
        ld bc,SMT_PORT
        call smt_w
        pop hl
        pop de
        pop bc
        ret
smt_w:  out (c),l
        out (c),h
        ret
        ENDIF
