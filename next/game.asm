; One game pass at 16.7 Hz, in the original's order: the systems before the
; hero (items, shots, patrol monsters), the hero, the ones after it (wave monsters, effects), then the HUD. Each adds
; its sprites in drawing order; spr_commit then readies them for the next display frame.

game_pass:
        IFDEF FPROF
        call fp_p0
        call game_pass0
        jp fp_p1
game_pass0:
        ENDIF
        call hero_toggles
        call spr_begin
        call x_walls_pass               ; breakable walls crumbling (walls.asm)
        call x_mb_pass                  ; moving blocks
        call x_items_pass               ; 14
        call x_wpn_pass                 ; 15
        call x_mon_pass_pre             ; 16-17
        ld a,(g_dying)
        or a
        jr z,.hero
        call x_logic_death              ; 4: the death sequence instead of the hero
        jr .after
.hero:  ld a,(h_st)                     ; (for the hero's sounds below)
        ld (hs_st),a
        ld a,(h_step)
        ld (hs_step),a
        call hero_update                ; 18
        call hero_sounds
        call camera_follow
        call hero_frame
        ld (herof),a
        ld hl,(h_x)                     ; the hero: global frame = the hero frame number (always1 0-38, always2 39+)
        ld de,(h_y)
        ld c,a
        ld b,0
        call spr_add
        call trig_scan                  ; (the hero's common exit)
        call x_wpn_post                 ; the orbit shield
.after:
        ld a,(g_guardian)
        or a
        jr z,.waves
        call x_grd_pass
        call x_wav_bombs                ; falling bombs still fall
        jr .post
.waves: call x_wav_pass                 ; 20
.post:  ld a,(g_hold)                   ; the shopkeeper walking in (keeper.asm)
        cp 3
        call z,x_kpr_pass
        call x_grd_post                 ; guardian death effects, world 3 corpse, camera lock (every pass)
        call x_mon_pass_post            ; 20-21
        call x_wpn_effects              ; the spark effects
        call x_fam_draw                 ; the familiar
        call x_logic_pass               ; 22-25
        call x_hud_pass                 ; (the HUD: whatever changed)
        call sky_pass                   ; the sky gradient on or off as sky_on and the guardian say
        call spr_commit
        jp after_pass                   ; what the pass requested: redraws, screens, loads

; a level (or its b half) begins: every system resets its level state
level_init:
        ld a,1                          ; the sky gradient on
        ld (sky_on),a
        xor a
        call x_logic_init
        call x_items_init
        call x_wpn_init
        call x_mon_init
        call x_wav_init
        call x_fam_init                 ; the familiar above the hero
        jp x_grd_init

; the hero's sounds, from what the update did:
; footstep (1,2) on a walk step from pose 2 or 6, jump (100: the Amiga's) entering 8/9, landing (13,3) entering
; 16/17, a ladder clank (8,2) on half the climb steps
hero_sounds:
        ld a,(h_st)
        ld b,a
        ld a,(hs_st)
        cp b
        jr z,.same
        ld a,b                          ; a new state
        cp 8
        jr z,.jump
        cp 9
        jr z,.jump
        cp 16
        jr z,.land
        cp 17
        ret nz
.land:  ld a,13
        ld c,3
        jp sfx
.jump:  ld a,100
        ld c,2
        jp sfx
.same:  ld a,(h_step)
        ld c,a
        ld a,(hs_step)
        cp c
        ret z                           ; no step
        ld c,a
        ld a,b
        cp 2
        jr c,.walk                      ; states 0 / 1
        cp 13
        jr z,.ladder
        cp 14
        ret nz
.ladder:
        call rand16x
        bit 0,l
        ret z
        ld a,8
        ld c,2
        jp sfx
.walk:  ld a,c
        cp 2
        jr z,.step
        cp 6
        ret nz
.step:  ld a,1
        ld c,2
        jp sfx

hs_st:      db 0
hs_step:      db 0
