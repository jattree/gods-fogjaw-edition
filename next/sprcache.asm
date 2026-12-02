; Sprite pattern cache (page PG_MON, after monsters.asm; sprites.asm's spr_commit and spr_idle call it through
; x_sc_commit / x_sc_idle). Its tables are in page LT_WPN (weapons.00N's page: 880 bytes at its start, the rest of
; levWP.gtb's 8 KB zeros), in MMU6 while it runs.
;
; Each pass's draw list needs its frames' 16x16 patterns in the pattern half not on screen (63 patterns: 0-62 or
; 64-126; 127 is the dot's). Uploading them all every pass (an OTIR of 128 bytes each, 30-50 a pass in a busy scene)
; was the largest single cost of a pass. Here each half remembers which frame starts at which of its slots, so a
; frame already in the half is not sent again: only its attributes change.
;
; A half holds what was put there two passes ago (the passes alternate halves), plus what sc_idle copies in after
; the last pass: in the display frames after a pass (once spr_show shows its half), the frames that pass used and the
; hidden half lacks are uploaded there, while the frame has time (sprites.asm spr_room: the raster line). So the next
; pass finds most of its frames in its half already, and the copying is done in the light frames, not the pass's.
;
; The draw list comes out as uploading everything in order would make it: an entry is drawn exactly when it was (the
; same running count of distinct frames' patterns against the 63), and shares an earlier entry's patterns when its
; frame came earlier in the pass. Only the pattern numbers differ. A new frame goes first fit into the slots no frame
; of this pass holds (a slot's stamp: the pass it was last used in), dropping any frame it overlaps; if no gap is big
; enough, the half is rebuilt from its first slot as before (every frame of the pass uploaded in order: they fit).
;
; Tables, a half each: the frame map (a byte a frame 0-1023: its first slot + 1 in this half, 0 none), and per slot
; the frame there and its first slot (to tell a dropped frame's leftovers from a frame still there), the stamp, and
; at a frame's first slot its pattern count and layout. Validity: spr_gen (sprites.asm) changes whenever sprite data
; may have changed (levels.asm lv_open: any file loaded; smooth.asm sm_reset: a new screen): both halves are then
; emptied. Loading a level's tables (and the resume's load) zeroes them too: empty, and gen 0 (a save doesn't hold
; page LT_WPN).

        MODULE sc

SC_PAGE     equ LT_WPN
FM0         equ $c400                   ; frame maps, 1024 bytes each
FM1         equ $c800
SA0         equ $cc                     ; slot tables (high byte): +$00 the frame's low byte, +$40 its high byte, +$80
SA1         equ $ce                     ; its first slot, +$C0 the stamp; the next 256: +$00 count, +$40 layout (at a
                                        ; first slot)
V_GEN       equ $d000                   ; the spr_gen the tables belong to
V_ST        equ $d001                   ; each half's stamp (1-255; 0: none yet)
PEND        equ $d100                   ; a pass's frames not in its half: frame (2), count, layout; 48 at most
            ASSERT FM0 >= $c000 + 880 && PEND + 4 * SPR_MAX <= $e000

; ---- a pass's commit ---------------------------------------------------------------------------------------------

@sc_commit:
        nextreg $56,SC_PAGE
        call gen_check
        ld a,(spr_half)
        xor 1
        ld (spr_newhalf),a
        call use_half
        call new_stamp
        xor a
        ld (vnext),a
        ld (npend),a
        ld a,(spr_n)
        or a
        jp z,.done
        ld b,a
        ld ix,spr_list
.ent:   push bc
        ld (ix + 7),0                   ; no cells (not drawn) unless it fits
        ld c,(ix + 4)
        ld b,(ix + 5)
        call lookup
        jr z,.miss
        dec a
        ld e,a                          ; E = its first slot
        ld a,(hp)
        ld h,a
        ld a,e
        or $c0
        ld l,a
        ld a,(stp)
        cp (hl)
        jr z,.shr                       ; an earlier entry's frame this pass: its patterns
        inc h                           ; in the half already: drawn if it fits
        ld l,e
        ld a,(vnext)
        add a,(hl)
        jr c,.next
        cp 64
        jr nc,.next
        ld (vnext),a
        ld b,(hl)
        dec h
        ld a,e
        or $c0
        ld l,a
        ld a,(stp)
.m:     ld (hl),a                       ; (its slots used this pass)
        inc l
        djnz .m
.shr:   ld a,(hp)
        inc a
        ld h,a
        ld a,e
        or $40
        ld l,a
        ld a,(hl)
        ld (ix + 7),a
        ld a,(base)
        add a,e
        ld (ix + 6),a
        jr .next
.miss:  call pend_find                  ; earlier this pass, not placed yet?
        jr nz,.new
        inc hl
        inc hl
        inc hl
        ld a,(hl)
        ld (ix + 7),a
        ld (ix + 6),$ff                 ; (fixup)
        jr .next
.new:   call fit
        jr z,.next
        ld (ix + 7),a
        ld (ix + 6),$ff
        ld e,a                          ; a new frame for this half: listed
        ld a,(npend)
        inc a
        ld (npend),a
        dec a
        add a,a
        add a,a
        ld hl,PEND
        add hl,a
        ld a,(ix + 4)
        ld (hl),a
        inc hl
        ld a,(ix + 5)
        ld (hl),a
        inc hl
        ld (hl),c
        inc hl
        ld (hl),e
.next:  ld bc,SPR_ES
        add ix,bc
        pop bc
        dec b
        jp nz,.ent
        ld a,(npend)                    ; the new frames placed, first fit, and uploaded
        or a
        jr z,.done
        ld b,a
        ld hl,PEND
.p:     push bc
        push hl
        ld e,(hl)
        inc hl
        ld d,(hl)
        inc hl
        ld (pl_fr),de
        ld c,(hl)
        inc hl
        ld a,(hl)
        ld (pl_ly),a
        ld a,c
        or a
        jr z,.pn                        ; (no patterns: nothing to place)
        call first_fit
        jr nz,.full
        call place
.pn:    pop hl
        ld de,4
        add hl,de
        pop bc
        djnz .p
        call fixup
.done:  ld a,1
        ld (spr_pw),a                   ; (sc_idle: this set into the other half once it is shown)
        ld (spr_ready),a
        xor a
        ld (pw_i),a
        ret
.full:  pop hl
        pop bc
        call rebuild
        jr .done

; BC = frame -> NZ, A = its first slot + 1 in the current half; Z: not there. HL -> its map byte. BC kept
lookup: ld a,b
        cp 4
        jr nc,.no
        ld hl,(fm)
        add hl,bc
        ld a,(hl)
        or a
        ret
.no:    xor a
        ret

; BC = frame -> Z: one of this pass's new frames, HL -> its PEND entry; else NZ. BC kept
pend_find:
        ld a,(npend)
        or a
        jr z,.no
        ld d,a
        ld hl,PEND
.f:     ld a,(hl)
        cp c
        jr nz,.n
        inc hl
        ld a,(hl)
        dec hl
        cp b
        ret z
.n:     inc hl
        inc hl
        inc hl
        inc hl
        dec d
        jr nz,.f
.no:    or 1
        ret

; BC = frame -> Z: not drawn (no such frame, or no room left in the half this pass); else NZ, A = layout (columns |
; rows << 4), C = patterns, counted in vnext
fit:    call spr_frame                  ; HL -> columns, rows, first pattern (word); carry if none (its page in MMU6)
        jr c,.no
        ld a,(hl)
        or a
        jr z,.no
        ld d,a
        inc hl
        ld e,(hl)
        nextreg $56,SC_PAGE             ; (the tables again)
        ld a,e
        add a,a
        add a,a
        add a,a
        add a,a
        or d
        ld b,a
        mul d,e
        ld a,(vnext)
        add a,e
        jr c,.no0
        cp 64
        jr nc,.no0
        ld (vnext),a
        ld c,e
        ld a,b
        or a
        ret
.no:    nextreg $56,SC_PAGE
.no0:   xor a
        ret

; C = count (> 0) -> Z, A = the first slot of the first run of C slots no frame of this pass (stamp) holds; NZ none.
; C kept
first_fit:
        ld a,(hp)
        ld h,a
        ld l,$c0
        ld a,(stp)
        ld d,a
        ld e,0                          ; the run so far
        ld b,63
.s:     ld a,(hl)
        inc l
        cp d
        jr z,.u
        inc e
        ld a,e
        cp c
        jr z,.got
        djnz .s
        or 1
        ret
.u:     ld e,0
        djnz .s
        or 1
        ret
.got:   ld a,l
        sub $c0
        sub c
        cp a
        ret

; A = first slot, C = count (> 0), frame pl_fr, layout pl_ly: placed in the current half (any frame still in the
; slots dropped from the map; the slots stamped this pass) and uploaded
place:  ld (pl_s),a
        ld b,c
        ld e,a                          ; E = slot
.t:     push bc
        ld a,(hp)                       ; the frame there now: dropped if the map still has it starting at its first
        ld h,a                          ; slot
        ld l,e
        ld c,(hl)
        set 6,l
        ld b,(hl)
        res 6,l
        set 7,l
        ld d,(hl)                       ; D = its first slot
        ld a,b
        cp 4
        jr nc,.own
        push hl
        ld hl,(fm)
        add hl,bc
        ld a,(hl)
        dec a
        cp d
        jr nz,.st
        ld (hl),0
.st:    pop hl
.own:   ld a,(pl_s)                     ; (L = slot + $80) the slot ours: its first slot, frame, stamp
        ld (hl),a
        res 7,l
        set 6,l
        ld a,(pl_fr + 1)
        ld (hl),a
        res 6,l
        ld a,(pl_fr)
        ld (hl),a
        ld a,l
        or $c0
        ld l,a
        ld a,(stp)
        ld (hl),a
        inc e
        pop bc
        djnz .t
        ld a,(hp)                       ; count and layout at the first slot, then the map
        inc a
        ld h,a
        ld a,(pl_s)
        ld l,a
        ld (hl),c
        set 6,l
        ld a,(pl_ly)
        ld (hl),a
        ld bc,(pl_fr)
        ld hl,(fm)
        add hl,bc
        ld a,(pl_s)
        inc a
        ld (hl),a
        call spr_frame                  ; uploaded: the frame's patterns from its file
        inc hl
        inc hl
        ld e,(hl)
        inc hl
        ld d,(hl)
        nextreg $56,SC_PAGE
        ld a,(hp)
        inc a
        ld h,a
        ld a,(pl_s)
        ld l,a
        ld c,(hl)
        ld hl,base
        add a,(hl)
        jp upload

; the entries waiting for their frame's first slot
fixup:  ld a,(spr_n)
        or a
        ret z
        ld b,a
        ld ix,spr_list
.e:     ld a,(ix + 7)
        or a
        jr z,.n
        ld a,(ix + 6)
        inc a
        jr nz,.n
        push bc
        ld c,(ix + 4)
        ld b,(ix + 5)
        call lookup
        pop bc
        jr z,.n                         ; (no patterns)
        dec a
        ld hl,base
        add a,(hl)
        ld (ix + 6),a
.n:     ld de,SPR_ES
        add ix,de
        djnz .e
        ret

; no gap for a new frame: the half from its first slot, every frame the pass draws uploaded in the list's order
; (they fit: 63 patterns at most)
rebuild:
        call clear_map
        call new_stamp
        xor a
        ld (rb_s),a
        ld a,(spr_n)
        or a
        ret z
        ld b,a
        ld ix,spr_list
.e:     push bc
        ld a,(ix + 7)
        or a
        jr z,.n
        ld c,(ix + 4)
        ld b,(ix + 5)
        ld (pl_fr),bc
        call lookup
        jr z,.new
        dec a
        jr .set
.new:   ld a,(ix + 7)                   ; count = columns * rows
        ld (pl_ly),a
        ld e,a
        and 15
        ld d,a
        ld a,e
        rrca
        rrca
        rrca
        rrca
        and 15
        ld e,a
        mul d,e
        ld c,e
        ld a,c
        or a
        ld a,(rb_s)
        jr z,.set                       ; (no patterns)
        push af
        add a,c
        ld (rb_s),a
        pop af
        push af
        call place
        pop af
.set:   ld hl,base
        add a,(hl)
        ld (ix + 6),a
.n:     ld de,SPR_ES
        add ix,de
        pop bc
        djnz .e
        IFDEF FPROF
        ld hl,fp_fb
        inc (hl)
        ENDIF
        ret

; ---- the light frames: the shown set into the hidden half --------------------------------------------------------

; (spr_idle: no set waiting for spr_show, spr_pw set) the frames of the shown half's last pass that the hidden half
; lacks, uploaded there while this frame has time (spr_room); pw_i keeps the place for the next frame
@sc_idle:
        nextreg $56,SC_PAGE
        ld a,(spr_gen)
        ld hl,V_GEN
        cp (hl)
        jp nz,.end                      ; (the tables are old: the next commit empties them)
        ld a,(spr_half)                 ; the shown half's tables (hs_*), then the hidden half's current
        call use_half
        ld a,(hp)
        ld (hs_hp),a
        ld hl,(fm)
        ld (hs_fm),hl
        ld a,(stp)
        ld (hs_st),a
        ld a,(spr_half)
        xor 1
        call use_half
        ld a,(pw_i)
        or a
        jr nz,.go
        call new_stamp                  ; first: the hidden half's frames the shown set uses, kept (stamped)
        ld e,0
.k:     call shown_head
        jr nz,.kn
        call lookup
        jr z,.kn
        push de
        dec a                           ; there: its slots stamped
        ld e,a
        ld a,(hp)
        inc a
        ld h,a
        ld l,e
        ld b,(hl)
        dec h
        ld a,e
        or $c0
        ld l,a
        ld a,(stp)
.km:    ld (hl),a
        inc l
        djnz .km
        pop de
.kn:    inc e
        ld a,e
        cp 63
        jr c,.k
        ld a,1
        ld (pw_i),a
.go:    ld a,(pw_i)                     ; the shown half's next slot (pw_i - 1)
        dec a
        cp 63
        jr nc,.end
        ld e,a
        call shown_head
        jr nz,.nx
        call lookup
        jr nz,.nx                       ; (in the hidden half already)
        ld (pl_fr),bc
        ld a,(hs_hp)                    ; its count and layout
        inc a
        ld h,a
        ld l,e
        ld c,(hl)
        set 6,l
        ld a,(hl)
        ld (pl_ly),a
        call spr_room
        ret c                           ; (no time left this frame: on in the next)
        call first_fit
        jr nz,.nx                       ; (no gap: the pass uploads it if it needs it)
        call place
.nx:    ld hl,pw_i
        inc (hl)
        jr .go
.end:   xor a
        ld (spr_pw),a
        ld (pw_i),a
        ret

; E = slot -> Z: in the shown half (hs_*), a frame used in its pass starts there, BC = the frame; else NZ. E kept
shown_head:
        ld a,(hs_hp)
        ld h,a
        ld a,e
        or $c0
        ld l,a
        ld a,(hs_st)                    ; (the shown half's stamp: its pass's)
        cp (hl)
        ret nz
        ld l,e
        set 7,l                         ; its first slot this one?
        ld a,(hl)
        cp e
        ret nz
        res 7,l
        ld c,(hl)
        set 6,l
        ld b,(hl)
        ld hl,(hs_fm)                   ; (and the map still has it there)
        add hl,bc
        ld a,(hl)
        dec a
        cp e
        ret

; ---- tables ------------------------------------------------------------------------------------------------------

; A = half (0, 1): its tables current (half, base, fm, hp, its stamp in stp). B, D, HL lost
use_half:
        ld (half),a
        ld hl,V_ST
        add hl,a
        ld b,(hl)
        or a
        ld a,b
        ld (stp),a
        ld b,0
        ld hl,FM0
        ld d,SA0
        jr z,.s
        ld b,64
        ld hl,FM1
        ld d,SA1
.s:     ld a,b
        ld (base),a
        ld (fm),hl
        ld a,d
        ld (hp),a
        ret

; a new stamp for the current half (stp): no slot used yet. At a wrap, every slot's stamp cleared
new_stamp:
        ld a,(half)
        ld hl,V_ST
        add hl,a
        ld a,(hl)
        inc a
        jr nz,.ok
        push hl
        ld a,(hp)
        ld h,a
        ld l,$c0
        ld b,64
.c:     ld (hl),0
        inc l
        djnz .c
        pop hl
        ld a,1
.ok:    ld (hl),a
        ld (stp),a
        ret

; the current half's frame map emptied
clear_map:
        ld hl,(fm)
        ld d,h
        ld e,l
        inc de
        ld bc,1023
        ld (hl),0
        ldir
        ret

; the sprite data changed (spr_gen): both halves emptied
gen_check:
        ld a,(spr_gen)
        ld hl,V_GEN
        cp (hl)
        ret z
        ld (hl),a
        ld hl,FM0
        ld de,FM0 + 1
        ld bc,2047
        ld (hl),0
        ldir
        ret

; C patterns (C > 0) from file pattern DE (spr_page's file) to pattern number A. The source address is worked out
; once: a frame's patterns follow each other, 64 to an 8K page (the next page when the address passes $FFFF)
upload:
        IFDEF FPROF
        push af
        ld a,(fp_up)
        add a,c
        ld (fp_up),a
        pop af
        ENDIF
        ld b,a                          ; port $303B: 256-byte slot, bit 7 = second 128 bytes
        srl a
        bit 0,b
        jr z,.s
        or $80
.s:     push bc
        ld bc,$303b
        out (c),a
        pop bc
        ld a,e                          ; page = file page + p / 64, offset (p % 64) * 128
        and $c0
        ld l,a
        ld h,d
        add hl,hl
        add hl,hl                       ; H = p / 64
        ld a,(spr_page)
        add a,h
        ld (up_pg),a
        nextreg $57,a
        ld a,e
        and $3f
        ld h,a
        ld l,0
        srl h
        rr l
        ld a,h
        or $e0
        ld h,a
        ld a,c                          ; A = patterns left
    IFDEF SPROTIR
.p:     ld bc,$805b                     ; 128 bytes to port $5B
        otir
        dec a
        ret z
        inc h
        dec h
        jr nz,.p
        ld h,$e0                        ; (past $FFFF: the next page)
        push af
        ld a,(up_pg)
        inc a
        ld (up_pg),a
        nextreg $57,a
        pop af
        jr .p
    ELSE
; by DMA, one pattern a transfer (its 128 bytes stop the CPU for about 640 T, a third of a sample period: the sample
; interrupt waits at most that long, none is lost): memory from HL, incrementing, to port $5B, continuous, then
; CONTINUE (the same addresses, a new count) for each next pattern; past $FFFF the next page from $E000
        ld bc,DMA_PORT
        ld d,a
        ld a,$83                        ; WR6: disable
        out (c),a
        ld a,$7d                        ; WR0: A -> B, port A's address, the length
        out (c),a
        out (c),l
        out (c),h
        ld a,128
        out (c),a
        xor a
        out (c),a
        ld a,$54                        ; WR1: port A memory, incrementing, timing 2
        out (c),a
        ld a,2
        out (c),a
        ld a,$68                        ; WR2: port B I/O, fixed, timing 2
        out (c),a
        ld a,2
        out (c),a
        ld a,$ad                        ; WR4: continuous, port B's address
        out (c),a
        ld a,$5b
        out (c),a
        xor a
        out (c),a
        ld a,$82                        ; WR5: stop at the end
        out (c),a
        ld a,$cf                        ; WR6: load
        out (c),a
        ld e,$87
.p:     out (c),e                       ; WR6: enable (the pattern goes now)
        dec d
        ret z
        ld a,$d3                        ; WR6: continue
        out (c),a
        ld a,l
        add a,128
        ld l,a
        jr nc,.p
        inc h
        jr nz,.p
        ld h,$e0                        ; (past $FFFF: the next page, its start)
        ld a,(up_pg)
        inc a
        ld (up_pg),a
        nextreg $57,a
        ld a,$1d                        ; WR0: port A's address
        out (c),a
        out (c),l
        out (c),h
        ld a,$cf                        ; WR6: load
        out (c),a
        jr .p
DMA_PORT    equ $6b
    ENDIF

half:       db 0                        ; the current half (use_half), its first pattern, frame map, slot tables
base:       db 0
fm:         dw FM0
hp:         db SA0
stp:        db 0                        ; its stamp now
vnext:      db 0                        ; patterns this pass's drawn frames take, so far
npend:      db 0                        ; new frames this pass (PEND)
pl_fr:      dw 0                        ; place's frame, layout, first slot
pl_ly:      db 0
pl_s:       db 0
rb_s:       db 0                        ; rebuild's next slot
pw_i:       db 0                        ; sc_idle: the shown half's slot to look at next, + 1 (0: the kept ones first)
hs_hp:      db 0                        ; sc_idle: the shown half's slot tables, frame map, stamp
hs_fm:      dw 0
hs_st:      db 0
up_pg:      db 0

        ENDMODULE
