# Surfside

A chill surf-racing game with Counter-Strike KZ style movement: source-engine air strafing, coyote
time, air turning, and surf ramps. One course, Surfer's Paradise, shared lobby with friends, and an update launcher.

Version: see `version.txt`.

## Running it

You need Godot 4.4 or newer (tested on 4.4.1; Godot 4.8 should open it, but that is not tested yet).

1. Open Godot, click **Import**, choose the `project.godot` file in this folder.
2. Press **F5** to run the game.

The first start builds Godot's import cache, so it can take a few seconds.

## Playing with friends

One player hosts, and the others join with an invite code.

- **Host:** open the lobby (it opens at start, or press **L**), enter your name and press **Host a game**.
  Your invite code is in the lobby from the start, on screen while you host, and in the Esc menu with a **Copy** button.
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
| D / A | Hold D on an orange ramp, A on a teal one. Let go and you slide off |
| Mouse | Look along the ramp, a little into the turn |
| W | Run off the start deck |
| Space | Jump |
| R | Restart from the start deck |
| Q | First person (crosshair only) or third person |
| Tab (hold) | Best times |
| L | Lobby (host, join, solo) |
| G | Graphics: High, Medium or Low. Medium is the default |
| F11 | Full screen |
| - / = | Mouse sensitivity |
| B | Auto bunny-hop |
| M, [ and ] | Music on or off, quieter, louder |
| Esc | Menu: resume, invite friends, back to the lobby, quit, and the controls |

In the air, hold A or D and turn the mouse the same way to gain a little speed.

## Course

**Surfer's Paradise** is nineteen single ramps down a canyon on an island, about 45 seconds for a clean run.
Touching the sand, or coming to a stop on a ramp, ends the run: you start over from the deck with a fresh clock.

### Changing the course

The ramps are the `RAMPS` table in `scripts/surf_course.gd`. Each one is placed where a rider leaving the ramp
before it would land, so changing one moves all that follow. The island is carved round the course, so bake it again afterwards (Python needs numpy, scipy
and Pillow):

```
mkdir -p /tmp/island
godot --headless --path . --script res://tools/dump_course.gd -- /tmp/island/course.json
python3 tools/bake_island.py /tmp/island
godot --headless --path . --script res://tools/bake_island.gd -- /tmp/island
```

Then ride it with the test bot: `godot --headless --fixed-fps 128 --path . --script res://tests/course_run.gd`.

## Updates (launcher)

`SurfsideLauncher.exe` is a standalone installer and updater. It does not need Godot. It checks an
update address for a newer version, downloads the game zip, checks its SHA-256 checksum, unpacks
`Surfside.exe` into its own folder, and starts the game. Friends only need the launcher.

To publish an update:

1. Bump `version.txt` and the version in `export_presets.cfg`, and add an entry at the top of
   `patch_notes.json`. The launcher shows those notes.
2. Run `GODOT=<path to Godot 4.4 or newer> python3 tools/make_update.py <folder-URL>`, where the
   URL is where the files will be hosted. This exports `build/Surfside.exe`, creates
   `dist/Surfside-<version>.zip` and `dist/latest.json`.
3. Upload both files to the hosting location.
4. Friends open the launcher and press the big button: it says Update, then Play.

Windows may show a SmartScreen warning for the unsigned launcher and game. Choose **More info**,
then **Run anyway**. If Windows blocks the files after unzipping, right-click the zip, choose
**Properties**, tick **Unblock**, then extract again.

## Project layout

- `scripts/main.gd` scene root: map loading, lighting, graphics levels, music, input, falls, multiplayer hookup
- `scripts/surf_player.gd` the Source-style movement
- `scripts/surf_course.gd` the ramps: layout and collision. `ramp_look.gd` paints them
- `scripts/island.gd` ground, sea, stream, waterfalls and plants, from `art/island/island.res`. `flora.gd` builds the plants
- `scripts/scenery.gd` decks, bunting, and beach life, from the parts in `beach_props.gd`, `beach_sea.gd` and `prop_kit.gd`
- `scripts/surfer_model.gd` the surfer
- `scripts/net.gd`, `remote_player.gd`, `invite_code.gd` multiplayer
- `scripts/lobby.gd`, `hud.gd`, `scoreboard.gd` screens
- `shaders/` ground, ramps, plants, sea, stream, waterfall and sky
- `tools/` baking the island, packing an update, and `render_art.gd` for the launcher's pictures. `make_song.py` makes the song and water sounds
- `SurfsideLauncher/` the launcher, its own Godot project

Cliff and grass textures are CC0 from ambientCG (`art/textures/CREDITS.txt`). Fonts are Montserrat and DM Sans (OFL).
The song and water sounds were made with the GeneralUser GS SoundFont by S. Christian Collins.

## Running the checks

```
godot --headless --path . --import
godot --headless --fixed-fps 128 --path . --script res://tests/course_run.gd
godot --headless --path . --script res://tests/movement_test.gd      (also coyote, air_turn, welcome, invite)
godot --headless --path . --script res://tests/net_test.gd -- host     (in one terminal)
godot --headless --path . --script res://tests/net_test.gd -- client   (in another)
```
