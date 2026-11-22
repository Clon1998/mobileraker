#!/usr/bin/env python3
"""Generates project.json: Mobileraker's "Midnight" store design for Shotsmith.

Raw screens come from tool/store_live.sh (misc/store_live/<device>/<scene>.png); tool/store_images.sh captures them
and exports the composed images. Change the design here and re-run this; tweaks made in the Shotsmith app are lost when
it runs again (or port them back here).

Every page has a style (where text and device go), so the set has a rhythm instead of eight identical pages:
  hero    two devices turned in space, text on top (first page)
  top     text on top, device running off the bottom edge
  bottom  text at the bottom, the whole device floating above it
  zoom    text on top, the device as wide as the page, running far off the bottom: the upper part of the screen
          up close. Never wider than the page, or it shows on the neighbouring pages.
plus an optional 3D tilt. Tall phones (class "iphone") are the base; the other classes become overrides. The Duo's
landscape pages put text and device side by side, alternating sides.

The iPhone Duo is one store set ("duo-inner", unfolded, landscape) that mixes both displays: its target has a Shotsmith
view of the cover display (folded, captures of tool/store_live.sh -d duo-cover), shown by a "companion" layer (see
COMPANIONS) next to the open Duo or alone.

The App Store creative assets (iOS 27: product page header and search results) are one landscape artwork each, on a
page of their own ("artwork", see ARTWORK) that only their classes export; they leave out the eight screenshot pages.
"""

import json
import math
import os
from pathlib import Path

ACCENT = "#5cc8ff"  # headline accent and eyebrow
WHITE = "#ffffff"
NAVY_TOP = "#0e2240"
NAVY_BOTTOM = "#060b18"

# (id, name, scene, per-class scene, eyebrow, headline)
PAGES = [
    # Tablet-sized screens show the whole dashboard at once and an almost empty overview: lead with the dashboard.
    ("printers", "All printers", "overview", {"ipad": "dashboard", "duo": "dashboard"}, "FOR KLIPPER PRINTERS",
     "All your printers.\n*One app.*"),
    ("live", "Live status", "printing", {}, "LIVE STATUS", "Every print,\n*live*"),
    ("notifications", "Notifications", "lockscreen", {"android": "notifications"},
     "NOTIFICATIONS", "Progress on your\n*lock screen*"),
    ("control", "Control", "dashboard_control", {}, "MACROS & CONTROLS", "Full control,\n*anywhere*"),
    ("files", "Files", "files", {}, "FILE MANAGER", "Your files,\n*one tap away*"),
    ("webcam", "Webcam", "dashboard", {}, "WEBCAM & TEMPERATURES", "Keep an eye\n*on everything*"),
    ("console", "Console", "console", {}, "CONSOLE", "G-code at\n*your fingertips*"),
    ("dark", "Dark Mode", "dashboard_dark", {}, "DARK MODE", "Easy on\n*the eyes*"),
]
# Pages a class leaves out of its export: Android has no dark dashboard capture yet, iPads no lock screen scene, and
# iPad/Duo show every dashboard page at once, so "control" and "webcam" would repeat the first page (the Duo shows
# "webcam" on its cover display instead).
HIDDEN = {"dark": ["android"], "notifications": ["ipad"], "control": ["ipad", "duo"], "webcam": ["ipad"]}

# Page style and 3D tilt (tiltX, tiltY). Per-class entries replace the shared one, so a class's visible pages still
# alternate after hiding some.
STYLES = {
    "printers": ("hero", (6.0, 24.0)),
    "live": ("bottom", None),
    "notifications": ("top", (4.0, 16.0)),
    "control": ("zoom", None),
    "files": ("bottom", (4.0, -14.0)),
    "webcam": ("top", None),
    "console": ("zoom", None),
    "dark": ("top", None),
}
CLASS_STYLES = {
    "ipad": {"files": ("top", (4.0, -12.0)), "console": ("bottom", None), "dark": ("zoom", None)},
}

