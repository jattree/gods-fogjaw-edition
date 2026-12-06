; Suspend and resume (page 80, after options.asm): SAVE AND QUIT on the in-game options screen writes the whole game
; to /gods/suspend.dat and goes to the menu; the menu then offers CONTINUE QUEST, which loads it and plays on from
; the same pass. One slot, like a handheld's suspend: the file is deleted once it has been loaded, so a lost life
; can't be taken back by loading again and the restart points keep their meaning.
;
; What is saved: whole 8K pages, the same ones whatever the level (engine.md's page table): fixed memory $8000-$BFFF
; (pages 4-5: code and every shared variable), the level tables the game changes (0-2: triggers, switches, events,
; trails), the shot map and walls (12), items (13), monsters (14), waves (15), the map and collision (26-27), and the
; code pages whose own variables are mixed with their code (8 HUD + guardian2, 79 logic + walls, 81 items + familiar,
; 82 weapons, 83 monsters, 84 / 95 waves, 85 guardians). Code pages are only valid in the build that wrote them:
; the header's build id (make.sh: a hash of the assembled code) rejects a save from any other build. Not saved,
; because the level's files give them back: graphics (blocks, sprite banks, the guardian's if it was in), the
; sound effects, the tables nobody writes (3, 6, 7: read again from levWP.gtb). From page 80 itself only the
; shopkeeper's visit count and walk (keeper.asm) matter: they go in the header.
;
; Pages are saved as their changes from how they were loaded: XORed with the same page as it is in the .nex (code
; and fixed memory; the loader leaves the .nex open for this, build.py) or in the level's files (tables, map,
; collision), which leaves mostly zeros, then PackBits-compressed as one stream (control byte c < $80: c + 1 bytes
; as they are, else the next byte c - $80 + 3 times; each page ends a run). The 152 KB of pages come to 6-7 KB.
; NextZXOS writes only about 25 KB a second on JNEXT, so the size is the save's time: about 1.8 s on JNEXT from
; the options screen's fade to the file closed (7.6 s for the pages as they are, 4.8 s packed but not XORed).
;
; File: a 512-byte header, then the stream. Header: magic (8), format version, page count, build id (4), checksum
; (s1, s2: Fletcher-16 sums of the header from +20 and of every page as it is in memory), flags (bit 0: the .nex
; was used), spare, level, soundtrack, the music file's position (4), keeper.asm's 8 bytes, the stream's length
; (4). The magic is written last (a seek back to the start after everything else): a write cut short leaves no
; magic, so no half file is ever offered or loaded. The menu checks the header and the file's length; CONTINUE
; QUEST first unpacks the whole stream into a scratch page for the checksum, so a damaged file is deleted before
; anything in play has been overwritten.
;
; A bad save (another build, a damaged or short stream: the checksum) is deleted. A read that fails (the card, the
; level's files the pages are XORed with, the .nex, the graphics a resume loads) is not the save's fault: the file
; stays and the menu says CONTINUE FAILED. Before the stream is unpacked into the game's pages that is all; after
; it, the code pages (whose variables the stream wrote) are read again from the .nex and the front end starts
; afresh (sus_reload). The file is deleted only once the resume has everything it needs.
;
; Fixed memory is copied to a staging page pair with interrupts off before it is saved (the interrupts' counters
; would change it between the checksum and the write). Restoring it: the saved copy is unpacked into the staging
; pages and copied back except what belongs to the machine rather than the game (sus_skip): the music stream and its
; interrupt's state, the far-call stack, the sound effects' table and channel, the frame counters, the settings
; (gods.cfg's: they stay as the menu has them).

SUS_VER     equ 1
F_UNLINK    equ $ad
SUS_HDR     equ 512                     ; header bytes in the file
SUS_STAGE   equ L2_BANK1 * 2            ; Layer 2 buffer 1's pages (redrawn after): fixed memory staged in the first
SUS_BUF     equ SUS_STAGE + 2           ; two, the stream's 8 KB buffer in the third (MMU7), a page as loaded in the
SUS_SCR     equ SUS_STAGE + 3           ; fourth
SUS_LINE3   equ MENU_OPT_Y + 32         ; the menu's fourth line (OPTIONS when CONTINUE QUEST takes the third)
SUS_NB      equ 48                      ; the .nex's bank list as far as the saved pages need it (banks 0-47)

sus_pages:  db 4, 5, LT_ALF, LT_ALF + 1, LT_TAIL, SHOT_PAGE, ITEM_PAGE, MN_DPAGE, WD_PAGE, MAP_PAGE, COLL_PAGE
            db PG_HUD, PG_LOGIC, PG_ITEMS, PG_WEAPONS, PG_MON, PG_WAVES, PG_WAVES2, PG_GUARD
SUS_N       equ $ - sus_pages
; where each page was loaded from: 0 nowhere (saved as it is), 1 the .nex, 2-4 levWP.gtb's pages 0-2, 5-6 levWP.gld's
; map and collision
sus_src:    db 1, 1, 2, 3, 4, 0, 0, 0, 1, 5, 6
            db 1, 1, 1, 1, 1, 1, 1, 1
            ASSERT $ - sus_src == SUS_N
            ASSERT sus_src - sus_pages == SUS_N && SUS_NB * 2 > PG_HUD && SUS_NB * 2 > PG_LOGIC
            ASSERT SUS_NB * 2 > PG_ITEMS && SUS_NB * 2 > PG_WEAPONS && SUS_NB * 2 > PG_MON && SUS_NB * 2 > PG_WAVES
            ASSERT SUS_NB * 2 > PG_WAVES2 && SUS_NB * 2 > PG_GUARD && SUS_NB * 2 > WD_PAGE

; fixed memory not restored: [from, to) pairs in address order
sus_skip:   dw $8000, start                     ; (the build's flags: a dev bundle's save loads in a full one)
            dw ctc_fx + 1, ctc_pan + 3          ; the sample interrupt's own (music.asm): the effect byte it holds
                                                ; and its pan's target (the code between is any save's: one build)
            dw sd_handle, sd_resume + 4         ; the music stream
            dw mus_path, ring_r + 2             ; (mus_role stays: what the game wants playing)
            dw far_tgt, far_tgt + 2             ; far calls
            dw cur_p3, far_stack + 8
            dw opt_smooth, opt_smooth + 1       ; the SMOOTH setting (gods.cfg's, as the menu has it)
            dw sfx_tab, sfx_idle + 1            ; the sound effects (load_sfx again; the ISR's; the count that
                                                ; centres the pan again, with the pan it belongs to)
            dw frame_flag, nex_h + 1            ; the frame interrupt's counters, the .nex's handle
            dw opt_sfx, cheat_weapons + 1       ; settings (cur_level is the game's)
            dw key_tab, key_tab + 10
            dw $bf00, 0                         ; (the IM2 table; end)
            ASSERT start <= ctc_fx + 1 && ctc_fx < ctc_pan && ctc_pan + 3 <= sd_handle
            ASSERT sd_resume + 4 <= mus_path && ring_r + 2 <= far_tgt && far_tgt + 2 <= cur_p3
            ASSERT far_stack + 8 <= opt_smooth && opt_smooth + 1 <= sfx_tab
            ASSERT sfx_idle + 1 <= frame_flag && nex_h + 1 <= opt_sfx
            ASSERT cheat_weapons + 1 <= key_tab && key_tab + 10 <= $bf00
            ASSERT cheat_weapons + 1 == cur_level

; ---- SAVE AND QUIT (main loop, after the options screen: x_sus_save) -----------------------------------------------
; -> A = 2: saved (main goes to the menu); A = 0: it failed (nothing left on the card), play on with SAVE FAILED
sus_save:
        xor a
        ld (g_quit),a                   ; (the saved game must not quit when it is loaded)
        ld (sus_err),a
        ld hl,(sd_pos)                  ; the music's place, to start it there again
        ld (sus_sdpos),hl
        ld hl,(sd_pos + 2)
        ld (sus_sdpos + 2),hl
        ld a,(mus_set)
        ld (sus_mset),a
        call sd_stop                    ; (the ring would loop while the card is busy)
        call sfx_quiet
        ld a,(cur_level)
        ld (sus_level),a
        ld hl,kpr_visit
        ld de,sus_kpr
        ld bc,8
        ldir
        ld hl,0
        ld (sus_len),hl
        ld (sus_len + 2),hl
        nextreg $56,SUS_STAGE           ; fixed memory staged, interrupts off: its interrupt counters must not
        nextreg $57,SUS_STAGE + 1       ; change between the checksum and the write
        ld hl,$8000
        ld de,$c000
        ld bc,$4000
        di
        ldir
        ei
        call sus_nexhead                ; the .nex's bank list (sus_nexok: it can be used)
        ld a,(sus_nexok)
        ld (sus_flags),a
        call sus_head                   ; version, count, build id; the header's part of the checksum
        ld ix,sus_path
        ld a,'*'
        ld b,FA_WRITE | FA_CREATE_AL
        rst $08
        db F_OPEN
        jp c,.fail0
        ld (sus_h),a
        ld ix,sus_hdr                   ; the header (no magic yet; past SUS_HL whatever follows it here)
        ld bc,SUS_HDR
        call sus_write
        jp c,.fail
        nextreg $57,SUS_BUF             ; the pages, packed through the buffer
        ld de,$e000
        ld hl,sus_pages
        ld b,SUS_N
.p:     push bc
        push hl
        call sus_page
        ld (sus_live),a
        nextreg $56,a
        push de
        ld hl,$c000
        call sus_sum                    ; (the checksum: the page as it is)
        pop de
        pop hl
        push hl
        push de
        nextreg $56,SUS_SCR             ; the page as loaded, XORed with it: its changes
        ld ix,$c000
        call sus_prist
        pop de
        jr c,.raw
        ld a,(sus_live)
        nextreg $57,a
        push de
        call sus_xor
        pop de
        nextreg $57,SUS_BUF
        jr .pk
.raw:   ld a,(sus_live)                 ; (loaded from nowhere: as it is)
        nextreg $56,a
.pk:    ld hl,$c000
        call sus_pack
        pop hl
        pop bc
        inc hl
        djnz .p
        ld hl,$e000                     ; the buffer's last part
        ex de,hl
        or a
        sbc hl,de
        ld b,h
        ld c,l
        call sus_flush
        ld a,(sus_err)
        or a
        jr nz,.fail
        ld hl,(sus_s1)                  ; the checksum, length and magic, then the header again at the start
        ld (sus_ck),hl
        ld hl,(sus_s2)
        ld (sus_ck + 2),hl
        ld hl,sus_magic_s
        ld de,sus_hdr
        ld bc,8
        ldir
        ld a,(sus_h)
        ld bc,0
        ld de,0
        ld ix,0
        ld l,0
        rst $08
        db F_SEEK
        jr c,.fail
        ld ix,sus_hdr
        ld bc,SUS_HL
        call sus_write
        jr c,.fail
        ld a,(sus_h)
        rst $08
        db F_CLOSE
        jr c,.fail0
        ld a,1                          ; the front end: straight to the menu
        ld (sus_tomenu),a
        ld a,2
        ret
.fail:  call sus_close
.fail0: call sus_unlink                 ; (whatever was written)
        ld hl,(sus_sdpos)               ; play on: the music where it was, and say so
        ld (sd_resume),hl
        ld hl,(sus_sdpos + 2)
        ld (sd_resume + 2),hl
        ld a,(mus_set)
        call music_set
        ld hl,sus_failed
        ld a,100
        call msg_post
        xor a
        ret

; the header's fixed fields; the checksum from 0 over its +20 up to the length (which goes in after)
sus_head:
        ld hl,sus_hdr
        ld b,8
.z:     ld (hl),0
        inc hl
        djnz .z
        ld (hl),SUS_VER
        inc hl
        ld (hl),SUS_N
        ld hl,sus_build
        ld de,sus_id
        ld bc,4
        ldir
sus_head_sum:
        ld hl,0
        ld (sus_s1),hl
        ld (sus_s2),hl
        ld hl,sus_hdr + 20
        ld bc,(sus_len - sus_hdr - 20) << 8 | 1
        jr sus_sum_bc

; HL = an 8K page's data: add it to the checksum
sus_sum:
        ld bc,$0020                     ; 32 x 256
sus_sum_bc:                             ; (C rounds of B bytes, B = 0: 256)
        ld de,(sus_s1)
        ld ix,(sus_s2)
.l:     ld a,(hl)
        inc hl
        add a,e
        ld e,a
        jr nc,.n
        inc d
.n:     add ix,de
        djnz .l
        dec c
        jr nz,.l
        ld (sus_s1),de
        ld (sus_s2),ix
        ret

; HL = $C000 (MMU6): pack the page into the stream at DE ($E000 + n, MMU7: written out whenever it is full)
sus_pack:
.next:  bit 5,h                         ; ($E000: the page is done)
        ret nz
        call .runlen
        ld a,b
        cp 3
        jr c,.lit
        add a,$80 - 3                   ; a run: control, byte
        call .put
        ld a,(hl)
        call .put
        ld c,b
        ld b,0
        add hl,bc
        jr .next
.lit:   ld (sus_lit),hl                 ; bytes as they are, until a run of 3 starts (128 at most)
        ld c,0
.l1:    inc c
        inc hl
        bit 5,h
        jr nz,.lend
        ld a,c
        cp 128
        jr z,.lend
        push bc
        call .runlen
        ld a,b
        pop bc
        cp 3
        jr c,.l1
.lend:  ld a,c
        dec a
        call .put
        push hl
        ld hl,(sus_lit)
        ld b,c
.lc:    ld a,(hl)
        inc hl
        call .put
        djnz .lc
        pop hl
        jr .next
; -> B = how many bytes from HL are the same as (HL): 1-130, within the page
.runlen:
        push hl
        ld a,(hl)
        ld bc,129 << 8 | 1
.r1:    inc hl
        bit 5,h
        jr nz,.r2
        cp (hl)
        jr nz,.r2
        inc c
        djnz .r1
.r2:    ld b,c
        pop hl
        ret
; A to the stream; a full buffer is written out
.put:   ld (de),a
        inc de
        ld a,d
        or e
        ret nz
        push bc
        push hl
        ld bc,$2000
        call sus_flush
        pop hl
        pop bc
        ld de,$e000
        ret

; BC bytes of the buffer ($E000) to the file, added to sus_len; sus_err set if they could not be written
sus_flush:
        push bc
        ld ix,$e000
        call sus_write
        pop bc
        jr nc,.ok
        ld a,1
        ld (sus_err),a
.ok:    ld hl,(sus_len)
        add hl,bc
        ld (sus_len),hl
        ret nc
        ld hl,(sus_len + 2)
        inc hl
        ld (sus_len + 2),hl
        ret

; HL -> a sus_pages entry -> A = the page it is in RAM (4 / 5, fixed memory: the staged copy)
sus_page:
        ld a,(hl)
        cp 4
        jr nz,.n4
        ld a,SUS_STAGE
.n4:    cp 5
        ret nz
        ld a,SUS_STAGE + 1
        ret

; MMU6 $C000 ^= MMU7 $E000, 8 KB
sus_xor:
        ld hl,$c000
        ld de,$e000
        ld bc,$0020
.x:     ld a,(de)
        xor (hl)
        ld (hl),a
        inc hl
        inc de
        djnz .x
        dec c
        jr nz,.x
        ret

; HL -> a sus_pages entry, IX = an 8K buffer (mapped): the page as it was loaded (sus_src) into it. Carry: it was
; loaded from nowhere, or (sus_err set) it could not be read. HL kept
sus_prist:
        ld (sus_pbuf),ix
        push hl
        ld de,sus_src - sus_pages
        add hl,de
        ld a,(hl)
        pop hl
        or a
        scf
        ret z
        dec a
        jr nz,.lev
        ld a,(sus_flags)                ; the .nex (if the save uses it)
        rra
        ccf
        ret c
        push hl
        ld a,(hl)
        call sus_nexoff
        pop hl
        jr c,.err
        ld a,(nex_h)
        push hl
        call .read
        pop hl
        ret nc
.err:   ld a,1
        ld (sus_err),a
        scf
        ret
.lev:   push hl                         ; levWP.gtb's pages 0-2, levWP.gld's map and collision (past 48 bytes)
        dec a
        ld de,0
        ld bc,'t' << 8 | 'b'
        cp 3
        jr c,.ext
        sub 3
        ld de,48
        ld bc,'l' << 8 | 'd'
.ext:   rrca                            ; A * $2000
        rrca
        rrca
        add a,d
        ld d,a
        push de
        ld hl,lv_path + 8              ; the level's name (not lv_name: it sets cur_level)
        ld a,(sus_level)
        srl a
        add a,'1'
        ld (hl),a
        inc hl
        ld a,(sus_level)
        and 1
        add a,'a'
        ld (hl),a
        ld hl,lv_path + 12
        ld (hl),b
        inc hl
        ld (hl),c
        ld ix,lv_path
        ld a,'*'
        ld b,FA_READ
        rst $08
        db F_OPEN
        pop de
        jr c,.lx
        ld (sus_ph),a
        ld bc,0
        call .read
        push af
        ld a,(sus_ph)
        rst $08
        db F_CLOSE
        pop af
.lx:    push af
        ld a,'l'                        ; (the name back to .gld)
        ld (lv_path + 12),a
        ld a,'d'
        ld (lv_path + 19),a
        pop af
        pop hl
        ret nc
        jr .err
; A = handle, BCDE = offset: 8 KB from there into (sus_pbuf)
.read:  ld (sus_ph),a
        ld ix,0
        ld l,0
        rst $08
        db F_SEEK
        ret c
        ld ix,(sus_pbuf)
        ld bc,$2000
        ld a,(sus_ph)
        jr rd_exact

; the .nex's list of banks (its header's bytes 18 on, the first SUS_NB: the saved pages' banks) into sus_nexb;
; sus_nexok = 1 if that worked
sus_nexhead:
        xor a
        ld (sus_nexok),a
        ld a,(nex_h)
        cp $ff
        ret z
        ld bc,0
        ld de,18
        ld ix,0
        ld l,0
        rst $08
        db F_SEEK
        ret c
        ld ix,sus_nexb
        ld bc,SUS_NB
        ld a,(nex_h)
        call rd_exact
        ret c
        ld a,1
        ld (sus_nexok),a
        ret

; A = handle, IX = buffer, BC = length: read it all (carry if not)
rd_exact:
        push bc
        rst $08
        db F_READ
        pop hl
        ret c
        or a
        sbc hl,bc
        ret z
        scf
        ret

; A = page -> BCDE = where it is in the .nex (its banks follow the 512-byte header in the order 5, 2, 0, 1, 3, 4,
; 6, 7 ... 111, those it has). Carry: not there
sus_nexoff:
        srl a
        ld (sus_bank),a
        sbc a,a                         ; (the upper half: $2000 on)
        and $20
        ld (sus_half),a
        ld b,0                          ; B = banks before it in the file
        ld hl,.first
.f:     ld a,(hl)
        inc hl
        cp 6
        jr z,.rest
        call .one
        jr c,.got
        jr .f
.rest:  ld c,6
.r:     ld a,c
        call .one
        jr c,.got
        inc c
        ld a,c
        cp SUS_NB
        jr c,.r
        ret                             ; (carry)
.got:   ld a,(sus_bank)                 ; in the file?
        call .has
        scf
        ret z
        ld a,b                          ; 512 + B * $4000 + the half
        srl a
        srl a
        ld c,a
        ld a,b
        and 3
        rrca
        rrca
        ld d,a
        ld a,(sus_half)
        add a,d
        add a,2
        ld d,a
        ld e,0
        ld b,0
        or a
        ret
; A = a bank: carry if it is sus_bank, else B + 1 if the file has it
.one:   push hl
        ld hl,sus_bank
        cp (hl)
        pop hl
        scf
        ret z
        call .has
        jr z,.no
        inc b
.no:    or a
        ret
; A = a bank -> NZ if the file has it
.has:   push hl
        push de
        ld e,a
        ld d,0
        ld hl,sus_nexb
        add hl,de
        ld a,(hl)
        or a
        pop de
        pop hl
        ret
.first: db 5, 2, 0, 1, 3, 4, 6

; IX = data, BC = length: write it all (carry if not)
sus_write:
        push bc
        ld a,(sus_h)
        rst $08
        db F_WRITE
        pop hl
        ret c
        or a
        sbc hl,bc
        ret z
        scf
        ret

sus_close:
        push af
        ld a,(sus_h)
        rst $08
        db F_CLOSE
        pop af
        ret

sus_unlink:
        ld ix,sus_path
        ld a,'*'
        rst $08
        db F_UNLINK
        ret

; ---- reading it back ------------------------------------------------------------------------------------------------

; open the file and check its header (read into IN_STAGE, kept in sus_hdr); the stream is next. Carry: no good (the
; file is closed), with sus_err = 1 if that was a read that failed (or the .nex the save needs could not be read)
sus_open:
        call sus_nexhead
        ld ix,sus_path
        ld a,'*'
        ld b,FA_READ
        rst $08
        db F_OPEN
        jr c,.io0
        ld (sus_h),a
        nextreg $56,IN_STAGE
        ld ix,$c000
        ld bc,SUS_HDR
        call rd_exact
        jr c,.io
        ld hl,$c000
        ld de,sus_hdr
        ld bc,SUS_HL
        ldir
        ld hl,sus_hdr                   ; magic, version, count, build id
        ld de,sus_magic_s
        ld b,8
.m:     ld a,(de)
        cp (hl)
        jr nz,.bad
        inc hl
        inc de
        djnz .m
        ld a,(hl)
        cp SUS_VER
        jr nz,.bad
        inc hl
        ld a,(hl)
        cp SUS_N
        jr nz,.bad
        inc hl
        ld de,sus_build
        ld b,4
.id:    ld a,(de)
        cp (hl)
        jr nz,.bad
        inc hl
        inc de
        djnz .id
        ld a,(sus_flags)                ; (made with the .nex: it must be there)
        rra
        jr nc,.nx
        ld a,(sus_nexok)
        or a
        jr z,.io
.nx:    ld hl,0                         ; the stream from the start (an empty buffer)
        ld (sus_ip),hl
        ld (sus_iend),hl
        ld a,(sus_level)
        cp 8
        ccf
        ret nc
.bad:   call sus_close
        scf
        ret
.io:    call sus_close
.io0:   ld a,1
        ld (sus_err),a
        scf
        ret

; A = the stream's next byte (MMU7 = SUS_BUF: read 8 KB at a time, the last read only what the header's length has
; left; sus_len counts down). A read that fails or comes back short sets sus_err bit 0, the stream running past
; its length bit 1; after either nothing more is read (the page in hand decodes from what the buffer holds, and the
; pass fails)
sus_get:
        push hl
        push de
        ld hl,(sus_ip)
        ld de,(sus_iend)
        or a
        sbc hl,de
        add hl,de
        call z,.fill
        ld a,(hl)
        inc hl
        ld (sus_ip),hl
        pop de
        pop hl
        ret
; -> HL = $E000: the buffer filled, sus_iend after its last byte
.fill:  push bc
        push ix
        ld bc,$2000
        ld a,(sus_err)
        or a
        jr nz,.end
        ld hl,(sus_len + 2)             ; BC = what is left, at most 8 KB
        ld a,h
        or l
        jr nz,.rd
        ld hl,(sus_len)
        sbc hl,bc
        jr nc,.rd
        add hl,bc
        ld b,h
        ld c,l
        ld a,b
        or c
        ld a,2
        jr z,.err
.rd:    ld hl,(sus_len)
        or a
        sbc hl,bc
        ld (sus_len),hl
        jr nc,.nb
        ld hl,(sus_len + 2)
        dec hl
        ld (sus_len + 2),hl
.nb:    ld ix,$e000
        ld a,(sus_h)
        push bc
        call rd_exact
        pop bc
        ld a,1
        jr nc,.end
.err:   ld (sus_err),a
        ld bc,$2000
.end:   ld hl,$e000
        add hl,bc
        ld (sus_iend),hl
        ld hl,$e000
        pop ix
        pop bc
        ret

; unpack the stream's next page to HL = $C000 (MMU6), never past $E000
sus_unpack:
.c:     bit 5,h
        ret nz
        call sus_get
        cp $80
        jr nc,.run
        inc a
        ld b,a
.l:     call sus_get
        bit 5,h
        ret nz
        ld (hl),a
        inc hl
        djnz .l
        jr .c
.run:   sub $80 - 3
        ld b,a
        call sus_get
.r:     bit 5,h
        ret nz
        ld (hl),a
        inc hl
        djnz .r
        jr .c

; HL -> a sus_pages entry, A = a page: the stream's next page into it (MMU6), undone from the page as loaded, and
; added to the checksum
sus_getpage:
        nextreg $56,a
        push hl
        ld hl,$c000
        call sus_unpack
        pop hl
        nextreg $57,SUS_SCR
        ld ix,$e000
        call sus_prist
        call nc,sus_xor
        nextreg $57,SUS_BUF
        ld hl,$c000
        jp sus_sum

; A = IN_STAGE: every page into that scratch page; 0: each into its own (fixed memory: the staging pages). The file
; opened, all of its pages, the file closed. Z: the checksum matches and nothing failed (sus_err: 1 a read failed,
; 2 the stream ran past its length; 0 and NZ: a bad header or checksum). Stops at the first failure
sus_pass:
        ld (sus_dst),a
        call sus_open
        jr c,.nz
        call sus_head_sum
        nextreg $57,SUS_BUF
        ld hl,sus_pages
        ld b,SUS_N
.p:     push bc
        push hl
        ld a,(sus_dst)
        or a
        call z,sus_page
        call sus_getpage
        pop hl
        pop bc
        ld a,(sus_err)
        or a
        jr nz,.x
        inc hl
        djnz .p
.x:     call sus_close
        ld a,(sus_err)
        or a
        ret nz
        ld hl,(sus_s1)
        ld de,(sus_ck)
        sbc hl,de
        ret nz
        ld hl,(sus_s2)
        ld de,(sus_ck + 2)
        sbc hl,de
        ret
.nz:    or 1
        ret

; the menu: sus_ok = 1 when there is a suspended game to offer (a good header, and the file's exact length)
sus_check:
        xor a
        ld (sus_ok),a
        call sus_open
        ret c
        ld hl,(sus_len)                 ; its last byte (SUS_HDR + length - 1) must be there, and nothing after it
        ld de,SUS_HDR - 1
        add hl,de
        ex de,hl
        ld hl,(sus_len + 2)
        ld bc,0
        adc hl,bc
        ld b,h
        ld c,l
        ld a,(sus_h)
        ld ix,0
        ld l,0
        rst $08
        db F_SEEK
        jr c,.no
        ld ix,$c000
        ld bc,2
        ld a,(sus_h)
        rst $08
        db F_READ
        jr c,.no
        dec bc
        ld a,b
        or c
        jr nz,.no
        inc a
        ld (sus_ok),a
.no:    jp sus_close

; CONTINUE QUEST chosen: unpack the whole file once into a scratch page for its checksum, before anything is
; overwritten. NC: good, and sus_go set (the front end returns; viewer.asm resume loads it). Carry: the menu again;
; a bad file deleted, or a read that failed (sus_cfail: the menu says CONTINUE FAILED, the file stays)
sus_continue:
        call sd_stop
        xor a
        ld (sus_err),a
        ld a,IN_STAGE
        call sus_pass
        jr nz,.no
        inc a
        ld (sus_go),a
        ret
.no:    ld a,(sus_err)
        rra
        jp c,sus_cf
        call sus_unlink
        scf
        ret

; ---- the resume (viewer.asm resume, through x_sus_load) -----------------------------------------------------------
; the saved level's graphics and tables (sus_hdr: sus_continue's), then the saved pages over them, the guardian's
; bank if it was in, fixed memory last; the file deleted. Carry: something could not be read: the file kept, the
; code pages as loaded (sus_reload) if the stream had reached them, and the caller starts the front end again, on
; the menu with CONTINUE FAILED
sus_load:
        ld a,(cur_level)                ; (the menu's start level, if this fails: lv_name sets it)
        ld (sus_cl),a
        xor a
        ld (sus_err),a
        call load_hud
        jr c,.fail0
        ld a,(sus_level)
        call load_sprites
        jr c,.fail0
        ld a,(sus_level)
        call load_level
        jr c,.fail0
        ld a,(sus_level)
        call load_tables
        jr c,.fail0
        xor a
        call sus_pass                   ; (from here the game's pages are the save's)
        jr nz,.fail1
        nextreg $56,PG_GUARD            ; the guardian's sprites, if they were in (a fight over, its corpse)
        ld a,(gd.gload - $6000 + $c000)
        or a
        jr z,.ng
        ld a,(gd.gw - $6000 + $c000)
        call load_grd
        jr c,.fail1
.ng:    call sus_fixed
        call sus_unlink                 ; loaded: the slot is empty again
        or a
        ret
.fail1: call sus_reload
.fail0: ld a,(sus_cl)
        ld (cur_level),a
        ld a,1
        ld (sus_tomenu),a
sus_cf: ld a,1
        ld (sus_cfail),a
        scf
        ret

; fixed memory, the shopkeeper and the music's place from the save
sus_fixed:
        nextreg $56,SUS_STAGE           ; fixed memory back ($C000 + x -> $8000 + x), but sus_skip's ranges
        nextreg $57,SUS_STAGE + 1
        ld de,$8000
        ld hl,sus_skip
.r:     ld c,(hl)                       ; BC = the next skipped range's start
        inc hl
        ld b,(hl)
        inc hl
        push hl
        ld h,b                          ; copy DE .. BC - 1
        ld l,c
        or a
        sbc hl,de
        jr z,.none
        ld b,h
        ld c,l
        ld h,d
        ld a,h
        add a,$40
        ld h,a
        ld l,e
        ldir
.none:  pop hl
        ld e,(hl)                       ; DE = its end (0: done)
        inc hl
        ld d,(hl)
        inc hl
        ld a,d
        or e
        jr nz,.r
        ld hl,sus_kpr                   ; the shopkeeper's state (page 80)
        ld de,kpr_visit
        ld bc,8
        ldir
        ld a,(sus_mset)                 ; the music from where it was, if the same soundtrack
        ld hl,mus_set
        cp (hl)
        ret nz
        ld hl,(sus_sdpos)
        ld (sd_resume),hl
        ld hl,(sus_sdpos + 2)
        ld (sd_resume + 2),hl
        ret

; a resume that failed once the stream had been unpacked into the game's pages: the code pages (code and variables)
; read again from the .nex, as the loader left them (fixed memory was unpacked into the staging pages, untouched;
; the level's pages come with the next game's files). Without the .nex to read them from: a reset
sus_reload:
        xor a
        ld (sus_err),a
        ld hl,sus_pages + 2
        ld b,SUS_N - 2
.l:     push bc
        push hl
        ld de,SUS_N                     ; (sus_src: loaded from the .nex?)
        add hl,de
        ld a,(hl)
        pop hl
        dec a
        jr nz,.n
        ld a,(hl)
        nextreg $56,a
        ld ix,$c000
        call sus_prist
.n:     pop bc
        inc hl
        djnz .l
        ld a,(sus_flags)
        rra
        jr nc,.rst
        ld a,(sus_err)
        or a
        ret z
.rst:   nextreg $02,1                   ; (a soft reset: NextZXOS)
        jr $

; ---- the menu (intro.asm menu_hook, with a suspended game) --------------------------------------------------------
; CONTINUE QUEST on the third line, OPTIONS on a fourth (its arrows: option 0's, 96 lines down), the edition under
; them; the arrows start at CONTINUE QUEST
sus_menu_hook:
        ld hl,txt_gold
        ld (txt_map),hl
        ld hl,s_continue
        ld a,MENU_OPT_Y
        call draw_text
        ld hl,s_options
        ld a,SUS_LINE3
        call draw_text
        ld hl,txt_grey
        ld (txt_map),hl
        ld hl,s_edition
        ld a,(sus_cfail)                ; (or what went wrong)
        or a
        jr z,.ed
        ld hl,s_cfail
.ed:    ld a,SUS_LINE3 + 24
        call draw_text
        nextreg $56,IN_ARROWS           ; option 3: after the last option's spans
        ld a,($c000)                    ; (two span blocks an option)
        add a,a
        ld b,a
        ld hl,$c002
.sk:    ld e,(hl)
        inc hl
        ld d,(hl)
        inc hl
        add hl,de
        djnz .sk
        ld (sus_ap),hl                  ; option 3's erase spans: option 0's draw spans moved, the screen's pixels
        ld hl,$c002
        ld e,(hl)
        inc hl
        ld d,(hl)
        inc hl
        add hl,de                       ; HL -> option 0's draw spans (length first)
        push hl
        xor a
        call sus_spans
        pop hl
        ld a,1                          ; and its draw spans: the same, moved
        call sus_spans
        ld hl,$c000
        inc (hl)
        xor a                           ; the arrows from BEGIN QUEST to CONTINUE QUEST
        ld c,0
        call arrow_spans
        ld a,2
        ld c,1
        call arrow_spans
        ld a,2
        ld (menu_sel),a
        ld (menu_go),a
        ret

; HL -> a span block (length, then spans: column word, first line, count, pixels): append it to (sus_ap) 96 lines
; down, with its own pixels (A = 1) or buffer 0's there (A = 0)
sus_spans:
        ld (sus_own),a
        ld c,(hl)
        inc hl
        ld b,(hl)
        inc hl
        ld de,(sus_ap)
        ex de,hl
        ld (hl),c
        inc hl
        ld (hl),b
        inc hl
        ex de,hl
        push hl
        add hl,bc
        ld (sus_end),hl
        pop hl
.s:     push hl                         ; HL = source, DE = destination
        ld bc,(sus_end)
        or a
        sbc hl,bc
        pop hl
        jr nc,.done
        ld c,(hl)                       ; BC = column
        inc hl
        ld b,(hl)
        inc hl
        ld a,c
        ld (de),a
        inc de
        ld a,b
        ld (de),a
        inc de
        ld a,(hl)                       ; first line + 96
        inc hl
        add a,96
        ld (de),a
        inc de
        ld (sus_y),a
        ld a,(hl)                       ; count
        inc hl
        ld (de),a
        inc de
        ld (sus_cnt),a
        ld a,c                          ; buffer 0's page for the column (MMU7)
        rlca
        rlca
        rlca
        and 7
        sla b
        sla b
        sla b
        or b
        add a,L2_BANK0 * 2
        nextreg $57,a
        ld a,c
        and 31
        or $e0
        ld b,a
        ld a,(sus_y)
        ld c,a                          ; BC -> buffer 0 at (column, line)
        ld a,(sus_cnt)
.px:    ex af,af'
        ld a,(sus_own)
        or a
        ld a,(hl)
        jr nz,.own
        ld a,(bc)
.own:   ld (de),a
        inc hl
        inc de
        inc c
        ex af,af'
        dec a
        jr nz,.px
        jr .s
.done:  ld (sus_ap),de
        ret

sus_path:   db "suspend.dat", 0
sus_magic_s: db "GODSSUSP"
s_continue: db "CONTINUE QUEST", 0
sus_failed: db "SAVE FAILED", 0
s_cfail:    db "CONTINUE FAILED", 0
sus_build:  dd 0                        ; the build id (make.sh patches it into page80.bin)
sus_h:      db 0
sus_ok:     db 0                        ; the menu: a suspended game can be continued
sus_tomenu: db 0                        ; just saved: the front end goes straight to the menu
sus_err:    db 0                        ; 1: a write or read failed (the card, a page as loaded); 2: the stream ran out
sus_cfail:  db 0                        ; the last CONTINUE QUEST could not read what it needed (the menu says so)
sus_cl:     db 0
sus_dst:    db 0
sus_live:   db 0
sus_pbuf:   dw 0
sus_ph:     db 0
sus_bank:   db 0
sus_half:   db 0
sus_nexok:  db 0                        ; the .nex is open (nex_h) and its bank list is in sus_nexb
sus_nexb:   ds SUS_NB
sus_s1:     dw 0
sus_s2:     dw 0
sus_lit:    dw 0
sus_ip:     dw 0                        ; the stream's next byte in its buffer (at sus_iend: read the next 8 KB)
sus_iend:   dw 0                        ; after the buffer's last byte ($0000: a full 8 KB)
sus_ap:     dw 0
sus_end:    dw 0
sus_y:      db 0
sus_own:    db 0
sus_cnt:    db 0
; the header (the first SUS_HL of the file's 512 bytes; the rest are whatever followed it here)
sus_hdr:    ds 8                        ; magic
            db 0, 0                     ; version, page count
sus_id:     ds 4
sus_ck:     ds 4                        ; s1, s2
sus_flags:  db 0                        ; bit 0: pages are XORed with the .nex's
            db 0
sus_level:  db 0                        ; +20: checksummed from here
sus_mset:   db 0
sus_sdpos:  ds 4
sus_kpr:    ds 8                        ; keeper.asm kpr_visit .. kpr_step
sus_len:    ds 4                        ; the stream's length (counts down as the stream is read)
SUS_HL      equ $ - sus_hdr
            ASSERT sus_level - sus_hdr == 20
            ASSERT kpr_step + 1 - kpr_visit == 8
