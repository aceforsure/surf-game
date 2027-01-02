# Surfside

A chill surf-racing game with Counter-Strike's surf movement: Valve's published movement steps and the
values surf servers use. One course in two lights, a shared
lobby with friends, and an update launcher.

Version: see `version.txt`.

## Running it

You need Godot 4.4 or newer (tested on 4.4.1; Godot 4.8 should open it, but that is not tested yet).

1. Open Godot, click **Import**, choose the `project.godot` file in this folder.
2. Press **F5** to run the game.

The first start builds Godot's import cache, so it can take a few seconds.

## Playing with friends

One player hosts, and the others join with an invite code. Everyone needs the same version of the game.

- **Host:** open the lobby (it opens at start, or press **L**), enter your name and press **Host a game**.
  Then send your friends the invite code. It is in the lobby, on screen while you host, and in the Esc menu
  with a **Copy** button.
- **Join:** paste the invite code into the box in the lobby and press **Join**.
- **Over the internet:** when you host, the game asks your router to let friends in (UPnP, UDP port 7777), and
  closes that door again when you stop. The lobby tells you whether it worked. The code then works both for
  friends elsewhere and for friends on your own network.
- **If your router doesn't open the door,** only people on your network can join. You can:
  - let a friend host, as their router may allow it
  - turn on UPnP in the router's settings and host again
  - forward UDP port 7777 to your computer in the router's settings. If the game can't find your internet address,
    send friends that address (a "what is my IP" site shows it) instead of the code. The Join box accepts both.
  - install [Tailscale](https://tailscale.com) (free) on both computers and connect them. The code then uses your
    Tailscale address. This also helps when your internet provider gives you no address of your own.
- **If a friend gets no answer:** you must still be in the game you host, and Windows must allow Surfside through the
  firewall. Tick both **Private** and **Public** when it asks.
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

In the air, hold A or D and turn the mouse the same way to steer and gain speed.

## Course

**Surfer's Paradise** and **Sunset Paradise** are the same course in daylight and at sunset: twenty obstacles through a canyon on an island: painted ramps, breaking waves, giant
surfboards, bamboo rafts and carved rock. A clean run takes about 50 seconds. Three boost pads (glowing arrows) give
the speed for the longest jumps. Touching the sand, or coming to a stop on a ramp, ends the run: you start
over from the deck with a fresh clock.

**Lost Canopy** is a course of its own: twenty-four obstacles and about a minute through a jungle, with two mega dives, two bounce mushrooms and four places where something blocks most of the ramp. Its table is in `scripts/jungle_course.gd`.

### Movement

`scripts/surf_player.gd` follows Valve's published `gamemovement.cpp` step by step. The values are at the top
of the file, as Counter-Strike names them:

| Setting | Value |
| --- | --- |
| sv_gravity | 800 |
| sv_airaccelerate | 150 (surf servers; 12 in a normal match) |
| sv_accelerate | 10 (surf servers) |
| sv_friction | 5.2 |
| sv_stopspeed | 80 |
| sv_air_max_wishspeed | 30 |
| sv_maxvelocity | 3500 |
| running speed | 250 (knife out) |
| jump | 301.993 |

Ours, not Counter-Strike's: coyote time, the boost pads, and a fix for the "ramp bug" like the one surf servers add.

### Changing the course

The ramps are the `RAMPS` table in `scripts/surf_course.gd`. Each one is placed where a rider leaving the ramp
before it would land, so changing one moves all that follow. Speed comes from the drop alone: a ramp that
ends higher (a more negative `out`) is left more slowly. The island is carved round the course, so bake it again afterwards (Python needs numpy, scipy
and Pillow):

```
mkdir -p /tmp/island
godot --headless --path . --script res://tools/dump_course.gd -- /tmp/island/course.json
python3 tools/bake_island.py /tmp/island
godot --headless --path . --script res://tools/bake_island.gd -- /tmp/island

# the same for Lost Canopy, after changing JungleCourse.RAMPS
mkdir -p /tmp/jungle_bake
godot --headless --path . --script res://tools/dump_course.gd -- /tmp/jungle_bake/course.json jungle
python3 tools/bake_jungle.py /tmp/jungle_bake
godot --headless --path . --script res://tools/bake_jungle.gd -- /tmp/jungle_bake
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
- `scripts/surf_course.gd` the ramps: layout and collision. `ramp_look.gd`, `wave_look.gd`, `ramp_kinds.gd` and `boost_look.gd` are what they look like. `cave.gd` is the cave and arches
- `scripts/map_lost_canopy.gd` the jungle: `jungle_look.gd` paints its ramps, `blockers.gd` is what stands in the way, `jungle_scenery.gd` builds the village, temple and stone god, `jungle_flora.gd` the plants
- `scripts/island.gd` ground, sea, stream, waterfalls and plants, from `art/island/island.res`. `flora.gd` builds the plants
- `scripts/scenery.gd` decks, bunting, and beach life, from the parts in `beach_props.gd`, `beach_sea.gd` and `prop_kit.gd`
- `scripts/surfer_model.gd` the surfer
- `scripts/sunset_look.gd` the evening sky, lamps and lanterns of Sunset Paradise
- `scripts/net.gd`, `remote_player.gd`, `invite_code.gd`, `port_opener.gd` multiplayer
- `scripts/lobby.gd`, `hud.gd`, `scoreboard.gd` screens
- `shaders/` ground, ramps, plants, sea, stream, waterfall and sky
- `tools/` baking the island, packing an update, and `render_art.gd` for the launcher's pictures. `make_water.py` makes the water sounds
- `SurfsideLauncher/` the launcher, its own Godot project

Cliff and grass textures are CC0 from ambientCG (`art/textures/CREDITS.txt`). Fonts are Montserrat and DM Sans (OFL).
Sound credits are in `audio/CREDITS.txt`.

## Running the checks

```
godot --headless --path . --import
godot --headless --fixed-fps 128 --path . --script res://tests/course_run.gd
godot --headless --path . --script res://tests/movement_test.gd      (also coyote, air_turn, welcome, invite)
godot --headless --path . --script res://tests/net_test.gd -- host     (in one terminal)
godot --headless --path . --script res://tests/net_test.gd -- client   (in another)
```
