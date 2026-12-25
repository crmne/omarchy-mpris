#!/usr/bin/env python3
"""Render the README and marketplace images from the plugin's real UI.

scripts/preview/shell.qml shows the real bar widget on a made-up desktop (a
stock theme's wallpaper under a stand-in for the Omarchy bar) and grabs it.
No media player is involved: the plugin's Service.qml is swapped for a
fixture with no MPRIS import, serving a fictional track by a made-up artist
and an abstract cover this script draws. Each run uses a stock Omarchy
theme, generated with Omarchy's own templates into a throwaway HOME, so the
images never show the theme in use here; fonts still come from ~/.config.

Quickshell is scaled to draw at exactly 3x device pixels and the windows are
grabbed directly, so nothing is resampled. It needs a running Wayland
session, since the desktop is a layer-shell surface: it is on screen for a
few seconds and takes no keyboard focus.

    preview.png       the bar on a desktop, with the appearance panel open.
                      The marketplace card shows only a band from the
                      middle, about 2.7 times as wide as it is tall, so the
                      bar and the top of the panel sit in that band, below
                      a title.
    preview-bar.png   the widget alone in several themes and states.

    scripts/render-preview.py [--only hero|bar]... [--keep DIR]
"""

import argparse
import json
import math
import os
from pathlib import Path
import random
import re
import shutil
import subprocess
import sys
import tempfile

from PIL import Image, ImageDraw, ImageFilter, ImageFont


ROOT = Path(__file__).resolve().parent.parent
OMARCHY = Path(os.environ.get("OMARCHY_PATH", "/usr/share/omarchy"))
SHELL = OMARCHY / "shell"
THEMES = OMARCHY / "themes"

HERO_THEME, HERO_WALLPAPER = "retro-82", "1-in-the-groove.webp"
# Each row of preview-bar.png: a theme and the widget's state in it.
BAR_ROWS = [("retro-82", "playing"), ("tokyo-night", "seek"),
            ("gruvbox", "paused"), ("catppuccin-latte", "playing")]
STATE_LABELS = {"playing": "playing", "paused": "paused", "seek": "seek buttons on"}
# The production files the widget loads; Service.qml is the fixture.
PLUGIN_FILES = ["BarWidget.qml", "BarGeometry.js", "ServiceSource.qml", "Bridge.js", "TextLimit.js",
                "Transport.js", "Artwork.qml", "Artwork.js", "bin"]


def monitor_scale():
    monitors = json.loads(subprocess.check_output(["hyprctl", "monitors", "-j"]))
    focused = next((m for m in monitors if m.get("focused")), monitors[0])
    return float(focused["scale"])


def theme_colors(theme):
    colors = {}
    for line in (THEMES / theme / "colors.toml").read_text().splitlines():
        m = re.match(r'\s*([a-z_]+)\s*=\s*"(#[0-9A-Fa-f]{6})"', line)
        if m:
            colors[m.group(1)] = m.group(2)
    return colors


def fake_home(work, theme):
    """A HOME whose current theme is a stock one, rendered from templates."""
    home = Path(tempfile.mkdtemp(prefix=f"home-{theme}.", dir=work))
    state = home / ".local/state/omarchy/current"
    (state / "next-theme").mkdir(parents=True)
    (home / ".config").symlink_to(Path.home() / ".config")
    (home / ".local/share").symlink_to(Path.home() / ".local/share")
    for name in ("colors.toml", "shell.toml"):
        if (THEMES / theme / name).exists():
            shutil.copy(THEMES / theme / name, state / "next-theme" / name)
    subprocess.run([str(OMARCHY / "bin/omarchy-theme-set-templates")], check=True,
                   stdout=subprocess.DEVNULL,
                   env=dict(os.environ, HOME=str(home), OMARCHY_PATH=str(OMARCHY)))
    if (THEMES / theme / "shell.toml").exists():
        shutil.copy(THEMES / theme / "shell.toml", state / "next-theme/shell.toml")
    (state / "next-theme").rename(state / "theme")
    return home


