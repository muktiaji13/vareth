# Development Roadmap

Status tracks only what has been built **and** verified. Acceptance criteria are copied from the GDD.

| Phase | Scope | Status |
|---|---|---|
| 0 | Project foundation | **Done**: project runs headless with no script errors |
| 1 | Movement prototype | **Implemented and tested headless**; manual feel check pending (see TEST_PLAN) |
| 2 | Combat prototype (light/heavy attack, dodge, hitbox/hurtbox, health, one enemy AI, hit reaction) | **Implemented and tested headless**; user play-tested & confirmed smooth after freeze fix |
| 3 | First magic (mana, Frost Bolt, Flame Burst, cooldowns, slots, VFX/SFX, first utility) | **Implemented and tested**; user play-tested; Frost SFX reworked in Phase 4 |
| 4 | Vertical slice Eldoria (village, forest, NPC, quest, dungeon, boss, inventory, loot, save/load, HUD/menus) | **Implemented and tested**; user verified |
| 5 | RPG systems (leveling, attributes, 4-branch skill tree, multi-slot equipment, crafting, branching quest/dialogue, Save v2 migration) | **Implemented and tested**; user play-tested & requested over-the-shoulder camera |
| 6 | World expansion (modular regions, procedural terrain, Ashen Valley, Stone Construct, resource nodes, World Event, faction content) | **Implemented and tested**; user play-tested & approved |
| 7 | Magic expansion (all 6 elements, 6 elemental combinations, spellbook/upgrades, elemental pylon puzzle, boss magic mechanics) | **Implemented and tested headless**; Spellbook UI verified at 1280×720, manual combat feel check pending (see TEST_PLAN) |
| 8 | Story content | Not started |
| 9 | Polish | Not started |

## Phase 1 acceptance (GDD): "character moves on the test map, does not fall through the floor, camera stable, controls responsive"

| Criterion | Evidence |
|---|---|
| Moves on the test map | `test_player_movement`, `test_player_world` |
| Does not pass through floor/walls | 80 m terminal-speed drop, sprint into wall, ramps, steps tests |
| Camera stable | collision push-in, margin, recovery, follow-lag and frame-rate tests; rate probe identical at 30/60/144 FPS |
| Controls responsive | acceleration/stop tests (full speed in ≤ 0.2 s, stop within 0.3 s), real input action test |
| "Responsive" as a *feel* | **Not verifiable headless.** Needs a manual play session. |

## Phase 2 acceptance (GDD): "player can fight an enemy, take damage, defeat it, and repeat the encounter"

| Criterion | Evidence |
|---|---|
| Fight an enemy | `test_player_combat`, `test_enemy_ai` (real beast vs real player, scripted input) |
| Take damage | enemy chase/telegraph/hit test, hit-reaction test, damage matches data |
| Defeat it | death test (Dead state, no collision, removed after corpse time) |
| Repeat the encounter | `test_retry_*` (player and enemies reset, no leftovers) |
| Dodge i-frames configurable and tested | `test_i_frames_are_what_protects_a_dodging_player` (with a negative control: same hit lands when i-frames are moved), `test_dodge_*`, `test_hit_*`, config validation |
| Combat *feel* (timing, hit-stop strength, enemy difficulty) | **Not verifiable headless.** Needs a play session. |

## Phase 3 acceptance (GDD): "spells truly work in combat and exploration"

| Criterion | Evidence |
|---|---|
| Mana pool, spending, delay, regen, retry reset | `test_mana`, `test_player_magic` |
| Frost Bolt (ranged projectile + chill slow) | `test_spell_data`, `test_player_magic` (projectile hits enemy, applies damage & 40 % chill slow verified on chasing beast; stopped by walls) |
| Flame Burst (close AoE + knockback/stagger) | `test_spell_data`, `test_player_magic` (hits multiple enemies in radius, applies knockback & stagger) |
| Cooldowns, 4 spell slots, HUD feedback | `test_player_magic` (cooldown lock, empty/no-mana signals, HUD mana bar + spell bar + messages); software-rendered frames inspected |
| VFX/SFX & shader-hitch safety | `SpellImpactVfx`, `default_bus_layout.tres`, 5 WAVs in `assets/audio/sfx/`, `BurnableBarrier` and chilled enemy glow never toggle `emission_enabled` |
| Magic utility in exploration | `BurnableBarrier` in arena's Ember Alcove: resists Frost Bolt, burns away on Flame Burst to unlock the Ember Cache pedestal |
| Spell *feel* & audio loudness | **Not verifiable headless.** Needs a manual play session on real hardware. |

