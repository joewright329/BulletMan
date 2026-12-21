# BulletMan

BulletMan is an online first-person arena shooter for up to 4 friends, built in Godot 4.
The look is clean retro (PS1/N64-inspired, without the wobble). The mechanics are modern: recharging shields, two-weapon carry, grenades, melee, and power weapons on timed respawns.

Plan: https://claude.ai/artifact/TX4Xw9edFf8ebK8dMpKbJ9

## Status: prototype (weeks 1 to 3)

What works now:

- Movement, mouse look, jump, sprint with stamina
- Shield (70) over health (45). Shields recharge 4 s after the last hit, then health refills.
- Assault rifle and pistol at spawn. Press Q to swap. Everything else is a map pickup (press E).
- 20 weapons (stats in `scripts/weapons.gd`). Everyday: Shotgun, Burst Rifle, Buzzsaw SMG, Hornet Machine Pistol, Six-Shooter, Longhorn Marksman, Twin Barrel, Pin Cushion Crossbow (bolts stick, then pop), Fish Hook Harpoon (drags people to you), Machete. Power: Sniper, Rocket Launcher, Sheriff's Delight (one bullet, kills anyone), Lawnmower Minigun, Bouncer Grenade Launcher (fire again to pop), Zapper Railgun (hold to charge, goes through people), Hot Plate Flamethrower (sets people on fire), Golden Frying Pan (one-hit melee, blocks shots from behind).
- Each map has its own weapons (`Loadout.MAP_WEAPONS`: its power weapons, and everyday guns that don't suit it). Weapon spots hold a pool: each time a spot comes back it picks a different weapon from its pool. Power spots come back every 2 minutes, with a countdown under the shield bar that names what's coming. A used-up power weapon is thrown away.
- Throwables: Frag, Sticky, Prox Mine and Remote Mine. G throws, X picks the next kind you carry. With remote mines out, G sets them off. Grenade pickups are walk-through.
- Power-ups (walk through to take): Overshield (east tower), Camo, Speed Boost, Damage Boost. Camo, speed and damage last 20 s.
- Equipment (Halo 3 style, `scripts/equipment.gd`): each map has two or three items that suit it, each always on its own spot (`scripts/equipment_spots.gd`, picked with `tools/equipment_spots.py`), back 40 s after it is taken. Walk over it to take it (one at a time, lost when you die), press H (or 4; d-pad left on a controller) to use it. Bubble Shield (a dome nothing shoots or blasts through, 12 s), Regenerator (fast shield and health refill inside, 10 s), Power Drainer (tossed ahead; drains everyone's shields nearby after 1 s, 8 s), Deployable Cover (an energy wall that stops shots and people until shot down, 20 s), Flare (whites out enemies looking at it), Radar Jammer (fake enemy blips on nearby motion trackers, 15 s). Lobby setting EQUIPMENT on/off; `--no-equipment`. Testing: `EQUIP_TEST=1` gives every bot a random piece at each spawn; bot runs print `EQUIPLOG` lines; `tools/equipment_shot.tscn` saves stills.
- Crouch (hold C or Ctrl). Crouch while sprinting to slide; jump out of a slide to keep its speed.
- Hit markers (red X on a kill), red arrows showing where damage came from
- Medals top-right (Double Kill, Headshot, Smackdown, Revenge, Hot Potato and more), Tab scoreboard, post-match stats screen with awards
- Headshots: the pistol does 3x once shields are down; the sniper always does 3x
- Melee (V or F), grenades (G, 2 per life)
- Online host and join for up to 4 players. The host decides hits and damage.
- Free for All (first to 10 kills), Team Deathmatch (first team to 25) and Capture the Flag (3 captures), each with a 10-minute time limit by default; kill feed and scores, 3 s respawn at the safest spawn point
- Grey-box Desert map: central ruin, two sniper towers, two ruined rooms, dunes, cover
- Playtest bots for solo and online test matches (see below)

Everything is grey-box: the meshes are placeholders, there's no sound yet, and the map is built in code (`scripts/desert_greybox.gd`).

## Run it on a Mac

1. Download Godot from https://godotengine.org/download/macos (the standard version, not .NET). Open the download and drag **Godot** into **Applications**.
2. Unzip `BulletMan.zip`. You get a folder called `BulletMan`.
3. Open Godot. In the Project Manager, click **Import**, go into the `BulletMan` folder, pick `project.godot`, then click **Import & Edit**.
4. Press **Cmd+B** (or the play button at the top right) to play. Click **Play on this computer** to run around on your own.

When you host for the first time, macOS asks whether Godot may accept incoming network connections. Click **Allow**, or your friends won't be able to join.

A mouse is best. On a trackpad, a two-finger click is right-click (zoom). Press Esc to get your cursor back.

## Run it on Windows or Linux

1. Install [Godot 4.8](https://godotengine.org/download) (the standard build, not .NET).
2. Open Godot, click **Import**, and pick this folder's `project.godot`.
3. Press **F5** to play.

To test multiplayer on one PC, open **Debug > Customize Run Instances**, enable multiple instances, and set it to 2. Press F5. In one window click **Play on this computer**. In the other, leave the address blank and click **Join a match**.

## Playing with friends

Everyone installs [Tailscale](https://tailscale.com) (free; on a Mac it's in the App Store) and joins the same tailnet.
The host clicks **Play on this computer**. The others type the host's Tailscale IP (100.x.y.z, shown in the Tailscale app) and click **Join**.
No router setup is needed. The game uses UDP port 24680.

## The cloud server

BulletMan can run as a dedicated server on a small Linux cloud server, so friends
just download the game, click **Join a match** and pick the server. No Tailscale.

- Download page: `docs/` (GitHub Pages, https://joewright329.github.io/bulletman/). Its
  buttons fetch the newest GitHub release. `docs/servers.json` lists the server address;
  every copy of the game reads it at start, so the address can change without a new download.
- Releases: `tools/build_release.sh` also makes `BulletMan-Server-Linux.zip` (no graphics,
  about 50 MB). GitHub Actions publishes it: **Actions > Publish a release > Run workflow** builds
  from main and makes release `build-<commit>` (`.github/workflows/release.yml`;
  `tools/publish_release.sh` does the same from a computer with gh write access).
  Older copies then show **New version out** on the title screen.
- Install on Ubuntu (as root): `curl -fsSL https://raw.githubusercontent.com/joewright329/bulletman/main/tools/server/install.sh | bash`
  (or paste it as the server's "user data" when creating it). It runs 2 separate games of up
  to 8 players (`BM_GAMES=2`, `BM_MAX_PLAYERS=8`), `bulletman@1` and `@2` on UDP 24680 and 24681; one
  address in `servers.json` is enough, because the Join list asks the first three ports. Each game's settings live in
  `/opt/bulletman/games/N/server.cfg` (name, port, password, `max_players` 2-8, playlist, bots);
  after a change: `systemctl restart bulletman@N`. systemd restarts a game if it stops;
  `bulletman-update` installs a new release and moves each game onto it once that game is empty.
  Measured: one busy game uses about 180 MB and a quarter to a third of one CPU core (6-8 players).
- How it plays: the first person in the lobby is the party leader and can change settings and
  start; when everyone is ready it starts in 5 s; after each match everyone votes on the next.
  The leader also picks how many players bots fill up to (Off, 2 to 7, or every slot; server.cfg
  `bots_fill_to`, 0 = every slot). When the last person leaves, it resets. Ports: UDP 24680-24681 (games), 24690-24691 (match list).
  `BM_PLAYLOG=1` makes a server print KILLLOG/SPAWNLOG lines for bot test analysis.
- Test locally: `godot --headless --path . -- --server --config=server.cfg --port=25700`, then
  `godot --headless --path . -- --join=127.0.0.1:25700 --server-test` (prints SERVER TEST PASS/FAIL),
  or `--password=x` to join a server with a password. `BM_SERVERS=127.0.0.1:25700` makes the
  Join list ask that address.

## Controls

These are the standard keys. Each player can change them on the **Controls** screen (title menu, or Esc then Controls in a match), along with mouse speed and invert look. They're saved on that computer (`scripts/keybinds.gd`, `user://controls.cfg`).

There are no ammo packs. Each gun has its own magazine and spare rounds (`weapons.gd`). For more, pick up guns: weapon spots, or the gun a player drops when they die, with whatever ammo was left in it. Walk over a dropped gun you already carry to take its rounds.

| Action | Key |
| --- | --- |
| Move / jump | WASD or arrow keys / Space |
| Sprint (runs out, refills after a rest) | Hold Shift while moving forward |
| Fire / zoom | Left mouse / hold right mouse |
| Swap weapon | Q |
| Reload | R |
| Inspect your gun | T |
| Melee | V or F |
| Grenade / set off remote mines | G |
| Next grenade kind | X |
| Crouch / slide (while sprinting) | C or Ctrl |
| Pick up weapon (tap: swap, hold on a pistol, SMG, Hornet or revolver: dual-wield) | E |
| Fire the left gun while dual-wielding | Right mouse |
| Ping (mark a spot for your team) | Z or middle mouse |
| Climb a ledge (mantle) | Hold jump and forward against it |
| Scoreboard | Hold Tab |
| Pause | Esc |
| Music on / off | F8 |
| Frame counter on / off | F3 |

### Controllers

Xbox, PlayStation and most other controllers work, wired or Bluetooth, on Mac and Windows (`scripts/pad.gd`). Plug in and play: controller and keyboard players can share a match. The game notices which you used last and shows that device's buttons in on-screen hints (Xbox or PlayStation names).

| Action | Controller (Xbox / PlayStation) |
| --- | --- |
| Move / look | Left stick / right stick |
| Fire / grenade | RT / LT (R2 / L2) |
| Melee / swap weapon | RB / LB (R1 / L1) |
| Jump | A (Cross) |
| Sprint (one press, runs while the stick is forward) | B (Circle) |
| Reload / pick up (hold: dual-wield) | X / Y (Square / Triangle) |
| Crouch / slide | Click the left stick |
| Zoom | Click the right stick |
| Fire the left gun while dual-wielding | LT (L2) |
| Ping / next grenade / inspect / mic on-off | D-pad up / down / left / right |
| Scoreboard / pause | View / Menu (Create / Options) |

Every button but the sticks and Start can be changed in the CONTROLLER column of the Controls screen, which also has controller look speed, invert look, aim assist and rumble. **Aim assist** (controller only, on by default): looking slows over an enemy, and while you push a stick near one the aim drifts slightly toward them; it never pulls against the way you are turning, and ignores teammates, camouflaged players and anyone behind cover. Menus: D-pad or left stick moves, A picks, B goes back; in a match, Start pauses and Start or B resumes. Names and join addresses still need the keyboard.

Test: `xvfb-run -a godot --path . --rendering-driver opengl3 -- --pad-test --host --fill-to=2 --bot-fill --map=desert` fakes controller input and prints PASS/FAIL for remapping, menus, stick look, aim assist and pausing (`tools/pad_test.gd`; `PAD_SHOT=<folder>` also saves pictures of the Controls screen and lobby).

## Graphics

The **Graphics** screen (title menu, or Esc then Graphics in a match) has Low, Medium and High, a render resolution slider (50 to 100%) and the frame counter. Changes show straight away, even mid-match, and are saved on that computer (`scripts/gfx.gd`, `user://graphics.cfg`). First run picks Medium on Apple Silicon Macs and PCs, Low on Intel Macs.

- **Low**: no reflections, bounce light, contact shadows, volumetric fog (plain distance fog instead) or bloom; only the sun casts shadows; no MSAA (FXAA); renders at 60% and upscales with FSR; half the effects particles and shells.
- **Medium**: contact shadows (cheap), coarser volumetric fog, reflection probe, bloom, the 4 most spread-out shadow lamps; MSAA 2x; 80% with FSR; three quarters of the effects.
- **High**: the full look: screen-space reflections, bounce light, every shadow lamp, temporal AA + MSAA 2x (FSR 2 below 100%), full resolution, all effects.

Medium and High add a film-style finish (`scripts/art/film_fx.gd`, `shaders/film_finish.gdshader`): sharpening, a soft vignette, subtle moving film grain (on by default) and camera motion blur (off by default; it skips anything within 1.2 m, so the gun stays sharp). Both toggles are on the Graphics screen; Low has none of it.

Each map's lighting is built at High (`scripts/art/light_pass.gd`), then `Gfx.apply_map` turns it down. Command line: `--gfx=low|medium|high`, `--fps` (counter on), `--motion-blur`; the old `--low-light` means Low. Check the levels live: `godot --path . -- --host --bot --map=wet_market --gfx-bench=/tmp/shots` prints frames per second for each (`tools/gfx_bench.gd`). Speed check: `--perf-probe` prints draw calls, triangles and frame times for a match plus a census of the map (biggest parts, shadow casters, scripts that run every frame); `--perf-probe=deep` adds what each part and each screen effect costs from one fixed view (`tools/perf_probe.gd`; cloud numbers are software rendering, so compare maps and changes, never quote them as Mac fps).

3D textures use GPU compression (`tools/vram_textures.py`, run by `tools/build_release.sh`): a much smaller download and far less graphics memory.

## Custom games

The host's settings live in `Net.settings` (set them with `Net.apply_settings({...})`; they sync to everyone). For testing, add these after `--` with `--host`:

| Flag | What it does |
| --- | --- |
| `--kills=10` / `--time=5` | Kill limit (0 = none) / time limit in minutes (most kills wins) |
| `--respawn=2` | Seconds before you respawn |
| `--mods=one_hit,melee_only,paintball,big_head` | Silly modifiers |
| `--map-pack=snipers` | What the weapon spots hold (`scripts/packs.gd`: classic, snipers, close, explosives, wild_west, power, melee) |
| `--start-pack=marksman` / `--player-packs` / `--pack=brawler` | What everyone spawns with / let each player pick / your own pick |
| `--no-powerups` / `--no-grenades` | Turn power-ups or grenade pickups off |

## Code map

| File | What it does |
| --- | --- |
| `scripts/main.gd` | Menu, starting and leaving a match, spawning players |
| `scripts/net.gd` | Autoload `Net`: connections, names, scores, input bindings |
| `scripts/player.gd` | Player movement, weapons, damage, shields, death and respawn |
| `scripts/weapons.gd` | Weapon stats (edit to tune) |
| `scripts/packs.gd` | Weapon packs and match modifiers for custom games |
| `scripts/bot_nav.gd` | Bot pathfinding (a navmesh baked when a bot plays) |
| `scripts/match_stats.gd` | Match stats and medals (under `Net.stats`) |
| `scripts/powerup.gd` / `scripts/projectile.gd` / `scripts/explosion.gd` | Power-ups and grenade pickups, rockets and crossbow bolts, shared blast damage |
| `scripts/hud_*.gd` | Hit markers and damage arrows, medals, power timers, scoreboard |
| `scripts/hud.gd` | HUD and pause menu |
| `scripts/grenade.gd` / `scripts/pickup.gd` | Grenades, mines, launcher rounds; weapon pickups (pools, power timers) |
| `scripts/desert_greybox.gd` | The grey-box Desert map |
| `scripts/art/gun_moves.gd` | First-person gun moves: draw, reload (per gun type), inspect, recoil springs and weight |
| `scripts/audio.gd` | Autoload `Audio`: menu and per-map music, sound effects (hooked to `Net` signals) |

## Voice chat

Open mic, no push-to-talk: while your mic is on, you're heard whenever you speak. Press **M** (change it on the Controls screen) or use the **Voice chat** screen (pause menu, or VOICE in the lobby) to turn it on or off. In team modes you hear your own team; in free for all and in the lobby, everyone hears everyone. Click a speaker in the lobby, or a player on the Voice chat screen, to mute them (remembered by name). A speaker lights up by whoever is talking: in the lobby list, on the scoreboard and bottom left of the HUD.

A noise gate sends nothing while you're quiet (Background noise filter: low, medium, high); there's also mic boost and other players' volume. Settings save in `user://voice.cfg`. The mic only opens when you're online with someone else, so the Mac asks for microphone permission the first time that happens.

How it works (`scripts/voice.gd`, autoload `Voice`): the mic plays into a muted `VoiceMic` bus with a capture effect, becomes 16 kHz mono, passes the gate, is packed with `scripts/voice_codec.gd` (IMA ADPCM, about 64 kbit/s per talker) and goes to the host on its own unreliable channel. The host forwards it to whoever should hear it. Free, no outside service. Test without a mic: `VOICE_TEST_TONE=1` replaces the mic with a beeping tone, `VOICE_TEST=1` turns voice on for bots and headless runs, and `VOICE_RECORD=/tmp/heard.wav` saves what that copy heard. `tools/voice_shot.gd` draws the Voice chat screen.

## Music and sound

Every map has its own looping track in `assets/audio/music/` (named by map id, plus `menu.ogg`). They all share one jungle / drum & bass core at 172 BPM; each map changes the key, melody and instruments to fit its setting. Sound effects are in `assets/audio/sfx/` (`fire_<weapon id>.wav` per weapon, footsteps, explosions, medals and so on).

All of it is generated from scratch by the Python scripts in `tools/music/`, so it is original and free to use. To change a track, edit `tools/music/tracks/themes.py` (or `desert.py`) and render it:

```
pip install numpy scipy
python3 tools/music/tracks/themes.py /tmp/out casino   # writes /tmp/out/casino.wav
ffmpeg -i /tmp/out/casino.wav -c:a libvorbis -q:a 3 assets/audio/music/casino.ogg
python3 tools/music/sfx.py assets/audio/sfx            # all sound effects
```

A female announcer calls out medals, the start countdown, time warnings, flag events and the result (`assets/audio/announcer/`, lines and voice in `tools/music/announcer.py`; the voice is Kokoro `af_bella`, free to use in games). Each map also has a quiet ambient loop (`assets/audio/ambience/`, made by `tools/music/ambience.py`) and its own footstep surface (sand, snow, metal, wood, stone, carpet).

Add `--no-music` or `--no-sound` after `--` on the command line to turn them off. Bots in `--headless` runs play no sound.

## Playtest bots

Bots play through the same controls a person uses. They walk every route on the map, pick up weapons, and fight. Each bot prints a report at the end: kills, accuracy, the places it reached, and where it got stuck.

```
# Solo: one bot explores the map on its own for 2 minutes
godot --headless --path . -- --name=Solo --host --bot --bot-time=120

# Together: a host bot plus guest bots (run each line in its own terminal)
godot --headless --path . -- --name=Ana --host --bot --bot-time=180
godot --headless --path . -- --name=Ben --join=127.0.0.1 --bot --bot-time=170
```

Add `--loadout=random` (or a weapon id such as `--loadout=railgun`) to make bots spawn with that weapon and every kind of grenade.
Each map lists its own bot routes in `BOT_ROUTES`.

Balance runs: one host fills the match with bots and logs every kill. `--fill-to=4` sets how many players, `--port=24701` lets several runs go side by side. Each kill prints a `KILLLOG time killer victim weapon head|body` line, and with `--loadout=random` each spawn prints `LOADOUT time player weapon`.

```
godot --headless --path . -- --host --bot --bot-fill --fill-to=4 --map=office --bot-time=240 --lobby-wait=1 --kills=0
```

Weapon test range (checks every weapon and grenade does damage, the harpoon pulls, the flamethrower burns and the pan blocks shots from behind):

```
godot --headless --path . -- --weapon-test
```

Film the first-person gun (draw, fire, reload, inspect, walk, strafe, jump, turn) for each gun with Movie Maker; it prints the frame each part starts on:

```
xvfb-run godot --path . --rendering-driver opengl3 --resolution 1280x720 --fixed-fps 30 --write-movie /tmp/fp.avi -- --map=desert --fp-anim --guns=rifle,pistol,shotgun
```

Add `BOT_DEBUG=1` in front of a command to print every spot where a bot gets stuck.

Lag tests: `tools/lag_relay.py` sits between joiners and the host and adds ping, jitter, packet loss or a full outage (there is no `tc`/netem in the cloud container). `tools/lag_test.sh` runs a whole bot match through it:

```
PORT=25000 tools/lag_test.sh t200 200 5 30 casino team_deathmatch 100      # 200 ms, 5% loss, +/-30 ms
RELAY_ARGS="--outage 45:57" PORT=25200 tools/lag_test.sh drop 80 1 5 desert team_deathmatch 120   # a 12 s Wi-Fi drop
```

## Lag and drop-outs

- Joiners decide their own hits (the host checks them). The host remembers where everyone was over the last moment and checks a joiner's hit against where the target was when the joiner saw it (their round trip twice, plus the smoothing delay, up to 1 s). A shot, swing or throw that a joiner made just before dying on the host still counts (a trade).
- Your own grenades, rockets, bolts and launcher rounds leave your hand at once, and a hit marker shows the moment your shot lands on your screen. The hit sound follows when the host confirms it.
- The host sends a small heartbeat. If a joiner hears nothing for 1.5 s, a "connection problem" banner shows. A connection that stays silent is dropped after at most 8 s (ENet's default was 30 s).
- A joiner who drops tries to reconnect for 40 s on their own (Esc gives up). The host keeps their kills, deaths, team, points, Gun Game step and stats under their name for the rest of the match, so rejoining by hand later also gets them back.
- A host who leaves, ends the lobby or closes the window tells everyone first, so they go back to the title with a message. If the host's game crashes, joiners see the banner, try to reconnect, then go back to the title.
