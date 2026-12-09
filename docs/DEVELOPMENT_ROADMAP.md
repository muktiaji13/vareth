# Development Roadmap

Status tracks only what has been built **and** verified. Acceptance criteria are copied from the GDD.

| Phase | Scope | Status |
|---|---|---|
| 0 | Project foundation | **Done**: project runs headless with no script errors |
| 1 | Movement prototype | **Implemented and tested headless**; manual feel check pending (see TEST_PLAN) |
| 2 | Combat prototype (light/heavy attack, dodge, hitbox/hurtbox, health, one enemy AI, hit reaction) | **Implemented and tested headless**; manual feel check pending |
| 3 | First magic (mana, Frost Bolt, Flame Burst, cooldowns, slots, first utility) | Not started |
| 4 | Vertical slice Eldoria (village, forest, NPC, quest, dungeon, boss, inventory, loot, save/load, HUD/menus) | Not started |
| 5 | RPG systems | Not started |
| 6 | World expansion (regions, terrain generation, streaming) | Not started |
| 7 | Magic expansion | Not started |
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
| Dodge i-frames configurable and tested | `test_dodge_*`, `test_hit_*_i_frame*`, config validation |
| Combat *feel* (timing, hit-stop strength, enemy difficulty) | **Not verifiable headless.** Needs a play session. |

## Next: Phase 3 plan (not started)

1. `Mana` component and `SpellDefinition` resources (cost, cooldown, range, damage, category); spell slots on the HUD.
2. A `Cast` player state and a projectile scene; Frost Bolt and Flame Burst as data-only definitions going through `DamageSystem` (damage type, resistances already supported).
3. First magic utility (e.g. Frost Bolt freezes water or ignites a wooden barrier) in the arena.
4. Spell keys: resolve the `E` conflict (Interact keeps `E`).

## Review follow-ups

Fixed after the independent review: vacuous test passes on runtime errors; stale grounded/coyote state after teleport/respawn (`PlayerController.is_grounded()`); shared camera config mutation.

Deferred minors: `respawn_height` still lives on the controller, not the config; camera yaw is not realigned to the spawn marker; mouse recapture needs a mouse click until the pause menu exists; quick-tap jumps give a ~0.34 m hop (no minimum hold); camera behaviour with render rate above physics rate is unverified (manual check at 144 FPS near walls).