## Phase 4 acceptance (GDD): "player can start the game, accept a quest, explore, fight, complete the dungeon, earn rewards, save, load, and continue"

| Criterion | Evidence |
|---|---|
| Eldoria Village + Whispering Woods + NPCs (`Elder Rowan`, `Kael`) | `scenes/regions/eldoria.tscn` (305 nodes, 412 nav polys), `test_eldoria_vertical_slice`, visual frames verified |
| Data-driven Quests & Dialogue (`!`/`?` markers, journal, HUD tracker) | `test_quests_and_dialogue`, `test_eldoria_vertical_slice` |
| Mini-dungeon (`Sunken Vault`) + Burnable Barricade + Waystone checkpoint | `scenes/dungeon/eldoria_vault.tscn` (148 nodes, 143 nav polys), `test_eldoria_vertical_slice` |
| Multi-phase Boss (`The Fractured Warden`) with magic Crystal Barrier counterplay | `test_boss_phases_crystal_barrier_magic_shatter_and_no_shader_flag_flip`, visual frame verified |
| Inventory, Loot drops, Chests, Consumable Potions, Equipment (`Warden's Blade`) | `test_inventory_and_items`, `test_equipped_weapon_increases_melee_damage_and_potions_restore_only_when_needed` |
| Versioned atomic Save/Load + `.bak` recovery + persistence across zones | `test_save_system`, `test_full_eldoria_vertical_slice_quest_dungeon_boss_save_load_and_turn_in` |
| Frost Bolt SFX rework + boss/quest/UI feel + full quit/relaunch save check | **Audio & real-hardware feel not verifiable headless.** Needs manual play session. |

## Phase 5 acceptance (GDD): "progression and quest state are saved properly"

| Criterion | Evidence |
|---|---|
| Leveling, configurable XP curve & 4 Attributes (Vitality, Intelligence, Agility, Strength) | `test_progression_and_crafting`, `test_rpg_systems` |
| 4-branch Skill Tree with prerequisites & live gameplay effects | `test_progression_and_crafting`, `test_rpg_systems` (verified spell damage, mana cost reduction, armor, melee scaling, no free-heal) |
| Multi-slot Equipment (Weapon, Armor, Accessory, Catalyst) with exact stat round-trip | `test_equip_and_unequip_every_item_restores_exact_derived_stats` |
| Data-driven Crafting (`EldoriaForge`, 6 recipes) | `test_all_crafting_recipes_validate_and_craft_consumes_ingredients`, `test_rpg_systems`, visual frame inspected |
| Branching Quest (*Fate of the Shard*: Restoration Order vs Free Arcanists) & reactive dialogue | `test_quests_and_dialogue`, `test_rpg_systems` |
| Save Schema v2 persistence + v1 -> v2 migration | `test_save_system`, `test_rpg_systems` |
| Progression pacing & UI feel | **Not verifiable headless.** Needs manual play session. |

## Phase 6 acceptance (GDD): "regions can be entered and left without losing important state; performance measured and bottlenecks handled"

