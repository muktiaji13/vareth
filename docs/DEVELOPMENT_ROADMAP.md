# Development Roadmap

Status tracks only what has been built **and** verified. Acceptance criteria are copied from the GDD.

| Phase | Scope | Status |
|---|---|---|
| 0 | Project foundation | **Done**: project runs headless with no script errors |
| 1 | Movement prototype | **Implemented and tested headless**; manual feel check pending (see TEST_PLAN) |
| 2 | Combat prototype (light/heavy attack, dodge, hitbox/hurtbox, health, one enemy AI, hit reaction) | **Implemented and tested headless**; user play-tested & confirmed smooth after freeze fix |
| 3 | First magic (mana, Frost Bolt, Flame Burst, cooldowns, slots, VFX/SFX, first utility) | **Implemented and tested headless**; manual feel & audio check pending (see TEST_PLAN) |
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

## Next: Phase 4 plan (not started) — Vertical Slice Eldoria

1. Compact playable Eldoria slice: village hub + surrounding frontier woods + small dungeon entrance/interior.
2. First NPCs (dialogue tree data + quest giver), starter quest (accept -> objective -> turn in -> reward).
3. Basic inventory, loot drops/pickups, and HUD/menu panels (inventory + quest journal).
4. Mini-dungeon with enemy encounter and first multi-phase boss encounter.
5. Versioned Save/Load system (position, stats, inventory, quest state, world flags) with validation and recovery.

## Review follow-ups

Fixed after the independent review: vacuous test passes on runtime errors; stale grounded/coyote state after teleport/respawn (`PlayerController.is_grounded()`); shared camera config mutation.

Deferred minors: `respawn_height` still lives on the controller, not the config; camera yaw is not realigned to the spawn marker; mouse recapture needs a mouse click until the pause menu exists; quick-tap jumps give a ~0.34 m hop (no minimum hold); camera behaviour with render rate above physics rate is unverified (manual check at 144 FPS near walls).

Phase 2 independent review: no Critical findings. Fixed: mouse recapture click also swinging (now a real pause), dead player un-killed by the world-fall respawn, active windows under 3 ticks never hitting (now rejected), the dodge/enemy test not actually proving i-frames (negative control added), hard-coded feedback values (now from `AttackDefinition`), HUD linger timer and null guards, dead-enemy visuals, encounter spawn transform and double start, leash hysteresis, navmesh availability check cost, harness gaps (engine errors, shared log, stale time scale).

Deferred (known): magic numbers still in code for visual placeholders and AI internals (dodge squash 0.65, dead tilt -80 degrees, chest/head ray heights, perception sleep 1 s, stuck guard timings, hit-flash values, corpse shrink timing); `respawn_height` not in a config; `EnemyController` is large and could split perception/navigation into components when a second enemy type arrives; `StateMachine` transitions inside `enter()`/`exit()` are not guarded (nothing does this today) and a same-state chain (Attack to Attack) starts its first update next tick; dormant enemies still run their state machine each tick (only perception is throttled); a `0`-damage attack is impossible because of the 1-damage floor.

Phase 3 independent review: 3 Critical, 8 Important, 9 Minor findings — all resolved and covered by regression tests (`test_player_magic.gd`, `test_status_effects.gd`). Fixed: Flame Burst hitting enemies and barricades through walls (now clamps center against `WORLD` and checks per-target LOS); `SpellProjectile` exploding on dead/invulnerable hurtboxes, lingering across `revive()`, or dereferencing freed `_caster` (now checks `deliver_hit()` return, sweeps `WORLD | ENEMY_HURTBOX | SPELL_TARGET`, and clears active projectiles on `revive()`/`_exit_tree()`); cyclic `const preload` RID leak in `SpellCaster` (moved to `@export` in `player.tscn`, and removed the RID-leak ignore filter from `tools/run_tests.sh` so future leaks fail CI); shared `SphereShape3D` mutation across projectiles; `SpellImpactVfx` timer expiring while paused (now node-owned `Tween`); unnormalized dot product and behind-player crosshair hits in `SpellCaster` aiming + vertical assist bound; `StatusEffects` not cleared on enemy death/`reset_to_home()`/`ReturnState` heal; local vs world spawn coords; `Hud` validity/rebind/crosshair/slot-dirty-check hardening; `CastState` release facing re-snap & interrupt audio stop; `BurnableBarrier._mesh_height()` `get_aabb()` portability; `StatusEffects` input bounds; `Mana` regen paused while dead; vacuous tests hardened.

Deferred (Phase 3): `SpellSlotWidget` mana cost uses integer rounding (`ceili`) — switch to decimal formatting if fractional costs are ever introduced; `EnemyController.flash_enabled = false` also disables the steady chill tint (revisit if a separate accessibility toggle is added for flashing vs steady status glows).

## Hit/kill freeze (reported by the user after play-testing)

Cause: the enemy's hit flash and windup glow flipped `emission_enabled` at runtime, forcing a shader recompile (150-500 ms) on every hit and kill. Fix: emission stays enabled with strength 0 and only the strength changes (enemy and pedestal). Verified: before the fix the scripted fight showed 138-196 ms frames around every hit and the kill; after, no frame above 130 ms (software GL, so absolute numbers differ on real hardware). The first draw of the emission shader variant can still cost one compile when an enemy first comes into view; a shader warm-up pass is a candidate if that is noticeable.
