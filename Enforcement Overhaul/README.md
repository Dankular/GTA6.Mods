# Enforcement Overhaul

Status: planning. No code yet, and the feature scope is not defined.

## Framework

[VISE](https://github.com/letilav0/VISE). The points below come from its README at
commit `3e5177e` and have not been tested in game here.

- Targets offline single-player GTA VI `1.0.2.1`.
- Lists VODKA among the supported runners.
- Luau mods are `.luau` files placed in the runner's `scripts/` folder, with hot reload.
- C/C++ mods are `.asi` (Windows) or `.so` (Linux) files placed in `plugins/`.

## Starting references (in the VISE repo)

Listed from the README index. Their contents have not been reviewed yet.

- `docs/re-deep/law-peds-world-1.0.2.1.md`: wanted/law system and police dispatch
- `docs/luau-cookbook.md`: Luau recipes
- `docs/sdk-quickstart.md`: C/C++ SDK
- `docs/mod-testing.md`: offline mod tests