| Criterion | Evidence |
|---|---|
| Over-the-right-shoulder camera (`+` unobstructed, lateral sphere collision, spell convergence) | `test_camera.gd`, 1280×720 Eldoria & Ashen Valley rendered frames verified |
| Modular Region 2 (**Ashen Valley — The Broken Mountains**) & `RegionDefinition` registry | `data/regions/*.tres`, `scenes/regions/ashen_valley.tscn` (268 nodes, 1,474 nav polys), `test_world_expansion.gd` |
| Deterministic procedural low-poly mountain terrain (`ProceduralTerrain`, 1 draw call) | `test_procedural_terrain.gd` (determinism, 30-seed BFS connectivity sweep, upward normals, steep-cliff negative control) |
| Gatherable Resource Nodes (`Ashen Iron` & `Origin Crystal`) + Tier-2 Forge gear | `ResourceNode` (`can_interact()`, full-pack guard, persistent vs renewable veins), `test_world_expansion.gd`, `test_progression_and_crafting.gd` |
| New Enemy Archetype (**Stone Construct** with physical/frost resistance & flame vulnerability) | `data/enemies/stone_construct.tres`, `scenes/enemies/stone_construct.tscn`, `test_world_expansion.gd` |
| Lightweight state-driven World Event (**Rift Surge: Shattered Quarry**) | `WorldEventZone` (deferred `body_entered` trigger, retry reset, zone-exit cleanup, WorldState persistence), `test_world_expansion.gd` |
| Faction-reactive NPC (**Scout Veyra**) & regional quest (*Echoes of the Quarry*) | `data/dialogue/scout_veyra.json`, `data/quests/ashen_quarry_survey.tres`, out-of-order kill sync, `test_world_expansion.gd` |
| Multi-region performance benchmark (`tools/perf_probe.gd`) | Eldoria `572` nodes (`46.8 MiB`) -> Ashen Valley `159.1 ms` load, `481` nodes (`47.3 MiB`) -> Eldoria return `85.4 ms`, `572` nodes (`46.8 MiB`), `0` orphan nodes, `0` RID leaks |
| Mountain traversal & combat balance feel | **Not verifiable headless.** Needs manual play session. |

## Phase 7 acceptance (GDD): "elements have distinct functions and combinations work according to rules"

| Criterion | Evidence |
|---|---|
| All 6 magic elements with distinct delivery mechanics (`Frost`, `Flame`, `Nature`, `Storm`, `Void`, `Aether`) | `data/spells/*.tres`, `test_spell_data.gd`, `test_magic_expansion.gd` (Projectile + Chill, AoE Burst + Burn, Root + On-Hit Heal, Multi-target Chain Arc, Wall/Slope/Cliff-safe Blink + i-frames, Absorbing Shield + Purify + Aether Surge + Resonance) |
| Data-driven Elemental Combination System (all 6 GDD combos + per-target cooldowns) | `ElementalComboDefinition`, `ElementalComboSystem`, `data/combos/*.tres`, `test_magic_expansion.gd` (*Shatter Storm*, *Wildfire Bloom*, *Rift Strike*, *Permafrost Snare*, *Aether Nova*, *Spatial Freeze*, killing-blow AoE splash) |
| Spellbook UI (`G`), deduplicated slot customization, Spell Rank 1–3 upgrades, Save/Load persistence | `SpellbookPanel`, `ProgressionSystem.spell_ranks`, `MainGame` `"spell_slots"` + old-save reset, 1280×720 render verified |
| Elemental World Puzzle (**Storm + Aether Resonance Pylons** in Ashen Valley) | `ElementalPylon`, `AshenElementalChest`, live `SpellCaster` casts + WorldState persistence in `test_magic_expansion.gd` |
| Boss Magic Mechanics (*The Fractured Warden*) | Elemental Combo Break (`1.2s` stagger, 4s cooldown), Crystal Barrier (`1.6s` break preserved on same-hit combo), Phase 3 Shockwave disruption (Aether/Storm), Boss root slow cap (`>= 35%` speed) |
| Live combo pacing, Blink traversal & audio mix | **Not verifiable headless.** Needs manual play session. |

## Phase 8 acceptance (GDD): "story can be played from start to a real, implemented ending"

