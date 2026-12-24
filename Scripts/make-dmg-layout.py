#!/usr/bin/env python3
"""Writes Resources/dmg-layout, the Finder window of the disk image: icon view, the app on
the left, Applications on the right. Needs `pip install ds_store`."""
from pathlib import Path

from ds_store import DSStore

target = Path(__file__).resolve().parent.parent / "Resources" / "dmg-layout"
target.unlink(missing_ok=True)
with DSStore.open(str(target), "w+") as store:
    store["."]["bwsp"] = {
        "WindowBounds": "{{200, 200}, {560, 360}}", "ShowToolbar": False, "ShowStatusBar": False,
        "ShowPathbar": False, "ShowSidebar": False, "ShowTabView": False, "ContainerShowSidebar": False,
    }
    store["."]["icvp"] = {
        "viewOptionsVersion": 1, "backgroundType": 0, "backgroundColorRed": 1.0, "backgroundColorGreen": 1.0,
        "backgroundColorBlue": 1.0, "iconSize": 112.0, "textSize": 13.0, "gridSpacing": 100.0, "gridOffsetX": 0.0,
        "gridOffsetY": 0.0, "labelOnBottom": True, "showIconPreview": True, "showItemInfo": False, "arrangeBy": "none",
    }
    store["."]["vSrn"] = ("long", 1)
    store["TouchDeck.app"]["Iloc"] = (150, 160)
    store["Applications"]["Iloc"] = (410, 160)
print(f"Wrote {target}")
