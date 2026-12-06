"""Builds the two release files into dist/:
  selkies_salvage.apworld            - goes in Archipelago's custom_worlds folder
  Selkies-Salvage-Archipelago-Mod.zip - the "archipelago" folder for the game
Run from the repository root:  python tools/build_release.py
"""
import json
import os
import zipfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
WORLD = os.path.join(ROOT, "apworld", "selkies_salvage")
MOD = os.path.join(ROOT, "mod", "archipelago")
DIST = os.path.join(ROOT, "dist")

# Packaging format version Archipelago expects in an .apworld's manifest
# (normally added by Archipelago's "Build APWorlds" tool).
CONTAINER_VERSION = 7


def build_apworld() -> str:
    manifest = json.load(open(os.path.join(WORLD, "archipelago.json"), encoding="utf-8"))
    manifest.update({"version": CONTAINER_VERSION, "compatible_version": CONTAINER_VERSION})
    out = os.path.join(DIST, "selkies_salvage.apworld")
    with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED) as z:
        for name in sorted(os.listdir(WORLD)):
            if name.endswith(".py"):
                z.write(os.path.join(WORLD, name), f"selkies_salvage/{name}")
        z.writestr("selkies_salvage/archipelago.json", json.dumps(manifest, indent=4))
    return out


def build_mod() -> str:
    out = os.path.join(DIST, "Selkies-Salvage-Archipelago-Mod.zip")
    with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED) as z:
        for name in sorted(os.listdir(MOD)):
            z.write(os.path.join(MOD, name), f"archipelago/{name}")
        z.write(os.path.join(ROOT, "templates", "Selkie.yaml"), "archipelago/Selkie.yaml")
    return out


if __name__ == "__main__":
    os.makedirs(DIST, exist_ok=True)
    for path in (build_apworld(), build_mod()):
        print("built", os.path.relpath(path, ROOT))