| Criterion | Evidence |
|---|---|
| **Crystal Mine** dungeon (`scenes/dungeon/crystal_mine.tscn`, 184 nodes, 174 nav polys) linked from Ashen Valley `CrystalMineGate` | `tools/build_crystal_mine.gd`, `data/regions/crystal_mine.tres`, `test_world_expansion.gd`, `test_story_and_endings.gd`, 1280×720 render verified |
| **The Hollow Guardian** multi-phase boss (`340 HP`, Phase 2 Crystal Barrier + Void Nova, `25 m` arena leash, south-facing, zero shader-flag toggles) | `data/enemies/hollow_guardian.tres`, `scenes/bosses/hollow_guardian.tscn`, `test_story_and_endings.gd` |
| Story Quest Ch. 2 (*Heart of the Fracture*), **Veilbound Envoy Lyra**, and inscribed **Lore Monoliths** (`+25 XP` once, persisted) | `data/quests/heart_of_the_fracture.tres`, `data/dialogue/envoy_lyra.json`, `LorePlaque`, `test_story_and_endings.gd` |
| 4 condition-backed endings at **The Origin Nexus** (`Restoration`, `Liberation`, `Severance`, and gated `Hidden Ending: Harmonic Synthesis`) + `EndingPanel` epilogue & Save/Load persistence | `data/dialogue/origin_nexus.json`, `EndingPanel`, `DialogueRunner.ending_triggered`, `test_story_and_endings.gd` (including out-of-order Nexus completion), 1280×720 render verified |
| Full narrative pacing & live playthrough to ending | **Not verifiable headless.** Needs manual play session. |

## Phase 9 acceptance (GDD): "build is stable, no major blockers, claimed features tested"

| Criterion | Evidence |
|---|---|
| **Settings & Accessibility** (`SettingsManager` + `SettingsPanel`: Master/SFX dB volume + mute, mouse sensitivity, Invert Y, Camera Shake `0–100%`, Reduce Hit Flashing for enemies & bosses, atomic `user://vareth_settings.json` persistence) | `test_settings_and_story.gd`, `test_settings_and_polish.gd`, 1280×720 render verified |
| Conflict-safe **Key Rebinding** (swap on collision, reserved-key guard, gamepad preservation, live HUD label refresh, keyboard focus retention) | `SettingsManager`, `SettingsPanel`, `test_settings_and_story.gd`, `test_settings_and_polish.gd` |
| Enemy elemental status visual polish (`ROOTED` emerald, `SHOCKED` gold, `VOID_MARKED` violet without shader-flag flips) | `EnemyController._update_visuals()`, `test_settings_and_polish.gd` |
| Release packaging & automated release gate (`export_presets.cfg`, `tools/verify_release.sh`, 4-region `tools/perf_probe.gd`) | `tools/verify_release.sh` PASSED: **235 tests / 2,839 checks / 0 failures / 0 errors / 0 RID leaks**, 900-tick boot smoke PASSED, 4-region probe (Eldoria `618` nodes / `50.3 MiB` -> Ashen `561` nodes -> Crystal Mine `443` nodes -> Eldoria `618` nodes, `0` orphan nodes); `check_godot_project.py` **0 errors / 0 warnings** across 400 files |
| Real-hardware GPU/FPS/audio balance & binary `godot --export-release` with local export templates | **Requires real hardware & installed Godot 4.7 export templates.** |

## Review follow-ups

Fixed after the independent review: vacuous test passes on runtime errors; stale grounded/coyote state after teleport/respawn (`PlayerController.is_grounded()`); shared camera config mutation.

Deferred minors: `respawn_height` still lives on the controller, not the config; camera yaw is not realigned to the spawn marker; mouse recapture needs a mouse click until the pause menu exists; quick-tap jumps give a ~0.34 m hop (no minimum hold); camera behaviour with render rate above physics rate is unverified (manual check at 144 FPS near walls).

Phase 2 independent review: no Critical findings. Fixed: mouse recapture click also swinging (now a real pause), dead player un-killed by the world-fall respawn, active windows under 3 ticks never hitting (now rejected), the dodge/enemy test not actually proving i-frames (negative control added), hard-coded feedback values (now from `AttackDefinition`), HUD linger timer and null guards, dead-enemy visuals, encounter spawn transform and double start, leash hysteresis, navmesh availability check cost, harness gaps (engine errors, shared log, stale time scale).

