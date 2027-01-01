# Surf Game

A chill surf-racing game with Counter-Strike KZ style movement: source-engine air strafing,
bunny-hopping, and surf ramps. Two courses, shared lobby with friends, and an update launcher.

Version: see `version.txt`.

## Running it

You need Godot 4.4 or newer (tested on 4.4.1; Godot 4.8 should open it, but that is not tested yet).

1. Open Godot, click **Import**, choose the `project.godot` file in this folder.
2. Press **F5** to run the game.

The first start builds Godot's import cache, so it can take a few seconds.

## Playing with friends

One player hosts, and the others join by IP address. The host's game is the server.

- **Host:** open the lobby (it opens at start, or press **L**), enter your name, keep port 7777, press **Host**.
  The lobby shows your address on your local network.
- **Join:** enter the host's IP address and port, press **Join**.
- Over the internet, either forward UDP port 7777 on the host's router, or put everyone on a VPN
  such as Tailscale and use the Tailscale addresses.
- Everyone sees each other's surfer with a name tag. Anyone can change the course (C, or keys 1 and 2)
  and the host's choice is applied for everyone. Finish times are announced to the others.
- **Scoreboard:** hold **Tab** to see every player's best time on each course. The current course is
  highlighted, and the rows are sorted by it.
- **Lead sound:** when someone sets a new fastest time on a course that takes the lead from the previous
  record holder (or is the first time anyone sets one), everyone hears a short victory sound and a
  message. A leader improving their own time does not trigger it.
- **Solo** leaves the server and plays alone. Solo play hears the sound on your first run of each course.

Each player's timer and personal best times are saved on their own machine. The scoreboard shows the
best times that the server has received during the session.

## Controls

| Key | Action |
| --- | --- |
| W A S D / arrows | Move |
| Mouse | Look |
| Space | Jump. With auto-hop off, tap Space on each landing like KZ |
| B | Auto bunny-hop on or off. On means holding Space keeps you hopping |
| R | Restart the run |
| E | Go to your last checkpoint |
| Tab (hold) | Scoreboard: every player's best times |
| C | Course menu (click a course) |
| 1 / 2 | Switch to Sunny Shore / Jungle Run |
| L | Lobby (host, join, solo) |
| - / = | Mouse sensitivity down / up |
| Esc | Release or capture the mouse |
| M | Music on / off |
| [ / ] | Music volume down / up |

## Courses

- **Sunny Shore:** 10 surf ramps with pillars to steer around, sandstone walls with lattice faces,
  and roofed tunnels over each run-out. Warm golden-hour beach look.
- **Jungle Run:** 12 ramps over a river, with bowl turns, stone columns, trees and bushes along the banks,
  and roofed jungle tunnels over the run-outs.

Each run-out is a roofed tunnel with open ends. The roof sits high above the floor, so no jump touches it.

### Sideways surf (Sunny Shore)

The lattice faces on the walls are sideways surf. Ride one like this:

- Touch the lattice wall in the air and hold **A** or **D** (towards the wall) to stay on it. You slide
  down it slower and keep your speed.
- Use the speed you gain on each wall to jump to the next obstacle.
- Let go of A or D and you glide off the wall. The run then restarts from the spawn.

### Falls

Falling off a sideways surface restarts the run from the spawn. Other falls send you back to your last
checkpoint. Checkpoints are placed at the start of each landing.

## Updates (launcher)

`SurfLauncher.exe` is a standalone installer and updater. It does not need Godot. It checks an
update address for a newer version, downloads the game zip, checks its SHA-256 checksum, unpacks
`SurfGame.exe` into its own folder, and starts the game. Friends only need the launcher.

To publish an update:

1. Bump `version.txt` (for example `0.6.1`), and the version in `export_presets.cfg`.
2. Run `GODOT=<path to Godot 4.4 or newer> python3 tools/make_update.py <folder-URL>`, where the
   URL is where the files will be hosted. This exports `build/SurfGame.exe`, creates
   `dist/SurfGame-<version>.zip` and `dist/latest.json`.
3. Upload both files to the hosting location (for example a GitHub release).
4. Friends open the launcher and press **Download**, then **Play**.

Windows may show a SmartScreen warning for the unsigned launcher and game. Choose **More info**,
then **Run anyway**. If Windows blocks the files after unzipping, right-click the zip, choose
**Properties**, tick **Unblock**, then extract again.

## Project layout

- `scripts/main.gd` scene root: course loading, environment, music, input, lobby and multiplayer hookup
- `scripts/surf_player.gd` the Source-style player movement
- `scripts/net.gd` multiplayer: joining, relaying positions, course changes, finish messages
- `scripts/remote_player.gd` other players' surfers, smoothed between updates
- `scripts/lobby.gd` host / join / solo screen
- `scripts/hud.gd` timer, speed, messages, menu, players online, version
- `scripts/map_kit.gd` shared course builder, `map_sunny_shore.gd` and `map_jungle.gd` are the two courses
- `shaders/` water and sand
- `audio/` synthwave music and surf sound (both original)
- `scripts/materials.gd` procedural sandstone, wood and lattice textures (no image files)
- `tests/` checks: `movement_test.gd` (movement), `course_run.gd` (a bot that finishes both courses,
  and checks roof clearance), `sideways_test.gd` (sideways surf: ride, glide-off and restart),
  `net_test.gd` (two-process multiplayer check), `screenshot.gd` (still frames)
- `tools/make_update.py` builds the update zip and manifest

## Running the checks

```
godot --headless --path . --import
godot --headless --path . --script res://tests/movement_test.gd
godot --headless --path . --script res://tests/course_run.gd
godot --headless --path . --script res://tests/sideways_test.gd
godot --headless --path . --script res://tests/net_test.gd -- host     (in one terminal)
godot --headless --path . --script res://tests/net_test.gd -- client   (in another)
```
