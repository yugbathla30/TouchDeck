#!/usr/bin/env python3
"""Draws the app icon and writes Resources/AppIcon.icns. Needs rsvg-convert."""
import struct
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
DECK_TOP, DECK_BOTTOM = "#34363A", "#1E1F22"
GLASS, GLASS_EDGE = "#F3F4F6", "#C9CCD1"
LIT = "#FFA51F"
QUIET = "#D9DBDF"


def svg(small: bool) -> str:
    """1024 units. Small sizes drop the quiet edges and make the lit one heavier."""
    x, y, w, h = (212, 318, 600, 388) if not small else (190, 296, 644, 432)
    r = 54
    inset = 30 if not small else 44
    bar = 46 if not small else 92
    quiet = "" if small else f"""
      <rect x="{x + w - inset - bar}" y="{y + inset}" width="{bar}" height="{h - inset * 2}" rx="{bar / 2}" fill="{QUIET}"/>
      <rect x="{x + inset + bar + 34}" y="{y + h - inset - bar}" width="{w - (inset + bar + 34) * 2}" height="{bar}" rx="{bar / 2}" fill="{QUIET}"/>"""
    return f"""<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1024 1024">
      <defs>
        <linearGradient id="deck" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="{DECK_TOP}"/><stop offset="1" stop-color="{DECK_BOTTOM}"/></linearGradient>
        <filter id="lift" x="-20%" y="-20%" width="140%" height="140%"><feGaussianBlur stdDeviation="10"/></filter>
      </defs>
      <rect x="100" y="110" width="824" height="824" rx="186" fill="#000" opacity="0.28" filter="url(#lift)"/>
      <rect x="100" y="100" width="824" height="824" rx="186" fill="url(#deck)"/>
      <rect x="102" y="102" width="820" height="820" rx="184" fill="none" stroke="#fff" stroke-opacity="0.10" stroke-width="4"/>
      <rect x="{x}" y="{y + 6}" width="{w}" height="{h}" rx="{r}" fill="#000" opacity="0.35"/>
      <rect x="{x}" y="{y}" width="{w}" height="{h}" rx="{r}" fill="{GLASS}"/>
      <rect x="{x + 1.5}" y="{y + 1.5}" width="{w - 3}" height="{h - 3}" rx="{r - 1.5}" fill="none" stroke="{GLASS_EDGE}" stroke-width="3"/>{quiet}
      <rect x="{x + inset}" y="{y + inset}" width="{bar}" height="{h - inset * 2}" rx="{bar / 2}" fill="{LIT}"/>
    </svg>"""


def png(size: int) -> bytes:
    return subprocess.run(["rsvg-convert", "-w", str(size), "-h", str(size)], input=svg(size <= 32).encode(), capture_output=True, check=True).stdout


def main() -> None:
    kinds = [(b"icp4", 16), (b"icp5", 32), (b"ic11", 32), (b"ic12", 64), (b"ic07", 128), (b"ic13", 256), (b"ic08", 256), (b"ic14", 512), (b"ic09", 512), (b"ic10", 1024)]
    cache: dict[int, bytes] = {}
    body = b""
    for kind, size in kinds:
        data = cache.setdefault(size, png(size)) if size in cache else cache.setdefault(size, png(size))
        body += kind + struct.pack(">I", len(data) + 8) + data
    out = ROOT / "Resources" / "AppIcon.icns"
    out.write_bytes(b"icns" + struct.pack(">I", len(body) + 8) + body)
    if len(sys.argv) > 1:
        Path(sys.argv[1]).write_bytes(cache[1024])
        Path(sys.argv[1]).with_name("icon-32.png").write_bytes(cache[32])
    print(f"{out} {out.stat().st_size} bytes")


if __name__ == "__main__":
    main()
