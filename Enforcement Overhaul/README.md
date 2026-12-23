# Enforcement Overhaul

Goal: police respond to any hostile NPC, not only the player, as in GTA V.

Status: **untested prototype**. It passes offline tests against a fake world and has
not been run in the game.

## Behavior

- Scans peds near the player a few times per second.
- A non-cop that is shooting or in melee combat becomes a suspect for 10 seconds
  after its last violent act. Mission peds are skipped.
- Each nearby cop without a suspect is ordered to fight the nearest one. Cops
  already in combat with the player are left alone.
- Starts in **observe** mode (logs to `vise.log`, orders nothing).

| Key | Action |
| :--- | :--- |
| `F6` | Toggle observe / enforce |
| `F11` | Experiment: give a suspect 1 wanted star and log the level before and after |

## Install

Copy `enforcement_overhaul.luau` to the runner's `scripts/` folder and
`lib/enforcement.luau` to `scripts/lib/`.

## Test offline

```bash
python3 path/to/VISE/scripts/vise-manage.py test "Enforcement Overhaul"
```

## Limits

- Only cops already nearby react. Nothing is dispatched.
- VISE's notes (`docs/re-deep/entity-lifecycle-1.0.2.1.md`) report that the nearby
  list holds up to 32 peds within about 50-66 m of the player.
- Melee combat does not say who started it, so someone defending themselves can
  become a suspect. The same goes for a guard or companion who opens fire.

## To verify in game

1. Observe mode logs "suspect spotted" when an NPC fights or shoots.
2. It logs "would engage" when a cop is nearby, which confirms `_IS_PED_A_COP`.
3. Enforce mode makes the cop attack the suspect.
4. Whether the game's police already react to NPC violence without this script.
5. `F11`: whether an NPC can hold a wanted level, and whether police then act on
   it. The natives take a `Ped` handle, but NPC behavior is not documented in
   what was reviewed.
