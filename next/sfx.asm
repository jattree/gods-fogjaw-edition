; Sound effects: the Amiga's samples (scripts/sfx_pack.py: /gods/data/sfx.gsx in pages SFX_PAGE.., 5208 Hz, signed,
; at their Amiga levels), one at a time, added to the music in the sample interrupt (music.asm ctc_isr). Called by
; the game's effect numbers: sfx A = number, C = priority (a new effect cuts in at the same or a higher priority).
; Each display frame sfx_frame copies the playing effect into SFX_RING (256 bytes, page-aligned in bank 5); the ISR
; reads one byte every third tick (5208 Hz) and adds it to the music byte, clamped. sfx_frame applies the effects'
; volume (SVOL_TAB, music.asm) as it copies.
;
; Stereo: sfx_at takes the source's world x in HL and pans the effect by where that is in the view (shownx): 64 px
; bands, hard left / left / centre / right / hard right (music.asm ctc_pan). Plain sfx (the menus, the HUD, the hero's
; own sounds, pickups) plays centred. The pan is set when an effect starts and stays for it.

SFX_PAGE    equ 63                      ; pages 63-70: table page, then samples (free in play; reloaded after options)
SFX_RING    equ $5000
SFX_NOX     equ $8000                   ; sfx_x: no place (centred)

; A = effect number, C = priority, HL = world x of the source's left edge (16 px wide): panned. Registers kept
sfx_at:
        ld (sfx_x),hl
        ; fall through

; A = effect number, C = priority (centred, unless through sfx_at). Registers kept
sfx:
        call fx_flash                   ; (some light the frame: frame.asm, whether effects are on or not)
        push hl
        push de
        push bc
        cp 128
        jr nc,.no
        ld b,a
        ld a,(opt_sfx)
        or a
        jr z,.no
        ld a,(sfx_left)                 ; playing something more important?
        ld e,a
        ld a,(sfx_left + 1)
        or e
        jr z,.ok
        ld a,(sfx_prio)
        cp c
        jr z,.ok
        jr nc,.no
.ok:    ld a,c
        ld (sfx_req_prio),a
        ld l,b                          ; table: count, first entry
        ld h,0
        add hl,hl
        ld de,sfx_tab
        add hl,de
        ld a,(hl)
        or a
        jr z,.no
        ld c,a
        inc hl
        ld b,(hl)                       ; first entry
        push bc
        call rand16x                     ; a random variant
        pop bc
        ld a,l
.mod:   sub c
        jr nc,.mod
        add a,c
        add a,b                         ; entry number
        ld l,a                          ; entry at sfx_tab + 256 + 5 n
        ld h,0
        ld d,h
        ld e,l
        add hl,hl
        add hl,hl
        add hl,de
        ld de,sfx_tab + 256
        add hl,de
        ld a,(hl)                       ; page (1..), offset, length
        add a,SFX_PAGE
        ld (sfx_pg),a
        inc hl
        ld e,(hl)
        inc hl
        ld d,(hl)
        inc hl
        ld a,d
        or $e0
        ld d,a
        ld (sfx_ptr),de
        ld e,(hl)
        inc hl
        ld d,(hl)
        ld (sfx_left),de
        ld a,(sfx_req_prio)
        ld (sfx_prio),a
        call sfx_pan
.no:    ld hl,SFX_NOX                   ; (the next one centred unless it says)
        ld (sfx_x),hl
        pop bc
        pop de
        pop hl
        ret

; the starting effect's pan from sfx_x: x + 8 - shownx in 64 px bands (0-4; left of the view 0, right of it 4), the
; ISR's output for it into ctc_pan (a single 16-bit write: the ISR sees the old target or the new)
sfx_pan:
        ld hl,(sfx_x)
        ld a,h
        cp SFX_NOX >> 8
        ld a,2                          ; no place: centred
        jr z,.set
        ld de,(shownx)
        or a
        sbc hl,de
        ld de,8
        add hl,de
        xor a
        bit 7,h
        jr nz,.set                      ; left of the view
        ld a,h
        cp 2
        ld a,4
        jr nc,.set                      ; far right of it
        ex de,hl
        ld b,6
        bsrl de,b
        ld a,e
        cp 5
        jr c,.set
        ld a,4
