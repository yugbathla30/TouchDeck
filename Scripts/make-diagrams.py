#!/usr/bin/env python3
"""Draws the SVG pictures in docs/assets from the app's own numbers: the default zones, the
corner reach and the acceleration curves. Change those in the source, then here."""
from pathlib import Path

OUT = Path(__file__).resolve().parent.parent / "docs" / "assets"
FONT = "-apple-system, BlinkMacSystemFont, 'SF Pro Text', 'Segoe UI', Helvetica, Arial, sans-serif"
INK, MUTED, LINE, GLASS, CARD, LIT, QUIET = "#1E1F22", "#5B5E66", "#C9CCD1", "#FFFFFF", "#F3F4F6", "#E8890C", "#E3E5E9"

# Defaults.swift and GestureEngine.swift; the size is a MacBook Air's trackpad in millimetres.
PAD_W, PAD_H = 142.7, 85.1
SIDE, TOP, BOTTOM, CELLS, CORNER = 0.075, 0.115, 0.115, 4, 14.0


def svg(width, height, body, style="", title="", card=True):
    ground = f'<rect x="0.5" y="0.5" width="{width - 1}" height="{height - 1}" rx="16" fill="{CARD}" stroke="{LINE}"/>' if card else ""
    return (f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {width} {height}" width="{width}" height="{height}" role="img" font-family="{FONT}">'
            f"<title>{title}</title><style>{style}</style>{ground}{body}</svg>\n")


def text(x, y, words, size=14, fill=INK, weight=400, anchor="start"):
    return f'<text x="{x:.1f}" y="{y:.1f}" font-size="{size}" fill="{fill}" font-weight="{weight}" text-anchor="{anchor}">{words}</text>'


def zone(x, y, w, h, fill=QUIET, extra=""):
    return f'<rect x="{x + 2:.1f}" y="{y + 2:.1f}" width="{w - 4:.1f}" height="{h - 4:.1f}" rx="7" fill="{fill}" {extra}/>'


def banner():
    x, y, w = 760, 92, 400
    h = w * PAD_H / PAD_W
    side, low = w * SIDE + 4, h * BOTTOM + 4
    travel = h - low - 60
    body = f"""
    <defs><linearGradient id="g" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#34363A"/><stop offset="1" stop-color="#17181A"/></linearGradient></defs>
    <rect width="1280" height="440" rx="24" fill="url(#g)"/>
    {text(96, 178, "TouchDeck", 76, "#FFFFFF", 700)}
    {text(98, 232, "Your trackpad has edges.", 30, "#E9EAEC", 500)}
    {text(98, 270, "Put them to work.", 30, "#E9EAEC", 500)}
    {text(98, 326, "Brightness, volume, media, shortcuts and scripts,", 19, "#B4B7BD")}
    {text(98, 354, "on zones you draw yourself.", 19, "#B4B7BD")}
    <rect x="{x}" y="{y + 5}" width="{w}" height="{h:.1f}" rx="26" fill="#000" opacity="0.4"/>
    <rect x="{x}" y="{y}" width="{w}" height="{h:.1f}" rx="26" fill="#F3F4F6"/>
    <rect x="{x + 10}" y="{y + 14}" width="{side:.1f}" height="{h - low - 26:.1f}" rx="12" fill="#D9DBDF"/>
    <g class="fill"><rect x="{x + 10}" y="{y + 14}" width="{side:.1f}" height="{h - low - 26:.1f}" rx="12" fill="#FFA51F"/></g>
    <rect x="{x + w - 10 - side:.1f}" y="{y + 14}" width="{side:.1f}" height="{h - low - 26:.1f}" rx="12" fill="#D9DBDF"/>
    <rect x="{x + 14}" y="{y + h - low - 4:.1f}" width="{w - 28}" height="{low - 6:.1f}" rx="10" fill="#D9DBDF"/>
    <rect x="{x + 226}" y="{y + 44}" width="76" height="56" rx="12" fill="none" stroke="#9EA2AA" stroke-width="2.5" stroke-dasharray="7 6"/>
    <g class="finger"><circle cx="{x + 10 + side / 2:.1f}" cy="{y + 34}" r="22" fill="#1E1F22" opacity="0.16"/><circle cx="{x + 10 + side / 2:.1f}" cy="{y + 34}" r="13" fill="#1E1F22" opacity="0.75"/></g>
    <rect x="{x + 84}" y="372" width="232" height="38" rx="13" fill="#4A4C51"/>
    <circle cx="{x + 108}" cy="391" r="5" fill="#fff"/><g stroke="#fff" stroke-width="2" stroke-linecap="round">{"".join(f'<path d="M{x + 108} 380v2.5" transform="rotate({a} {x + 108} 391)"/>' for a in range(0, 360, 45))}</g>
    <rect x="{x + 130}" y="388" width="164" height="6" rx="3" fill="#6E7178"/>
    <g class="level"><rect x="{x + 130}" y="388" width="164" height="6" rx="3" fill="#fff"/></g>"""
    style = f"""
    .finger{{animation:f 6s ease-in-out infinite}}
    .fill{{transform-origin:0 {y + 14 + h - low - 26:.0f}px;animation:c 6s ease-in-out infinite}}
    .level{{transform-origin:{x + 130}px 0;animation:l 6s ease-in-out infinite}}
    @keyframes f{{0%,8%,92%,100%{{transform:translateY({travel * 0.62:.0f}px)}}45%,55%{{transform:translateY(0)}}}}
    @keyframes c{{0%,8%,92%,100%{{transform:scaleY(.36)}}45%,55%{{transform:scaleY(.94)}}}}
    @keyframes l{{0%,8%,92%,100%{{transform:scaleX(.36)}}45%,55%{{transform:scaleX(.94)}}}}
    @media (prefers-reduced-motion:reduce){{.finger,.fill,.level{{animation:none}}.finger{{transform:translateY({travel * 0.3:.0f}px)}}.fill{{transform:scaleY(.66)}}.level{{transform:scaleX(.66)}}}}"""
    return svg(1280, 440, body, style, "TouchDeck: your trackpad has edges, put them to work", card=False)


