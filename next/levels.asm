; Levels from the SD card: /gods/data/levWP.gld into the pages the drawing and collision code read (map MAP_PAGE,
; collision COLL_PAGE, blocks from BLK_PAGE), and the hero frames /gods/data/hero.gfr into HERO_PAGE+
; (scripts/make_bundle.py has the formats). A missing file leaves what the .nex brought (test builds embed level 1a).

; A = level 0-7 (1a, 1b, 2a .. 4b): load it. Carry if it is not on the card.
load_level:
        call lv_name                    ; "levWP": W = level / 2 + 1, P = a or b
        ld ix,lv_path
        call lv_open
        ret c
        ld ix,lv_head                   ; header, then the palette into pal
        ld bc,16
        call lv_read
        jp c,lv_close
        ld ix,pal
        ld bc,32
        call lv_read
        jp c,lv_close
        ld a,MAP_PAGE                   ; map, collision, blocks: whole pages until the file ends
        ld b,2 + 8
        jp lv_pages

; the level's tables (A = level 0-7): /gods/data/levWP.gtb into pages 0, 1, 2, 3, 6, 7 (engine.md)
load_tables:
        call lv_name
        ld a,'t'                        ; .gld -> .gtb
        ld (lv_path + 12),a
        ld a,'b'
        ld (lv_path + 13),a
        ld ix,lv_path
        call lv_open
        push af
        ld a,'l'                        ; (the name back to .gld)
        ld (lv_path + 12),a
        ld a,'d'
        ld (lv_path + 13),a
        pop af
        ret c
        ld hl,.pages
.p:     ld a,(hl)
        cp $ff
        jp z,lv_close
        push hl
        nextreg $56,a
        ld ix,$c000
        ld bc,$2000
        call lv_read
        pop hl
        jp c,lv_close
        inc hl
        jr .p
.pages: db LT_ALF, LT_ALF + 1, LT_TAIL, LT_OBJ, LT_WPN, LT_PAT, $ff

; A = level 0-7 -> its name in lv_path ("levWP")
lv_name:
        ld (cur_level),a
        srl a
        add a,'1'
        ld (lv_path + 8),a
        ld a,(cur_level)
        and 1
        add a,'a'
        ld (lv_path + 9),a
        ret

; the sprite banks: the fixed one (hero, items, shots, effects) and the level's monsters (A = level 0-7). Carry if
; either could not be read (the level's is still tried)
load_sprites:
        srl a
        add a,'1'
        ld (spl_path + 11),a
        ld ix,spf_path
        call lv_open
        call nc,.fix
        sbc a,a                         ; A = $FF: the fixed bank failed
        push af
        ld ix,spl_path
        call lv_open
        ld a,SPR_LEV_PAGE
        ld b,8
        call nc,lv_pages
        pop bc
        ret c
        ld a,b
        add a,a                         ; (carry from the fixed bank)
        ret
.fix:   ld a,SPR_FIX_PAGE
        ld b,16
        jr lv_pages

; the guardian's sprite bank (A = world 1-4): /gods/data/sprgrdN.gsp into SPR_GRD_PAGE+ (guardian.asm)
load_grd:
        add a,'0'
        ld (spg_path + 11),a
        ld ix,spg_path
        call lv_open
        ret c
        ld a,SPR_GRD_PAGE
        ld b,9                          ; (9 pages, 86-94: the largest, sprgrd2, is 68480 bytes; 95 is the waves' second page)
        jr lv_pages

; the sound effects into pages 63-70, their table into fixed memory
load_sfx:
        ld ix,sfx_path
        call lv_open
        ret c
        ld a,SFX_PAGE
        ld b,8
        call lv_pages
        jp sfx_table

; the menus' sound effects (sfxfe.gsx, make_bundle.py: 19 and 29 in one page) into page 63, their table into fixed
; memory: the front end uses pages 64-70 for its own data; the game's are loaded again for play
load_fesfx:
        ld ix,sfxfe_path
        call lv_open
        ret c
        ld a,SFX_PAGE
        ld b,1
        call lv_pages
        jp sfx_table

; the HUD's graphics into page 9
load_hud:
        ld ix,hud_path
        call lv_open
        ret c
        ld a,9
        ld b,1
        jp lv_pages

; the hero's frames
load_hero:
        ld ix,hero_path
        call lv_open
        ret c
        ld a,HERO_PAGE
        ld b,8
        ; fall through

; A = first page, B = most pages: read the rest of the open file into them, 8 KB a page
lv_pages:
        push bc
        push af
        nextreg $56,a
        ld ix,$c000
        ld bc,$2000
        call lv_read
        pop de                          ; D = page
        pop hl                          ; H = pages left
        jr c,lv_close
        ld a,b                          ; a short read: the end of the file (normal, so carry clear)
        cp $20
        jr nc,.full
        xor a
        jr lv_close
.full:
        ld a,d
        inc a
        ld b,h
        djnz lv_pages
lv_close:
        push af
        ld a,(lv_handle)
        rst $08
        db F_CLOSE
        pop af
        ret

lv_open:
        ld a,(spr_gen)                  ; (any file: sprite data may change, sprites.asm spr_flush)
        inc a
        ld (spr_gen),a
        ld a,'*'
        ld b,FA_READ
        rst $08
        db F_OPEN
        ret c
        ld (lv_handle),a
        ret

lv_read:
        call mus_feed                   ; (the music fed between a load's reads)
        ld a,(lv_handle)
        rst $08
        db F_READ
        ret

lv_path:    db "data/levWP.gld", 0
hero_path:  db "data/hero.gfr", 0
spf_path:   db "data/sprfix.gsp", 0
hud_path:   db "data/hud.gfx", 0
sfx_path:   db "data/sfx.gsx", 0
sfxfe_path: db "data/sfxfe.gsx", 0
spl_path:   db "data/sprlevN.gsp", 0
spg_path:   db "data/sprgrdN.gsp", 0
lv_handle:  db 0
lv_head:    ds 16
