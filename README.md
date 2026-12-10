# Game

Browser-based 3D top-down game built with Godot 4 (GDScript, GL Compatibility renderer).

The current state is a **turn-based combat prototype** (see the design decisions, v2): a low-poly hero (`hero.glb`) in a 100×100 m grass arena closed off by marble walls, with a few orange boxes as obstacles, seen from an isometric top-down camera. Enemies are **placed on the map in advance** in four groups (no spawning): brutes (melee, green orc with a club) and cultists (ranged, purple robe, cast bolts).

- **Moving:** right-click the ground to walk there (WASD also works). The hero follows a path around obstacles (a navigation mesh baked when the level starts), and the path and a destination marker are drawn on the ground while walking. Outside combat movement is free and real-time. Health slowly comes back outside combat (a testing convenience).
- **Combat starts** when an enemy sees you (within 9–10 m, in line of sight) or when you attack one. Every enemy within 12 m of it joins. Everyone rolls initiative (d20 + bonus); if you attacked first, you go first.
- **Your turn:** walk up to **8 m** (a blue ring shows what is left; hovering the ground previews the path, blue as far as you can walk this turn and red beyond, with its length) and take **one action**: choose an attack in the action bar at the bottom (**1** Sword, 2.2 m reach; **2** Fireball, 15 m, shown as an orange ring), then left-click an enemy. The fireball needs a clear shot: if an enemy or an obstacle is in the way, it doesn't fire and a message says what blocks it. **Esc** cancels the choice. Hovering an attack button shows its damage (and the range of results), cost (1 action), range and hit bonus. The bar shows your **action** (a green pip) and **movement** (a bar with the meters left); what a chosen or hovered attack, a hovered path or a walk in progress will use is marked in yellow on them. **Space** (or the button) ends the turn; it also ends by itself when both are used.
- **Attacks** roll d20 + bonus against the target's armor class (AC); a natural 20 crits (double dice), a natural 1 misses. Hovering an enemy shows its HP and AC and the chosen attack's hit chance and damage (or why it can't hit). Each attack roll appears as a d20 in the top-right corner (natural roll, total vs AC, hit or miss, damage), for your attacks and the enemies'. Every roll is also written to the combat log (bottom left).
- **Enemy turns:** enemies also walk along paths around obstacles. Brutes walk up to 5 m toward you and swing if they reach you; cultists cast a bolt if they are within 14 m with a clear shot, or else walk closer.
- When every enemy in the fight is dead, you are back to exploring. Enemies play a Death animation and give XP. At zero health the player falls over and a menu with a **Restart** button appears.

The top-left HUD shows health and XP; the top of the screen shows the turn order in combat. The FPS and build version are in the top-right corner.

The game is published to **GitHub Pages** automatically on every push to `main`.

```
.
├── .github/workflows/deploy-game.yml   # Build on PRs; build + publish to GitHub Pages on main
├── game/                               # Godot project root
│   ├── project.godot
│   ├── export_presets.cfg              # "Web" preset (committed on purpose)
│   ├── entities/player/                # player.tscn, player.gd, hero.glb (model + animations)
│   ├── combat/                         # combat_manager.gd (turns, initiative, line of sight), dice.gd (dice rolls)
│   ├── entities/enemy/                 # enemy.tscn, enemy.gd, brute.glb (melee enemy; enemy.gd is also the base class for other enemies)
│   ├── entities/enemy_ranged/          # ranged_enemy.tscn, ranged_enemy.gd, cultist.glb, spell_bolt.tscn (ranged enemy and its bolt's look)
│   ├── entities/fireball/              # fireball.tscn (the fireball's look; fireball.gd is from the real-time version and unused)
│   ├── entities/obstacle/              # obstacle_box.tscn (orange 2 m box, static collider; five are placed in the arena)
│   ├── ui/debug_overlay.gd             # FPS + build version label (top-right)
│   ├── ui/hud.tscn, hud.gd             # Health + XP bars (top-left), red damage flash
│   ├── ui/combat_hud.gd                # Turn order, action bar (attacks, movement, End turn), dice display, messages, combat log, hover tooltip
│   ├── ui/game_over_menu.tscn, .gd     # Death screen with Restart (pauses the game)
│   └── world/                          # main.tscn (main scene), navigation.gd (bakes the walkable area at start), arena.tscn (grass ground + marble walls), follow_camera.gd (isometric camera), enemy_spawner.gd (wave spawner from the real-time version, not used)
├── infra/nginx/game.conf               # Not used yet: for a later droplet deployment
├── .godot-version                      # Exact Godot version used locally and in CI
└── README.md
```

## Requirements

- **Godot `4.7.2`** (stable): the exact version is in [`.godot-version`](.godot-version), and CI reads it from there. Use the standard build, not the .NET/Mono one. Download it from <https://godotengine.org/download/archive/>.
- **Web export templates** for the same version. In the editor, go to *Editor → Manage Export Templates → Download and Install*.

When you upgrade Godot, change `.godot-version` (just `4.x.y`, without `-stable`), open the project once in the new editor and commit any files it rewrites.

## Open and run

1. Start Godot, click **Import**, and select `game/project.godot`.
2. Press **F5** (Play) to run the main scene (`world/main.tscn`).

Controls: **right click** walks to the clicked spot (`move_to`); **W A S D** or the **arrow keys** also move the player relative to the camera (`move_*`). **1 / 2** or the action bar choose the sword or the fireball, **left click** on an enemy attacks with it (`click`), **Esc** cancels. **Q / E** turn the camera by 45° and the **mouse wheel** zooms. **Space** or **Enter** ends your turn (`end_turn`). All actions are under *Project Settings → Input Map* and use physical key positions.

The enemies are placed by hand in `world/main.tscn` under `Enemies` (and the boxes under `Obstacles`); move, add or remove instances of `enemy.tscn` and `ranged_enemy.tscn` there. You can tune the rest in the Inspector:

| Node | Export | Default |
|---|---|---|
| `Player` | `max_health`, `armor_class`, `initiative_bonus`, `attack_bonus`, `move_range` | 50, 14, +2, +6, 8 m |
| `Player` | `melee_damage`, `melee_range`, `fireball_damage`, `fireball_range` | 1d10+4, 2.2 m, 2d6+2, 15 m |
| `Player` | `speed`, `acceleration`, `deceleration`, `turn_speed`, `regen_out_of_combat` | 6 m/s, 40 m/s², 60 m/s², 14, 3 HP/s |
| `Player` | `melee_anim_speed`, `cast_anim_speed`, `first_level_xp`, `level_xp_growth` | ×1.3, ×1.4, 100 XP, ×1.25 per level |
| `Enemy` (brute, `entities/enemy/enemy.tscn`) | `max_health`, `armor_class`, `initiative_bonus`, `attack_bonus`, `damage` | 18, 12, +0, +4, 1d6+2 |
| `Enemy` | `attack_range`, `move_range`, `speed`, `sight_range`, `xp_reward` | 1.9 m, 5 m, 3.5 m/s, 9 m, 20 XP |
| `RangedEnemy` (cultist, `entities/enemy_ranged/ranged_enemy.tscn`) | `max_health`, `armor_class`, `initiative_bonus`, `attack_bonus`, `damage` | 14, 11, +2, +4, 1d6+1 |
| `RangedEnemy` | `attack_range`, `preferred_distance`, `move_range`, `sight_range`, `xp_reward` | 14 m, 9 m, 5 m, 10 m, 30 XP |
| `Combat` (`main.tscn`) | `join_radius` | 12 m |
| `FollowCamera` | `pitch_degrees`, `yaw_degrees`, `distance`, `min_distance`, `max_distance` | 55°, 45°, 16 m, 7 m, 30 m |

The debug label shows `Build: dev` when you run in the editor, or in a local export that has no `version.txt`.

### Conventions

- **GDScript only, statically typed.** `untyped_declaration` is set to *error* in the project settings, so `var x = 1` will not run. Write `var x: int = 1` or `var x := 1`.
- **GL Compatibility renderer only.** It is the only renderer that runs on the web, so check features against it.
- **Physics interpolation is on.** Move bodies in `_physics_process`. Anything that follows a body in `_process`, like the camera, should read `get_global_transform_interpolated()`.
- **No addons.**

## Web build

### Export

From the editor: *Project → Export… → Web → Export Project* (the output is `build/web/index.html`).

From the command line (the export path is relative to `game/`):

```sh
mkdir -p build/web
godot --headless --path game --import
godot --headless --path game --export-release "Web" ../build/web/index.html
```

### Test locally before pushing

Browsers will not load the `.wasm` file over `file://`, so serve the folder over HTTP:

```sh
cd build/web
python3 -m http.server 8000
```

Then open <http://localhost:8000> in Chrome or Firefox.

### Web constraints (why the preset looks the way it does)

- **Thread support is OFF** (`variant/thread_support=false`) and must stay off. A threaded Godot build needs `SharedArrayBuffer`, which only works when the server sends COOP/COEP headers (cross-origin isolation). GitHub Pages can't send custom headers, so a threaded build would not start there.
- **Everything is loaded by relative path** (`index.js`, `index.wasm`, `index.pck`, `version.txt`), so the game works from a subpath such as `https://<user>.github.io/<repo>/`. Don't add root-relative paths (`/something`) in a custom HTML shell or `Head Include`.
- **Keyboard focus:** the preset's *Focus Canvas on Start* option gives the game canvas keyboard focus as soon as the game loads, so WASD works immediately. If input doesn't respond (for example after clicking the address bar or switching tabs), **click the game once**.
- **Caching:** GitHub Pages sends `Cache-Control: max-age=600` for every file, and you can't change that. A tester who opened the game recently may get the previous build for up to **10 minutes** after a deploy.
  - Godot's web loader always fetches `<name>.wasm` and `<name>.pck` by fixed names, and it has no supported way to add a version query string to those URLs. Cache-busting them would require patching `fetch()` or rewriting the exported files, so we don't do it.
  - **Workaround:** do a hard refresh (**Ctrl+Shift+R**, or **Cmd+Shift+R** on macOS), or open DevTools with *Disable cache* checked. Check the `Build:` label or `version.txt` against the latest commit to confirm which build you have.

## Publishing to GitHub Pages

### One-time setup

1. Push the repository to GitHub.
2. Open **Settings → Pages → Build and deployment → Source** and select **GitHub Actions**.
3. That's it. No secrets are needed, because the workflow authenticates with the built-in `GITHUB_TOKEN` (OIDC).

> On a **free GitHub plan, Pages only works for public repositories.** Private repositories need GitHub Pro, Team or Enterprise.

### Where the game lives

- Game: `https://<user>.github.io/<repo>/`
- Live build info: `https://<user>.github.io/<repo>/version.txt` has two lines: the commit SHA, then the build time in UTC. The in-game label shows the same values (short SHA + time).

The workflow run summary and the `github-pages` environment (in the repo sidebar under *Deployments*) also link to the published URL.

### What the workflow does

`.github/workflows/deploy-game.yml`:

| Event | `build` job | `deploy` job |
|---|---|---|
| Push to `main` touching `game/**`, `.godot-version` or the workflow | ✅ | ✅ publishes to Pages |
| Pull request to `main` (same paths) | ✅ (incl. verification) | ❌ skipped |
| Manual run (*Actions → Deploy game → Run workflow*) | ✅ | ✅ only when run on `main` |

`build` job:

1. Reads the Godot version from `.godot-version`.
2. Restores Godot from the `actions/cache` cache (keyed on the version). On a cache miss, it downloads the official Linux editor and export templates from GitHub releases and checks them against `SHA512-SUMS.txt`. It installs only the web templates, to `~/.local/share/godot/export_templates/<version>.stable/`, because the full set is over 1 GB.
3. Runs `godot --headless --path game --import`, then the `Web` export to `build/web/`.
4. Fails if `index.html`, `index.js`, `index.wasm` or `index.pck` is missing, and prints the file sizes.
5. Writes `build/web/version.txt`.
6. Uploads the Pages artifact (only on `main`).

`deploy` job: runs `actions/deploy-pages` and writes the URL to the run summary.

All runs share the `pages` concurrency group, so deployments never overlap and are never cancelled halfway.

## Later: droplet deployment

GitHub Pages is the test host for now. When the game moves to its own server (DigitalOcean droplet + nginx):

- **Only the `deploy` job changes.** It will rsync `build/web` to the server over SSH and switch a `current` symlink. Those steps will also need SSH credentials as repository secrets.
- **The `build` job stays the same.** It produces the same `build/web` output, including `version.txt`.
- `infra/nginx/game.conf` is a ready-made site config for that server. It serves the build with the `application/wasm` MIME type and gzip, sends `no-cache` so new deploys show up immediately, and has a commented-out `/api/` proxy to `127.0.0.1:8080` for the future backend.
- With your own server you control the headers, so the caching limitation above goes away.