# Duo pages that also show the cover display (the closed Duo, the target's "cover" view), as a "companion" device:
# page -> (scene, placement). Pages with the closed Duo alone drop their own device (None in duo_layout). Over the
# Duo's pages this alternates: both, open, closed, open, closed, open, both.
COMPANIONS = {
    # The open Duo with the dashboard, the closed one with the overview in front of it.
    "printers": ("overview", {"x": 0.25, "y": 0.68, "height": 0.58, "tiltX": 4.0, "tiltY": 14.0}),
    # The lock screen on the closed Duo, alone: what you see without unfolding.
    "notifications": ("lockscreen", {"x": 0.7, "y": 0.53, "height": 0.84, "tiltX": 4.0, "tiltY": -16.0}),
    # Folded, the dashboard with the webcam, as on a phone.
    "webcam": ("dashboard", {"x": 0.7, "y": 0.53, "height": 0.84, "tiltX": 4.0, "tiltY": 16.0}),
    # Mirrored hero: dark on both displays.
    "dark": ("dashboard_dark", {"x": 0.75, "y": 0.68, "height": 0.58, "tiltX": 4.0, "tiltY": -14.0}),
}
# Companion layers drawn on top of the page's own device (the closed Duo in front of the open one).
COMPANION_IN_FRONT = {"printers", "dark"}

# Glow positions per page (x offset within the page, y), roughly behind each page's device.
GLOWS = {"printers": (0.3, 0.45), "live": (0.7, 0.35), "notifications": (0.3, 0.7), "control": (0.7, 0.55),
         "files": (0.3, 0.38), "webcam": (0.72, 0.68), "console": (0.3, 0.6), "dark": (0.65, 0.62)}

# Sizes per class. Text heights: two headline lines plus the eyebrow, as fractions of the page height.
CLASSES = {
    "iphone": {"eyebrow": 0.038, "headline": 0.088, "top_text": 0.06, "device_top": (0.68, 0.8),
               "device_bottom": (0.42, 0.74), "bottom_headline": 0.955, "bottom_eyebrow": 0.86,
               "zoom": (0.645, 0.93), "hero_back": (0.34, 0.6, 0.64), "hero_front": (0.64, 0.69, 0.72)},
    "android": {"eyebrow": 0.038, "headline": 0.08, "top_text": 0.055, "device_top": (0.69, 0.76),
                "device_bottom": (0.42, 0.7), "bottom_headline": 0.955, "bottom_eyebrow": 0.845,
                "zoom": (0.785, 1.16), "hero_back": (0.34, 0.62, 0.64), "hero_front": (0.64, 0.71, 0.7)},
    "ipad": {"eyebrow": 0.03, "headline": 0.068, "top_text": 0.05, "device_top": (0.665, 0.76),
             "device_bottom": (0.42, 0.7), "bottom_headline": 0.955, "bottom_eyebrow": 0.835,
             "zoom": (0.67, 0.98), "hero_back": (0.36, 0.6, 0.62), "hero_front": (0.62, 0.68, 0.7)},
}
BASE = "iphone"


def style_of(cls, pid):
    return CLASS_STYLES.get(cls, {}).get(pid, STYLES[pid])


def tall_layout(cls, pid):
    """Eyebrow, headline, device and back device of a portrait page; x within the page."""
    c = CLASSES[cls]
    style, tilt = style_of(cls, pid)
    tx, ty = tilt or (0.0, 0.0)
    turn = {"tiltX": tx, "tiltY": ty, "rotation": 0.0}
    top_eyebrow = {"x": 0.5, "y": c["top_text"], "anchorY": "top", "maxWidth": 0.86, "fontSize": c["eyebrow"]}
    top_headline = {"x": 0.5, "y": c["top_text"] + 0.025, "anchorY": "top", "maxWidth": 0.86,
                    "fontSize": c["headline"]}
    layout = {"eyebrow": top_eyebrow, "headline": top_headline, "back": None}
    if style == "hero":
        bx, by, bh = c["hero_back"]
        fx, fy, fh = c["hero_front"]
        layout["back"] = {"x": bx, "y": by, "height": bh, **turn}
        layout["device"] = {"x": fx, "y": fy, "height": fh, **turn}
    elif style == "top":
        y, h = c["device_top"]
        layout["device"] = {"x": 0.5, "y": y, "height": h, **turn}
    elif style == "zoom":
        y, h = c["zoom"]
        layout["device"] = {"x": 0.5, "y": y, "height": h, **turn}
    elif style == "bottom":
        y, h = c["device_bottom"]
        layout["device"] = {"x": 0.5, "y": y, "height": h, **turn}
        layout["eyebrow"] = {**top_eyebrow, "y": c["bottom_eyebrow"], "anchorY": "bottom"}
        layout["headline"] = {**top_headline, "y": c["bottom_headline"], "anchorY": "bottom"}
    else:
        raise ValueError(style)
    return layout


