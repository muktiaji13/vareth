# Vareth: The Fractured Realm

3D open-world fantasy action RPG prototype built with **Godot 4.7 (GDScript)**, Compatibility renderer, stylized low-poly look. Single-player, third-person.

> **Status: Phases 0-7 (foundation, movement, combat, first magic, Eldoria vertical slice, RPG systems, World Expansion / Ashen Valley, Magic Expansion — all 6 elements & combinations).** Final Story Content (Phase 8) and Polish/Packaging (Phase 9) in [docs/GDD.md](docs/GDD.md) are **not implemented yet**.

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
| Spell slot 3 — Chain Lightning (multi-target arc) | F | D-pad Up |
| Spell slot 4 — Void Blink (wall-safe teleport + pulse) | C | D-pad Down |
| Magic & Spellbook (all 6 elements, slot swaps, Rank 1–3 upgrades, combos) | G | - |
| Quick Health / Mana Potion | 1 / 2 | D-pad Left / Right |
| Inventory | Tab | - |
| Quest Journal | J | - |
| Character Sheet & Skill Tree | K | - |
| Retry after dying | Enter | Back / Select |
| Toggle walk | X | (tilt the stick lightly) |
| Interact | E | Y / Triangle |
| Pause / resume (frees and recaptures the mouse) | Esc | Start |
| Debug overlay (FPS, state, speed, nodes, draw calls) | F3 | - |

Bindings live in the Input Map. `tools/generate_input_map.gd` is the single source of truth for the defaults; a rebinding UI is planned (Settings, later phase).

### Eldoria vertical slice (boot scene: `scenes/boot/main.tscn`)

- **Eldoria Village (safe hub):** Talk to **Elder Rowan** (`!`) for the main quest (*The Fractured Vault*) and **Kael the Apothecary** (`!`) for starter Health Potions + the *Apothecary's Remedy* herb quest. Craft potions and gear (Weapon, Armor, Accessory, Catalyst) at the glowing **Eldoria Forge**, rest & autosave at the **Village Waystone**, and open the **Village Supply Chest**.
- **Whispering Woods (north road):** Fight 3 Corrupted Beasts (they grant XP and drop **Corrupted Fangs**), gather 2 glowing **Moonleaf Herbs**, and burn the wooden barricade at the eastern trail with Flame Burst (`R`) to reach a hidden chest.
- **Sunken Vault (mini-dungeon, far north):** Clear the Guardian Hall beasts & chest, burn the Sealed Passage barricade (`R`), rest/autosave at the **Sanctum Waystone**, then battle **The Fractured Warden** (3-phase boss — shatter its golden Phase 2 **Crystal Barrier** with Frost Bolt `Q` or Flame Burst `R`!). Claim the **Eldoria Origin Shard**, take the unsealed Return Portal back to Eldoria Village, and turn in the quest to earn **Warden's Blade** (+8 melee damage) and unlock the branching **Fate of the Shard** quest (choose **Elder Rowan / Restoration Order** for *Warden's Aegis* armor, or **Kael / Free Arcanists** for *Aether Catalyst*).
- **RPG Progression (`K`):** Gain XP from enemies, chests, quests, and the boss to level up (+3 Attribute Points, +1 Skill Point per level). Spend points on Vitality, Intelligence, Agility, Strength and unlock skills across 4 branches (Magic Mastery, Combat Mastery, Exploration, Survival).
- **Ashen Valley — The Broken Mountains (Region 2, west of Whispering Woods):** Follow the western trail through **Ashen Pass** into a deterministic low-poly mountain valley with 5 interconnected landmarks (**Eldoria Pass**, **Warden's Overlook**, **Shattered Quarry**, **Western Ridge**, **Crystal Mine Entrance**). Meet **Scout Veyra** (reacts to your Eldoria faction choice and offers *Echoes of the Quarry*), mine **Ashen Iron Veins** and **Origin Crystal Outcrops** to craft Tier-2 gear at the **Ashen Field Forge**, fight **Stone Constructs** (resistant to physical/Frost, vulnerable to Flame Burst), and clear the **Rift Surge** World Event in the Shattered Quarry.
- **Magic Expansion (`G` — 6 Elements & Elemental Combinations):** Equip and upgrade all 6 elements (**Frost Bolt**, **Flame Burst**, **Root Snare**, **Chain Lightning**, **Void Blink**, **Aether Shield**) from Rank 1 to Rank 3 using Skill Points, customize slots `Q/R/F/C`, trigger all 6 data-driven **Elemental Combinations** (*Shatter Storm*, *Wildfire Bloom*, *Rift Strike*, *Permafrost Snare*, *Aether Nova*, *Spatial Freeze*), solve the **Storm + Aether Resonance Pylon Puzzle** in Ashen Valley, and break *The Fractured Warden* with Elemental Combo Break & Phase 3 Shockwave disruption.
- **Over-the-shoulder camera:** Camera sits over the character's right shoulder so the player stands left of the center `+` crosshair with unobstructed forward sightlines and automatic lateral wall collision.
- **Save & Load (Schema v2):** Press `Esc` for the Pause Menu (**Resume / Save Game / Load Game / Quit**). Waystones, chests, quests, world events, zone transitions, and boss defeats also autosave, and Phase 4 (v1) saves automatically migrate to v2.
- The original movement/combat/magic greybox test arena remains available at `scenes/world/test_arena.tscn`.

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