Deferred (known): magic numbers still in code for visual placeholders and AI internals (dodge squash 0.65, dead tilt -80 degrees, chest/head ray heights, perception sleep 1 s, stuck guard timings, hit-flash values, corpse shrink timing); `respawn_height` not in a config; `EnemyController` is large and could split perception/navigation into components when a second enemy type arrives; `StateMachine` transitions inside `enter()`/`exit()` are not guarded (nothing does this today) and a same-state chain (Attack to Attack) starts its first update next tick; dormant enemies still run their state machine each tick (only perception is throttled); a `0`-damage attack is impossible because of the 1-damage floor.

Phase 3 independent review: 3 Critical, 8 Important, 9 Minor findings — all resolved and covered by regression tests (`test_player_magic.gd`, `test_status_effects.gd`). Fixed: Flame Burst hitting enemies and barricades through walls (now clamps center against `WORLD` and checks per-target LOS); `SpellProjectile` exploding on dead/invulnerable hurtboxes, lingering across `revive()`, or dereferencing freed `_caster` (now checks `deliver_hit()` return, sweeps `WORLD | ENEMY_HURTBOX | SPELL_TARGET`, and clears active projectiles on `revive()`/`_exit_tree()`); cyclic `const preload` RID leak in `SpellCaster` (moved to `@export` in `player.tscn`, and removed the RID-leak ignore filter from `tools/run_tests.sh` so future leaks fail CI); shared `SphereShape3D` mutation across projectiles; `SpellImpactVfx` timer expiring while paused (now node-owned `Tween`); unnormalized dot product and behind-player crosshair hits in `SpellCaster` aiming + vertical assist bound; `StatusEffects` not cleared on enemy death/`reset_to_home()`/`ReturnState` heal; local vs world spawn coords; `Hud` validity/rebind/crosshair/slot-dirty-check hardening; `CastState` release facing re-snap & interrupt audio stop; `BurnableBarrier._mesh_height()` `get_aabb()` portability; `StatusEffects` input bounds; `Mana` regen paused while dead; vacuous tests hardened.

Deferred (Phase 3): `SpellSlotWidget` mana cost uses integer rounding (`ceili`) — switch to decimal formatting if fractional costs are ever introduced; `EnemyController.flash_enabled = false` also disables the steady chill tint (revisit if a separate accessibility toggle is added for flashing vs steady status glows).

Phase 4 independent review: 4 Critical, 7 Important, 6 Minor findings — all resolved and covered by regression tests (`test_eldoria_vertical_slice.gd`, `test_pause.gd`). Fixed: loading a save while dead leaving `Health._dead = true` / `mana.regen_enabled = false` / `DeathLabel` stuck (added `PlayerController.restore_vitals()` and blocked saving while dead); out-of-order boss defeat permanently soft-locking `eldoria_shards` (added `QuestSystem.sync_world_state()` + persistent `visited_zone_*` and `boss_defeated_*` flags); write-only checkpoints broken on save/load retry and cross-zone retry (`MainGame.retry_from_checkpoint()` now handles same-zone and cross-zone checkpoints); 180° rotated `Spawn_from_vault` rotating `Player` root and inverting facing/hitbox (`teleport_to()` keeps root unrotated and aligns model + camera yaw); `BossController` missing `NavigationAgent3D`, arena leash, and shockwave `WORLD` LOS occlusion; `WoodsBarricade` alcove gap allowing player to walk around without Flame Burst; modal UI bugs (prompt restoration on close, `PauseLabel` overlap removed, `InventoryPanel` `remove_child` + focus preservation, `_ui_audio` `PROCESS_MODE_ALWAYS` + inventory potion SFX, `Space` jump leak prevented); 1-frame ghost collision in `apply_world_state()`; dead `pause_controller.gd` removed; `SanctumRelicChest` locked behind `boss_warden_defeated`; `LootPickup` full-stack guard; Windows `.bak` overwrite safety in `SaveSystem`.