def draw_cover(path, size=600):
    """An abstract, made-up album cover: dusk sky, a low sun, rolling bands."""
    rng = random.Random(7)
    top, bottom = (36, 28, 74), (226, 104, 118)
    sky = Image.new("RGB", (1, size))
    for y in range(size):
        t = (y / size) ** 1.4
        sky.putpixel((0, y), tuple(round(a + (b - a) * t) for a, b in zip(top, bottom)))
    image = sky.resize((size, size)).convert("RGBA")
    glow = Image.new("RGBA", image.size, (0, 0, 0, 0))
    ImageDraw.Draw(glow).ellipse((150, 170, 450, 470), fill=(255, 214, 150, 150))
    image.alpha_composite(glow.filter(ImageFilter.GaussianBlur(60)))
    ImageDraw.Draw(image).ellipse((205, 225, 395, 415), fill=(255, 226, 170, 255))
    bands = [((122, 54, 110), 360, 34), ((84, 36, 92), 410, 28), ((52, 26, 70), 455, 24), ((26, 16, 44), 500, 20)]
    for i, (color, base, amp) in enumerate(bands):
        layer = Image.new("RGBA", image.size, (0, 0, 0, 0))
        phase = rng.uniform(0, math.tau)
        points = [(x, base + amp * math.sin(x / (70 + 25 * i) + phase)) for x in range(0, size + 6, 6)]
        ImageDraw.Draw(layer).polygon(points + [(size, size), (0, size)], fill=color + (255,))
        image.alpha_composite(layer)
    grain = Image.effect_noise(image.size, 18).convert("L")
    image = Image.blend(image.convert("RGB"), Image.merge("RGB", (grain, grain, grain)), 0.04)
    image.save(path)


def plugin_dir(cfg):
    """The plugin as the shell would load it, with the fixture for Service.qml."""
    plugin = cfg / "plugin"
    plugin.mkdir()
    for name in PLUGIN_FILES:
        (plugin / name).symlink_to(ROOT / name)
    shutil.copy(ROOT / "scripts/preview/Service.qml", plugin / "Service.qml")


def run(work, theme, scale, shots, cover, wallpaper=None):
    """Runs the harness once; returns its output directory and geometries."""
    home = fake_home(work, theme)
    cfg = Path(tempfile.mkdtemp(prefix=f"cfg-{theme}-{scale}x.", dir=work))
    (cfg / "Commons").symlink_to(SHELL / "Commons")
    (cfg / "Ui").symlink_to(SHELL / "Ui")
    plugin_dir(cfg)
    (cfg / "shell.qml").write_text((ROOT / "scripts/preview/shell.qml").read_text())
    out = cfg / "out"
    out.mkdir()
    env = dict(os.environ, HOME=str(home), MPRIS_PREVIEW_OUT=str(out),
               MPRIS_PREVIEW_SHOTS=",".join(shots), MPRIS_PREVIEW_COVER=str(cover),
               MPRIS_PREVIEW_WALLPAPER=str(wallpaper or ""),
               QT_SCALE_FACTOR=f"{scale / monitor_scale():.6f}")
    log = subprocess.run(["timeout", "90s", "quickshell", "-p", str(cfg), "--no-color"],
                         env=env, capture_output=True, text=True)
    text = log.stdout + log.stderr
    # A script error in the plugin is a bug even when an image comes out.
    errors = [line for line in text.splitlines()
              if re.search(r"MPRIS-PREVIEW-ERROR|TypeError|ReferenceError|SyntaxError|is not a function|is not defined|not attached to a window|Unable to assign|is not a type", line)]
    if errors:
        sys.exit("QML errors while rendering:\n" + "\n".join(errors))
    geometry = {}
    for line in text.splitlines():
        if "MPRIS-GEOMETRY " in line:
            data = json.loads(line.split("MPRIS-GEOMETRY ", 1)[1])
            geometry[data["name"]] = data
    for shot in shots:
        name = shot.replace(":", "-")
        if not (out / f"{name}.png").exists():
            sys.exit(f"missing {name}.png\n{text}")
    return out, geometry


def font(size, weight="Regular"):
    for family in (f"IBM Plex Sans:style={weight}", f"sans:style={weight}"):
        path = subprocess.check_output(["fc-match", "-f", "%{file}", family], text=True)
        if path:
            return ImageFont.truetype(path, size)


def rgb(hex_):
    return tuple(int(hex_[i:i + 2], 16) for i in (1, 3, 5))


def rounded(image, radius, corners=(True, True, True, True)):
    """Rounds the chosen corners: top left, top right, bottom left, bottom right."""
    w, h = image.size
    big = 4  # drawn large and scaled down, for a smooth edge
    mask = Image.new("L", (w * big, h * big), 255)
    draw = ImageDraw.Draw(mask)
    r = radius * big
    spots = ((0, 0), (w * big - r, 0), (0, h * big - r), (w * big - r, h * big - r))
    for on, (x, y), (cx, cy) in zip(corners, spots, ((r, r), (0, r), (r, 0), (0, 0))):
        if on:
            draw.rectangle((x, y, x + r, y + r), fill=0)
            draw.ellipse((x + cx - r, y + cy - r, x + cx + r, y + cy + r), fill=255)
    image = image.convert("RGBA")
    image.putalpha(mask.resize((w, h), Image.LANCZOS))
    return image


