# Game

Browser-based 3D top-down game built with Godot 4 (GDScript, GL Compatibility renderer).

The current state is a minimal starting point: a low-poly hero (`hero.glb`, with Idle, Run and cast animations) that you move with WASD while a third-person camera behind its shoulder follows it (turned with the mouse), inside a 100×100 m grass arena closed off by marble walls (no obstacles inside for now). Waves of enemies spawn at spots the camera can't see. A new wave comes only after 70% of the previous one has died, the waves grow over time, and at most 40 enemies are alive at once to keep the frame rate up. Enemies walk straight toward the player (no pathfinding yet). There are two kinds:

- **Brute** (melee, green orc with a club): when it gets close it winds up (glows orange) and slams; the hit removes health, flashes the player and the screen red and knocks the player back. Getting out of range during the wind-up dodges the hit.
- **Cultist** (ranged, purple robe with a staff, from 15 s into the run, about 1 in 4 enemies): walks in until it is about 11 m away and can see the player, then stands still and casts purple bolts at where the player is. The bolts fly straight, so moving sideways dodges them; walls stop them.

Both play a Death animation when killed and give XP. The left mouse button swings the sword at enemies in front of the player; the right mouse button casts a fireball toward the crosshair, which flies straight, hits the first enemy in its way, and disappears if it runs into a wall. An enemy dies after 4 hits and gives XP. The top-left HUD shows a red health bar and, below it, a blue XP bar with the current level. At zero health the player falls over and a menu with a **Restart** button appears. The FPS and build version are in the top-right corner.

The game is published to **GitHub Pages** automatically on every push to `main`.

```
.
├── .github/workflows/deploy-game.yml   # Build on PRs; build + publish to GitHub Pages on main
├── game/                               # Godot project root
│   ├── project.godot
│   ├── export_presets.cfg              # "Web" preset (committed on purpose)
│   ├── entities/player/                # player.tscn, player.gd, hero.glb (model + animations)
│   ├── entities/enemy/                 # enemy.tscn, enemy.gd, brute.glb (melee enemy; enemy.gd is also the base class for other enemies)
│   ├── entities/enemy_ranged/          # ranged_enemy.tscn, ranged_enemy.gd, cultist.glb, spell_bolt.tscn/.gd (ranged enemy and its projectile)
│   ├── entities/fireball/              # fireball.tscn, fireball.gd (straight-flying projectile aimed with the mouse)
│   ├── entities/obstacle/              # obstacle_box.tscn (orange 2 m box, static collider; not placed in the map right now)
│   ├── ui/debug_overlay.gd             # FPS + build version label (top-right)
│   ├── ui/hud.tscn, hud.gd             # Health + XP bars (top-left), red damage flash
│   ├── ui/game_over_menu.tscn, .gd     # Death screen with Restart (pauses the game)
│   └── world/                          # main.tscn (main scene), arena.tscn (grass ground + marble walls), enemy_spawner.gd, follow_camera.gd (third-person camera + crosshair)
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

Controls: **W A S D** or the **arrow keys** move the player relative to the camera. The keys are bound to the `move_up`, `move_down`, `move_left` and `move_right` actions under *Project Settings → Input Map*. They use physical key positions, so they also work on AZERTY and other layouts. **Click the game once** to capture the mouse; then the mouse turns the camera and **Esc** frees the cursor again. The **left mouse button** (`melee` action) swings the sword and the **right mouse button** (`cast` action) casts a fireball toward the crosshair; hold either to keep attacking. Attacks only work while the mouse is captured, so the click that captures it doesn't also attack.

You can tune movement and camera settings in the Inspector:

| Node | Export | Default |
|---|---|---|
| `Player` | `speed`, `acceleration`, `deceleration`, `cast_interval` | 6 m/s, 40 m/s², 60 m/s², 0.8 s |
| `Player` | `cast_anim_speed`, `turn_speed` | ×1.8, 14 |
| `Player` | `melee_interval`, `melee_anim_speed`, `melee_damage`, `melee_range`, `melee_arc_degrees` | 0.6 s, ×1.5, 40, 2.6 m, 140° |
| `Player` | `max_health`, `knockback_speed`, `first_level_xp`, `level_xp_growth` | 100, 7 m/s, 100 XP, ×1.25 per level |
| `Enemy` (brute, `entities/enemy/enemy.tscn`) | `speed`, `acceleration`, `stop_distance`, `max_health` | 3.5 m/s, 20 m/s², 1.5 m, 100 |
| `Enemy` | `attack_damage`, `attack_range`, `attack_cooldown`, `attack_hit_time`, `xp_reward` | 10, 2 m, 1.2 s, 0.46 s, 20 XP |
| `RangedEnemy` (cultist, `entities/enemy_ranged/ranged_enemy.tscn`) | `speed`, `max_health`, `attack_range`, `preferred_distance` | 3 m/s, 70, 14 m, 11 m |
| `RangedEnemy` | `attack_damage`, `attack_cooldown`, `attack_hit_time`, `bolt_speed`, `xp_reward` | 8, 2.2 s, 0.58 s, 11 m/s, 30 XP |
| `Enemies` (spawner in `main.tscn`) | `kill_share_for_next_wave`, `wave_delay`, `start_wave_size`, `extra_enemy_every`, `max_wave_size`, `max_alive` | 70%, 1.5 s, 3, +1 per 20 s, 12, 40 |
| `Enemies` | `min_spawn_distance`, `max_spawn_distance`, `view_padding`, `arena_half_size` | 20 m, 45 m, 2 m, 48 m |
| `Enemies` | `ranged_start_time`, `ranged_chance` | 15 s, 25% |
| `Fireball` (`entities/fireball/fireball.tscn`) | `speed`, `damage`, `hit_radius`, `lifetime` | 14 m/s, 25, 0.6 m, 5 s |
| `FollowCamera` | `distance`, `pivot_height`, `shoulder_offset`, `mouse_sensitivity` | 4.5 m, 1.6 m, 0.6 m, 0.15°/px |
| `FollowCamera` | `pitch_degrees`, `min_pitch_degrees`, `max_pitch_degrees`, `wall_margin` | 15°, −30°, 60°, 0.3 m |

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