def zones():
    k, x, y = 5.4, 205, 92
    w, h = PAD_W * k, PAD_H * k
    side, top, low = w * SIDE, h * TOP, h * BOTTOM
    reach = CORNER * k
    hatch = f'<pattern id="h" width="8" height="8" patternUnits="userSpaceOnUse" patternTransform="rotate(45)"><rect width="8" height="8" fill="#FCE7C8"/><path d="M0 0v8" stroke="{LIT}" stroke-width="2"/></pattern>'
    b = [f"<defs>{hatch}</defs>", f'<rect x="{x}" y="{y}" width="{w:.1f}" height="{h:.1f}" rx="22" fill="{GLASS}" stroke="{LINE}" stroke-width="2"/>']
    for i in range(CELLS):
        b.append(zone(x + i * w / CELLS, y, w / CELLS, top, "#FFFFFF", f'stroke="{LINE}" stroke-width="1.5" stroke-dasharray="6 5"'))
        b.append(text(x + (i + 0.5) * w / CELLS, y + top / 2 + 5, ["Screenshot", "Mission Control", "Spotlight", "Lock (hold)"][i], 13, MUTED, 500, "middle"))
    b.append(zone(x, y + top, side, h - top - low, "#FFD699"))
    b.append(zone(x + w - side, y + top, side, h - top - low, "#FFD699"))
    b.append(zone(x, y + h - low, w, low))
    for cx in (x, x + w - side):
        b.append(f'<rect x="{cx + 7:.1f}" y="{y + h - low + 6:.1f}" width="{side - 14:.1f}" height="{low - 14:.1f}" rx="5" fill="url(#h)"/>')
    b.append(text(x + w / 2, y + h - low / 2 + 5, "Bottom edge: slide to scrub, double tap to play or pause", 14, INK, 500, "middle"))
    cx, cy, cw, ch = x + w * 0.52, y + h * 0.30, w * 0.22, h * 0.28
    b.append(f'<rect x="{cx:.1f}" y="{cy:.1f}" width="{cw:.1f}" height="{ch:.1f}" rx="10" fill="#FFF6E8" stroke="{LIT}" stroke-width="2" stroke-dasharray="8 6"/>')
    b.append(text(cx + cw / 2, cy + ch / 2 - 4, "Your own zone", 15, INK, 600, "middle") + text(cx + cw / 2, cy + ch / 2 + 17, "anywhere on the pad", 13, MUTED, 400, "middle"))
    b.append(text(x + w * 0.12, y + h * 0.62, "Outside every zone", 15, INK, 600) + text(x + w * 0.12, y + h * 0.62 + 21, "pointing, clicking and scrolling stay as they are", 13, MUTED))
    mid = y + top + (h - top - low) / 2
    b.append(text(x - 22, mid - 8, "Left edge", 15, INK, 600, "end") + text(x - 22, mid + 12, "Brightness", 13, MUTED, 400, "end") + text(x - 22, mid + 30, "⌥ Keyboard light", 13, MUTED, 400, "end"))
    r = x + w + 22
    b.append(text(r, mid - 8, "Right edge", 15, INK, 600) + text(r, mid + 12, "Volume", 13, MUTED) + text(r, mid + 30, "Double tap: mute", 13, MUTED))
    b.append(text(x, y - 20, "Top strip: four cells, off until you switch it on", 14, INK, 600))
    fy = y + h + 38
    b.append(f'<rect x="{x}" y="{fy - 13}" width="26" height="16" rx="4" fill="url(#h)"/>' + text(x + 36, fy, f"Shared corner: a slide up belongs to the side edge, a slide across to the bottom edge. Edges reach {CORNER:.0f} mm into it.", 13, MUTED))
    b.append(text(x, fy + 26, f"Drawn to scale: {PAD_W} × {PAD_H} mm, the trackpad of a MacBook Air (M4). Side edges {PAD_W * SIDE:.1f} mm wide, bottom edge {PAD_H * BOTTOM:.1f} mm tall.", 13, MUTED))
    return svg(1180, int(fy + 50), "".join(b), title="The default zones on a trackpad, drawn to scale, with one custom zone")


