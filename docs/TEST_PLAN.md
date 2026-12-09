# Test Plan

## How to run everything

```bash
godot --headless --path . --import                                   # once per checkout / after adding class_name scripts
tools/run_tests.sh                                                   # full suite; fails on test failures AND any SCRIPT ERROR
godot --headless --path . --fixed-fps 60 --quit-after 600            # smoke run of the main scene; grep output for ERROR/SCRIPT ERROR
python3 <godot-nodes-scenes skill>/scripts/check_godot_project.py .  # static res:// path / uid / node-path check (optional)
```

`--fixed-fps 60` makes each frame exactly one physics tick so tests run fast and deterministically. Filter: `-- jump` runs only files/tests whose name contains `jump`.

Engine shutdown diagnostics about resources still in use at exit are filtered out (the runner keeps a static navmesh alive); every other `ERROR` fails the run. Godot exits 0 after script errors, and a runtime error aborts a test function silently. The runner therefore fails any test that records zero checks, and `tools/run_tests.sh` also fails on `SCRIPT ERROR`.

## Suites

| File | What it proves |
|---|---|
| `unit/test_action_buffer.gd` | Buffered presses fire once, expire, clear. |
| `unit/test_configs.gd` | Shipped `.tres` configs load and validate; invalid values are rejected; jump velocity gives the configured apex. |
| `unit/test_input_and_camera_math.gd` | Gait classification; camera-relative direction; diagonals normalized; follow smoothing frame-rate independent (30 vs 144 FPS); pitch clamp. |
| `unit/test_input_map.gd` | All actions exist; keyboard and gamepad bindings; physical keys; pad bindings not tied to device 0; no duplicate bindings. |
| `integration/test_player_movement.gd` | Landing and rest, gait speeds (2.2/5/8), acceleration, stopping distance, camera-relative motion, diagonals, facing, real `Input` actions. |
| `integration/test_player_jump.gd` | Jump apex, state sequence, variable height, 1.0 m block cleared / 2.0 m not, coyote accept/reject, no air jump, jump buffer, 80 m drop (no tunnelling, speed cap, hard landing), hard-landing lockout. |
| `integration/test_player_world.gd` | Wall blocks sprint, 25° ramp climb and follow, downhill stays grounded, 55° blocked, 0.1 m steps, respawn. |
| `integration/test_player_teleport.gd` | `teleport_to`/`respawn`: airborne teleport enters Fall at once, no free mid-air coyote jump, coyote and buffers cleared, camera snaps, settles to Idle. |
| `unit/test_damage_system.gd`, `unit/test_health.gd`, `unit/test_combat_data.gd` | Damage formula (floor, resistance cap, armor), Health (death once, invulnerability sources, heal/reset), shipped combat data valid and fairly tuned (heavy vs light, telegraph vs i-frames). |
| `integration/test_player_combat.gd` | **Negative-controlled i-frame test** (rolling into a live hitbox is absorbed by the i-frames and lands once they are moved away), dead players stay dead after falling out of the world, revive cleanup, minimum active window. Attacks hit once per swing, windup, reach and facing, 3-hit combo, buffering, heavy, facing lock, no air attacks, swing visual; dodge i-frame window/cooldown/distance/cancel; flinch, grace, interruption, death and revive. |
| `integration/test_enemy_ai.gd` | Sight range, reaction delay, no seeing through walls, rear awareness, chase -> telegraph -> hit, dodge avoids the attack, stagger and immunity, death and cleanup, give-up and return home, dormancy (no raycasts), pathing around a wall via the navmesh (mutation-checked: fails without navigation). |
| `integration/test_pause.gd` | Esc pauses everything (player frozen, label shown) and resumes. Mouse release/recapture is **not** checked (headless ignores mouse mode). |
| `integration/test_encounter_hud_feel.gd` | Encounter spawn/clear/retry (no leftovers), retry key only while dead, arena spawns 3 enemies and has navigation, HUD health/target/death, hit feedback (trauma, hit-stop, restore, no damage change), overlapping hit-stops, shake off. |
| `integration/test_camera.gd` | Full distance in the open, push-in against a wall with margin, recovery, faces the player, look directions and pitch limits, follow lag, independence from body rotation. |
| `integration/test_interaction_and_boot.gd` | Focus/perform/release, nearest wins, no shared pedestal state, the real boot scene settles at the spawn. |
| `unit/test_mana.gd`, `unit/test_status_effects.gd`, `unit/test_spell_data.gd` | Mana spend/delay/regen/reset; StatusEffects apply/refresh/expire/speed multiplier; shipped Frost Bolt, Flame Burst, and PlayerMagicConfig validate cleanly and satisfy gameplay invariants. |
| `integration/test_player_magic.gd` | Frost Bolt spend/cooldown/flight/damage/chill slow (verified on chasing enemy), Flame Burst AoE damage/knockback/stagger, wall blocking (swept ray & point-blank muzzle check), soft aim assist, out-of-mana & cooldown & empty-slot rejections, interrupt on hit, mana reset on retry, burnable barricade burns on Flame Burst and resists Frost Bolt (without flipping `emission_enabled`), HUD mana bar / spell bar / cast-failed messages, arena Ember Alcove presence. |
| `unit/test_inventory_and_items.gd` | All 6 shipped `.tres` items validate; stack caps, unknown IDs, equip/unequip bonus, auto-unequip on removal, `to_dict`/`from_dict` serialization round-trip. |
| `unit/test_quests_and_dialogue.gd` | Both shipped quests validate; objective tracking, pre-collected item sync, `consume_on_turn_in`, rewards, NPC `!`/`?` markers, `DialogueRunner.validate_graph()` (including negative dead-end/broken-link control), full Rowan & Kael dialogue walkthroughs (one-time gift flag). |
| `unit/test_save_system.gd` | Atomic save + load round-trip, `.bak` fallback when primary is truncated/corrupted, newer-version refusal (`newer_version`), invalid-payload rejection, and real **v1 -> v2 schema migration** preserving gear, quests, and flags. |
| `unit/test_progression_and_crafting.gd` | Progression config & all 8 skills validate, XP curve & multi-leveling, skill prerequisites, exact derived-stat restoration when equipping/unequipping every equipment item, 4-slot stacking, and all 6 crafting recipes (ingredient checks, consumption, max_stack guard). |
| `integration/test_eldoria_vertical_slice.gd` | Boss phases 1–3, Crystal Barrier magic shatter, wall LOS, i-frames, no shader flag flips; load-while-dead revival, out-of-order quest reconciliation, same-zone & cross-zone checkpoint retry, unrotated 180° portal spawn facing, alcove seal, and full Eldoria vertical slice save/load loop. |
| `integration/test_rpg_systems.gd` | Live combat/spell/armor/mana-cost scaling from Attributes, Skills, and Equipment (with no free-heal on armor equip), `EldoriaForge` crafting, branching *"Fate of the Shard"* faction quest (Arcanists vs Restoration rewards & reactive dialogue), CharacterPanel focus, and full v2 Save/Load persistence of progression & branching quest state. |
| `unit/test_procedural_terrain.gd` | Deterministic seeded terrain heightfield, 30-seed BFS landmark connectivity sweep, single-surface faceted mesh & collision face count, upward `+Y` normals, steep-cliff negative control, and `RegionDefinition` validation. |
| `integration/test_world_expansion.gd` | Eldoria <-> Ashen Valley portal round-trip, terrain landing safety, persistent vs renewable `ResourceNode` veins + full-pack guard + depleted prompt hide, `Stone Construct` physical/frost resistance & flame vulnerability + 60 XP/drop, `QuarryRiftEvent` real `body_entered` trigger + death/retry reset + completion + Save/Load persistence, locked `CrystalMineGate`, Tier-2 Forge crafting, and Scout Veyra faction-reactive dialogue + *Echoes of the Quarry* quest (including out-of-order kill sync & 220 XP reward). |
| `unit/test_magic_expansion.gd` | All 6 `ElementalComboDefinition` `.tres` rules validate (+ negative control), `StatusEffects` root/consume/purify-preserves-buffs, `Health` absorbing shield + overflow + reset, and `ProgressionSystem` spell rank 1–3 upgrades, `VALID_SPELL_IDS` / malformed JSON guards, and serialization. |
| `integration/test_magic_expansion.gd` | Live execution of all 4 new elements (`Root Snare` on-hit heal + root immobilize, `Chain Lightning` 3-target arc, `Void Blink` wall/wall-flush safety + phase i-frames, `Aether Shield` 40 HP barrier + grace i-frames + purify + Aether Surge), all 6 Elemental Combinations + per-target cooldown + killing-blow AoE splash, `SpellbookPanel` (`G`) + slot deduplication + per-spell CD preservation + Save/Load persistence + pre-Phase-7 save reset, live `SpellCaster` casts solving Ashen Valley's Storm + Aether Pylon Puzzle, and Boss Crystal Barrier/Combo Break/Phase 3 Shockwave disruption. |

