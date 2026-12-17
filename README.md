# BulletMan

BulletMan is an online first-person arena shooter for up to 4 friends, built in Godot 4.
The look is clean retro (PS1/N64-inspired, without the wobble). The mechanics are modern: recharging shields, two-weapon carry, grenades, melee, and power weapons on timed respawns.

Plan: https://claude.ai/artifact/TX4Xw9edFf8ebK8dMpKbJ9

## Status: prototype (weeks 1 to 3)

What works now:

- Movement, mouse look, jump, sprint with stamina
- Shield (70) over health (45). Shields recharge 4 s after the last hit, then health refills.
- Assault rifle and pistol at spawn. Press Q to swap. Shotgun and the power weapons are map pickups (press E).
- Power weapons: Rocket Launcher (centre platform) and Sniper Rifle (west tower). Each comes back 2 minutes after it is taken, with a countdown under the shield bar, and the kill feed says when it is up.
- Power-ups (walk through to take): Overshield (east tower), Camo, Speed Boost, Damage Boost. Camo, speed and damage last 20 s.
- Crouch (hold C or Ctrl). Crouch while sprinting to slide; jump out of a slide to keep its speed.
- Hit markers (red X on a kill), red arrows showing where damage came from
- Medals top-right (Double Kill, Headshot, Smackdown, Revenge, Hot Potato and more), Tab scoreboard, post-match stats screen with awards
- Headshots: the pistol does 3x once shields are down; the sniper always does 3x
- Melee (V or F), grenades (G, 2 per life)
- Online host and join for up to 4 players. The host decides hits and damage.
- Deathmatch, first to 15 kills, kill feed and scores, 3 s respawn at the safest spawn point
- Grey-box Desert map: central ruin, two sniper towers, two ruined rooms, dunes, cover
- Playtest bots for solo and online test matches (see below)

Everything is grey-box: the meshes are placeholders, there's no sound yet, and the map is built in code (`scripts/desert_greybox.gd`).

## Run it on a Mac

1. Download Godot from https://godotengine.org/download/macos (the standard version, not .NET). Open the download and drag **Godot** into **Applications**.
2. Unzip `BulletMan.zip`. You get a folder called `BulletMan`.
3. Open Godot. In the Project Manager, click **Import**, go into the `BulletMan` folder, pick `project.godot`, then click **Import & Edit**.
4. Press **Cmd+B** (or the play button at the top right) to play. Click **Host a match** to run around on your own.

When you host for the first time, macOS asks whether Godot may accept incoming network connections. Click **Allow**, or your friends won't be able to join.

A mouse is best. On a trackpad, a two-finger click is right-click (zoom). Press Esc to get your cursor back.

## Run it on Windows or Linux

1. Install [Godot 4.8](https://godotengine.org/download) (the standard build, not .NET).
2. Open Godot, click **Import**, and pick this folder's `project.godot`.
3. Press **F5** to play.

To test multiplayer on one PC, open **Debug > Customize Run Instances**, enable multiple instances, and set it to 2. Press F5. In one window click **Host a match**. In the other, leave the address blank and click **Join a match**.

## Playing with friends

Everyone installs [Tailscale](https://tailscale.com) (free; on a Mac it's in the App Store) and joins the same tailnet.
The host clicks **Host a match**. The others type the host's Tailscale IP (100.x.y.z, shown in the Tailscale app) and click **Join**.
No router setup is needed. The game uses UDP port 24680.

## Controls

| Action | Key |
| --- | --- |
| Move / jump | WASD or arrow keys / Space |
| Sprint (runs out, refills after a rest) | Hold Shift while moving forward |
| Fire / zoom | Left mouse / hold right mouse |
| Swap weapon | Q |
| Reload | R |
| Melee | V or F |
| Grenade | G |
| Crouch / slide (while sprinting) | C or Ctrl |
| Pick up weapon | E |
| Scoreboard | Hold Tab |
| Pause | Esc |

## Code map

| File | What it does |
| --- | --- |
| `scripts/main.gd` | Menu, starting and leaving a match, spawning players |
| `scripts/net.gd` | Autoload `Net`: connections, names, scores, input bindings |
| `scripts/player.gd` | Player movement, weapons, damage, shields, death and respawn |
| `scripts/weapons.gd` | Weapon stats (edit to tune) |
| `scripts/match_stats.gd` | Match stats and medals (under `Net.stats`) |
| `scripts/powerup.gd` / `scripts/rocket.gd` / `scripts/explosion.gd` | Power-ups, rockets, shared blast damage |
| `scripts/hud_*.gd` | Hit markers and damage arrows, medals, power timers, scoreboard |
| `scripts/hud.gd` | HUD and pause menu |
| `scripts/grenade.gd` / `scripts/pickup.gd` | Grenades and weapon pickups (power weapon timers) |
| `scripts/desert_greybox.gd` | The grey-box Desert map |

## Playtest bots

Bots play through the same controls a person uses. They walk every route on the map, pick up weapons, and fight. Each bot prints a report at the end: kills, accuracy, the places it reached, and where it got stuck.

```
# Solo: one bot explores the map on its own for 2 minutes
godot --headless --path . -- --name=Solo --host --bot --bot-time=120

# Together: a host bot plus guest bots (run each line in its own terminal)
godot --headless --path . -- --name=Ana --host --bot --bot-time=180
godot --headless --path . -- --name=Ben --join=127.0.0.1 --bot --bot-time=170
```

Add `BOT_DEBUG=1` in front of a command to print every spot where a bot gets stuck.