Phase 5 independent review: 4 Critical, 8 Important, 4 Minor findings — all resolved and covered by regression tests (`test_quests_and_dialogue.gd`, `test_progression_and_crafting.gd`, `test_save_system.gd`, `test_rpg_systems.gd`). Fixed: finite `moonleaf_herb` soft-lock between `woods_herbs` and Forge crafting (wild herbs in Whispering Woods now regrow on zone re-entry, added a 3rd wild herb + 2 herbs in `WoodsHiddenChest`); `kael_apothecary.json` entry table shadowing Kael's welcome gift and `woods_herbs` after `faction_choice` is set (prioritized `intro_gift` and added conditional `OPT_ACCEPT_HERBS` to faction/shard nodes); `Tab` swallowed by `ui_focus_next` when closing `InventoryPanel` (moved modal hotkeys in `GameMenus` to `_input()`); HUD `QuickBarLabel` overlapping `SpellBar` at 1280×720 (split into two stacked lines within `x <= 430`); `SpellSlotWidget` showing stale mana cost after `Arcane Flow` (now displays dynamic effective mana cost, e.g. `10.2 mana`); `fate_of_the_shard` completable without holding `origin_shard_eldoria` (added `COLLECT_ITEM` objective with `consume_on_turn_in = true`, `has_item` choice guards, and `shard_need_item` reminder); `DialogueRunner.validate_graph()` skipping `actions` validation and missing `is Array` guards; `ProgressionSystem.from_dict()` accepting orphaned tier-2 skills and stale XP at `max_level`; uncapped armor scaling (`max_armor = 10.0` cap in `ProgressionConfig`); spurious `quest_updated` toast during `MainGame.load_game()` (`_loading_save` guard + quest-before-inventory load order); `SaveSystem` accepting `version < 1`; UI polish (`if not visible: return` refresh guards, `follow_focus` + disabled horizontal scroll on all modal `ScrollContainer`s, smart word wrap on wrapped labels, `"Owned"`/`"Pack Full"` status in `CraftingPanel`, and completed faction branch badges in `QuestJournalPanel`). Also added end-to-end v1 -> v2 `MainGame.load_game()` test, Restoration Order branch test, high-HP (>100) save/load test, and live movement/dodge/potion/melee/HUD-cost skill tests.

Phase 6 & Camera independent review: 2 Critical, 6 Important, 8 Minor findings — all resolved and covered by regression tests (`test_procedural_terrain.gd`, `test_camera.gd`, `test_world_expansion.gd`). Fixed: `WorldEventZone` mutating `monitoring` and calling `add_child()` synchronously inside `body_entered` (now defers `trigger_event()`, uses `set_deferred(&"monitoring", ...)`, and guards against stale post-teleport broadphase overlaps via distance check); `ashen_quarry_survey.tres` misnamed `reward_xp`/`category` properties awarding 0 XP (corrected to `xp_reward = 220` / `is_main = false`); over-the-shoulder lateral collision upgraded from thin ray to `SphereShape3D` `cast_motion()` updated in `_process()` after `_apply_rotation()` + `_apply_rotation()` inside `snap_to_target()`; `SpellCaster` crosshair ray now includes `PhysicsLayers.SPELL_TARGET` and converges down to `0.25 m` so close enemies and barriers under `+` never miss left; `ResourceNode` now overrides `can_interact()` (hiding HUD prompts when depleted) and checks `count + yield_count > max_stack`; out-of-order Stone Construct kills reconciled via `WorldState` (`kills_<enemy_id>`); `WorldEventZone._clear_wave_enemies()` disconnects `died` and disables `hurtbox` before `queue_free()`; raised Ashen Valley boundary walls to `40 m` (top `y = 34 m`) and added solid `StaticBody3D` colliders to `ResourceNode` and `WorldEventZone`; added `Encounter` error logging on bad `enemy_scene_path`, `CameraConfig` `shoulder_recover_rate` validation, richer World Event reward toast, and exact synchronous `load_zone` timing in `perf_probe.gd`.