def curves():
    def gain(slow, fast, v):
        middle = 60.0 ** 2 * (fast - 1) / (1 - slow)
        return slow + (fast - slow) * v * v / (v * v + middle)
    x, y, w, h, vmax, gmax = 70, 60, 560, 270, 240.0, 2.5
    px, py = lambda v: x + v / vmax * w, lambda g: y + h - g / gmax * h
    b = [text(x, 34, "Acceleration: change per millimetre at each finger speed", 15, INK, 600)]
    for g in (0, 0.5, 1, 1.5, 2, 2.5):
        b.append(f'<path d="M{x} {py(g):.1f}h{w}" stroke="{LINE}" stroke-width="1"/>' + text(x - 10, py(g) + 4, f"{g:g}×", 12, MUTED, 400, "end"))
    for v in range(0, 241, 60):
        b.append(text(px(v), y + h + 22, f"{v}", 12, MUTED, 400, "middle"))
    b.append(text(x + w / 2, y + h + 44, "Finger speed in mm per second", 13, MUTED, 400, "middle"))
    for name, ends, colour in (("Strong", (0.35, 2.4), INK), ("Gentle (default)", (0.6, 1.6), LIT), ("Even", None, "#8A8E97")):
        f = (lambda v: 1.0) if ends is None else (lambda v, e=ends: gain(*e, v))
        points = " ".join(f"{px(v):.1f},{py(f(v)):.1f}" for v in range(0, 241, 4))
        b.append(f'<polyline points="{points}" fill="none" stroke="{colour}" stroke-width="3" stroke-linejoin="round"/>' + text(px(240) + 12, py(f(240)) + 5, name, 14, colour if colour != "#8A8E97" else MUTED, 600))
    b.append(f'<circle cx="{px(60):.1f}" cy="{py(1):.1f}" r="5" fill="{INK}"/>' + text(px(60) + 10, py(1) + 20, "All curves meet at 60 mm/s", 12, MUTED))
    return svg(780, 396, "".join(b), title="Acceleration curves Even, Gentle and Strong")


def setup():
    b, w = [], 270
    steps = [("Open the disk image", "Double-click the .dmg"), ("Drag to Applications", "One move, no installer"),
             ("Choose Open Anyway", "Once, in Privacy &amp; Security"), ("Slide along an edge", "Nothing to configure")]
    for i, (title, detail) in enumerate(steps):
        x = 24 + i * (w + 14)
        c = x + w / 2
        b.append(f'<rect x="{x}" y="24" width="{w}" height="222" rx="14" fill="#FFFFFF" stroke="{LINE}"/>')
        b.append(f'<circle cx="{x + 26}" cy="50" r="13" fill="{INK}"/>' + text(x + 26, 55, str(i + 1), 14, "#FFFFFF", 600, "middle"))
        b.append(text(c, 204, title, 16, INK, 600, "middle") + text(c, 226, detail, 13, MUTED, 400, "middle"))
    def app(cx, cy, s):
        return (f'<rect x="{cx - s / 2}" y="{cy - s / 2}" width="{s}" height="{s}" rx="{s * .23}" fill="#2A2B2F"/><rect x="{cx - s * .32}" y="{cy - s * .21}" width="{s * .64}" height="{s * .42}" rx="{s * .07}" fill="#F3F4F6"/>'
                f'<rect x="{cx - s * .28}" y="{cy - s * .17}" width="{s * .07}" height="{s * .34}" rx="{s * .035}" fill="#FFA51F"/>')
    def folder(cx, cy):
        return f'<path d="M{cx - 30} {cy - 20}q0 -6 6 -6h15l7 7h26q6 0 6 6v31q0 6 -6 6h-48q-6 0 -6 -6z" fill="#8FB7E8"/>' + text(cx, cy + 9, "A", 20, "#FFFFFF", 700, "middle")
    c = [24 + i * (w + 14) + w / 2 for i in range(4)]
    b.append(f'<path d="M{c[0] - 26} 74h38l16 16v58q0 6 -6 6h-48q-6 0 -6 -6v-68q0 -6 6 -6z" fill="{QUIET}" stroke="{LINE}" stroke-width="2"/>' + app(c[0], 118, 38))
    b.append(app(c[1] - 58, 114, 56) + f'<path d="M{c[1] - 18} 114h34m-9 -8l9 8l-9 8" fill="none" stroke="{LIT}" stroke-width="4" stroke-linecap="round" stroke-linejoin="round"/>' + folder(c[1] + 58, 114))
    b.append(f'<rect x="{c[2] - 78}" y="96" width="156" height="38" rx="9" fill="{CARD}" stroke="{LINE}" stroke-width="2"/>' + text(c[2], 121, "Open Anyway", 16, INK, 600, "middle"))
    b.append(f'<rect x="{c[3] - 66}" y="76" width="132" height="79" rx="12" fill="{CARD}" stroke="{LINE}" stroke-width="2"/><rect x="{c[3] - 61}" y="82" width="11" height="58" rx="5" fill="#FFA51F"/>'
             f'<circle cx="{c[3] - 55}" cy="104" r="11" fill="{INK}" opacity=".8"/><path d="M{c[3] - 30} 130v-34m-7 8l7 -8l7 8" fill="none" stroke="{LIT}" stroke-width="4" stroke-linecap="round" stroke-linejoin="round"/>')
    return svg(24 + 4 * (w + 14) + 10, 270, "".join(b), title="Setup in four steps: open the disk image, drag to Applications, choose Open Anyway, slide")