def duo_layout(pid):
    """Landscape: text in one third, the device in the rest, sides alternating over the Duo's visible pages."""
    visible = [p for p, *_ in PAGES if "duo" not in HIDDEN.get(p, [])]
    left = visible.index(pid) % 2 == 0 if pid in visible else True
    tx, dx = (0.19, 0.68) if left else (0.81, 0.32)
    flat = {"tiltX": 0.0, "tiltY": 0.0, "rotation": 0.0}  # turned, the wide device would reach into the text
    if pid in ("printers", "dark"):  # text on top, the open Duo and the closed one (COMPANIONS) below it
        mirrored = pid == "dark"
        return {
            "eyebrow": {"x": 0.5, "y": 0.07, "anchorY": "top", "maxWidth": 0.8, "fontSize": 0.03},
            "headline": {"x": 0.5, "y": 0.1, "anchorY": "top", "maxWidth": 0.8, "fontSize": 0.068},
            "device": {"x": 0.4 if mirrored else 0.6, "y": 0.66, "height": 0.6, "tiltX": 4.0,
                       "tiltY": -14.0 if mirrored else 14.0, "rotation": 0.0},
            "back": None,
        }
    if pid in ("notifications", "webcam"):  # only the closed Duo (COMPANIONS), narrow, so the text gets more room
        return {
            "eyebrow": {"x": 0.27, "y": 0.41, "anchorY": "bottom", "maxWidth": 0.42, "fontSize": 0.03},
            "headline": {"x": 0.27, "y": 0.5, "anchorY": "middle", "maxWidth": 0.42, "fontSize": 0.068},
            "device": None,
            "back": None,
        }
    return {
        "eyebrow": {"x": tx, "y": 0.41, "anchorY": "bottom", "maxWidth": 0.31, "fontSize": 0.03},
        "headline": {"x": tx, "y": 0.5, "anchorY": "middle", "maxWidth": 0.31, "fontSize": 0.068},
        "device": {"x": dx, "y": 0.5, "height": 0.66, **flat},
        "back": None,
    }


def layout(cls, pid):
    result = duo_layout(pid) if cls == "duo" else tall_layout(cls, pid)
    view = COMPANIONS.get(pid) if cls == "duo" else None
    result["companion"] = None if view is None else {"rotation": 0.0, **view[1]}
    return result


ALL_CLASSES = ["iphone", "ipad", "duo", "android"]

# App Store creative assets: (id, width, height, safe area x, y, width, height in px, from App Store Connect's
# creative assets specifications, as in Shotsmith's presets). "universal" serves both the header and search results;
# the other two let Apple use a crop made for that spot. Each is its own class.
ARTWORK = [
    ("appstore-universal", "App Store universal", 5244, 2950, (1921, 660, 1402, 962)),
    ("appstore-header", "App Store header", 3840, 1646, (1097, 493, 1646, 661)),
    ("appstore-search", "App Store search", 3840, 2560, (836, 765, 2168, 1030)),
]
ARTWORK_CLASSES = [a[0] for a in ARTWORK]
ARTWORK_PAGE = len(PAGES)  # panorama index of the artwork page, after the screenshot pages
PHONE_ASPECT = 0.48  # width / height of the 6.9" iPhone frame
# Artwork designs, picked with ARTWORK_DESIGN (or the SHOTSMITH_ARTWORK environment variable to compare them):
#   flank      text in the middle, two phones on each side turned towards it
#   spotlight  text on top, one big phone rising from the bottom edge, two more behind it
#   fan        text on top, a hand of phones fanned out along an arc at the bottom
#   wall       a tilted wall of screens behind a dark vignette, big text in the middle
#   wall_devices  the wall with iPhones, iPads and the iPhone Duo (open and closed) instead of only iPhones
ARTWORK_DESIGN = os.environ.get("SHOTSMITH_ARTWORK", "wall")
EYEBROW = "FOR KLIPPER PRINTERS"
HEADLINE = "All your printers.\n*One app.*"
SCENES = ["overview", "dashboard", "printing", "dashboard_dark", "files", "console", "dashboard_control",
          "lockscreen"]


def safe_box(cls):
    _, _, w, h, (sx, sy, sw, sh) = next(a for a in ARTWORK if a[0] == cls)
    return w, h, sx / w, (sx + sw) / w, sy / h, (sy + sh) / h


def phone(scene, x, y, height, tilt_x=0.0, tilt_y=0.0, rotation=0.0, opacity=0.55):
    return {"type": "device", "x": x, "y": y, "height": height, "rotation": rotation, "tiltX": tilt_x,
            "tiltY": tilt_y, "perspective": 2.5, "shadow": shadow(opacity, 0.03, 0.015), "screenshot": scene}


