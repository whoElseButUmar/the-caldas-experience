"""Build the illustrated Finder window and check the final read-only image."""

import argparse
from pathlib import Path
import subprocess
import tempfile

from dmgbuild import build_dmg
from ds_store import DSStore

NAME = "The Caldas Experience"
APP = NAME + ".app"
ART = Path(__file__).with_name("Meadow.jpg").resolve()
# Finder uses points. Leave meadow below the pets for different path bar heights.
WINDOW = ((120, 96), (724, 538))
POSITIONS = {APP: (205, 176), "Applications": (519, 176)}
ICON_SIZE = 86


def build(app, image):
    build_dmg(str(image), NAME, settings={
        "format": "UDZO",
        "filesystem": "HFS+",
        "files": [str(app)],
        "symlinks": {"Applications": "/Applications"},
        "icon": str(app / "Contents/Resources/Caldas.icns"),
        "background": str(ART),
        "window_rect": WINDOW,
        "icon_size": ICON_SIZE,
        "text_size": 12,
        "icon_locations": POSITIONS,
    })


def verify(app, image, volume):
    subprocess.run(["hdiutil", "verify", "-quiet", image], check=True)
    subprocess.run(["hdiutil", "attach", "-quiet", "-readonly", "-nobrowse",
                    "-noautoopen", "-mountpoint", volume, image], check=True)
    try:
        bundle = volume / APP
        subprocess.run(["codesign", "--verify", "--deep", "--strict",
                        "--all-architectures", bundle], check=True)
        subprocess.run(["diff", "-qr", app, bundle], check=True)
        if (volume / "Applications").readlink() != Path("/Applications"):
            raise ValueError("Missing link to Applications")
        for filename, source in [(".background.jpg", ART),
                                 (".VolumeIcon.icns", app / "Contents/Resources/Caldas.icns")]:
            if (volume / filename).read_bytes() != source.read_bytes():
                raise ValueError(f"Installer artwork mismatch in {filename}")
        with DSStore.open(str(volume / ".DS_Store"), "r") as layout:
            view = layout["."]["icvp"]
            if view["backgroundType"] != 2 or not view.get("backgroundImageAlias"):
                raise ValueError("Missing Finder background")
            if view["iconSize"] != ICON_SIZE or view["arrangeBy"] != "none":
                raise ValueError("Unexpected Finder icon settings")
            origin, size = WINDOW
            bounds = "{{%d, %d}, {%d, %d}}" % (*origin, *size)
            if layout["."]["bwsp"]["WindowBounds"] != bounds:
                raise ValueError("Unexpected Finder window size")
            for item, position in POSITIONS.items():
                if tuple(layout[item]["Iloc"]) != position:
                    raise ValueError(f"Unexpected icon position for {item}")
    finally:
        subprocess.run(["hdiutil", "detach", "-quiet", volume], check=True)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("action", choices=["build", "verify"])
    parser.add_argument("app", type=Path)
    parser.add_argument("image", type=Path)
    args = parser.parse_args()
    app = args.app.resolve(strict=True)
    image = args.image.resolve()
    if app.name != APP or not app.is_dir():
        parser.error(f"Expected the {APP} bundle")
    if args.action == "build":
        build(app, image)
    else:
        with tempfile.TemporaryDirectory() as temp:
            verify(app, image, Path(temp) / "mount")
