#!/usr/bin/env python3
"""Downloads the Poly Haven assets listed in polyhaven.txt (all CC0).

Textures: diffuse, OpenGL normal and packed AO/rough/metal (arm) JPGs.
Models: the glTF with its bin and textures. Re-running skips files that exist.
Usage: python3 tools/assets/fetch_polyhaven.py  (from the repo root; uses curl)
"""
import json
import os
import subprocess
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = os.path.join(ROOT, "assets", "polyhaven")


def curl(url, dest=None):
    args = ["curl", "-sfL", url]
    if dest:
        args += ["-o", dest]
    return subprocess.run(args, check=True, capture_output=dest is None).stdout


def main():
    listing = os.path.join(os.path.dirname(os.path.abspath(__file__)), "polyhaven.txt")
    for line in open(listing, encoding="utf-8"):
        line = line.split("#")[0].strip()
        if not line:
            continue
        kind, asset, res = line.split()
        files = json.loads(curl(f"https://api.polyhaven.com/files/{asset}"))
        folder = os.path.join(OUT, kind + "s", asset)
        os.makedirs(folder, exist_ok=True)
        todo = []
        if kind == "texture":
            for key in ("Diffuse", "nor_gl", "arm"):
                f = files[key][res]["jpg"]
                todo.append((f["url"], os.path.join(folder, os.path.basename(f["url"]))))
        else:
            g = files["gltf"][res]["gltf"]
            todo.append((g["url"], os.path.join(folder, os.path.basename(g["url"]))))
            for rel, inc in g["include"].items():
                todo.append((inc["url"], os.path.join(folder, rel)))
        for url, dest in todo:
            if os.path.exists(dest):
                continue
            os.makedirs(os.path.dirname(dest), exist_ok=True)
            curl(url, dest)
        print(kind, asset, "ok")


if __name__ == "__main__":
    sys.exit(main())