def shadow(canvas, box, radius, blur, opacity):
    layer = Image.new("RGBA", canvas.size, (0, 0, 0, 0))
    ImageDraw.Draw(layer).rounded_rectangle(box, radius, fill=(0, 0, 0, int(255 * opacity)))
    canvas.alpha_composite(layer.filter(ImageFilter.GaussianBlur(blur)))


def hero(work, cover):
    """The bar on a desktop, the appearance panel open beneath it, under a title."""
    wallpaper = THEMES / HERO_THEME / "backgrounds" / HERO_WALLPAPER
    out, geometry = run(work, HERO_THEME, 3, ["desktop:playing"], cover, wallpaper)
    g = geometry["desktop-playing"]
    s = 3
    desk = Image.open(out / "desktop-playing.png").convert("RGBA")
    card = Image.open(out / "desktop-playing-card.png").convert("RGBA")
    desk.alpha_composite(card, (round(g["card"]["x"] * s), round(g["card"]["y"] * s)))

    W, H, left, top = 2560, 1600, 180, 360
    colors = theme_colors(HERO_THEME)
    canvas = Image.open(wallpaper).convert("RGB")
    scale = max(W / canvas.width, H / canvas.height)
    canvas = canvas.resize((round(canvas.width * scale), round(canvas.height * scale)), Image.LANCZOS)
    canvas = canvas.crop(((canvas.width - W) // 2, (canvas.height - H) // 2, (canvas.width - W) // 2 + W, (canvas.height - H) // 2 + H))
    canvas = canvas.filter(ImageFilter.GaussianBlur(40))
    canvas = Image.blend(canvas, Image.new("RGB", (W, H), rgb(colors["background"])), 0.72).convert("RGBA")

    # The screen's top right corner: the right part of the bar and the panel.
    view = desk.crop((desk.width - (W - left), 0, desk.width, H - top))
    view = rounded(view, 30, (True, False, False, False))
    shadow(canvas, (left, top, W + 60, H + 60), 30, 36, 0.55)
    canvas.alpha_composite(view, (left, top))

    draw = ImageDraw.Draw(canvas)
    draw.text((left, 118), "Media Controls + Album Art", font=font(92, "SemiBold"), fill=rgb(colors["foreground"]))
    draw.text((left + 4, 236), "What's playing, its cover and its controls, right in the Omarchy bar.",
              font=font(40), fill=rgb(colors["foreground"]) + (170,))
    return canvas.convert("RGB")


def bar_strip(work, cover):
    """The widget alone in several themes and states, each on its bar."""
    rows = []
    for theme, state in BAR_ROWS:
        out, _ = run(work, theme, 3, [f"bar:{state}"], cover)
        rows.append((theme, state, Image.open(out / f"bar-{state}.png").convert("RGBA"), theme_colors(theme)))
    pad, gap, label_h, inset = 64, 36, 60, 36
    width = max(r[2].width for r in rows) + 2 * pad + 2 * inset
    height = pad + sum(label_h + r[2].height + 2 * 18 for r in rows) + gap * (len(rows) - 1) + pad
    base = theme_colors(HERO_THEME)
    canvas = Image.new("RGBA", (width, height), tuple(max(0, c - 8) for c in rgb(base["background"])) + (255,))
    draw = ImageDraw.Draw(canvas)
    label = font(30)
    y = pad
    for theme, state, image, colors in rows:
        name = theme.replace("-", " ").title()
        draw.text((pad, y), f"{name}, {STATE_LABELS[state]}", font=label, fill=rgb(base["foreground"]) + (190,))
        y += label_h
        bar = Image.new("RGBA", (width - 2 * pad, image.height + 36), rgb(colors["background"]) + (255,))
        bar.alpha_composite(image, (bar.width - image.width - inset, 18))
        canvas.alpha_composite(rounded(bar, 14), (pad, y))
        y += bar.height + gap
    return canvas.convert("RGB")


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--keep", help="keep the work directory here")
    parser.add_argument("--only", choices=["hero", "bar"], action="append")
    args = parser.parse_args()
    work = Path(tempfile.mkdtemp(prefix="mpris-preview."))
    try:
        cover = work / "cover.png"
        draw_cover(cover)
        jobs = {"hero": ("preview.png", hero), "bar": ("preview-bar.png", bar_strip)}
        for key in args.only or jobs:
            name, make = jobs[key]
            image = make(work, cover)
            image.save(ROOT / name, optimize=True)
            print(f"{name}: {image.width}x{image.height}")
    finally:
        if args.keep:
            shutil.copytree(work, args.keep, dirs_exist_ok=True, symlinks=True)
        shutil.rmtree(work)


if __name__ == "__main__":
    main()
