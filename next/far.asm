; Far calls into the banked code pages, which run in MMU3 ($6000-$7FFF). In the game MMU3 holds the map (MAP_PAGE)
; for the drawing code; a stub maps the code page, calls into it, and puts back whatever was there. Every register
; and flag passes through unchanged both ways. A stub per entry point, 6 bytes:
;   name: call far_call / db PAGE / dw target      IX and IY kept for the caller
;   name: call far_callr / db PAGE / dw target     IX and IY come back from the target (x_shot_hit's IX = hp ...)

far_call:
        ex (sp),hl                      ; HL -> the stub's data; the caller's HL on the stack
        push af
        push de
        call far_setup
        pop de
        pop af
        pop hl                          ; (sp) = the stub caller's return
        push ix
        push iy
        call far_go
        pop iy
        pop ix
        jp far_leave

far_callr:
        ex (sp),hl
        push af
        push de
        call far_setup
        pop de
        pop af
        pop hl
        call far_go
        jp far_leave

far_go: jp 0                            ; the target, patched by far_setup (no stub is called from an interrupt)
far_tgt     equ $-2

; HL -> page byte, target word: push the page MMU3 holds now, map the new one, patch far_go. A, DE, HL lost
far_setup:
        ld de,(far_sp)
        ld a,(cur_p3)
        ld (de),a
        inc de
        ld (far_sp),de
        ld a,(hl)
        inc hl
        ld (cur_p3),a
        nextreg $53,a
        ld e,(hl)
        inc hl
        ld d,(hl)
        ld (far_tgt),de
        ret

far_leave:
        push af
        push hl
        ld hl,(far_sp)
        dec hl
        ld (far_sp),hl
        ld a,(hl)
        ld (cur_p3),a
        nextreg $53,a
        pop hl
        pop af
        ret

; MMU3 = A, remembered for far_leave (the game sets MAP_PAGE with this)
set_p3:
        ld (cur_p3),a
        nextreg $53,a
        ret

cur_p3:     db 11                       ; bank 5's upper page, as NextZXOS leaves it
far_sp:     dw far_stack
far_stack:  ds 8

; the refresh setting to NR $05
apply_hz:
        ld a,$05
        call rdreg
        and %11111011
        ld b,a
        ld a,(opt_hz)
        add a,a
        add a,a
        or b
        nextreg $05,a
        ld (nr05),a
        ret

; the game's display redrawn (game_screen), callable from banked code: MMU3 goes back to the caller's page after
redraw_play:
        ld a,(cur_p3)
        push af
        call sfx_quiet                  ; (interrupts on: the music plays on through the drawing)
        call game_screen
        pop af
        jp set_p3

; ---- stubs ---------------------------------------------------------------------------------------------
x_front_end:
        call far_call
        db PG_FRONT
        dw front_end
x_options_run:
        call far_call
        db PG_FRONT
        dw options_run
x_options_game:
        call far_call
        db PG_FRONT
        dw options_game
x_att_stop:
        call far_call
        db PG_FRONT
        dw att_stop
x_pause:
        call far_call
        db PG_HUD
        dw pause
x_sus_save:
        call far_call
        db PG_FRONT
        dw sus_save
x_sus_load:
        call far_call
        db PG_FRONT
        dw sus_load
x_load_level:
        call far_call
        db PG_FRONT
        dw load_level
x_load_hero:
        call far_call
        db PG_FRONT
        dw load_hero
x_load_sprites:
        call far_call
        db PG_FRONT
        dw load_sprites
x_logic_init:
        call far_call
        db PG_LOGIC
        dw logic_init
x_teleport:
        call far_call
        db PG_LOGIC
        dw lg_teleport
x_trig_cell:
        call far_call
        db PG_LOGIC
        dw trig_cell
x_logic_pass:
        call far_call
        db PG_LOGIC
        dw logic_pass
x_items_init:
        call far_call
        db PG_ITEMS
        dw items_init
x_items_pass:
        call far_call
        db PG_ITEMS
        dw items_pass
x_item_spawn:
        call far_call
        db PG_ITEMS
        dw item_spawn
x_item_drop:
        call far_call
        db PG_ITEMS
        dw item_drop
x_wpn_init:
        call far_call
        db PG_WEAPONS
        dw wpn_init
x_wpn_pass:
        call far_call
        db PG_WEAPONS
        dw wpn_pass
x_weapon_pickup:
        call far_call
        db PG_WEAPONS
        dw weapon_pickup
x_wpn_post:
        call far_callr
        db PG_WEAPONS
        dw wpn_post
x_wpn_effects:
        call far_callr
        db PG_WEAPONS
        dw wpn_effects
x_wpn_try:
        call far_callr
        db PG_WEAPONS
        dw wpn_try
x_wpn_spawn_r:
        call far_callr
        db PG_WEAPONS
        dw wpn_spawn_r
x_wpn_spawn_l:
        call far_callr
        db PG_WEAPONS
        dw wpn_spawn_l
x_wpn_starburst:
        call far_callr
        db PG_WEAPONS
        dw wpn_starburst
x_wpn_shield:
        call far_callr
        db PG_WEAPONS
        dw wpn_shield
x_wpn_clear:
        call far_callr
        db PG_WEAPONS
        dw wpn_clear
x_wpn_spark:
        call far_callr
        db PG_WEAPONS
        dw wpn_spark
x_shot_hit:
        call far_callr
        db PG_WEAPONS
        dw shot_hit
    IFDEF HEROTEST
x_wpn_test:
        call far_callr
        db PG_WEAPONS
        dw wpn_test
    ENDIF
x_sky_build:
        call far_call
        db PG_LOGIC
        dw sb_build
x_sky_patch:
        call far_call
        db PG_LOGIC
        dw sb_patch
x_mon_init:
        call far_call
        db PG_MON
        dw mon_init
x_mon_pass_pre:
        call far_call
        db PG_MON
        dw mon_pass_pre
x_mon_pass_post:
        call far_call
        db PG_MON
        dw mon_pass_post
x_mon_start_flyer:
        call far_call
        db PG_MON
        dw mon_start_flyer
x_mon_start_patrol:
        call far_call
        db PG_MON
        dw mon_start_patrol
x_mon_shot_straight:
        call far_callr
        db PG_MON
        dw mon_shot_straight
x_mon_shot_hero:
        call far_callr
        db PG_MON
        dw mon_shot_hero
x_mon_shot_aimed:
        call far_callr
        db PG_MON
        dw mon_shot_aimed
x_mon_sparkle:
        call far_callr
        db PG_MON
        dw mon_sparkle
x_mon_spark:
        call far_callr
        db PG_MON
        dw mon_spark
x_mon_hit:
        call far_callr
        db PG_MON
        dw mon_hit
x_mon_on_trigger:
        call far_callr
        db PG_MON
        dw mon_on_trigger
x_wav_init:
        call far_call
        db PG_WAVES
        dw wav_init
x_wav_pass:
        call far_call
        db PG_WAVES
        dw wav_pass
x_wav_start_a:
        call far_call
        db PG_WAVES
        dw wav_start_a
x_wav_start_b:
        call far_call
        db PG_WAVES
        dw wav_start_b
x_wa_move:
        call far_callr
        db PG_WAVES2
        dw wa_move
x_wv2_init:
        call far_callr
        db PG_WAVES2
        dw wv2_init
x_wv2_pre:
        call far_callr
        db PG_WAVES2
        dw wv2_pre
x_wv2_post:
        call far_callr
        db PG_WAVES2
        dw wv2_post
x_item_spawn_off:                       ; (waves: a bat back to an item, inactive)
        call far_call
        db PG_ITEMS
        dw item_spawn_off
x_wav_hatch:
        call far_callr
        db PG_WAVES2
        dw wav_hatch
x_wav_bomb:
        call far_callr
        db PG_WAVES2
        dw wav_bomb
x_wav_bombs:
        call far_callr
        db PG_WAVES2
        dw wav_bombs
    IFDEF WVT_RNG
x_wvt_rand:
        call far_call
        db PG_WAVES
        dw wvt_rand
    ENDIF
x_grd_init:
        call far_call
        db PG_GUARD
        dw grd_init
x_grd_start:
        call far_call
        db PG_GUARD
        dw grd_start
x_grd_pass:
        call far_call
        db PG_GUARD
        dw grd_pass
x_grd_post:
        call far_call
        db PG_GUARD
        dw grd_post
x_grd_respawn:
        call far_call
        db PG_GUARD
        dw grd_respawn
x_g2_init:                              ; the guardians' second file (guardian2.asm, page PG_HUD from $6800)
        call far_call
        db PG_HUD
        dw g2_init
x_g2_spark_emit:
        call far_call
        db PG_HUD
        dw g2_spark_emit
x_g2_sparks:
        call far_call
        db PG_HUD
        dw g2_sparks
x_g2_shake_go:
        call far_call
        db PG_HUD
        dw g2_shake_go
x_g2_shake_step:
        call far_call
        db PG_HUD
        dw g2_shake_step
x_g2_w2_reset:
        call far_call
        db PG_HUD
        dw g2_w2_reset
x_g2_chain:
        call far_call
        db PG_HUD
        dw g2_chain
x_g2_chain_hits:
        call far_call
        db PG_HUD
        dw g2_chain_hits
x_g2_w2_target:
        call far_call
        db PG_HUD
        dw g2_w2_target
x_load_grd:
        call far_call
        db PG_FRONT
        dw load_grd
x_kpr_init:                             ; the shopkeeper (keeper.asm)
        call far_call
        db PG_FRONT
        dw kpr_init
x_kpr_summon:
        call far_call
        db PG_FRONT
        dw kpr_summon
x_kpr_start:
        call far_call
        db PG_FRONT
        dw kpr_start
x_kpr_pass:
        call far_call
        db PG_FRONT
        dw kpr_pass
x_load_tables:
        call far_call
        db PG_FRONT
        dw load_tables
x_tally_show:
        call far_call
        db PG_FRONT2
        dw tally_show
x_shop_run:
        call far_call
        db PG_FRONT2
        dw shop_run
x_shop_sprites:
        call far_call
        db PG_FRONT2
        dw shop_sprites
x_password_show:
        call far_call
        db PG_FRONT2
        dw password_show
x_password_entry:
        call far_call
        db PG_FRONT2
        dw password_entry
x_password_start:
        call far_call
        db PG_FRONT2
        dw password_start
x_hiscore_check:
        call far_call
        db PG_FRONT2
        dw hiscore_check
x_gameover_show:
        call far_call
        db PG_FRONT2
        dw gameover_show
x_topten_draw:
        call far_call
        db PG_FRONT2
        dw topten_draw
x_topten_show:
        call far_call
        db PG_FRONT2
        dw topten_show
x_pzfx_on:                              ; the pause's copper bars (pzfx.asm, page PG_ITEMS)
        call far_call
        db PG_ITEMS
        dw pzfx_on
x_pzfx_frame:
        call far_call
        db PG_ITEMS
        dw pzfx_frame
x_pzfx_off:
        call far_call
        db PG_ITEMS
        dw pzfx_off
x_snk_on:                               ; the pause's word snake (snake.asm, page PG_WAVES)
        call far_call
        db PG_WAVES
        dw snk_on
x_snk_frame:
        call far_call
        db PG_WAVES
        dw snk_frame
x_snk_off:
        call far_call
        db PG_WAVES
        dw snk_off
x_menu_loop:
        call far_call
        db PG_FRONT
        dw menu_loop
x_wpn_power_up:
        call far_call
        db PG_WEAPONS
        dw wpn_power_up
x_wpn_spread:
        call far_call
        db PG_WEAPONS
        dw wpn_spread
x_inv_reset:
        call far_call
        db PG_ITEMS
        dw inv_reset
x_inv_crouch:
        call far_call
        db PG_ITEMS
        dw inv_crouch
x_inv_stand:
        call far_call
        db PG_ITEMS
        dw inv_stand
x_logic_death:
        call far_call
        db PG_LOGIC
        dw logic_death
x_obj_class:
        call far_call
        db PG_ITEMS
        dw obj_class
x_it_sparkle:
        call far_call
        db PG_ITEMS
        dw it_sparkle
x_item_clear_near:
        call far_call
        db PG_ITEMS
        dw item_clear_near
x_lever_toggle:
        call far_call
        db PG_ITEMS
        dw lever_toggle
x_hud_init:
        call far_call
        db PG_HUD
        dw hud_init
x_hud_pass:
        call far_call
        db PG_HUD
        dw hud_pass
x_load_hud:
        call far_call
        db PG_FRONT
        dw load_hud
x_load_sfx:
        call far_call
        db PG_FRONT
        dw load_sfx
x_mb_pass:
        call far_call
        db PG_LOGIC
        dw mb_pass

; ---- the ending and the loading screen (ending.asm, page 62; hud.asm, page 8) ----
x_payoff_show:
        call far_call
        db PG_FRONT2
        dw payoff_show
x_hud_bar:
        call far_call
        db PG_HUD
        dw hud_bar
x_hud_frame:
        call far_call
        db PG_HUD
        dw hud_frame
x_hud_msg:
        call far_call
        db PG_HUD
        dw hud_msg_only
x_cfg_load:
        call far_call
        db PG_FRONT
        dw cfg_load

; ---- breakable walls (walls.asm, page PG_LOGIC) ----
x_walls_pass:
        call far_call
        db PG_LOGIC
        dw walls_pass
x_wall_shot:
        call far_call
        db PG_LOGIC
        dw wall_shot
x_wall_bomb:
        call far_call
        db PG_LOGIC
        dw wall_bomb
x_item_clear_box:
        call far_call
        db PG_ITEMS
        dw item_clear_box
; the familiar (familiar.asm, in PG_ITEMS)
x_fam_pass:
        call far_call
        db PG_ITEMS
        dw fam_pass
x_fam_draw:
        call far_call
        db PG_ITEMS
        dw fam_draw
x_fam_init:
        call far_call
        db PG_ITEMS
        dw fam_init
x_fam_follow:
        call far_call
        db PG_ITEMS
        dw fam_follow
x_fam_item:
        call far_call
        db PG_ITEMS
        dw fam_item
x_fam_hit:
        call far_call
        db PG_ITEMS
        dw fam_hit
x_fam_bankset:
        call far_call
        db PG_ITEMS
        dw fam_bankset

; the jars a pass redraws, in the next frame (hud.asm, page 8)
x_hud_late:
        call far_call
        db PG_HUD
        dw hud_late

; the sprite pattern cache (sprcache.asm, page 83): a pass's commit, a light frame's copying
x_sc_commit:
        call far_call
        db PG_MON
        dw sc_commit
x_sc_idle:
        call far_call
        db PG_MON
        dw sc_idle

        IFDEF SPRTRACE
x_spt_pass:                             ; (test builds: sprtrace.asm, page 84)
        call far_call
        db PG_WAVES
        dw spt_pass
        ENDIF

; smooth movement: the matching (smmatch.asm, page 79), from spr_show
x_sm_match:
        call far_call
        db PG_LOGIC
        dw sm_match