Phase 7 Magic Expansion independent review: 4 Critical, 8 Important, 10 Minor findings — all Critical, all Important, and high-impact Minor items resolved and covered by regression tests (`test_magic_expansion.gd`, `test_spell_data.gd`). Fixed: `Void Blink` safety overhaul (inset raised capsule sweep against `WORLD | ENEMY` so wall-flush starts and uphill mountain slopes work cleanly, backward-stepped floor & 1.8 m headroom probes prevent cliff drops or ceiling/roof clipping, `PlayerController.apply_blink_position()` sets `_floor_state_stale`); `Aether Shield` full-absorption hits now emit `Hurtbox.hit_received` with `amount = 0` via `Health.last_absorbed`, granting post-hit grace i-frames without staggering the player; `SpellCaster` now tracks cooldowns per `spell.id` (no mid-combat CD resets), deduplicates/swaps slots on `set_slot()` (no 4x duplicate cooldown bypass), and resets to default slots when loading pre-Phase-7 saves; eliminated infinite Root lock (`Root Snare` 2.2s / 4.5s CD, `Permafrost Snare` consumes Root into 65% Chill, Boss min speed cap 35%, Rooted enemies cannot lunge or thrash repathing); `Chain Lightning` exclusion sweep skips dead hurtboxes and non-accepting receptors; killing-blow AoE combos splash onto nearby enemies, two-pass AoE applies `Aether Surge` to all burst targets before combo consumption, and `Aether Shield` applies `AETHER_SURGE` after its own pulse; `Root Snare` heals on landing a hit (no free air-casting heal); Boss Crystal Barrier + Combo preserves full `1.6s` break stagger; `ProgressionSystem` validates `VALID_SPELL_IDS` & numeric JSON types; `SpellbookPanel` avoids double rebuilds and preserves focused spell row; `SpellSlotWidget` widened to `88 px` + `QuickBarLabel` clipped; `ElementalPylon` obelisk baked into navmesh; stable `generate_sfx.py` ordering avoids binary churn on existing WAVs.

Phase 8 & 9 independent review: 2 Critical, 7 Important, 3 Minor findings — all 12 resolved and covered by regression tests (`test_settings_and_story.gd`, `test_story_and_endings.gd`, `test_settings_and_polish.gd`). Fixed: Crystal Mine partition-wall gaps at `z = -12` and `z = -39` (`DriftNorthL/R` & `SanctumGateL/R` widened to overlap adjacent chamber walls, sealing out-of-bounds/barrier bypass); `HollowGuardian` mid-fight corner leashing (added `BossDefinition.leash_range = 25.0` + `BossController.disengaged` signal unbinding HUD boss bar); reserved gameplay/system key collisions & partial-JSON duplicate bindings in `SettingsManager` (`get_reserved_reason()` + conflict-swapping `from_dict()`); `reduce_flashing` missing on `BossController`, world-event spawns, and checkpoint respawns; hardcoded `"The Fractured Warden"` strings in `Hud` Phase 3 / Crystal Barrier toasts; overwritten custom prompts on `LorePlaque` and `OriginNexus`; dropped keyboard/gamepad focus in `SettingsPanel.refresh()`; `SettingsPanel` & `EndingPanel` vertical margins lifted clear of HUD spell slots; `verify_release.sh` error checking on boot-smoke & perf stages + `perf_probe.gd` non-zero exit on orphan leaks; unpaused camera-shake test assertion & `load_settings_on_ready = false` isolation across all `MainGame` tests; south-facing `HollowGuardian`, BurnableBarrier excluded from Crystal Mine navmesh, `0.95 m / 3.1 m` boss navmesh sizing; `build/` ignored & excluded in `export_presets.cfg`; Lyra `ready_nexus` Codex hint, epilogue-replay autosave skip, and Crystal Mine encounter-cleared toast. Also fixed `WorldState.has_flag()` GDScript 4 `bool(String)` runtime error and swapped `QuestObjective.Kind` indices in `heart_of_the_fracture.tres`.

## Hit/kill freeze (reported by the user after play-testing)

Cause: the enemy's hit flash and windup glow flipped `emission_enabled` at runtime, forcing a shader recompile (150-500 ms) on every hit and kill. Fix: emission stays enabled with strength 0 and only the strength changes (enemy and pedestal). Verified: before the fix the scripted fight showed 138-196 ms frames around every hit and the kill; after, no frame above 130 ms (software GL, so absolute numbers differ on real hardware). The first draw of the emission shader variant can still cost one compile when an enemy first comes into view; a shader warm-up pass is a candidate if that is noticeable.