.set:
        IFDEF SFXLOG
        push af                         ; (test builds: the pan and the source's view x / 2 to JNEXT's magic port)
        ld bc,$00c3
        out (c),a
        ld a,(sfx_x + 1)
        cp SFX_NOX >> 8
        ld a,$ff
        jr z,.lg
        ld hl,(sfx_x)
        ld de,(shownx)
        or a
        sbc hl,de
        srl h
        rr l
        ld a,l
.lg:    out (c),a
        pop af
        ENDIF
        add a,a
        ld hl,pan_out
        add hl,a
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        ld (ctc_pan + 1),hl
        ret

pan_out:    dw ctc_l2, ctc_l1, ctc_c, ctc_r1, ctc_r2

; each display frame: the ring topped up behind the ISR's reader with the effect (or silence)
sfx_frame:
        ld a,(sfx_w)
        ld e,a
        ld a,(sfx_r)                    ; free = (r - w - 1) & 255
        sub e
        dec a
        ret z
        ld b,a                          ; B bytes, to DE
        ld a,(sfx_pg)
        nextreg $57,a
        ld d,SFX_RING >> 8
        ld hl,(sfx_left)
        ld a,h
        or l
        jr z,.sil
        ld c,b                          ; C = the effect's bytes among them: all B, or what is left of it
        ld a,h
        or a
        jr nz,.cnt
        ld a,l
        cp b
        jr nc,.cnt
        ld c,a
.cnt:   ld a,b                          ; B = the silence after them
        sub c
        ld b,a
        push bc
        ld b,0
        sbc hl,bc                       ; (no carry: C <= B)
        ld (sfx_left),hl
        push ix
        ld ixl,c
        ld hl,(sfx_ptr)
        ld b,SVOL_TAB >> 8              ; at the effects' volume
.f:     ld c,(hl)
        inc hl
        ld a,(bc)
        ld (de),a
        inc e
        dec ixl
        jr nz,.f
        pop ix
        ld (sfx_ptr),hl
        pop bc
        inc b
        dec b
        jr z,.end
.sil:   xor a
.s:     ld (de),a
        inc e
        djnz .s
.end:   ld a,e
        ld (sfx_w),a
        ld de,(sfx_left)
        ld a,d                          ; the effect over: after 3 frames of silence (its last bytes out of the
        or e                            ; 256-byte ring) the pan back to centred, the ISR's shortest output: a
        jr nz,.busy                     ; pan left as the last effect had it cost every sample the longer one
        ld hl,sfx_idle
        ld a,(hl)
        cp 3
        ret nc
        inc (hl)
        cp 2
        ret nz
        ld hl,ctc_c
        ld (ctc_pan + 1),hl
        ret
.busy:  xor a
        ld (sfx_idle),a
        ret

; before a long job with no frames (a full redraw, ~120 ms): the effect stopped and its ring silent, so the sample
; interrupt, which keeps playing the music from its 4 KB ring meanwhile, doesn't loop stale effect bytes
sfx_quiet:
        push hl
        push de
        push bc
        ld hl,0
        ld (sfx_left),hl
        ld hl,SFX_RING
        ld de,SFX_RING + 1
        ld bc,255
        ld (hl),0
        ldir
        ld hl,ctc_fx + 1                ; (and the byte the interrupt holds: it fetches one every third sample)
        ld (hl),0
        pop bc
        pop de
        pop hl
        ret

; after loading sfx.gsx: its table into fixed memory (so sfx never maps a page)
sfx_table:
        nextreg $57,SFX_PAGE
        ld hl,$e000
        ld de,sfx_tab
        ld bc,SFX_TAB_SIZE
        ldir
        ret

SFX_TAB_SIZE equ 256 + 5 * 64
sfx_tab:    ds SFX_TAB_SIZE             ; 128 x (count, first), then entries (page, offset, length)
sfx_pg:     db SFX_PAGE + 1
sfx_ptr:    dw $e000
sfx_left:   dw 0
sfx_prio:   db 0
sfx_req_prio: db 0
sfx_x:      dw SFX_NOX                  ; (sfx_at's)
sfx_w:      db 0
sfx_r:      db 0                        ; (the ISR's)
sfx_div:    db 3
sfx_idle:   db 3                        ; frames the ring has been silent since an effect (3: centred again)
