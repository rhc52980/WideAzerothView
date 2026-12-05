"""Draws the project logo (512x512) and a banner (1280x720). Needs Pillow. Run: python tools/make_art.py"""
from PIL import Image, ImageDraw, ImageFont, ImageFilter
import os
OUT = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "art")
F = "C:/Windows/Fonts/"
def font(n, s): return ImageFont.truetype(F + n, s)

def gradient(w, h, top, bot):
    im = Image.new("RGB", (w, h)); d = ImageDraw.Draw(im)
    for y in range(h):
        t = y / (h - 1)
        d.line([(0, y), (w, y)], fill=tuple(int(top[i] + (bot[i] - top[i]) * t) for i in range(3)))
    return im

def monitor(d, box, fill, edge=(120, 140, 190), r=16, lw=6):
    d.rounded_rectangle(box, r, fill=fill, outline=edge, width=lw)

def scene_game(d, box):
    """The game monitor: sky, mountains, sun."""
    x0, y0, x1, y1 = box; w, h = x1 - x0, y1 - y0
    d.rectangle(box, fill=(26, 40, 78))
    d.ellipse((x0 + w*0.62, y0 + h*0.18, x0 + w*0.62 + w*0.2, y0 + h*0.18 + w*0.2), fill=(255, 196, 92))
    d.polygon([(x0, y1), (x0, y0 + h*0.62), (x0 + w*0.28, y0 + h*0.38), (x0 + w*0.5, y0 + h*0.62),
               (x0 + w*0.72, y0 + h*0.45), (x1, y0 + h*0.68), (x1, y1)], fill=(14, 22, 48))
    d.polygon([(x0, y1), (x0, y0 + h*0.8), (x0 + w*0.35, y0 + h*0.66), (x0 + w*0.7, y0 + h*0.82), (x1, y0 + h*0.74), (x1, y1)], fill=(8, 12, 30))

def panel(d, box, title_w=0.5, accent=(255, 196, 92)):
    d.rounded_rectangle(box, 8, fill=(18, 22, 36), outline=(110, 125, 170), width=3)
    x0, y0, x1, y1 = box
    d.rectangle((x0 + 6, y0 + 6, x0 + 6 + (x1 - x0 - 12) * title_w, y0 + 16), fill=accent)
    for i in range(3):
        yy = y0 + 28 + i * 14
        if yy + 6 < y1 - 6: d.rectangle((x0 + 8, yy, x1 - 8 - i * 12, yy + 6), fill=(60, 72, 108))

def logo(size=512):
    S = 4; W = size * S
    im = gradient(W, W, (24, 30, 58), (10, 12, 26)); d = ImageDraw.Draw(im)
    # two monitors side by side
    mw, mh = int(W*0.40), int(W*0.30); gap = int(W*0.03)
    x0 = (W - (2*mw + gap)) // 2; y0 = int(W*0.20)
    m1 = (x0, y0, x0 + mw, y0 + mh); m2 = (x0 + mw + gap, y0, x0 + 2*mw + gap, y0 + mh)
    monitor(d, m1, (0, 0, 0), lw=10); monitor(d, m2, (14, 18, 32), lw=10)
    scene_game(d, (m1[0]+10, m1[1]+10, m1[2]-10, m1[3]-10))
    pw, ph = int(mw*0.38), int(mh*0.44)
    panel(d, (m2[0] + 30, m2[1] + 30, m2[0] + 30 + pw, m2[1] + 30 + ph))
    panel(d, (m2[2] - 30 - pw, m2[1] + 50 + int(ph*0.1), m2[2] - 30, m2[1] + 50 + int(ph*0.1) + ph), 0.7, (110, 200, 255))
    # stands
    for m in (m1, m2):
        cx = (m[0] + m[2]) // 2
        d.rectangle((cx - 18, m[3], cx + 18, m[3] + int(W*0.04)), fill=(90, 105, 150))
        d.rounded_rectangle((cx - int(W*0.07), m[3] + int(W*0.04), cx + int(W*0.07), m[3] + int(W*0.055)), 6, fill=(90, 105, 150))
    # arrow from game to panels
    ay = y0 + mh + int(W*0.14)
    d.text((W//2, int(W*0.70)), "WideAzeroth", font=font("segoeuib.ttf", int(W*0.115)), fill=(255, 255, 255), anchor="mm")
    d.text((W//2, int(W*0.835)), "for WoW Forever", font=font("seguisb.ttf", int(W*0.058)), fill=(255, 196, 92), anchor="mm")
    d.text((W//2, int(W*0.92)), "game here  \u2022  menus there", font=font("seguisb.ttf", int(W*0.04)), fill=(150, 165, 205), anchor="mm")
    return im.resize((size, size), Image.LANCZOS)

def banner(w=1280, h=720):
    S = 2; W, H = w*S, h*S
    im = gradient(W, H, (22, 28, 54), (8, 10, 22)); d = ImageDraw.Draw(im)
    d.text((W//2, int(H*0.13)), "WideAzeroth for WoW Forever", font=font("segoeuib.ttf", int(H*0.085)), fill=(255, 255, 255), anchor="mm")
    d.text((W//2, int(H*0.235)), "Game on one monitor. Menus, map and chat on the others.", font=font("seguisb.ttf", int(H*0.042)), fill=(255, 196, 92), anchor="mm")
    mw, mh = int(W*0.40), int(H*0.50); gap = int(W*0.02)
    x0 = (W - (2*mw + gap)) // 2; y0 = int(H*0.32)
    m1 = (x0, y0, x0 + mw, y0 + mh); m2 = (x0 + mw + gap, y0, x0 + 2*mw + gap, y0 + mh)
    monitor(d, m1, (0, 0, 0), lw=12); monitor(d, m2, (14, 18, 32), lw=12)
    scene_game(d, (m1[0]+12, m1[1]+12, m1[2]-12, m1[3]-12))
    pw, ph = int(mw*0.30), int(mh*0.42)
    panel(d, (m2[0] + 40, m2[1] + 40, m2[0] + 40 + pw, m2[1] + 40 + ph))
    panel(d, (m2[0] + 40 + pw + 30, m2[1] + 40, m2[0] + 40 + 2*pw + 30, m2[1] + 40 + int(ph*0.75)), 0.6, (110, 200, 255))
    panel(d, (m2[0] + 40, m2[1] + 70 + ph, m2[2] - 40, m2[3] - 40), 0.35, (160, 230, 140))
    d.text((m1[0] + mw//2, m1[3] + int(H*0.05)), "GAME", font=font("segoeuib.ttf", int(H*0.035)), fill=(150, 165, 205), anchor="mm")
    d.text((m2[0] + mw//2, m2[3] + int(H*0.05)), "MENUS  \u2022  MAP  \u2022  CHAT  \u2022  TRACKERS", font=font("segoeuib.ttf", int(H*0.035)), fill=(150, 165, 205), anchor="mm")
    d.text((W//2, int(H*0.96)), "Starts by itself  \u2022  remembers positions  \u2022  any monitor sizes", font=font("seguisb.ttf", int(H*0.032)), fill=(120, 135, 175), anchor="mm")
    return im.resize((w, h), Image.LANCZOS)

os.makedirs(OUT, exist_ok=True)
logo(512).save(os.path.join(OUT, "logo-512.png"))
logo(256).save(os.path.join(OUT, "logo-256.png"))
banner().save(os.path.join(OUT, "banner-1280x720.png"))
print("wrote", OUT)
