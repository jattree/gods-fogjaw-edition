; The shop (page 62 with front2.asm, which includes this file).
;
;   shop_run: the shop screen (/gods/data/shop.gsc) with the shop sprites (/gods/data/sprshop.gsp) loaded into the
;       level monsters' bank (pages 71+). Its list: the password start's (by cur_level) while g_password_start
;       is set, else the shopkeeper's visit list [(level - 1) * 2 + visit], visit 0 then 1 within a level
;       (from 0 again when g_level changes). On EXIT "loading.....", a fade, and the level's
;       monsters (sprlevN.gsp) back in their bank. The caller redraws the playfield (game_screen: after_pass does).
;       Leaves pages 63-70 (the sound effects) alone. Interrupts on.
;   shop_sprites: just the shop sprites into the monsters' bank (frames 448+: shopspr 0-15 is the walking
;       shopkeeper), for a walker before the shop; shop_run loads them again.
;
; The grid: 3 x 6 cells from (96, 53), 32 apart, the item icon at +8, +7 (frame 170 + object, 302 + weapon); cell 17
; is EXIT. Up/down/left/right move (held: repeats every 2 passes after 8), fire on an item describes it in the
; scroller, fire on it again buys it (a weapon that would replace another first warns, and is bought on the next fire;
; the old one is traded in for half its price per power level). One pass every 2 frames.
;
; The familiar's objects (39 familiar, 40 magic wings, 41 power claws) go to familiar.asm (x_fam_item); 40 and 41 are
; offered only while the familiar lives.
; Shared state used: g_gold (32-bit), g_energy / g_energy_shown, g_lives, g_inv / g_inv_sel, g_weapon / g_power
; (g_power taken as the weapon's current power: the trade-in is price * (power - base + 1) / 2),
; g_halfdmg. Weapons go through x_weapon_pickup (A = weapon: it must pick the bank, add a level to a weapon already
; held, or install it replacing the bank's old one), power potions through x_wpn_power_up
; (A = 1 or 2), the weapon arcs through x_wpn_spread (A = 0 standard, 1 intense, 2 wide).

SH_FIRST    equ SPR_LEV_FIRST           ; the shop group's first frame
SH_FONT     equ SH_FIRST + 43           ; shopfnt: + ASCII code
SH_SCRX     equ 112                     ; the scroller: the ST's window starts here (a text's x counts from it),
SH_SCRL     equ 120                     ; and these are the first and last columns between its caps
SH_SCRR     equ 232
SH_LINE     equ 175 + FL_TOP - 32       ; its first row's video line (the picture's row 32 is line 0)
SH_AHEAD    equ 90                      ; sh_scroll never begins to draw in this many lines before SH_LINE
SH_EXIT     equ 17

shop_sprites:
        ld ix,p_sprshop
        ld b,FA_READ
        call fl_open
        ret c
        ld a,SPR_LEV_PAGE
        ld b,8
        jp fl_pages

; the shop group's font reaches frame 613, past SPR_GRD_FIRST: spr_shop keeps spr_frame in the level bank meanwhile
shop_run:
        ld a,1
        ld (spr_shop),a
        call .run
        push af
        xor a
        ld (spr_shop),a
        pop af
        ret
.run:   ld a,(g_password_start)
        or a
        jr nz,.pw
        ld a,(g_level)                  ; the shopkeeper: this level's visit 0, then 1
        ld hl,sh_vlevel
        cp (hl)
        ld (hl),a
        jr z,.same
        xor a
        ld (sh_visit),a
.same:  ld a,(g_level)
        dec a
        add a,a
        ld hl,sh_visit
        add a,(hl)
        ld b,a
        ld a,(hl)
        cp 1
        adc a,0                         ; (at most 1)
        ld (hl),a
        ld a,b
        and 7
        jr .l
.pw:    ld a,(cur_level)                ; password start: level 1, 2 -> L1 #2, 3 -> L2 #2, 4 -> L3 #2
        srl a
        ld hl,pass_lists
        add a,l
        ld l,a
        adc a,h
        sub l
        ld h,a
        ld a,(hl)
.l:     ld (sh_list),a
        call shop_sprites
        ld ix,p_shop
        call fl_screen
        ld hl,pal                       ; in the game's palette, not shop.pi1's (the sky is
        ld de,fl_hdr + 4                ; colour 1, entries 16+)
        ld bc,32
        ldir
        ld hl,(g_gold)                  ; the money shown rolls toward the gold
        ld (sh_money),hl
        ld hl,(g_gold + 2)
        ld (sh_money + 2),hl
        xor a
        ld (sh_cur),a
        ld (sh_rc),a
        ld (sh_last),a
        ld (sh_warn),a
        ld hl,sh_bought
        ld (hl),a
        inc hl
        ld (hl),a
        inc hl
        ld (hl),a
        ld a,$ff
        ld (sh_sel),a
        ld hl,s_none
        call sh_post
        call sh_build
        call sh_grid
        call sh_moneyshow
        call sh_jar
        call sh_scroll
        call sh_caps
        xor a
        call fl_fade
        call fl_sync