def words(string, x, y, anchor, width, size, **style):
    return {"type": "text", "text": {"en": string}, "x": x, "y": y, "anchorY": anchor, "maxWidth": width,
            "fit": "shrink", "align": "center", "rotation": 0.0, "fontSize": size, **style}


def ellipse(x, y, width, height, fill, opacity=1.0):
    return {"type": "shape", "shape": "ellipse", "x": x, "y": y, "width": width, "height": height, "rotation": 0.0,
            "cornerRadius": 0.0, "fill": fill, "opacity": opacity}


def eyebrow_text(x, y, anchor, width, size):
    return words(EYEBROW, x, y, anchor, width, size, fontWeight=700, color=ACCENT, lineHeight=1.0)


def cap(cls, headline):
    """Search results' safe area is tall for its width: a headline sized by its height crowds everything else out."""
    return min(headline, 0.08) if cls == "appstore-search" else headline


def text_block(left, right, top, bottom, headline):
    """Eyebrow and two-line headline, centred in the box."""
    mid = (top + bottom) / 2
    return {"eyebrow": eyebrow_text(0.5, mid - headline * 1.1 - 0.01, "bottom", right - left, headline * 0.36),
            "headline": words(HEADLINE, 0.5, mid + headline * 0.05, "middle", right - left, headline)}


def design_flank(cls):
    w, h, left, right, top, bottom = safe_box(cls)
    search = cls == "appstore-search"
    headline = 0.085 if search else min(0.4 * (bottom - top), 0.11)
    phone_h = {"appstore-header": 1.05, "appstore-search": 0.86}.get(cls, 0.92)
    phone_w = phone_h * PHONE_ASPECT * h / w
    gap = -0.07 if search else 0.025  # search's safe area is wide: its phones reach into it
    text_w = right - left + 2 * min(gap, 0.0) - 0.06 * (gap < 0)
    layers = {"glow": ellipse(0.5, (top + bottom) / 2, 1.1, min(1.6, 1.1 * w / h), radial("#2b7ae2bb"))}
    for scene, side, behind in [("dashboard", -1, True), ("dashboard_dark", 1, True),
                                ("overview", -1, False), ("printing", 1, False)]:
        x = (left if side < 0 else right) + side * (gap + phone_w / 2)
        height, y = phone_h, 0.56
        if behind:
            x, height, y = x + side * phone_w * 0.62, height * 0.86, 0.5
        layers[f"phone_{scene}"] = phone(scene, x, y, height, 4.0, side * 18.0, opacity=0.45 if behind else 0.6)
    layers.update(text_block(0.5 - text_w / 2, 0.5 + text_w / 2, top, bottom, headline))
    return layers


def design_spotlight(cls):
    """Text in the upper part of the safe area, the print up close below it, overview and dark dashboard behind."""
    w, h, left, right, top, bottom = safe_box(cls)
    span = bottom - top
    headline = cap(cls, min(0.27 * span, 0.085))
    phone_h = {"appstore-header": 1.5, "appstore-search": 1.25}.get(cls, 1.3)
    phone_w = phone_h * PHONE_ASPECT * h / w
    phone_top = top + span * 0.62
    y = phone_top + phone_h / 2
    layers = {"glow": ellipse(0.5, phone_top + 0.1, 1.0, 0.9 * w / h / 1.6, radial("#2b7ae2cc"))}
    for scene, side in [("overview", -1), ("dashboard_dark", 1)]:
        layers[f"phone_{scene}"] = phone(scene, 0.5 + side * phone_w * 0.78, y + 0.07, phone_h * 0.94,
                                         tilt_x=8.0, rotation=side * 7.0, opacity=0.5)
    layers["phone_printing"] = phone("printing", 0.5, y, phone_h, tilt_x=8.0, opacity=0.65)
    layers["eyebrow"] = eyebrow_text(0.5, top + 0.005, "top", right - left, headline * 0.38)
    layers["headline"] = words(HEADLINE, 0.5, top + headline * 0.38 + 0.03, "top", right - left, headline)
    return layers


