# Game Design Document: summary

The full master GDD (Indonesian) was provided with the task prompt (`Vareth_Master_GDD_and_AI_Agent_Prompt.md`). That file was **not found on disk** in this environment (`/home/mukti/Vareth_Master_GDD_and_AI_Agent_Prompt.md` does not exist), so this document is a working summary of its binding points, not a copy. Replace it with the original file when available.

## Identity
Vareth: The Fractured Realm. 3D open-world fantasy action RPG, single-player, third-person. Godot 4.x, GDScript, stylized low-poly, low-to-mid PC, Compatibility renderer first.

## Pillars
Meaningful exploration, flexible magic (6 elements: Frost, Flame, Nature, Storm, Void, Aether), action combat, progression, a world with story.

## Regions
Eldoria (start), Ashen Valley, Noctis Forest, Solhara, The Shattered Sky. Build incrementally; measure performance before scaling.

## Roadmap
Phases 0-9 are tracked in [DEVELOPMENT_ROADMAP.md](DEVELOPMENT_ROADMAP.md). Phases 0-5 are built (foundation, movement, combat, first magic, Eldoria vertical slice, RPG systems).

## Working rules (condensed from the GDD)
1. One milestone at a time; playable first, polish later.
2. Never claim a feature is done without running and testing it; report real test results.
3. Data-driven, modular, no god scripts, no global singletons for everything.
4. No external assets or plugins without a recorded source and licence.
5. Low-end first: profile instead of guessing; do not claim "low-end optimized" before measuring.
6. Definition of done: implemented, no syntax or resource errors, reachable in gameplay/UI, normal and failure paths tested, persistence if needed, nothing broken, docs updated, honest results.

## Control scheme target
WASD, mouse, Shift sprint, Space jump, Ctrl dodge, LMB light attack, RMB heavy/aim, spell slots (`Q/R/F/C`; `E` stays Interact to avoid the GDD conflict), quick potions (`1/2`), Tab inventory, M map, J journal, E interact, Esc pause. Rebindable. (Implemented so far: movement, sprint, jump, interact, light/heavy attack, dodge, spell slots 1–4, quick potions, inventory, quest journal, pause menu with save/load. Not yet: map, settings/rebind UI.)
