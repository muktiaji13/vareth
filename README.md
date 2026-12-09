# Vareth: The Fractured Realm

3D open-world fantasy action RPG prototype built with **Godot 4.7 (GDScript)**, Compatibility renderer, stylized low-poly look. Single-player, third-person.

> **Status: Phases 0-3 (foundation, movement, combat, first magic).** Quests, NPCs, inventory, save/load, world streaming and the remaining elements in [docs/GDD.md](docs/GDD.md) are **not implemented yet**.

## Run it

Requires Godot 4.7.x (developed against 4.7.2). No plugins or external assets.

```bash
godot --path .                       # play the movement prototype (boot scene: scenes/boot/main.tscn)
godot --headless --path . --import   # first time on a fresh checkout: builds .godot/ and the class cache
```

### Controls (defaults, physical key positions so they work on AZERTY/Dvorak)

| Action | Keyboard / Mouse | Gamepad |
|---|---|---|
| Move | W A S D | Left stick (light tilt = walk) |
| Look | Mouse, arrow keys | Right stick |
| Sprint | Left Shift | Left stick click |
| Jump (hold to keep hopping) | Space | A / Cross |
| Light attack (3-hit combo) | Left mouse | X / Square |
| Heavy attack | Right mouse | Right trigger |
| Dodge roll (brief invulnerability) | Left Ctrl | B / Circle |
| Spell slot 1 — Frost Bolt (projectile + chill) | Q | Left bumper (LB) |
| Spell slot 2 — Flame Burst (close AoE + burns wood) | R | Right bumper (RB) |
| Spell slots 3 & 4 (empty for now) | F / C | D-pad Up / Down |
| Retry after dying | Enter | Back / Select |
| Toggle walk | X | (tilt the stick lightly) |
| Interact | E | Y / Triangle |
| Pause / resume (frees and recaptures the mouse) | Esc | Start |
| Debug overlay (FPS, state, speed, nodes, draw calls) | F3 | - |

Bindings live in the Input Map. `tools/generate_input_map.gd` is the single source of truth for the defaults; a rebinding UI is planned (Settings, later phase).

### Test arena (what to try)

- **Ramps (left):** 15°, 30°, 40° walkable; 50° is a wall.
- **Jump course (right):** blocks of 0.5, 1.0, 1.4 m are reachable; the 2.0 m block is not (jump height is 1.5 m).
- **Stairs (far right):** ten 0.1 m steps, walkable without jumping.
- **Corridor:** 2.5 m wide, 3 m tall, to see the camera squeeze in.
- **Back wall (behind spawn):** walk backwards into it to see camera collision.
- **Tower (ahead):** climb the 30° ramp, jump off for a hard landing.
- **Pedestal and sign near the spawn:** press E (interaction prompt + message).
- Fall off the world edge to respawn.
- **Enemies (south-west):** one Corrupted Beast waits near (-14, 22) and two more in the pillar ring near (-32, 28). Their attack glows red during a 0.55 s windup: dodge through it, trade melee hits, or cast Frost Bolt (`Q`, slows them) and Flame Burst (`R`, close-range AoE knockback/stagger). Dying shows YOU DIED; press Enter to retry (player, mana, and enemies reset).
- **Ember Alcove (north-east, near 30, -34):** a wooden barricade seals an alcove holding an Ember Cache pedestal. Cast Flame Burst (`R`) next to it to burn the barricade away and reach the pedestal (Frost Bolt does not burn it).

## Test

```bash
tools/run_tests.sh          # all tests; optional filter: tools/run_tests.sh jump
```

The script fails on test failures and on any `SCRIPT ERROR` (Godot itself exits 0 after script errors). See [docs/TEST_PLAN.md](docs/TEST_PLAN.md).

## Project layout

See [docs/TECHNICAL_ARCHITECTURE.md](docs/TECHNICAL_ARCHITECTURE.md). Short version: `scenes/` (player, magic, enemies, interactables, world, ui, boot), `scripts/` (core, player, combat, magic, ai, world, ui), `data/` (tunable `.tres` resources), `assets/` (shaders, placeholder SFX), `tests/` (unit + integration), `tools/` (generators and probes), `docs/`.

## Docs

- [docs/GDD.md](docs/GDD.md): design summary and the rules the project follows
- [docs/TECHNICAL_ARCHITECTURE.md](docs/TECHNICAL_ARCHITECTURE.md)
- [docs/DEVELOPMENT_ROADMAP.md](docs/DEVELOPMENT_ROADMAP.md)
- [docs/TEST_PLAN.md](docs/TEST_PLAN.md)
- [docs/ASSETS.md](docs/ASSETS.md): asset sources and licences (currently none external)
