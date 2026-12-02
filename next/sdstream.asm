; Streamed music from the SD card (esxDOS API under NextZXOS), into the same RING the CTC ISR plays (music.asm).
;
; A track file: 8-byte header "GM", version 1, 0, loop start (32-bit little-endian, byte offset in the file, counted
; from the start of the file including the header), then 8-bit unsigned mono samples at 15625 Hz. At the end of the
; file the stream seeks back to the loop start; a jingle has loop start = file size (it then plays silence).
;
; esxDOS calls (RST $08 + function byte): F_OPEN $9A (A = drive '*', IX = name, B = mode), F_READ $9D (A = handle,
; IX = buffer, BC = length -> BC = read), F_SEEK $9F (A = handle, BCDE = offset, IXL = mode 0 = from the start: for
; non-dot callers IX replaces HL, so the mode is IXL, not L), F_CLOSE $9B. Carry set on error. Our CTC ISR keeps running during the calls (its vectors, code and RING are outside the DivMMC pages).

F_OPEN      equ $9a
F_CLOSE     equ $9b
F_READ      equ $9d
F_SEEK      equ $9f
FA_READ     equ $01
FA_WRITE    equ $02
FA_CREATE_AL equ $0c                    ; create, or truncate
F_WRITE     equ $9e

; HL = zero-terminated path: open the track and start streaming it (carry set if it could not be opened)
sd_play:
        push hl
        call sd_stop
        pop ix
        ld a,'*'
        ld b,FA_READ
        rst $08
        db F_OPEN
        ret c
        ld (sd_handle),a
        ld ix,sd_header                 ; header: magic and loop start
        ld bc,8
        rst $08
        db F_READ
        jr c,.bad
        ld a,(sd_header)
        cp 'G'
        jr nz,.bad
        ld hl,8                         ; file position: just past the header
        ld (sd_pos),hl
        ld hl,0
        ld (sd_pos + 2),hl
        ld hl,(sd_resume)               ; start part-way in, if asked (sd_resume: file offset, then cleared)
        ld a,h
        or l
        ld de,(sd_resume + 2)
        or d
        or e
        jr z,.start
        ld a,(sd_handle)
        ld de,(sd_resume)
        ld bc,(sd_resume + 2)
        ld ix,0
        ld l,0
        rst $08
        db F_SEEK
        jr c,.bad
        ld hl,(sd_resume)
        ld (sd_pos),hl
        ld hl,(sd_resume + 2)
        ld (sd_pos + 2),hl
        ld hl,0                         ; used: the next track starts from the top
        ld (sd_resume),hl
        ld (sd_resume + 2),hl
.start:
        xor a                           ; (fed: ring_watch counts from here)
        ld (mus_fed),a
        ld hl,RING                      ; prime the whole ring, then start the timer
        ld (ring_w),hl
        ld (ring_r),hl
        xor a
        ld (sd_eofs),a
        ld bc,RING_MASK
        call sd_fill_bc
        call ctc_start
        ld a,1
        ld (mus_on),a
        or a
        ret
.bad:   call sd_close
        scf
        ret

sd_stop:
        call stream_stop
        xor a
        ld (mus_on),a
sd_close:
        ld a,(sd_handle)
        or a
        ret z
        rst $08
        db F_CLOSE
        xor a
        ld (sd_handle),a
        ret

; per frame: refill the ring behind the ISR's read pointer
sd_frame:
        ld hl,(ring_r)
        ld de,(ring_w)
        or a
        sbc hl,de
        dec hl
        ld a,h
        and RING_MASK >> 8
        ld b,a
        ld c,l
        ld a,b
        or c
        ret z
; BC bytes into the ring at ring_w, in up to two pieces (the ring wraps), seeking back to the loop at end of file
sd_fill_bc:
        ld (sd_want),bc
.more:  ld hl,(sd_want)
        ld a,h
        or l
        ret z
        ld de,(ring_w)                  ; piece = min(want, bytes to the end of the ring)
        ld hl,RING + RING_MASK + 1
        or a
        sbc hl,de
        ld bc,(sd_want)
        push hl
        or a
        sbc hl,bc
        pop hl
        jr c,.piece                     ; to-end < want: read to the end of the ring
        ld h,b
        ld l,c
.piece: ld b,h
        ld c,l
        ld ix,(ring_w)
        ld a,(sd_handle)
        rst $08
        db F_READ
        jr c,.eof
        ld a,b
        or c
        jr z,.eof                       ; nothing left: loop
        xor a
        ld (sd_eofs),a
        ld hl,(sd_pos)                  ; file position += read
        add hl,bc
        ld (sd_pos),hl
        jr nc,.pos
        ld hl,(sd_pos + 2)
        inc hl
        ld (sd_pos + 2),hl
.pos:   ld hl,(ring_w)                  ; advance by what was read
        add hl,bc
        ld a,h
        and RING_MASK >> 8
        or RING >> 8
        ld h,a
        ld (ring_w),hl
        ld hl,(sd_want)
        or a
        sbc hl,bc
        ld (sd_want),hl
        jr .more
.eof:   ld hl,sd_eofs                   ; twice in a row (a jingle, loop start = end): silence
        inc (hl)
        ld a,(hl)
        cp 2
        jr nc,.quiet
        ld a,(sd_handle)                ; back to the loop start
        ld de,(sd_header + 4)
        ld bc,(sd_header + 6)
        ld ix,0                         ; mode 0: from the start (IXL; L too for safety)
        ld l,0
        rst $08
        db F_SEEK
        jr c,.quiet
        ld hl,(sd_header + 4)
        ld (sd_pos),hl
        ld hl,(sd_header + 6)
        ld (sd_pos + 2),hl
        jp .more
.quiet: ld bc,(sd_want)
        ld hl,(ring_w)
.q:     ld a,b
        or c
        jr z,.qd
        ld (hl),$80
        inc hl
        res 4,h
        dec bc
        jr .q
.qd:    ld (ring_w),hl
        ld hl,0
        ld (sd_want),hl
        ret

sd_handle:  db 0
sd_header:  ds 8
sd_want:    dw 0
sd_eofs:    db 0
sd_pos:     ds 4                        ; file position of the next byte read
sd_resume:  ds 4                        ; sd_play starts here when non-zero (and clears it)
