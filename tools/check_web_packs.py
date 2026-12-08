#!/usr/bin/env python3
"""Check that the web export ships one texture pack per GPU family.

usage: check_web_packs.py <build_dir> [max_mb]
index.pck must hold only ETC2 textures (phones, Macs), index_desktop.pck only S3TC
(PC browsers), both the same set, and index.html must pick between them.
"""
import pathlib
import re
import sys

CTEX = re.compile(rb"([0-9a-f]{32})\.(etc2|s3tc|astc|bptc)\.ctex")


def textures(pck):
    found = {}
    for name, fmt in CTEX.findall(pck.read_bytes()):
        found.setdefault(fmt.decode(), set()).add(name)
    return found


def main():
    build = pathlib.Path(sys.argv[1])
    max_mb = int(sys.argv[2]) if len(sys.argv) > 2 else 150
    errors = []
    mobile = textures(build / "index.pck")
    desktop = textures(build / "index_desktop.pck")
    if not mobile.get("etc2"):
        errors.append("index.pck ne contient aucune texture ETC2")
    if not desktop.get("s3tc"):
        errors.append("index_desktop.pck ne contient aucune texture S3TC")
    if "s3tc" in mobile:
        errors.append("index.pck contient des textures S3TC (taille doublée)")
    if "etc2" in desktop:
        errors.append("index_desktop.pck contient des textures ETC2 (taille doublée)")
    if mobile.get("etc2", set()) != desktop.get("s3tc", set()):
        errors.append("les deux paquets n'ont pas les mêmes textures")
    if "_desktop.pck" not in (build / "index.html").read_text():
        errors.append("index.html ne choisit pas le paquet desktop (html/custom_html_shell du preset Web)")
    for pck in ("index.pck", "index_desktop.pck"):
        size = (build / pck).stat().st_size // 1048576
        print(f"{pck} : {size} Mo")
        if size > max_mb:
            errors.append(f"{pck} dépasse {max_mb} Mo (téléchargement trop lourd sur téléphone)")
    print(f"textures : {len(mobile.get('etc2', ()))} ETC2, {len(desktop.get('s3tc', ()))} S3TC")
    for e in errors:
        print(f"::error::{e}")
    return 1 if errors else 0


if __name__ == "__main__":
    sys.exit(main())
