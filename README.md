# Game

Browser-based 3D top-down game built with Godot 4 (GDScript, GL Compatibility renderer).

The current state is a **party-based, turn-based combat prototype** (see the design docs "Sistem statova, kockica i klasa" and "Skill tree").

- **Class select:** the game starts on a screen with four classes: Warrior, Ranger, Mage and Rogue. Each card shows the portrait, the six stats (STR, DEX, INT, VIT, SPI, LCK), health, mana, armor class and starting abilities. The class you pick is your character (marked ★); the other three join as companions.
- **Party panel (left):** one card per member with portrait, health and mana (bars with numbers), level, XP and AC. Outside combat, click a card or press **F1-F4** to control that member; **Shift/Ctrl-click** adds or removes members; **All** or **Ctrl+A** selects the whole party. Right-clicking the ground sends every selected member there in a small formation; WASD moves them too.
- **Stats** follow the design doc: HP = 20 + 5 × VIT, mana = 10 + 5 × SPI (regen 1 + rank SPI per turn), AC = 10 + armor AC bonus + rank DEX, magic resist MR = 10 + rank SPI, initiative d20 + rank DEX. Critical on 20 − floor(LCK / 10) or more (the Rogue crits on 19-20); a critical doubles the dice.
- **Physical attacks:** d20 + 2 + rank of the weapon's stat + weapon weight modifier vs AC. Damage = max(1, dice + base + floor(stat × factor) − max(0, target DR − weapon penetration)).
- **Spells** (Mage fireball, cultist bolt): d20 + 2 + rank INT (enemies: their attack bonus) vs MR; they ignore DR (still at least 1). The log and the dice say "vs AC 15" or "vs MR 13".
- **Action points (AP):** combat starts with 4 AP; each later turn adds 4, up to 6, and unused AP carries over. Walking costs 1 AP per *meters per AP* of the armor (meters are bought in whole AP; leftover meters are lost at the end of the turn). Each attack costs its weapon's AP and a spell its AP, so several attacks a turn are possible. The turn ends with **End turn** (Space) or by itself when nothing is left to do. Enemies follow the same rules.
- **Combat** starts when an enemy sees a party member or you attack one; the enemy's group and the party members within 6 m of the member who started it join (others join when an enemy notices them). Each combatant takes its own turn in initiative order; the member whose turn it is is the one you control. Enemies attack the nearest member in the fight. XP for kills is split among the living members. Fallen members stay down; when the whole party falls, the game over menu restarts the level with the same class.

| Armor | AC bonus | DR | Meters per AP |
|---|---|---|---|
| None | 0 | 0 | 3.0 |
| Light (leather, cloth) | 2 | 1 | 3.0 |
| Medium (chain mail) | 4 | 3 | 2.5 |
| Heavy (plate) | 6 | 6 | 2.0 |

| Weapon | AP per attack | To hit | Armor penetration |
|---|---|---|---|
| Light | 1 | +2 | 0 |
| Medium | 2 | +0 | 2 |
| Heavy | 3 | −2 | 5 |

| Class | STR/DEX/INT/VIT/SPI/LCK | Armor | AC / DR / MR | Walk on 4 AP | Abilities |
|---|---|---|---|---|---|
| Warrior | 10/5/5/9/5/6 | Chain mail (medium) | 15 / 3 / 11 | 10 m | Long sword: medium, 2 AP, 1d8+3 + STR × 0.5, 2.2 m (2 attacks a turn) |
| Ranger | 5/10/5/7/5/8 | Leather (light) | 14 / 1 / 11 | 12 m | Short bow: light, 1 AP, 1d4+1 + DEX × 0.3, 18 m |
| Mage | 5/5/10/6/9/5 | None | 11 / 0 / 11 | 12 m | Fireball: spell, 2 AP, 8 mana, 2d6+2 + INT × 0.5, 15 m · Staff strike: light, 1 AP, 1d6 + STR × 0.3 |
| Rogue | 6/9/5/5/5/10 | Leather (light) | 13 / 1 / 11 | 12 m | Daggers: light, 1 AP, 1d4+1 + DEX × 0.3 (4 attacks a turn) |

- Enemies (brutes and cultists) are placed on the map in four groups, with a few boxes as obstacles. Health and mana slowly come back outside combat (a testing convenience).