Integration tests use a small deterministic world built in `tests/integration/player_test_case.gd` (geometry documented in its header), not the arena, so arena edits do not break them.

## Tools (not part of the pass/fail suite)

| Tool | Use |
|---|---|
| `tools/rate_probe.gd` | Run at `--fixed-fps 30/60/144`; player end position must be identical (simulation is in `_physics_process`). |
| `tools/material_toggle_probe.gd` | Shows the shader-recompile hitch of flipping a material flag at runtime (`-- toggle` vs `-- constant`, run under `xvfb-run ... --resolution 320x180`). |
| `tools/frame_probe.gd` | Plays a scripted fight in real time and prints frames slower than a threshold next to hit/kill events (`-- spike=130 nostop noflash`). Run it on the machine that stutters; under software GL only CPU-side costs show. |
| `tools/perf_probe.gd` | Headless CPU-side numbers: nodes, objects, memory, script/physics time. No GPU data. |
| `tools/build_test_arena.gd` | Regenerates `scenes/world/test_arena.tscn`. |
| `tools/generate_input_map.gd` | Regenerates the `[input]` section of `project.godot`. |

## Manual checks (cannot be automated here)

Feel and visuals need a person at the keyboard. Checklist for each milestone:

1. Walk, run, sprint feel responsive; stopping is crisp, not slidey. Hold Space to hop continuously; release to stop.
2. Jump height feels right (can clear the 1.4 m block, not the 2.0 m block); landing feels weighted after a drop from the tower.
3. Camera never shows the inside of a wall (back wall, corridor, pillars); no jitter while sprinting at high and low FPS (try `--max-fps 30`, then `--disable-vsync`).
4. Mouse look and gamepad right stick feel right; Esc releases the mouse, click recaptures.
5. F3 overlay readable; interaction prompt appears near the pedestal and sign and shows the right key.
6. Gamepad: plug in a pad, check move/look/jump/sprint/interact/attacks/dodge (right trigger = heavy).
7. Combat feel: does the 3-hit combo flow, is the hit-stop/shake punchy but not nauseating, is the dodge window forgiving, is the beast's windup readable, is the fight too easy or too hard? Does anything feel unfair (hits through walls, stun-locks)?
8. Pause (Esc / Start): the mouse appears and the game freezes; Esc again recaptures it and resumes. (Mouse mode cannot be verified headless.)
9. Try to break it: retry mid-fight, die during a dodge, fight two beasts at once, kite a beast across the arena.
10. Magic feel & audio: cast Frost Bolt (`Q`) and Flame Burst (`R`) at Corrupted Beasts — verify aim assist feels helpful (not jarring), projectile speed & hit feedback feel snappy, chilled enemy glow and slow are readable, HUD mana bar and cooldown sweep read clearly, and synthesized SFX play at comfortable volume without clipping.
11. Magic utility: find the wooden barricade in the north-east Ember Alcove; hit it with Frost Bolt (stays intact), then Flame Burst (ignites, dissolves smoothly without any frame hitch), then interact (`E`) with the Ember Cache pedestal inside.
12. Frost SFX rework: cast and land Frost Bolt (`Q`) — verify the sound is now an icy wind whoosh + ice-shard shatter (no rising whistle).
13. Eldoria vertical slice & quit/relaunch save test: talk to Elder Rowan & Kael (`E`), accept quests, loot chests/herbs/beasts, enter Sunken Vault, burn the barricade (`R`), rest at Sanctum Waystone, fight The Fractured Warden (break Phase 2 Crystal Barrier with `Q`/`R`), save via `Esc -> Save Game`, **quit the game completely, relaunch, load**, and verify zone, position, HP/Mana, inventory, quest state, burned barriers, opened chests, and defeated boss stay intact, then return to Eldoria Village and turn in the quest.
14. Over-the-right-shoulder camera & Ashen Valley check: verify the character sits cleanly to the left of the center `+` crosshair without blocking aim (including right-side walls and casting Frost Bolt `Q` at distant and close targets), walk west through Whispering Woods' Ashen Pass into Ashen Valley, mine Ashen Iron / Origin Crystal veins, talk to Scout Veyra on Warden's Overlook, trigger & clear the Shattered Quarry Rift Surge, craft Tier-2 gear at the Ashen Field Forge, and confirm mountain slope traversal and F3 FPS/draw calls stay smooth.
15. Phase 7 Magic Expansion check: press `G` to open the Magic & Spellbook panel, swap spells across `Q/R/F/C` and upgrade a spell's Rank with a Skill Point, test all 6 elements (`Frost Bolt`, `Flame Burst`, `Root Snare`, `Chain Lightning`, `Void Blink` on mountain slopes and near walls, `Aether Shield` absorbing hits with HUD shield readout), trigger Elemental Combinations (e.g. `Frost Bolt` -> `Chain Lightning` for *Shatter Storm*, `Root Snare` -> `Flame Burst` for *Wildfire Bloom*, `Void Blink` -> `Chain Lightning` for *Rift Strike*), solve the Storm + Aether Pylon Puzzle near Ashen Valley's Crystal Mine Entrance, and verify audio loudness across all 9 new elemental/combo SFX.

