"""Godot imports a model again only when its .gltf text changes, not when the .bin beside it does: a build
that changes nothing but colors or positions would never reach the game. So every exported .gltf carries a
fingerprint of its .bin (asset.extras.bin), and the scripts here call stamp() after each export.

python3 art/blender/stamp.py [folder or .gltf ...]   (models/ if nothing is named)
"""
import hashlib
import json
import os
import sys


def stamp(path):
    """Writes the fingerprint of a model's .bin into its .gltf; True if that changed the file."""
    with open(path, encoding="utf-8") as file:
        data = json.load(file)
    prints = hashlib.md5()
    for buffer in data.get("buffers", []):
        uri = buffer.get("uri", "")
        if uri and not uri.startswith("data:"):
            with open(os.path.join(os.path.dirname(path), uri), "rb") as file:
                prints.update(file.read())
    extras = data["asset"].setdefault("extras", {})
    if extras.get("bin") == prints.hexdigest():
        return False
    extras["bin"] = prints.hexdigest()
    with open(path, "w", encoding="utf-8") as file:
        json.dump(data, file, ensure_ascii=False, separators=(",", ":"))
    return True


def main():
    root = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
    changed = 0
    for place in sys.argv[1:] or [os.path.join(root, "models")]:
        files = [place] if place.endswith(".gltf") else [os.path.join(folder, name) for folder, _, names in os.walk(place) for name in names if name.endswith(".gltf")]
        changed += sum(stamp(path) for path in sorted(files))
    print("STAMPED", changed)


if __name__ == "__main__":
    main()