The game is published to **GitHub Pages** automatically on every push to `main`.

```
.
├── .github/workflows/deploy-game.yml   # Build on PRs; build + publish to GitHub Pages on main
├── game/                               # Godot project root
│   ├── project.godot
│   ├── export_presets.cfg              # "Web" preset (committed on purpose)
│   ├── entities/party/                 # party.gd (input, selection), party_member.gd, models/ and portraits/ per class
│   ├── combat/                         # combat_manager.gd (turns, initiative, line of sight), dice.gd (dice rolls), character_stats.gd, hero_classes.gd, gear.gd (armor/weapon weight classes), action_points.gd (AP)
│   ├── entities/enemy/                 # enemy.tscn, enemy.gd, brute.glb (melee enemy; enemy.gd is also the base class for other enemies)
│   ├── entities/enemy_ranged/          # ranged_enemy.tscn, ranged_enemy.gd, cultist.glb, spell_bolt.tscn (ranged enemy and its bolt's look)
│   ├── entities/fireball/              # fireball.tscn (the fireball's look; fireball.gd is from the real-time version and unused)
│   ├── entities/obstacle/              # obstacle_box.tscn (orange 2 m box, static collider; five are placed in the arena)
│   ├── ui/debug_overlay.gd             # FPS + build version label (top-right)
│   ├── ui/class_select.tscn, .gd       # Class select screen (main scene)
│   ├── ui/party_panel.gd               # Party cards (left)
│   ├── ui/combat_hud.gd                # Turn order, action bar (abilities with AP cost, AP pips, End turn), dice display, messages, combat log, hover tooltip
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
2. Press **F5** (Play) to run the main scene (`ui/class_select.tscn`, then `world/main.tscn`).

Controls: **right click** walks to the clicked spot (`move_to`); **W A S D** or the **arrow keys** also move the player relative to the camera (`move_*`). **1 / 2** or the action bar choose an ability, **left click** on an enemy attacks with it (`click`; the ability stays chosen while you have the AP for another attack), **Esc** cancels. **Q / E** turn the camera by 45° and the **mouse wheel** zooms. **Space** or **Enter** ends your turn (`end_turn`). All actions are under *Project Settings → Input Map* and use physical key positions.

The enemies are placed by hand in `world/main.tscn` under `Enemies` (and the boxes under `Obstacles`); move, add or remove instances of `enemy.tscn` and `ranged_enemy.tscn` there. You can tune the rest in the Inspector:

| Node | Export | Default |
|---|---|---|
| `Party` member (class data in `combat/hero_classes.gd`, armor/weapons in `combat/gear.gd`) | `speed`, `acceleration`, `deceleration`, `turn_speed`, `regen_out_of_combat` | 5.5 m/s, 40 m/s², 60 m/s², 14, 3 HP/s |
| `Enemy` (brute, `entities/enemy/enemy.tscn`) | `max_health`, `armor_class`, `damage_reduction`, `magic_resist`, `initiative_bonus`, `attack_bonus`, `damage` | 30, 12, 2, 10, +0, +4, 1d6+2 |
| `Enemy` | `attack_ap_cost`, `armor_penetration`, `attack_is_spell`, `meters_per_ap` | 2 AP (medium), 2, no, 2.5 m |
| `Enemy` | `attack_range`, `speed`, `sight_range`, `xp_reward` | 1.9 m, 3.5 m/s, 9 m, 20 XP |
| `RangedEnemy` (cultist, `entities/enemy_ranged/ranged_enemy.tscn`) | `max_health`, `armor_class`, `damage_reduction`, `magic_resist`, `initiative_bonus`, `attack_bonus`, `damage` | 22, 11, 0, 13, +2, +4, 1d6+1 |
| `RangedEnemy` | `attack_ap_cost`, `attack_is_spell`, `meters_per_ap` | 2 AP (spell), yes, 3.0 m |
| `RangedEnemy` | `attack_range`, `preferred_distance`, `sight_range`, `xp_reward` | 14 m, 9 m, 10 m, 30 XP |
| `Combat` (`main.tscn`) | `join_radius`, `party_join_radius` | 12 m, 6 m |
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