def design_fan(cls):
    """A hand of phones on an arc whose centre lies far below the page; the middle one is the print."""
    w, h, left, right, top, bottom = safe_box(cls)
    headline = cap(cls, min(0.36 * (bottom - top), 0.1))
    hp = {"appstore-header": 0.82, "appstore-search": 0.62}.get(cls, 0.66) * h  # phone height, px
    radius = 2.2 * hp
    middle_y = bottom * h + hp * 0.42  # the middle phone's top a little above the safe area's bottom
    centre_y = middle_y + radius
    step = PHONE_ASPECT * hp * 0.82 / radius  # neighbours overlap a little
    count = 7 if cls == "appstore-header" else 5
    order = ["files", "overview", "dashboard", "printing", "dashboard_dark", "console", "dashboard_control"]
    layers = {"glow": ellipse(0.5, bottom, 1.2, 1.1 * w / h / 1.6, radial("#2b7ae2bb"))}
    # Outer phones first, so the middle one is on top.
    for i in sorted(range(7), key=lambda i: -abs(i - 3)):
        if abs(i - 3) > count // 2:
            continue
        angle = (i - 3) * step
        x = (w / 2 + radius * math.sin(angle)) / w
        y = (centre_y - radius * math.cos(angle)) / h
        layers[f"fan_{i}"] = phone(order[i], x, y, hp / h, rotation=math.degrees(angle),
                                   opacity=0.6 if i == 3 else 0.5)
    layers.update(text_block(left, right, top, top + (bottom - top) * 0.62, headline))
    return layers


def design_wall(cls):
    """Screens in a tilted grid filling the page, darkened in the middle under big text."""
    w, h, left, right, top, bottom = safe_box(cls)
    angle = math.radians(-16.0)
    hp = 0.58 * min(h, 2950 * 0.75)  # same phone size in px on every asset, so the wall's density matches
    wp = hp * PHONE_ASPECT
    dx, dy = wp * 1.14, hp * 1.07
    cx, cy = w / 2, h / 2
    layers = {}
    n = 0
    reach = math.hypot(w, h) / 2 + hp
    for col in range(-8, 9):
        for row in range(-5, 6):
            gx = col * dx
            gy = row * dy + (dy * 0.45 if col % 2 else 0.0)
            px = cx + gx * math.cos(angle) - gy * math.sin(angle)
            py = cy + gx * math.sin(angle) + gy * math.cos(angle)
            if not (-wp < px < w + wp and -hp * 0.6 < py < h + hp * 0.6) or math.hypot(px - cx, py - cy) > reach:
                continue
            scene = SCENES[(col * 3 + row) % len(SCENES)]
            layers[f"wall_{col}_{row}"] = phone(scene, px / w, py / h, hp / h, rotation=math.degrees(angle),
                                                opacity=0.35)
    return wall_finish(cls, layers)


def wall_finish(cls, layers):
    """The scrim, the vignette and the text on top of a wall."""
    w, h, left, right, top, bottom = safe_box(cls)
    mid_y = (top + bottom) / 2
    layers["scrim"] = {"type": "shape", "shape": "rect", "x": 0.5, "y": 0.5, "width": 1.0, "height": 1.0,
                       "rotation": 0.0, "cornerRadius": 0.0, "fill": {"type": "solid", "color": NAVY_BOTTOM},
                       "opacity": 0.55}
    vw, vh = (right - left) * 2.1, (bottom - top) * 2.6 * w / h / 1.78
    # The gradient is a circle over the longer side: fade out by the short side, or its edge shows.
    short = min(vw * w, vh * h) / max(vw * w, vh * h)
    layers["vignette"] = ellipse(0.5, mid_y, vw, vh,
                                 {"type": "radial", "centerX": 0.5, "centerY": 0.5, "radius": 0.5,
                                  "stops": [{"offset": 0.0, "color": "#060b18f2"},
                                            {"offset": short * 0.5, "color": "#060b18c8"},
                                            {"offset": short, "color": "#060b1800"},
                                            {"offset": 1.0, "color": "#060b1800"}]})
    layers.update(text_block(left, right, top, bottom, cap(cls, min(0.4 * (bottom - top), 0.115)) * 1.1))
    return layers


# Devices on the mixed wall: frame width / height (from the Shotsmith frames) and how the layer shows it. The
# creative asset targets show the 6.9" iPhone; the others come from the iPad and Duo targets (the closed Duo is the
# Duo target's cover view).
WALL_DEVICES = {
    "iphone": (1470 / 3000, {}),
    "duo_cover": (1574 / 2194, {"targetFrom": "duo-inner", "view": "cover"}),
    "ipad": (2300 / 3000, {"targetFrom": "ipad-13"}),
    "duo": (3093 / 2247, {"targetFrom": "duo-inner"}),
}
# Narrow columns hold phones (and the closed Duo), wide ones iPads and the open Duo, alternating.
WALL_COLUMNS = {"narrow": (1.0, ["iphone", "duo_cover", "iphone"]), "wide": (1.7, ["ipad", "duo"])}
NO_LOCKSCREEN = {"ipad"}  # iPads have no lock screen capture


