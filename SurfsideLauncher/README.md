# Surfside Launcher

Downloads and starts Surfside. It checks the update address for a newer version, downloads the
game zip, checks its SHA-256 checksum, unpacks it, and starts the game.

## Before you start

- Install Godot 4.4 or newer. The launcher uses it to run the game. Godot is free from godotengine.org.
- Open this folder in Godot (**Import**, choose `project.godot`) and press **F5**.
  When you run it from the Godot editor, the launcher finds Godot by itself.

## Using it

1. **Check** looks for a newer version. It also runs automatically when the launcher starts.
2. **Download** appears when a newer version exists. It downloads the game, checks it, and installs it.
   The first install also builds the game's import cache, which can take a moment.
3. **Play** starts the game. Then press **L** in the game to host or join.

## Settings

- **Update address:** the `latest.json` the host gives you. Set this once, or change `DEFAULT_MANIFEST`
  in `launcher.gd` before you hand the launcher to friends so they don't need to type it.
- **Godot program:** the path to Godot 4. Only needed when the launcher is exported as an exe,
  because then it can't find Godot by itself.

## Testing it

With a local update server running (see the game's README for `make_update.py`):

```
godot --headless --path . --import
godot --headless --path . --script res://tests/update_test.gd
```
