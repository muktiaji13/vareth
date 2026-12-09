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
| Dodge i-frames configurable and tested | `test_i_frames_are_what_protects_a_dodging_player` (with a negative control: same hit lands when i-frames are moved), `test_dodge_*`, `test_hit_*`, config validation |
| Combat *feel* (timing, hit-stop strength, enemy difficulty) | **Not verifiable headless.** Needs a play session. |

## Next: Phase 3 plan (not started)

1. `Mana` component and `SpellDefinition` resources (cost, cooldown, range, damage, category); spell slots on the HUD.
2. A `Cast` player state and a projectile scene; Frost Bolt and Flame Burst as data-only definitions going through `DamageSystem` (damage type, resistances already supported).
3. First magic utility (e.g. Frost Bolt freezes water or ignites a wooden barrier) in the arena.
4. Spell keys: resolve the `E` conflict (Interact keeps `E`).

## Review follow-ups

Fixed after the independent review: vacuous test passes on runtime errors; stale grounded/coyote state after teleport/respawn (`PlayerController.is_grounded()`); shared camera config mutation.

Deferred minors: `respawn_height` still lives on the controller, not the config; camera yaw is not realigned to the spawn marker; mouse recapture needs a mouse click until the pause menu exists; quick-tap jumps give a ~0.34 m hop (no minimum hold); camera behaviour with render rate above physics rate is unverified (manual check at 144 FPS near walls).

Phase 2 independent review: no Critical findings. Fixed: mouse recapture click also swinging (now a real pause), dead player un-killed by the world-fall respawn, active windows under 3 ticks never hitting (now rejected), the dodge/enemy test not actually proving i-frames (negative control added), hard-coded feedback values (now from `AttackDefinition`), HUD linger timer and null guards, dead-enemy visuals, encounter spawn transform and double start, leash hysteresis, navmesh availability check cost, harness gaps (engine errors, shared log, stale time scale).

Deferred (known): magic numbers still in code for visual placeholders and AI internals (dodge squash 0.65, dead tilt -80 degrees, chest/head ray heights, perception sleep 1 s, stuck guard timings, hit-flash values, corpse shrink timing); `respawn_height` not in a config; `EnemyController` is large and could split perception/navigation into components when a second enemy type arrives; `StateMachine` transitions inside `enter()`/`exit()` are not guarded (nothing does this today) and a same-state chain (Attack to Attack) starts its first update next tick; dormant enemies still run their state machine each tick (only perception is throttled); a `0`-damage attack is impossible because of the 1-damage floor.

## Hit/kill freeze (reported by the user after play-testing)

Cause: the enemy's hit flash and windup glow flipped `emission_enabled` at runtime, forcing a shader recompile (150-500 ms) on every hit and kill. Fix: emission stays enabled with strength 0 and only the strength changes (enemy and pedestal). Verified: before the fix the scripted fight showed 138-196 ms frames around every hit and the kill; after, no frame above 130 ms (software GL, so absolute numbers differ on real hardware). The first draw of the emission shader variant can still cost one compile when an enemy first comes into view; a shader warm-up pass is a candidate if that is noticeable.
