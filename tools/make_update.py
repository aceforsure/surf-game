#!/usr/bin/env python3
"""Builds an update for the launcher: a Windows program plus its version file.

Steps:
  1. Exports the game to build/Surfside.exe with Godot (set GODOT to the Godot 4.x program if
     `godot` is not on the PATH). The export needs the Windows export template installed.
  2. Packs Surfside.exe and version.txt into dist/Surfside-<version>.zip.
  3. Writes dist/latest.json (the manifest the launcher reads) and dist/bad.json (a test
     manifest with a wrong checksum, for the launcher's refusal test).

Usage:
  python3 tools/make_update.py <folder-URL-where-the-files-will-be-hosted>

Example (GitHub release assets):
  python3 tools/make_update.py https://github.com/YOUR_NAME/surf-game/releases/download/v0.6.0
The version comes from version.txt in the project root.
"""
import hashlib
import json
import os
import subprocess
import sys
import zipfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
EXPORT_PRESET = "Windows Desktop"


def sha256_of(path: str) -> str:
    with open(path, "rb") as f:
        return hashlib.sha256(f.read()).hexdigest()


def main() -> None:
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    base = sys.argv[1].rstrip("/")
    with open(os.path.join(ROOT, "version.txt"), encoding="utf-8") as f:
        version = f.read().strip()

    godot = os.environ.get("GODOT", "godot")
    build = os.path.join(ROOT, "build")
    os.makedirs(build, exist_ok=True)
    exe_path = os.path.join(build, "Surfside.exe")
    result = subprocess.run(
        [godot, "--headless", "--path", ROOT, "--export-release", EXPORT_PRESET, exe_path],
        capture_output=True, text=True,
    )
    if result.returncode != 0 or not os.path.exists(exe_path):
        sys.exit("Export failed:\n" + result.stdout + result.stderr)

    dist = os.path.join(ROOT, "dist")
    os.makedirs(dist, exist_ok=True)
    zip_name = f"Surfside-{version}.zip"
    zip_path = os.path.join(dist, zip_name)
    with zipfile.ZipFile(zip_path, "w", zipfile.ZIP_DEFLATED) as z:
        z.write(exe_path, "Surfside.exe")
        z.write(os.path.join(ROOT, "version.txt"), "version.txt")

    sha = sha256_of(zip_path)
    manifest = {
        "version": version,
        "url": f"{base}/{zip_name}",
        "sha256": sha,
        "notes": "",
    }
    # Older launchers offer this one. Raise it together with LAUNCHER_VERSION in launcher.gd.
    manifest["launcher"] = {"version": "1.0.0", "url": "https://github.com/aceforsure/surf-game/raw/main/downloads/SurfsideLauncher-Windows.zip"}
    # The launcher shows these on its Home and Patch notes tabs.
    with open(os.path.join(ROOT, "patch_notes.json"), encoding="utf-8") as f:
        manifest["news"] = json.load(f)
    if manifest["news"][0]["version"] != version:
        sys.exit(f"patch_notes.json starts with {manifest['news'][0]['version']}, but version.txt says {version}.")
    with open(os.path.join(dist, "latest.json"), "w", encoding="utf-8") as f:
        json.dump(manifest, f, indent=2)
        f.write("\n")
    bad = dict(manifest, sha256="0" * 64)
    with open(os.path.join(dist, "bad.json"), "w", encoding="utf-8") as f:
        json.dump(bad, f, indent=2)
        f.write("\n")

    print(f"Packed Surfside.exe and version.txt into {zip_path}")
    print(f"Version {version}, SHA-256 {sha}")


if __name__ == "__main__":
    main()