def design_wall_devices(cls):
    """The wall with every device Mobileraker runs on: iPhones, iPads and the iPhone Duo, open and closed."""
    w, h, *_ = safe_box(cls)
    angle = math.radians(-16.0)
    narrow = 0.49 * 0.55 * min(h, 2950 * 0.75)  # width of a narrow column, px
    gap = narrow * 0.13
    kinds = ["narrow", "wide"]
    reach = math.hypot(w, h) / 2 + narrow * 3
    # Column centres along the wall's x axis, centred on the page.
    cols, u = [], 0.0
    for c in range(0, 14):
        width = WALL_COLUMNS[kinds[c % 2]][0] * narrow
        cols.append((c, u + width / 2, width))
        u += width + gap
    shift = cols[len(cols) // 2][1]
    layers = {}
    n = 0
    for c, u, width in cols:
        u -= shift
        kind = kinds[c % 2]
        cycle = WALL_COLUMNS[kind][1]
        v = -reach - ((c * 0.37) % 1.0) * width * 2.0  # columns start staggered
        k = 0
        while v < reach:
            device = cycle[k % len(cycle)]
            aspect, extra = WALL_DEVICES[device]
            dh = width / aspect
            cv = v + dh / 2
            v += dh + gap
            px = w / 2 + u * math.cos(angle) - cv * math.sin(angle)
            py = h / 2 + u * math.sin(angle) + cv * math.cos(angle)
            k += 1
            if not (-width < px < w + width and -dh * 0.6 < py < h + dh * 0.6):
                continue
            scenes = [s for s in SCENES if not (device in NO_LOCKSCREEN and s == "lockscreen")]
            scene = scenes[(c * 3 + k * 5) % len(scenes)]
            layers[f"mixed_{c}_{k}"] = {**phone(scene, px / w, py / h, dh / h, rotation=math.degrees(angle),
                                                opacity=0.35), **extra}
    return wall_finish(cls, layers)


DESIGNS = {"flank": design_flank, "spotlight": design_spotlight, "fan": design_fan, "wall": design_wall,
           "wall_devices": design_wall_devices}


def artwork_elements():
    """One layer per id any class's design has: props of the first class that has it, overrides for the others,
    hidden for classes without it and for every screenshot class."""
    per_class = {cls: DESIGNS[ARTWORK_DESIGN](cls) for cls in ARTWORK_CLASSES}
    ids = []
    for layers in sorted(per_class.values(), key=len, reverse=True):  # the fullest design sets the stacking order
        ids += [i for i in layers if i not in ids]
    els = []
    for lid in ids:
        having = [c for c in ARTWORK_CLASSES if lid in per_class[c]]
        base = placed(per_class[having[0]][lid], ARTWORK_PAGE)
        overrides = {}
        for cls in ARTWORK_CLASSES:
            if lid not in per_class[cls]:
                overrides[cls] = {"hidden": True}
                continue
            mine = placed(per_class[cls][lid], ARTWORK_PAGE)
            overrides[cls] = {"hidden": False, **{k: v for k, v in mine.items() if base.get(k) != v}}
        els.append({**base, **common(f"art_{lid}", f"Artwork {lid}", overrides), "hidden": True})
    return els


def common(id_, name, overrides=None):
    return {"id": id_, "name": name, "locked": False, "hidden": False, "overrides": overrides or {}}


def shadow(opacity, blur, offset_y):
    return {"color": "#000000", "opacity": opacity, "blur": blur, "offsetX": 0.0, "offsetY": offset_y}


def radial(color_in, color_out="#2b7ae200"):
    # The gradient is a circle over the shape's longer side: fade out well before the ellipse's short edge.
    return {"type": "radial", "centerX": 0.5, "centerY": 0.5, "radius": 0.5,
            "stops": [{"offset": 0.0, "color": color_in}, {"offset": 0.3, "color": color_in[:7] + "55"},
                      {"offset": 0.62, "color": color_out}, {"offset": 1.0, "color": color_out}]}


def placed(props, page):
    """Page-relative x to panorama x."""
    return {**props, "x": page + props["x"]} if props is not None else None


def split(pid, page, key, extra=None):
    """Base props (tall phone) and per-class overrides for one part of a page; a class without it hides the layer."""
    base = placed(layout(BASE, pid)[key], page)
    overrides = {}
    for cls in ALL_CLASSES:
        if cls == BASE:
            continue
        mine = placed(layout(cls, pid)[key], page)
        if base is None:
            diff = {} if mine is None else {"hidden": False, **mine}
        else:
            diff = {"hidden": True} if mine is None else {k: v for k, v in mine.items() if base.get(k) != v}
        diff.update((extra or {}).get(cls, {}))
        if diff:
            overrides[cls] = diff
    return base, overrides


def device(id_, name, scene, pid, page, key, opacity=0.55, scenes=None):
    base, overrides = split(pid, page, key, {c: {"screenshot": s} for c, s in (scenes or {}).items()})
    return {"type": "device", **common(id_, name, overrides), "x": base["x"], "y": base["y"],
            "height": base["height"], "rotation": base["rotation"], "tiltX": base["tiltX"], "tiltY": base["tiltY"],
            "perspective": 2.5, "shadow": shadow(opacity, 0.03, 0.015), "screenshot": scene}


def companion(pid, name, page):
    """The closed Duo (the target's cover view) on this page: hidden for every class but the Duo."""
    _, overrides = split(pid, page, "companion", {"duo": {"view": "cover", "screenshot": COMPANIONS[pid][0]}})
    base = overrides["duo"]
    return {"type": "device", **common(f"companion_{pid}", f"Closed Duo {name}", overrides), "hidden": True,
            "x": base["x"], "y": base["y"], "height": base["height"], "rotation": 0.0, "tiltX": base["tiltX"],
            "tiltY": base["tiltY"], "perspective": 2.5, "shadow": shadow(0.6, 0.03, 0.015),
            "screenshot": base["screenshot"]}


def text(id_, name, string, pid, page, key, **style):
    base, overrides = split(pid, page, key)
    return {"type": "text", **common(id_, name, overrides), "text": {"en": string}, "x": base["x"],
            "y": base["y"], "anchorY": base["anchorY"], "maxWidth": base["maxWidth"], "fit": "shrink",
            "align": "center", "rotation": 0.0, "fontSize": base["fontSize"], **style}


def elements():
    els = [
        {"type": "background", **common("bg", "Midnight"), "scope": "eachSlide",
         "fill": {"type": "linear", "angle": 180.0,
                  "stops": [{"offset": 0.0, "color": NAVY_TOP}, {"offset": 1.0, "color": NAVY_BOTTOM}]}},
        # Dark Mode gets an OLED black page, so it stands apart from the navy ones.
        {"type": "background", **common("bg_dark", "Dark Mode page"), "scope": "slide", "slideId": "dark",
         "fill": {"type": "linear", "angle": 180.0,
                  "stops": [{"offset": 0.0, "color": "#05070d"}, {"offset": 1.0, "color": "#000000"}]}},
        # One wide band of light across the whole panorama ties the pages together.
        {"type": "background", **common("bg_band", "Band"), "scope": "panorama",
         "fill": {"type": "linear", "angle": 100.0,
                  "stops": [{"offset": 0.0, "color": "#2b7ae200"}, {"offset": 0.5, "color": "#2b7ae214"},
                            {"offset": 1.0, "color": "#1fb5c900"}]}},
    ]
    for i, (pid, name, *_rest) in enumerate(PAGES):
        gx, gy = GLOWS[pid]
        dark = pid == "dark"
        els.append({"type": "shape", **common(f"glow_{pid}", f"Glow {name}"), "shape": "ellipse",
                    "x": i + gx, "y": gy, "width": 1.5, "height": 0.6, "rotation": 0.0, "cornerRadius": 0.0,
                    "fill": radial("#7a5cff88" if dark else "#2b7ae2aa" if i % 2 == 0 else "#1fb5c999"),
                    "opacity": 1.0,
                    # The landscape page needs a rounder ellipse, or the fade is cut off at its short edge.
                    "overrides": {"duo": {"width": 0.9, "height": 1.0},
                                  **{c: {"hidden": True} for c in ARTWORK_CLASSES}}})
        els.append({"type": "shape", **common(f"glow2_{pid}", f"Glow 2 {name}"), "shape": "ellipse",
                    "x": i + 1 - gx, "y": 1 - gy, "width": 0.9, "height": 0.3, "rotation": 0.0,
                    "cornerRadius": 0.0, "fill": radial("#7a5cff55", "#7a5cff00"), "opacity": 1.0,
                    "overrides": {"duo": {"width": 0.5, "height": 0.6}}})

    for i, (pid, name, scene, scenes, eyebrow, headline) in enumerate(PAGES):
        if layout(BASE, pid)["back"] is not None:
            # The dark dashboard behind (Android: the print, it has no dark capture).
            els.append(device(f"device_{pid}_back", f"Back {name}", "dashboard_dark", pid, i, "back",
                              opacity=0.45, scenes={"android": "printing"}))
        if pid in COMPANIONS and pid not in COMPANION_IN_FRONT:
            els.append(companion(pid, name, i))
        els.append(device(f"device_{pid}", f"Device {name}", scene, pid, i, "device", scenes=scenes))
        if pid in COMPANIONS and pid in COMPANION_IN_FRONT:
            els.append(companion(pid, name, i))
        els.append(text(f"eyebrow_{pid}", f"Eyebrow {name}", eyebrow, pid, i, "eyebrow",
                        fontWeight=700, color=ACCENT, lineHeight=1.0))
        els.append(text(f"headline_{pid}", f"Headline {name}", headline, pid, i, "headline"))
    return els + artwork_elements()


def target(id_, store, w, h, cls, frame, source, views=None):
    return {"id": id_, "store": store, "size": {"width": w, "height": h}, "class": cls, "frame": frame,
            "screenshots": source, **({"views": views} if views else {})}


DUO_INNER_FRAME = "iphone-duo-night-sky-inner-landscape"
DUO_COVER_FRAME = "iphone-duo-night-sky-outer-portrait"
# The Duo target's cover display (a Shotsmith view), with the captures of tool/store_live.sh -d duo-cover.
VIEW_COVER = {"id": "cover", "name": "Cover display", "frame": DUO_COVER_FRAME, "screenshots": "duo-cover",
              "size": {"width": 1398, "height": 2034}}


def project():
    return {
        "version": 3,  # target views
        "name": "Mobileraker",
        "locales": ["en"],
        "defaultLocale": "en",
        "classes": [{"id": "iphone", "name": "iPhone"}, {"id": "ipad", "name": "iPad"},
                    {"id": "duo", "name": "iPhone Duo"}, {"id": "android", "name": "Android phone"},
                    *({"id": cid, "name": name} for cid, name, *_ in ARTWORK)],
        "targets": [
            target("iphone-6.9", "apple", 1320, 2868, "iphone", "iphone-18-pro-max-black-portrait", "iphone-6.9"),
            # 6.5" has no current simulator: the 6.9" screens, scaled.
            target("iphone-6.5", "apple", 1284, 2778, "iphone", "iphone-18-pro-max-black-portrait", "iphone-6.9"),
            target("iphone-6.3", "apple", 1206, 2622, "iphone", "iphone-18-pro-black-portrait", "iphone-6.3"),
            target("ipad-13", "apple", 2064, 2752, "ipad", "ipad-pro-13-space-black-portrait", "ipad-13"),
            target("duo-inner", "apple", 2853, 2007, "duo", DUO_INNER_FRAME, "duo", [VIEW_COVER]),
            target("android-phone", "google", 1080, 1920, "android", "pixel_9_pro", "android-phone"),
            *({**target(cid, "apple", w, h, cid, "iphone-18-pro-max-black-portrait", "iphone-6.9"), "artwork": True,
               "safeArea": {"x": x, "y": y, "width": sw, "height": sh}}
              for cid, _, w, h, (x, y, sw, sh) in ARTWORK),
        ],
        "screenshots": {"root": "../store_live", "pattern": "{source}/{scene}.png"},
        "fonts": [],
        "slides": [*({"id": pid, "name": name, "hiddenIn": HIDDEN.get(pid, []) + ARTWORK_CLASSES}
                     for pid, name, *_ in PAGES),
                   {"id": "artwork", "name": "Store artwork", "hiddenIn": ALL_CLASSES}],
        "elements": elements(),
        "textStyle": {"fontFamily": "Inter", "fontWeight": 800, "fontSize": 0.088, "lineHeight": 1.08,
                      "color": WHITE, "accentColor": ACCENT},
    }


if __name__ == "__main__":
    out = Path(__file__).with_name("project.json")
    out.write_text(json.dumps(project(), indent=2, ensure_ascii=False) + "\n")
    print(f"wrote {out}")