def own_zone():
    b, w = [], 366
    steps = [("Drag on empty glass", "The new zone is selected right away"), ("Add a gesture", "Add, then Double tap"), ("Choose the action", "Mission Control, for example")]
    for i, (title, detail) in enumerate(steps):
        x = 24 + i * (w + 14)
        c = x + w / 2
        b.append(f'<rect x="{x}" y="24" width="{w}" height="262" rx="14" fill="#FFFFFF" stroke="{LINE}"/>')
        b.append(f'<circle cx="{x + 26}" cy="50" r="13" fill="{INK}"/>' + text(x + 26, 55, str(i + 1), 14, "#FFFFFF", 600, "middle"))
        b.append(text(c, 244, title, 16, INK, 600, "middle") + text(c, 266, detail, 13, MUTED, 400, "middle"))
        px, py, pw, ph = c - 116, 62, 232, 138
        b.append(f'<rect x="{px}" y="{py}" width="{pw}" height="{ph}" rx="15" fill="{CARD}" stroke="{LINE}" stroke-width="2"/>')
        b.append(zone(px + 3, py + 16, 18, ph - 38) + zone(px + pw - 21, py + 16, 18, ph - 38) + zone(px + 3, py + ph - 21, pw - 6, 18))
        zx, zy, zw, zh = px + 130, py + 20, 68, 52
        dash = ' stroke-dasharray="6 5"' if i == 0 else ""
        b.append(f'<rect x="{zx}" y="{zy}" width="{zw}" height="{zh}" rx="8" fill="#FFF0DA" stroke="{LIT}" stroke-width="2.5"{dash}/>')
        mx, my = zx + zw / 2, zy + zh / 2
        if i == 0:
            b.append(f'<path d="M{zx - 8} {zy - 8}L{zx + zw} {zy + zh}" stroke="{INK}" stroke-width="2" stroke-dasharray="3 4"/><path d="M{zx + zw} {zy + zh}l0 17l4.5 -4l3.5 7.5l3.5 -1.7l-3.5 -7.3l6 -.5z" fill="{INK}" stroke="#fff" stroke-width="1.2"/>')
        elif i == 1:
            b.append(f'<circle cx="{mx}" cy="{my}" r="8" fill="{INK}"/><circle cx="{mx}" cy="{my}" r="13" fill="none" stroke="{INK}" stroke-width="2"/><circle cx="{mx}" cy="{my}" r="19" fill="none" stroke="{INK}" stroke-width="2" opacity=".4"/>')
        else:
            b.append(f'<g fill="none" stroke="{INK}" stroke-width="2.2"><rect x="{mx - 21}" y="{my - 13}" width="24" height="16" rx="3"/><rect x="{mx + 8}" y="{my - 13}" width="13" height="16" rx="3"/><rect x="{mx - 21}" y="{my + 8}" width="42" height="6" rx="2.5"/></g>')
    return svg(24 + 3 * (w + 14) + 10, 310, "".join(b), title="A zone of your own in three steps: drag on empty glass, add a gesture, choose the action")


OUT.mkdir(parents=True, exist_ok=True)
for name, draw in (("banner", banner), ("zones", zones), ("curves", curves), ("setup", setup), ("own-zone", own_zone)):
    (OUT / f"{name}.svg").write_text(draw(), encoding="utf-8")
    print(f"docs/assets/{name}.svg")