.pass:  call sh_scroll                  ; first: the two waits end just after a frame interrupt (unless the
        call sh_input                   ; music's card read was slow) whatever the pass before took: a cursor
        call sh_money_step              ; move is 325 lines, a purchase about 3,000. sh_scroll waits if it must
        call sh_energy_step
        call fl_wait
        call fl_wait
        ld a,(sh_exit)
        or a
        jr z,.pass
        ld hl,s_loading                 ; EXIT: "loading.....", then back to the level
        call sh_post
        ld b,30
.ld:    push bc
        call sh_scroll
        call fl_wait
        call fl_wait
        pop bc
        djnz .ld
        ld a,1
        call fl_fade
        xor a
        ld (sh_exit),a
        ld a,(g_level)                  ; the level's monsters back in their bank
        add a,'0'
        ld (p_sprlev + 11),a
        ld ix,p_sprlev
        ld b,FA_READ
        call fl_open
        jr c,.done
        ld a,SPR_LEV_PAGE
        ld b,8
        jp fl_pages
.done:  ret

; ---- input, once a pass ------------------------------------------------------------------------------------------

sh_input:
        call fl_keys
        ld (sh_keys),a
        and $0f
        ld c,a
        jr nz,.held
        xor a
        ld (sh_rc),a
        ld (sh_last),a
        jr .fire
.held:  ld a,(sh_last)
        or a
        jr nz,.same
        ld a,1
        ld (sh_rc),a
        ld a,c
        ld (sh_last),a
        jr .move
.same:  cp c
        jr z,.cnt
        xor a                           ; another direction while one is held: no move
        ld (sh_rc),a
        jr .fire
.cnt:   ld hl,sh_rc
        inc (hl)
        ld a,(hl)
        cp 8
        jr c,.fire
        ld (hl),6
.move:  ld a,(sh_cur)
        ld b,a
        bit 3,c                         ; right
        jr z,.l
        cp SH_EXIT
        jr nc,.l
        inc a
.l:     bit 2,c
        jr z,.u
        or a
        jr z,.u
        dec a
.u:     bit 0,c
        jr z,.d
        cp 6
        jr c,.d
        sub 6
.d:     bit 1,c
        jr z,.mv
        cp SH_EXIT - 5
        jr nc,.mv
        add a,6
.mv:    cp b
        jr z,.fire
        ld (sh_cur),a
        ld a,b
        call sh_cell                    ; old cell plain, new one selected
        ld a,(sh_cur)
        call sh_cell
        ld a,19
        ld c,2
        call sfx
.fire:  ld a,(sh_keys)
        ld hl,sh_fprev
        ld c,(hl)
        and 16
        ld (hl),a
        ret z
        ld a,c
        or a
        ret nz                          ; still held from before
        ld a,(sh_cur)
        cp SH_EXIT
        jr nz,.item
        ld (sh_exit),a
        ret
.item:  call sh_item                    ; A = the item there, carry if none
        ret c
        ld b,a
        ld a,(sh_sel)
        cp b
        jr z,.buy
        ld a,b                          ; first fire: describe it
        ld (sh_sel),a
        xor a
        ld (sh_warn),a
        ld a,b
        jp sh_describe
.buy:   ld a,b
        cp $c0
        jp nc,sh_buy_weapon
        ; fall through

; ---- buying ------------------------------------------------------------------------------------------------------

; A = object: pay, then its effect now or into the inventory
sh_buy_object:
        ld (sh_obj),a
        call sh_price
        ld (sh_paid),hl
        call sh_pay
        ld a,29
        ld c,3
        call sfx
        ld a,(sh_obj)
        call sh_rank                    ; bought this visit: not offered again
        ld (sh_rk),a
        call sh_bit
        ld a,(hl)
        or c
        ld (hl),a
        ld a,(sh_rk)                    ; instant, or an inventory item?
        ld hl,instant
        add a,l
        ld l,a
        adc a,h
        sub l
        ld h,a
        ld a,(hl)
        or a
        jr nz,.now
        ld hl,g_inv                     ; the first free slot that is not the selected one
        ld b,0
.slot:  ld a,(hl)
        cp $ff
        jr nz,.nx
        ld a,(g_inv_sel)
        cp b
        jr z,.nx
        ld a,(sh_obj)
        ld (hl),a
        ld hl,g_hud
        set 3,(hl)
        jr .rebuild
.nx:    inc hl
        inc b
        ld a,b
        cp 4
        jr c,.slot
        ld hl,(sh_paid)                 ; full: the money back
        call sh_refund
        ld hl,s_full
        call sh_post
        jr .rebuild
.now:   call sh_effect
.rebuild:
        call sh_build
        call sh_grid
        jp sh_jar

; the effects of the instant objects, by rank
sh_effect:
        ld a,(sh_obj)
        ld hl,effects
.f:     cp (hl)
        jr z,.got
        inc hl
        inc hl
        inc hl
        bit 7,(hl)
        jr z,.f
        ret
.got:   inc hl
        ld e,(hl)
        inc hl
        ld d,(hl)
        ex de,hl
        jp (hl)
ef_heal12:
        ld a,25
        ld c,55
        call sfx
        ld a,12
        jp heal_hero
ef_heal24:
        ld a,26
        ld c,55
        call sfx
        ld a,24
        jp heal_hero
ef_food2:
        ld a,2
        jp heal_hero
ef_food4:
        ld a,4
        jp heal_hero
ef_food3:
        ld a,3
        jp heal_hero
ef_power2:
        ld a,2
        jp x_wpn_power_up
ef_power1:
        ld a,1
        jp x_wpn_power_up
ef_shield:
        ld a,1
        ld (g_halfdmg),a
        ret
ef_life:
        ld hl,g_lives
        inc (hl)
        ld hl,g_hud
        set 1,(hl)
        ld a,27
        ld c,55
        jp sfx
ef_arc0:
        xor a
        jp x_wpn_spread
ef_arc1:
        ld a,1
        jp x_wpn_spread
ef_arc2:
        ld a,2
        jp x_wpn_spread

; A = item (192 + weapon): warn once if it replaces another weapon, else buy it (trading the old one in)
sh_buy_weapon:
        sub $c0
        ld (sh_obj),a
        call sh_bank                    ; HL -> the bank's weapon, B = bank
        ld a,(hl)
        ld (sh_old),a
        ld a,b
        ld (sh_bk),a
        ld a,(sh_old)
        cp $ff
        jp z,.buy
        ld b,a
        ld a,(sh_obj)
        cp b
        jp z,.buy
        ld a,(sh_warn)
        or a
        jr nz,.trade
        inc a
        ld (sh_warn),a
        ld hl,s_warning                 ; "Warning.. this weapon replaces the <old>"
        ld de,sh_msg
        call sh_copy
        ld a,(sh_old)
        call sh_wrec
        ld de,32
        add hl,de
        ld de,(sh_mend)
        call sh_copy
        ld hl,sh_msg
        jp sh_postx
.trade: ld a,(sh_old)                   ; trade-in: price * (power - base + 1) / 2
        call sh_wrec
        ld de,6
        add hl,de
        ld a,(hl)                       ; base power (low byte)
        inc hl
        ld a,(hl)
        ld c,a
        ld a,(sh_bk)
        ld hl,g_power
        add a,l
        ld l,a
        adc a,h
        sub l
        ld h,a
        ld a,(hl)
        sub c
        inc a                           ; levels
        jp p,.lv
        ld a,1
.lv:    or a
        jr nz,.lv1
        inc a
.lv1:   ld b,a
        ld a,(sh_old)
        add a,$c0
        call sh_price
        ld (sh_val),hl
        ld hl,0
        ld (sh_val + 2),hl
        ld (sh_acc),hl
        ld (sh_acc + 2),hl
.m:     ld hl,(sh_acc)
        ld de,(sh_val)
        add hl,de
        ld (sh_acc),hl
        jr nc,.mc
        ld hl,(sh_acc + 2)
        inc hl
        ld (sh_acc + 2),hl
.mc:    djnz .m
        ld hl,sh_acc + 3                ; / 2
        srl (hl)
        dec hl
        rr (hl)
        dec hl
        rr (hl)
        dec hl
        rr (hl)
        ld hl,(sh_acc)
        call sh_refund
        ld hl,(sh_acc + 2)
        ld de,(g_gold + 2)
        add hl,de
        ld (g_gold + 2),hl
.buy:   ld a,29
        ld c,3
        call sfx
        ld a,(sh_obj)
        add a,$c0
        call sh_price
        call sh_pay
        ld a,(sh_obj)
        call x_weapon_pickup
        xor a
        ld (sh_warn),a
        ld a,$ff
        ld (sh_sel),a
        call sh_build
        jp sh_grid

; A = weapon -> HL -> its bank in g_weapon, B = bank
sh_bank:
        ld c,a
        cp 2                            ; fireball: bank 2
        ld b,2
        jr z,.got
        call sh_wrec                    ; class 0: bank 0
        inc hl
        ld a,(hl)
        or a
        ld b,0
        jr z,.got
        ld b,1
        ld a,(g_weapon + 1)
        cp $ff
        jr z,.got
        ld b,2
        ld a,(g_weapon + 2)
        cp $ff
        jr z,.got
        ld a,(g_power + 2)              ; both held: the weaker one
        ld c,a
        ld a,(g_power + 1)
        cp c
        ld b,1
        jr c,.got
        inc b
.got:   ld hl,g_weapon
        ld a,b
        add a,l
        ld l,a
        adc a,h
        sub l
        ld h,a
        ret

; ---- the item list ---------------------------------------------------------------------------------------------

; the list's items the hero may buy now, by price (ties in reverse list order), into sh_items / sh_prices; sh_n, sh_off
sh_build:
        ld a,(sh_list)
        add a,a
        ld hl,lists
        add a,l
        ld l,a
        adc a,h
        sub l
        ld h,a
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        xor a
        ld (sh_n),a
.it:    ld a,(hl)
        inc hl
        cp $ff
        jr z,.sort
        push hl
        call sh_offer
        pop hl
        jr .it
.sort:  ld a,(sh_n)                     ; insertion sort by price, ties last-listed first
        cp 2
        jr c,.cnt
        ld b,1
.i:     push bc
.j:     ld a,b                          ; while j > 0 and price[j-1] >= price[j]: swap
        or a
        jr z,.ni
        ld l,b
        ld h,0
        add hl,hl
        ld de,sh_prices
        add hl,de
        ld e,(hl)
        inc hl
        ld d,(hl)                       ; price[j]
        dec hl
        dec hl
        ld a,(hl)
        dec hl
        ld c,(hl)                       ; HL -> price[j-1] low; A:C = its high, low
        push hl
        ld h,a
        ld l,c
        or a
        sbc hl,de
        pop hl
        jr c,.ni                        ; (equal prices swap too: ties come out in reverse list order)
        ld (hl),e                       ; swap prices
        inc hl
        ld a,(hl)
        ld (hl),d
        inc hl
        ld (hl),c
        inc hl
        ld (hl),a
        ld hl,sh_items                  ; and items
        ld a,l
        add a,b
        ld l,a
        adc a,h
        sub l
        ld h,a
        ld a,(hl)
        dec hl
        ld c,(hl)
        ld (hl),a
        inc hl
        ld (hl),c
        dec b
        jr .j
.ni:    pop bc
        inc b
        ld a,(sh_n)
        cp b
        jr nz,.i
.cnt:   ld a,(sh_n)                     ; more than 17: the dearest 17
        sub SH_EXIT
        jr nc,.off
        xor a
.off:   ld (sh_off),a
        ld a,(sh_n)
        or a
        ret nz
        ld a,SH_EXIT                    ; nothing to sell: the cursor on EXIT
        ld (sh_cur),a
        ret

; A = item: add it to sh_items if it is offered now
sh_offer:
        ld (sh_obj),a
        cp $c0
        jr nc,.price
        cp 40                           ; wings and claws: only with a familiar
        jr z,.fam
        cp 41
        jr nz,.nfam
.fam:   ld hl,(fam_energy)
        inc hl
        ld a,h
        or l
        ret z
        ld a,(sh_obj)
.nfam:  cp 2                            ; power potions: only with a weapon
        jr z,.pp
        cp 3
        jr nz,.bt
.pp:    ld a,(g_weapon)
        ld hl,g_weapon + 1
        and (hl)
        inc hl
        and (hl)
        inc a
        ret z                           ; all three $FF
.bt:    ld a,(sh_obj)                   ; bought this visit?
        call sh_rank
        call sh_bit
        ld a,(hl)
        and c
        ret nz
.price: ld a,(sh_obj)
        call sh_price                   ; dearer than the gold: not offered
        ex de,hl
        ld hl,(g_gold + 2)
        ld a,h
        or l
        jr nz,.ok
        ld hl,(g_gold)
        or a
        sbc hl,de
        ret c
.ok:    ld a,(sh_n)
        cp 30
        ret nc
        ld l,a
        ld h,0
        ld bc,sh_items
        add hl,bc
        ld b,a
        ld a,(sh_obj)
        ld (hl),a
        ld l,b
        ld h,0
        add hl,hl
        ld bc,sh_prices
        add hl,bc
        ld (hl),e
        inc hl
        ld (hl),d
        ld hl,sh_n
        inc (hl)
        ret

; A = cell -> A = its item, carry if none
sh_item:
        ld b,a
        ld a,(sh_n)
        or a
        scf
        ret z
        ld a,(sh_off)
        add a,b
        ld b,a
        ld a,(sh_n)
        dec a
        cp b
        ret c
        ld hl,sh_items
        ld a,l
        add a,b
        ld l,a
        adc a,h
        sub l
        ld h,a
        ld a,(hl)
        or a
        ret

; A = item -> HL = price (objects.00N +6, weapons.00N +74, big-endian)
sh_price:
        cp $c0
        jr nc,.w
        call sh_orec
        ld de,6
        jr .rd
.w:     sub $c0
        call sh_wrec
        ld de,74
.rd:    add hl,de
        ld d,(hl)
        inc hl
        ld e,(hl)
        ex de,hl
        ret

; A = object -> HL -> its objects.00N record (page LT_OBJ in MMU6); DE kept
sh_orec:
        nextreg $56,LT_OBJ
        push de
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        ld d,h
        ld e,l
        add hl,hl
        add hl,de                       ; 48 a
        ld de,$c000
        add hl,de
        pop de
        ret

; A = weapon -> HL -> its weapons.00N record (page LT_WPN in MMU6); DE kept
sh_wrec:
        nextreg $56,LT_WPN
        push de
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        ld d,h
        ld e,l
        add hl,hl
        add hl,hl
        add hl,de                       ; 80 w
        ld de,$c000
        add hl,de
        pop de
        ret

; A = object -> A = rank: class-0 objects before it (the index into the effect and INSTANT tables)
sh_rank:
        or a
        ret z
        ld b,a
        xor a
        call sh_orec
        ld de,5
        add hl,de
        ld de,48
        ld c,0
.r:     ld a,(hl)
        or a
        jr nz,.n
        inc c
.n:     add hl,de
        djnz .r
        ld a,c
        ret

; A = rank -> HL -> its byte in sh_bought, C = its bit
sh_bit:
        ld b,a
        and 7
        ld c,1
        jr z,.s
.sh:    sla c
        dec a
        jr nz,.sh
.s:     ld a,b
        rrca
        rrca
        rrca
        and 3
        ld hl,sh_bought
        add a,l
        ld l,a
        adc a,h
        sub l
        ld h,a
        ret

; gold -= HL / += HL (32-bit)
sh_pay:
        ex de,hl
        ld hl,(g_gold)
        or a
        sbc hl,de
        ld (g_gold),hl
        ret nc
        ld hl,(g_gold + 2)
        dec hl
        ld (g_gold + 2),hl
        ret
sh_refund:
        ld de,(g_gold)
        add hl,de
        ld (g_gold),hl
        ret nc
        ld hl,(g_gold + 2)
        inc hl
        ld (g_gold + 2),hl
        ret

; ---- messages: the scroller (128 x 9 at (112, 175); 113 columns of it show, between the caps) ---------------------

; A = item: "<17> name <17> description <17> [Power n <17>] Value 00000 <17>"
sh_describe:
        ld (sh_obj),a
        ld de,sh_msg
        ld a,17
        call sh_putc
        ld a,(sh_obj)
        cp $c0
        jr nc,.w
        call sh_orec
        ld bc,8
        jr .t
.w:     sub $c0
        call sh_wrec
        ld bc,32
.t:     add hl,bc
        push hl
        call sh_name                    ; name (16)
        pop hl
        ld bc,16
        add hl,bc
        ld a,(hl)
        or a
        jr z,.nod
        call sh_name                    ; description (24)
.nod:   ld a,(sh_obj)
        cp $c0
        jr c,.val
        ld hl,s_power
        call sh_copy
        ld a,(sh_obj)
        sub $c0
        call sh_wrec
        ld bc,7
        add hl,bc
        ld a,(hl)
        add a,'0'
        cp '9' + 1
        jr c,.p1
        ld a,'9'                        ; (25: shown as 9, one digit)
.p1:    call sh_putc
        ld a,' '
        call sh_putc
        ld a,17
        call sh_putc
.val:   ld hl,s_value
        call sh_copy
        push de
        ld a,(sh_obj)
        call sh_price
        ld (sh_val),hl
        ld hl,0
        ld (sh_val + 2),hl
        ld hl,sh_val
        call fl_decimal
        pop de
        ld hl,fl_dec + 3
        ld bc,5
        ldir
        ld a,' '
        call sh_putc
        ld a,17
        call sh_putc
        xor a
        ld (de),a
        ld hl,sh_msg
        jr sh_postx

; " text " from HL (0-terminated or at most 24) to DE
sh_name:
        ld a,' '
        call sh_putc
        ld b,24
.c:     ld a,(hl)
        or a
        jr z,.e
        call sh_putc
        inc hl
        djnz .c
.e:     ld a,' '
        call sh_putc
        ld a,17
sh_putc:
        ld (de),a
        inc de
        ret

; HL -> DE until the 0 (DE left on it, sh_mend = DE)
sh_copy:
        ld a,(hl)
        ld (de),a
        ld (sh_mend),de
        or a
        ret z
        inc hl
        inc de
        jr sh_copy

; HL = text (in this page): show it in the scroller, from the right edge
sh_post:
        ld de,sh_msg
        call sh_copy
        ld hl,sh_msg
sh_postx:
        ld a,(hl)                       ; length
        ld b,0
.n:     ld a,(hl)
        or a
        jr z,.e
        inc b
        inc hl
        jr .n
.e:     ld a,b
        ld (sh_len),a
        ld hl,128
        ld (sh_sx),hl
        ld a,1
        ld (sh_new),a
        ret

; each pass: the text 2 px further left. What shows between the caps moves two columns left and the two columns at
; the right are drawn again: 41 to 51 raster lines' work, 70 on a new text's first pass, which empties the window
; too. This is the buffer on show, so it must be over before the display reaches these rows: shop_run calls it
; straight after its wait for the frame (in the emulators it begins 2 lines after the frame interrupt, and the
; display is here 232 lines after that at 50 Hz, 209 at 60), and whenever it is called it first waits out the
; SH_AHEAD lines before the rows and the rows themselves (the wait for the frame ends with the music's card read,
; which on a real card may be slow: this, not the call's place, is what keeps it clear). The ST redraws
; the window, the whole text and then the caps in a hidden buffer; done here, that took about 382 lines with the
; window full of letters, and every other frame showed the text part drawn and over the window's ends. Nothing is
; drawn under the caps, so they are drawn once (sh_caps); what shows each pass is what the ST's shows.
sh_scroll:
        ld a,(sh_new)
        ld hl,sh_len
        or (hl)
        ret z                           ; no text, and none posted: nothing to draw
.wait:  ld a,$1e                        ; the video line: 256 on (bit 0) is below everything
        call rdreg
        rra
        jr c,.draw
        ld a,$1f
        call rdreg
        sub SH_LINE - SH_AHEAD - 2      ; 0 .. SH_AHEAD + 10: the display is coming, or here (2 lines more: the
        cp SH_AHEAD + 2 + 9             ; raster moves on between this read and the drawing)
        jr c,.wait
.draw:  ld hl,sh_new
        ld a,(hl)
        or a
        jr z,.go
        ld (hl),0                       ; a new text starts right of the window: the old one's out first
        ld hl,SH_SCRL
        ld a,175
        ld bc,(SH_SCRR - SH_SCRL + 1) << 8 | 9
        call fl_restore
.go:    ld a,(sh_len)
        or a
        ret z
        call sh_shift
        ld hl,SH_SCRR - 1               ; the two columns at the right: empty, then the characters' parts in them
        ld a,175
        ld bc,2 << 8 | 9
        call fl_restore
        xor a
        ld (b_skip),a
        ld (b_h),a
        ld hl,(sh_sx)                   ; x of the first character, from SH_SCRX
        ld (sh_cx),hl
        ld hl,sh_msg
.ch:    ld a,(hl)
        or a
        jr z,.end
        inc hl
        push hl
        ld (sh_c),a
        ld hl,(sh_cx)                   ; its columns are cx .. cx + 8: t = cx less the x whose last column is the
        ld de,SH_SCRX + 8 - (SH_SCRR - 1)   ; first of the two
        add hl,de
        bit 7,h
        jr nz,.next                     ; left of them
        ld a,h
        or a
        jr nz,.stop                     ; right of them, as the rest are
        ld a,l
        cp 10
        jr nc,.stop
        ld b,a
        ld hl,SH_SCRR - 1
        ld a,8
        sub b                           ; its column in the first of the two: 8 - t
        jr nc,.in
        inc hl                          ; t = 9: its first column, in the second
        xor a
        ld (b_sx),a
        jr .one
.in:    ld (b_sx),a
        ld a,b
        or a
        ld a,2
        jr nz,.w
.one:   ld a,1                          ; (t = 0: its last column alone)
.w:     ld (b_w),a
        ld a,(sh_c)
        add a,SH_FONT & $ff
        ld c,a
        ld a,SH_FONT >> 8
        adc a,0
        ld b,a
        ld a,175
        call fl_blitx
.next:  ld hl,(sh_cx)
        ld de,8
        add hl,de
        ld (sh_cx),hl
        pop hl
        jr .ch
.stop:  pop hl
.end:   ld hl,(sh_sx)                   ; 2 px left; out of the window: from the right again
        dec hl
        dec hl
        ld (sh_sx),hl
        ld a,(sh_len)
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        ld de,(sh_sx)
        add hl,de
        bit 7,h
        ret z
        ld hl,128
        ld (sh_sx),hl
        ret

; the columns between the caps two to the left (the last two are left as they were), in the buffer on show
sh_shift:
        ld hl,SH_SCRL
        ld b,SH_SCRR - SH_SCRL - 1
.col:   push bc
        push hl
        call .at                        ; the column to fill in MMU7
        nextreg $57,a
        ld a,d
        or $e0
        ld d,a
        push de
        inc hl
        inc hl
        call .at                        ; the one two to its right in MMU6
        nextreg $56,a
        ld a,d
        or $c0
        ld h,a
        ld l,e
        pop de
        ld bc,9
        ldir
        pop hl
        inc hl
        pop bc
        djnz .col
        ret
; HL = column -> A = its page in buffer 0, D = the column in that page, E = the scroller's first row
.at:    ld a,l
        and 31
        ld d,a
        ld a,l
        rlca
        rlca
        rlca
        and 7
        ld e,a
        ld a,h
        add a,a
        add a,a
        add a,a
        or e
        add a,L2_BANK0 * 2
        ld e,175 + FL_TOP
        ret

; the caps over the window's ends (16 x 11 at (112, 174) and (224, 174))
sh_caps:
        ld bc,SH_FIRST + 41
        ld hl,112
        ld a,174
        call fl_blit
        ld bc,SH_FIRST + 42
        ld hl,224
        ld a,174
        jp fl_blit

; ---- drawing -----------------------------------------------------------------------------------------------------

; all 18 cells
sh_grid:
        xor a
.c:     push af
        call sh_cell
        pop af
        inc a
        cp SH_EXIT + 1
        jr c,.c
        ret

; A = cell: background back, its box (frame 16, 17 under the cursor; EXIT 18 / 19), its item's icon
sh_cell:
        ld (sh_cl),a
        ld c,a                          ; x = 96 + 32 (n % 6), y = 53 + 32 (n / 6)
        ld b,0
.div:   sub 6
        jr c,.dv
        inc b
        jr .div
.dv:    add a,6
        add a,a
        add a,a
        add a,a
        add a,a
        add a,a
        add a,96
        ld l,a
        ld h,0
        jr nc,.x
        inc h
.x:     ld (sh_x),hl
        ld a,b
        add a,a
        add a,a
        add a,a
        add a,a
        add a,a
        add a,53
        ld (sh_y),a
        ld bc,32 << 8 | 24
        call fl_restore
        ld a,(sh_cl)
        ld c,16
        cp SH_EXIT
        jr nz,.b
        ld c,18
.b:     ld b,a
        ld a,(sh_cur)
        cp b
        jr nz,.nc
        inc c
.nc:    ld a,c
        add a,SH_FIRST & $ff
        ld c,a
        ld b,SH_FIRST >> 8
        ld hl,(sh_x)
        ld a,(sh_y)
        call fl_blit
        ld a,(sh_cl)
        cp SH_EXIT
        ret z
        call sh_item
        ret c
        ld bc,170                       ; the icon: object 170 + n, weapon 302 + w
        cp $c0
        jr c,.o
        sub $c0
        ld bc,302
.o:     add a,c
        ld c,a
        adc a,b
        sub c
        ld b,a
        ld hl,(sh_x)
        ld de,8
        add hl,de
        ld a,(sh_y)
        add a,7
        jp fl_blit

; the money shown, 7 digits at (16, 176) (the score digits, always3 frame 127)
sh_moneyshow:
        ld hl,16
        ld a,176
        ld bc,56 << 8 | 8
        call fl_restore
        ld hl,sh_money
        call fl_decimal
        ld hl,fl_dec + 1
        ld de,16
        ld b,7
.d:     push bc
        push hl
        push de
        ld a,(hl)
        sub '0'
        add a,a
        add a,a
        add a,a
        ld (b_sx),a
        ld a,8
        ld (b_w),a
        xor a
        ld (b_skip),a
        ex de,hl
        ld bc,127
        ld a,176
        call fl_blitx
        pop de
        ld hl,8
        add hl,de
        ex de,hl
        pop hl
        inc hl
        pop bc
        djnz .d
        ret

; each pass: the money shown 750 nearer the gold (sound (29, 1) while it moves)
sh_money_step:
        call .cmp
        ret z
        ld bc,750
        jr c,.down
        ld hl,(sh_money)
        add hl,bc
        ld (sh_money),hl
        jr nc,.u
        ld hl,(sh_money + 2)
        inc hl
        ld (sh_money + 2),hl
.u:     call .cmp
        jr nc,.snd                      ; not past the gold
        jr .gold
.down:  ld hl,(sh_money)
        or a
        sbc hl,bc
        ld (sh_money),hl
        jr nc,.d
        ld hl,(sh_money + 2)
        dec hl
        ld (sh_money + 2),hl
.d:     call .cmp
        jr c,.snd
        jr z,.snd
.gold:  ld hl,(g_gold)
        ld (sh_money),hl
        ld hl,(g_gold + 2)
        ld (sh_money + 2),hl
.snd:   ld a,29
        ld c,1
        call sfx
        jp sh_moneyshow
; gold vs money: Z equal, C gold below
.cmp:   ld hl,(g_gold + 2)
        ld de,(sh_money + 2)
        or a
        sbc hl,de
        ret nz
        ld hl,(g_gold)
        ld de,(sh_money)
        or a
        sbc hl,de
        ret

; each pass: the energy shown a step nearer the energy, the jar redrawn when it moves
sh_energy_step:
        ld a,(g_energy)
        ld b,a
        ld a,(g_energy_shown)
        cp b
        ret z
        jr c,.up
        dec a
        jr .s
.up:    inc a
.s:     ld (g_energy_shown),a
        ; fall through

; the energy jar at (16, 144) (16 lines above its HUD place)
sh_jar:
        ld hl,16
        ld a,144
        ld bc,24 << 8 | 24
        call fl_restore
        xor a
        ld (b_skip),a
        ld (b_sx),a
        ld a,24
        ld (b_w),a
        ld bc,126
        ld hl,16
        ld a,144
        call fl_blitx
        ld a,(g_energy_shown)
        bit 7,a
        jr z,.p
        xor a
.p:     ld b,a
        ld a,24
        sub b
        jr nc,.t
        xor a
.t:     srl a
        add a,6
        ld (b_skip),a
        ld bc,122
        ld hl,16
        ld a,144
        jp fl_blitx

; ---- data --------------------------------------------------------------------------------------------------------

; the shop lists (W = weapon: 192 + its number), in list order (the shop sorts them by price)
W           equ $c0
lists:      dw l11, l12, l21, l22, l31, l32, l41, l42
l11:        db W+0, 0, 38, W+5, 2, 35, 36, 44, 51, 52, 53, 70, 71, 72, $ff
l12:        db 0, 38, W+5, 2, 35, 36, 42, W+2, W+9, 44, 51, 52, 53, 70, 71, 72, $ff
l21:        db 0, 38, W+5, 35, 36, 42, W+9, W+2, W+6, 2, 3, 44, 51, 52, 53, 70, 71, 72, $ff
l22:        db 0, 38, W+5, 40, 35, 41, 36, 42, W+2, W+6, 37, 39, 2, 3, 44, 51, 52, 53, 70, 71, 72, $ff
l31:        db 0, 38, W+5, 40, W+10, 35, 41, 36, W+7, W+2, W+6, 2, 37, 39, 44, 51, 52, 53, 70, 71, 72, 3, $ff
l32:        db W+2, W+6, W+7, W+8, W+10, 0, 2, 3, 35, 36, 37, 38, 39, 40, 41, 42, 44, 51, 52, 53, 70, 71, 72, $ff
l41:        db 0, 38, 40, W+10, 35, 41, 36, 42, W+8, W+2, W+6, 37, 39, 3, 2, 44, 51, 52, 53, 70, 71, 72, W+7, $ff
l42:        db $ff
pass_lists: db 1, 1, 3, 5                ; the password start's list per level
; INSTANT[rank]: 0 = into the inventory
instant:    db 1, 1, 1, 1, 0, 1, 0, 1, 1, 1, 2, 1, 0, 0, 1, 1, 1, 0, 1, 1, 1, 1, 1
; object -> effect
effects:    db 0
            dw ef_heal12
            db 2
            dw ef_power1
            db 3
            dw ef_power2
            db 35
            dw ef_heal24
            db 37
            dw ef_shield
            db 42
            dw ef_life
            db 51
            dw ef_arc0
            db 52
            dw ef_arc1
            db 53
            dw ef_arc2
            db 70
            dw ef_food2
            db 71
            dw ef_food4
            db 72
            dw ef_food3
            db 39
            dw x_fam_item
            db 40
            dw x_fam_item
            db 41
            dw x_fam_item
            db $80
s_none:     db 0
s_full:     db 17, " Inventory Full - You cannot buy that ", 17, 0
s_warning:  db 17, " Warning.. this weapon replaces the ", 0
s_power:    db " Power ", 0
s_value:    db " Value ", 0
s_loading:  db "loading.....", 0
p_shop:     db "data/shop.gsc", 0
p_sprshop:  db "data/sprshop.gsp", 0
p_sprlev:   db "data/sprlevN.gsp", 0
sh_list:    db 0
sh_cur:     db 0
sh_cl:      db 0
sh_x:       dw 0
sh_y:       db 0
sh_keys:    db 0
sh_fprev:   db 16
sh_rc:      db 0
sh_last:    db 0
sh_sel:     db $ff
sh_warn:    db 0
sh_exit:    db 0
sh_obj:     db 0
sh_rk:      db 0
sh_old:     db 0
sh_bk:      db 0
sh_paid:    dw 0
sh_val:     ds 4
sh_acc:     ds 4
sh_money:   ds 4
sh_bought:  ds 3
sh_n:       db 0
sh_off:     db 0
sh_len:     db 0
sh_new:     db 0                        ; a text was posted: sh_scroll empties the window first
sh_sx:      dw 0
sh_cx:      dw 0
sh_c:       db 0
sh_mend:    dw 0
