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

## Calling the police

Call the **Police** contact on the phone. One police Granger with two officers
spawns behind you and patrols around the spot you called from. The officers
engage hostiles using the rules above. One unit can be out at a time. It is
released after 5 minutes, if you move more than 200 m away, or if the car or
both officers are gone.

## Install

Copy `enforcement_overhaul.luau` to the runner's `scripts/` folder and
the files in `lib/` to `scripts/lib/`. The phone contact uses VISE's bundled
`scripts/lib/phone_comms.luau`.

## Test offline

```bash
python3 path/to/VISE/scripts/vise-manage.py test "Enforcement Overhaul"
```

## Limits

- Without a call, only cops already nearby react.
- VISE's notes (`docs/re-deep/entity-lifecycle-1.0.2.1.md`) report that the nearby
  list holds up to 32 peds within about 50-66 m of the player.
- Melee combat does not say who started it, so someone defending themselves can
  become a suspect. The same goes for a guard or companion who opens fire.

## To verify in game

1. `vise.log` shows "suspect spotted" when an NPC fights or shoots.
2. A nearby cop attacks the suspect, and the log shows "cop ordered to engage".
3. Whether the game's police already react to NPC violence without this script.