## Performance measurements

Each milestone must record (see the GDD): FPS, frame time, CPU, memory, draw calls, node count, navigation cost, load time, save/load time. Phase 1 has no navigation or save system. Only headless CPU numbers were taken; GPU/FPS/draw-call figures require running on real hardware with F3.


## Phase 8 & 9 Automated Verification (`tools/verify_release.sh`)

Run the full release gate:

```bash
tools/verify_release.sh
```

What it verifies:
1. **Automated Test Suite (`tools/run_tests.sh`):** 235 unit & integration tests (2,839 checks) including `test_settings_and_story.gd`, `test_story_and_endings.gd`, and `test_settings_and_polish.gd`. Fails on any assertion failure, `SCRIPT ERROR`, `Parse Error`, `ERROR:`, or RID leak.
2. **Headless 900-Tick Boot Smoke Test:** Boots `scenes/boot/main.tscn` for 15 simulated seconds at 60 Hz and checks logs for script/engine errors.
3. **4-Region Performance Probe (`tools/perf_probe.gd`):** Measures Eldoria → Ashen Valley → Crystal Mine → Eldoria transitions (node count, static RAM, synchronous load time, and enforces `orphan_nodes == 0`).

### Manual Hardware Checklist (Not Verifiable Headlessly)
- Real-GPU FPS, draw calls, and frame-time pacing across Eldoria, Ashen Valley, and Crystal Mine (`F3` overlay at 1280×720).
- Audio loudness, bus balance (`Master` / `SFX`), and mute responsiveness in **Esc → Settings**.
- Full playthrough feel from Eldoria Village through Sunken Vault, Ashen Valley, Crystal Mine, *The Hollow Guardian*, and an Ending epilogue.
- Desktop binary export (`godot --headless --export-release "Linux/X11"` / `"Windows Desktop"`) once Godot 4.7 export templates are installed locally.
