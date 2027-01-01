# Surfside

A chill surf-racing game with Counter-Strike KZ style movement: source-engine air strafing, coyote
time, air turning, and surf channels. One course, Surfer's Paradise, shared lobby with friends, and an update launcher.

Version: see `version.txt`.

## Running it

You need Godot 4.4 or newer (tested on 4.4.1; Godot 4.8 should open it, but that is not tested yet).

1. Open Godot, click **Import**, choose the `project.godot` file in this folder.
2. Press **F5** to run the game.

The first start builds Godot's import cache, so it can take a few seconds.

## Playing with friends

One player hosts, and the others join with an invite code.

- **Host:** open the lobby (it opens at start, or press **L**), enter your name and press **Host a game**.
  Your invite code appears. Press **Copy** and send it to your friends.
- **Join:** paste the invite code into the box in the lobby and press **Join**.
- **Over the internet:** install [Tailscale](https://tailscale.com) (free) on both computers and sign in
  to the same account. The invite code then uses your Tailscale address, which works from anywhere.
  On the same Wi-Fi or network, no setup is needed.
- Everyone sees each other's surfer with a name tag. Finish times are announced to the others.
- **Scoreboard:** hold **Tab** to see every player's best time.
- **Lead sound:** when someone sets a new fastest time that takes the lead from the previous record holder
  (or is the first time anyone sets one), everyone hears a short victory sound and a message. A leader
  improving their own time does not trigger it.
- **Solo** leaves the server and plays alone. Solo play hears the sound on your first run.

Each player's timer and personal best times are saved on their own machine. The scoreboard shows the
best times that the server has received during the session.

## Controls

| Key | Action |
| --- | --- |
| W A S D / arrows | Move |
| Mouse | Look |
| Space | Jump. With auto-hop off, tap Space on each landing like KZ. Jumps still work for a moment after you roll off an edge (coyote time) |
| B | Auto bunny-hop on or off. On means holding Space keeps you hopping |
| R | Restart the run from the start platform |
| E | Go to your last checkpoint |
| Tab (hold) | Scoreboard: every player's best times |
| L | Lobby (host, join, solo) |
| - / = | Mouse sensitivity down / up |
| Esc | Show the controls panel and free the mouse (press again to capture it) |
| Q | Switch between first person (crosshair only) and third person (your surfer seen from behind) |
| G | Global light (SDFGI) on or off. It is on by default |
| M | Music on / off |
| [ / ] | Music volume down / up |

In the air, hold **A** or **D** and turn the mouse the same way (A with a left turn, D with a right turn) to
gain a little speed. The gain is slight, so it helps you build speed over a run rather than in one jump.

## Course

**Surfer's Paradise** is the only course. It is a closed tunnel of ten V-shaped surf channels, with walls,
a roof, and a beach room inside: palms, towels, umbrellas, beach balls, and a volleyball net. The
channels are the surf faces. Glide down their sides and keep your speed; the run has only a few landings.

### Surfing the channels

- Land on a channel's inner face and let gravity carry you down it. Holding W adds speed; you don't need it.
- Holding A or D in the air steers you with the mouse, as above.
- Falling off the course, or into a channel with nothing under you for 2 seconds, sends you back to your last
  checkpoint.

### Falls

- Falling for 2 seconds in a row with nothing under or beside you sends you back to your last checkpoint.
- Falling below the course also sends you back to your last checkpoint.
- Checkpoints are placed at the start of each channel.

## Updates (launcher)

`SurfsideLauncher.exe` is a standalone installer and updater. It does not need Godot. It checks an
update address for a newer version, downloads the game zip, checks its SHA-256 checksum, unpacks
`Surfside.exe` into its own folder, and starts the game. Friends only need the launcher.

To publish an update:

1. Bump `version.txt` (for example `0.6.1`), and the version in `export_presets.cfg`.
2. Run `GODOT=<path to Godot 4.4 or newer> python3 tools/make_update.py <folder-URL>`, where the
   URL is where the files will be hosted. This exports `build/Surfside.exe`, creates
   `dist/Surfside-<version>.zip` and `dist/latest.json`.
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
