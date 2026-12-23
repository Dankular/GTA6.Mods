# Jobs

Side jobs for offline single-player GTA VI `1.0.2.1`, written in Luau for
[VISE](https://github.com/letilav0/VISE).

**Status: passes offline tests against VISE's fake game. Not yet run in the real
game.**

## Jobs

**Trucking.** Hubs are marked on the map: Stone Hills Sawmill, Domestic Timbers,
Frank's Freight and Port VC Terminal. Walk up, use the `TRUCKING JOBS` prompt,
pick a cargo and then a route (the menu shows the pay). A truck and trailer are
created for you, or your own truck is used if you are driving a suitable one.
Get in, drive to the marker, and stop with the trailer there for 3 seconds.
Damage to the truck takes up to half the pay.

**Taxi.** Sit in the driver's seat of a cab (`stanierg2` or `minivan`) and press
`J`. A nearby pedestrian hails you; stop beside them, take them where they ask,
and stop there. Fares keep coming until you press `K` or leave the cab for 30
seconds. A quick ride with no damage earns a tip.

| Key | Action |
| :--- | :--- |
| `J` | Start a taxi shift |
| `K` | Cancel the active job |
| `F7` | At a hub: trucks spawn where you are standing, facing your way |

The keys are set in `lib/jobs/config.luau` and `lib/jobs/taxi_data.luau`. They
have not been checked for clashes with the game or other mods.

## Install

Copy into the runner's VISE `scripts/` folder:

```text
jobs.luau   ->  scripts/jobs.luau
lib/jobs/   ->  scripts/lib/jobs/
```

`scripts/lib/` also needs VISE's own `mission_flow`, `world_nav`,
`list_menu_helpers` and `prompt_helpers`. Copy them from VISE's `scripts/lib/`
if they are not already there.

## Check these in game

These could not be confirmed from VISE's source or notes:

- **Spawn spots.** Without an `F7` spot, the truck appears 18 m ahead of you. Face
  open ground, or set a spot.
- **Marker positions.** They are map label points, so one may be indoors, on a
  roof or away from a road. Edit `trucking_data.luau` and `taxi_data.luau`.
- **Finding the new truck.** `VEHICLE::GET_CLOSEST_VEHICLE` is called with flag
  `70`, its GTA V value.
- **Trailer coupling.** The arguments of `ATTACH_VEHICLE_TO_TRAILER` are
  inferred. If the trailer is loose, reverse onto it.
- **Trailer contents.** Cargo names were matched to trailer model names
  (`trailerfuel`, `trailerlivestock`, ...). `Lumber` uses the plain `trailers`
  model, and no log trailer was found.
- **Tractor and trailer pairing.** Which trucks can tow which trailers is not
  known.
- **Passengers.** The nearest pedestrian to a random point is taken, with no
  filter for police or story characters.
- **Map markers after loading a save.** Hub markers may disappear until the
  script is reloaded.

## Add a job

1. Create `lib/jobs/<name>.luau` returning a table.
2. Add `require("jobs/<name>")` to `lib/jobs/registry.luau`.

| Field | Purpose |
| :--- | :--- |
| `id`, `title` | Unique id and the name on the HUD |
| `first_state` | State the job's flow starts in |
| `prepare(params)` | Returns the starting data, or `nil` and why not |
| `build(callbacks)` | Returns a `mission_flow` flow; pass it `callbacks` |
| `hud()` | Lines to show while active (no natives here) |
| `idle(start)` | Optional. Runs while no job is active; call `start(params)` |
| `idle_hud()` | Optional. A hint line while no job is active |
| `leave_idle()` | Optional. Remove prompts and menus when any job starts |

One job runs at a time. `lib/jobs/env.luau` has the shared helpers (player,
vehicles, blips, messages, `Env.pay`), and `vehicle_spawn.luau` creates a vehicle
and returns its handle. Register anything you create with `ctx:track_cleanup`.

Other scripts can use the events `jobs:start` (`{ job = "taxi" }`) and
`jobs:cancel`, and listen for `jobs:paid` and `jobs:ended`.

## Test

From a VISE checkout with `vise-mod-test` built
(`-DVISE_BUILD_LUAU_PLUGIN=ON`, target `vise_mod_test`):

```bash
python3 scripts/vise-manage.py test path/to/Jobs --runner path/to/vise-mod-test
```

Tested against VISE commit `3e5177e`. Coordinates and model hashes come from
VISE's menu catalogs (MIT).
