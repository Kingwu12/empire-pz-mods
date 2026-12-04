#!/usr/bin/env python3
"""Preview images of the Crew economy window (78_CrewEconomyUI.lua), drawn from the layout test's own draw calls.

Runs tests/chores/crewui_test.lua with CREWUI_DUMP, which prints every draw call of each scene (@@SCENE / @@P / @@R /
@@T / @@W lines), and paints the chosen scenes with PIL: a dark game-like backdrop, the window chrome, then each
rect, border, text and widget exactly where the mod placed it. Text uses DejaVu Sans Mono sized so a character is as
wide as the test's measure (Small 7, Medium 9, Large 12 px), so a cut or an overlap in the test is one here too.

  NODE_PATH=$HOME/node_modules python3 tools/dev/crewui_preview.py [out_dir]
  NODE_PATH=$HOME/node_modules python3 tools/dev/crewui_preview.py --planner [out_dir]

--planner draws the "Best jobs" preview (80_CrewPlanner.lua) from tests/chores/crewplanner_test.lua with PLANNER_DUMP
(the same @@ lines) instead.

Not the engine: real fonts are proportional, and the 3D portrait is a drawn stand-in (one image only; the others show
the initials badge the game shows until the 3D picture draws).
"""
import os
import subprocess
import sys

from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
Q = os.path.join(ROOT, "EmpireQoL", "42", "media", "lua", "client")
CW = {"Small": 7, "Medium": 9, "Large": 12}
MONO = "/usr/share/fonts/truetype/dejavu/DejaVuSansMono.ttf"
SANS = "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf"

# scene name -> file name. The portrait shows the initials badge, as the game does until a 3D picture draws; the
# stand-in picture (a whole figure, framed head to feet) is its own image.
PICKS = {
    "crew_1280x800_Medium_demo": "1-crew-1280x800-medium.png",
    "production_1280x800_Medium_demo": "2-economy-1280x800-medium.png",
    "stock_1280x800_Medium_demo": "3-stock-1280x800-medium.png",
    "crew_800x600_Large_demo": "4-crew-800x600-large.png",
    "production_800x600_Large_demo": "5-economy-800x600-large.png",
    "stock_800x600_Large_demo": "6-stock-800x600-large.png",
    "crew_1280x800_Small_demo": "7-crew-1280x800-small.png",
    "production_1280x800_Small_demo": "8-economy-1280x800-small.png",
    "crew_1280x800_Medium_hard": "9-crew-long-names-1280x800-medium.png",
    "production_1280x800_Medium_hard": "10-economy-long-names.png",
    "stock_1280x800_Medium_hard": "11-stock-long-names.png",
    "production_800x600_Large_hard": "12-economy-long-names-800x600-large.png",
    "production_1280x800_Medium_hard_end": "13-economy-long-names-scrolled-to-the-end.png",
    "production_1280x800_Medium_off": "14-economy-chains-off.png",
    "production_1280x800_Medium_error": "15-economy-chains-error.png",
    "crew_1280x800_Medium_nocrew": "16-crew-empty.png",
    "stock_1280x800_Medium_nocrew": "17-stock-empty.png",
    "crew_800x600_Large_hard": "19-crew-long-names-800x600-large.png",
    "crew_800x600_Medium_hard": "20-crew-long-names-800x600-medium.png",
    "crew_800x600_Small_hard": "21-crew-long-names-800x600-small.png",
    "stock_800x600_Large_hard": "22-stock-long-names-800x600-large.png",
    "stock_800x600_Small_hard": "23-stock-long-names-800x600-small.png",
    "production_800x600_Medium_hard": "24-economy-long-names-800x600-medium.png",
    "production_800x600_Large_error": "25-economy-chains-error-800x600-large.png",
    "crew_800x600_Large_nocrew": "26-crew-empty-800x600-large.png",
    "crew_1920x1080_Medium_demo_fix": "29-crew-refusal-button-1920x1080-medium.png",
    "crew_800x600_Large_demo_fix": "30-crew-refusal-button-800x600-large.png",
    "production_1920x1080_Medium_demo": "31-economy-1920x1080-medium.png",
    # the Economy tab (84's ledger): empty, a small base, King's case (20 crew, 9 here, 30 goods: 10; at full HD: 35), a
    # good's detail, the stopped chains, large text (at full HD: 32), every good shown
    "production_1280x800_Medium_nocrew": "e1-economy-empty-1280x800-medium.png",
    "production_1920x1080_Medium_demo_detail": "e4-economy-detail-plank-1920x1080-medium.png",
    "production_800x600_Large_demo_detail": "e5-economy-detail-egg-800x600-large.png",
    "production_800x600_Large_demo_stopped": "e6-economy-stopped-chains-800x600-large.png",
    "production_1280x800_Medium_hard_all": "e8-economy-show-all-scrolled-1280x800-medium.png",
    "production_1280x800_Medium_hard_detail": "e9-economy-detail-long-name-1280x800-medium.png",
    "production_800x600_Small_demo": "e10-economy-800x600-small.png",
    "production_1920x1080_Large_demo": "32-economy-1920x1080-large.png",
    "production_1920x1080_Medium_hard": "35-economy-long-names-1920x1080-medium.png",
    "production_800x600_Medium_hard_message": "36-economy-answer-800x600-medium.png",
    "production_1280x800_Medium_demo_kcal": "e11-economy-realistic-hunger-1280x800-medium.png",
    "production_1280x800_Medium_demo_cans": "e12-economy-cans-need-an-opener-1280x800-medium.png",
    "hands_1280x800_Medium_demo_cans": "37b-hands-off-cans-need-an-opener.png",
    "hands_1280x800_Medium_demo": "37-hands-off-1280x800-medium.png",
    "hands_800x600_Large_hard": "38-hands-off-long-names-800x600-large.png",
    "hands_800x600_Large_hard_end": "39-hands-off-long-names-scrolled-to-the-end.png",
    "hands_1280x800_Medium_nocrew": "40-hands-off-no-crew.png",
    # realistic water (84_CrewThirst, 2 Dec 2026): the red water card under the food card, the Water line under the
    # Food line at large text, the taps line and tile, the Economy tab's Water row (one figure: 8 crew x 2 l = 16 l)
    "hands_1280x800_Medium_demo_water": "w1-hands-off-water-card-1280x800-medium.png",
    "hands_800x600_Large_demo_waterline": "w2-hands-off-water-line-800x600-large.png",
    "hands_1280x800_Medium_demo_taps": "w3-hands-off-taps-1280x800-medium.png",
    "production_1280x800_Medium_demo_water": "w4-economy-water-litres-1280x800-medium.png",
    # slaughter (86_CrewSlaughter, 2 Dec 2026): the knife and butcher hook to-dos, the Slaughter line at the end of the pens
    "hands_1280x800_Medium_demo_slaughter": "s1-hands-off-slaughter-1280x800-medium.png",
    "hands_800x600_Large_demo_slaughter": "s2-hands-off-slaughter-800x600-large.png",
    # the Work areas tab (1 Dec 2026): no base, a base, long names, every kind, the worker pick, Delete asking, answers
    "areas_1280x800_Medium_nocrew": "41-areas-no-base.png",
    "areas_1280x800_Medium_demo": "42-areas-1280x800-medium.png",
    "areas_1280x800_Medium_hard": "43-areas-long-names-clear.png",
    "areas_1280x800_Medium_hard_pick": "44-areas-long-names-who-works-it.png",
    "areas_1280x800_Medium_hard_pickEnd": "45-areas-who-works-it-scrolled-to-the-end.png",
    "areas_1280x800_Medium_hard_plant": "46-areas-plant.png",
    "areas_1280x800_Medium_hard_yard": "47-areas-wood-yard.png",
    "areas_1280x800_Medium_hard_fish": "48-areas-fishing.png",
    "areas_1280x800_Medium_hard_farm": "49-areas-farm.png",
    "areas_1280x800_Medium_hard_pen": "50-areas-pens.png",
    "areas_1280x800_Medium_hard_water": "51-areas-water.png",
    "areas_1280x800_Medium_hard_armed": "52-areas-delete-asks.png",
    "areas_1280x800_Medium_hard_message": "53-areas-long-answer.png",
    "areas_1280x800_Medium_hard_base3": "54-areas-empty-base.png",
    "areas_1280x800_Medium_demo_pick": "55-areas-who-works-it.png",
    "areas_1280x800_Medium_error": "56-areas-error.png",
    "areas_800x600_Large_demo": "57-areas-800x600-large.png",
    "areas_800x600_Large_hard": "58-areas-long-names-800x600-large.png",
    "areas_800x600_Large_hard_pick": "59-areas-who-works-it-800x600-large.png",
    "areas_800x600_Large_nocrew": "60-areas-no-base-800x600-large.png",
    "areas_800x600_Large_hard_fish": "61-areas-fishing-800x600-large.png",
    "areas_800x600_Large_demo_pen": "62-areas-pens-800x600-large.png",
    # a member not back at their post after five tries (82, 2 Dec 2026): why, what to do, Bring here
    "crew_1920x1080_Medium_demo_stuck": "s1-crew-not-back-bring-here-1920x1080-medium.png",
    "crew_800x600_Large_demo_stuck": "s2-crew-not-back-bring-here-800x600-large.png",
    "crew_1280x800_Small_demo_stuck": "s3-crew-not-back-bring-here-1280x800-small.png",
}
# crops of her profile panel
# Best jobs (--planner): scene name -> file name
PLANNER_PICKS = {
    "planner_1280x800_Medium_busy": "p1-busy-1280x800-medium.png",
    "planner_1280x800_Medium_busy_end": "p2-busy-1280x800-medium-no-change.png",
    "planner_1920x1080_Small_busy": "p3-busy-1920x1080-small.png",
    "planner_1280x800_Medium_todo": "p4-todo-1280x800-medium.png",
    "planner_1920x1080_Large_busy": "p5-busy-1920x1080-large.png",
    "planner_600x440_Medium_busy": "p6-busy-600x440-medium-more-below.png",
    "planner_600x440_Large_busy_end": "p7-busy-600x440-large-scrolled.png",
    "planner_1280x800_Small_few": "p8-two-members-1280x800-small.png",
    "planner_1920x1080_Mediumx2_busy": "p9-busy-1920x1080-medium-2x-font.png",
    "planner_1920x1080_Largex2_busy": "p10-busy-1920x1080-large-2x-font.png",
    "planner_1280x800_Largex2_busy": "p11-busy-1280x800-large-2x-font.png",
    "planner_1280x800_Smallx2_todo": "p12-todo-1280x800-small-2x-font.png",
    "planner_1920x1080_Largex2_busy_end": "p13-busy-1920x1080-large-2x-font-scrolled.png",
}

DETAILS = [
    ("crew_1280x800_Medium_demo", "18-detail-panel-medium.png"),
    ("crew_800x600_Large_demo", "27-detail-panel-800x600-large.png"),
    ("crew_1280x800_Medium_demo_portrait", "28-detail-portrait-stand-in.png"),
    ("crew_1280x800_Large_demo_stuck", "s4-detail-not-back-1280x800-large.png"),
]


def run_dump(planner=False):
    env = dict(os.environ)
    env.setdefault("NODE_PATH", os.path.expanduser("~/node_modules"))
    cmd = ["node", os.path.join(ROOT, "tests", "chores", "runner.js"), os.path.join(Q, "78_CrewEconomyUI.lua"),
           os.path.join(ROOT, "tests", "chores", "crewui_test.lua"), os.path.join(Q, "76_CrewEconomy.lua"),
           os.path.join(Q, "63_CrewAutoJobs.lua"), os.path.join(ROOT, "tests", "chores", "npccrew_standin.lua"),
           os.path.join(Q, "84_CrewLedger.lua"), "CREWUI_DUMP"]
    if planner:
        cmd = ["node", os.path.join(ROOT, "tests", "chores", "runner.js"), os.path.join(Q, "80_CrewPlanner.lua"),
               os.path.join(ROOT, "tests", "chores", "crewplanner_test.lua"), os.path.join(Q, "63_CrewAutoJobs.lua"),
               os.path.join(Q, "76_CrewEconomy.lua"), os.path.join(Q, "78_CrewEconomyUI.lua"), "PLANNER_DUMP"]
    out = subprocess.run(cmd, cwd=ROOT, env=env, capture_output=True, text=True, check=False).stdout
    scenes, cur = {}, None
    for line in out.splitlines():
        if line.startswith("@@SCENE "):
            _, name, w, h, th = line.split(" ", 4)
            cur = {"w": int(w), "h": int(h), "th": int(th), "ops": [], "panels": {}}
            scenes[name] = cur
        elif cur is None:
            continue
        elif line.startswith("@@P "):
            _, pn, x, y, w, h = line.split(" ", 5)
            cur["panels"][pn] = (int(x), int(y), int(w), int(h))
        elif line.startswith(("@@R ", "@@T ", "@@W ")):
            cur["ops"].append(line)
    return scenes


_fonts = {}


def font(key):
    # "Large*2": the game's font size option at 2x (the test measures every glyph twice as wide and tall)
    if key not in _fonts:
        base, _, scale = key.partition("*")
        cw = CW.get(base, 7) * (int(scale) if scale else 1)
        size = 8
        while ImageFont.truetype(MONO, size + 1).getlength("M") <= cw + 0.01:
            size += 1
        # fractional size that gives the exact advance
        f = ImageFont.truetype(MONO, size)
        adv = f.getlength("M")
        _fonts[key] = ImageFont.truetype(MONO, size * cw / adv) if adv else f
    return _fonts[key]


def rgba(r, g, b, a):
    return (int(max(0, min(1, r)) * 255), int(max(0, min(1, g)) * 255), int(max(0, min(1, b)) * 255), int(max(0, min(1, a)) * 255))


def paint(scene, title="Crew economy"):
    W, H, th = scene["w"], scene["h"], scene["th"]
    img = Image.new("RGBA", (W, H), (38, 44, 36, 255))
    bg = ImageDraw.Draw(img)
    for i in range(0, W + H, 28):            # a dim floor pattern under the window, like the game world behind it
        bg.line([(i, 0), (i - H, H)], fill=(44, 51, 41, 255), width=10)
    layer = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    d.rectangle([0, 0, W - 1, H - 1], fill=(0, 0, 0, 204))                       # the window background (vanilla 0.8)
    d.rectangle([0, 0, W - 1, th - 1], fill=(40, 40, 40, 255))                    # title bar
    tf = ImageFont.truetype(SANS, 12)
    tw = d.textlength(title, font=tf)
    d.text(((W - tw) / 2, 1), title, font=tf, fill=(230, 230, 230, 255))
    d.rectangle([W - th + 2, 2, W - 3, th - 3], outline=(160, 160, 160, 255))    # close box
    d.line([(W - th + 5, 5), (W - 6, th - 6)], fill=(200, 200, 200, 255))
    d.line([(W - 6, 5), (W - th + 5, th - 6)], fill=(200, 200, 200, 255))
    d.rectangle([0, 0, W - 1, H - 1], outline=(100, 100, 100, 255))
    for i in range(3):                                                             # resize corner
        d.line([(W - 4 - i * 4, H - 2), (W - 2, H - 4 - i * 4)], fill=(120, 120, 120, 255))
    img = Image.alpha_composite(img, layer)
    for op in scene["ops"]:
        layer = Image.new("RGBA", (W, H), (0, 0, 0, 0))
        d = ImageDraw.Draw(layer)
        if op.startswith("@@R "):
            _, kind, x, y, w, h, r, g, b, a = op.split(" ")
            x, y, w, h = int(x), int(y), int(w), int(h)
            col = rgba(float(r), float(g), float(b), float(a))
            if kind == "rect":
                d.rectangle([x, y, x + w - 1, y + h - 1], fill=col)
            else:
                d.rectangle([x, y, x + w - 1, y + h - 1], outline=col)
        elif op.startswith("@@T "):
            parts = op.split(" ", 8)
            x, y, fk = int(parts[1]), int(parts[2]), parts[3]
            r, g, b, a = (float(v) for v in parts[4:8])
            text = parts[8] if len(parts) > 8 else ""
            d.text((x, y), text, font=font(fk), fill=rgba(r, g, b, a))
        elif op.startswith("@@W "):
            parts = op.split(" ", 6)
            wt, x, y, w, h = parts[1], int(parts[2]), int(parts[3]), int(parts[4]), int(parts[5])
            text = parts[6] if len(parts) > 6 else ""
            if wt == "button":
                # the title is a @@T line after this one
                d.rectangle([x, y, x + w - 1, y + h - 1], fill=(60, 60, 60, 230), outline=(140, 140, 140, 255))
            elif wt == "combo":
                d.rectangle([x, y, x + w - 1, y + h - 1], fill=(25, 25, 25, 240), outline=(140, 140, 140, 255))
                fk = "Small" if h < 24 else ("Medium" if h < 32 else "Large")
                f = font(fk)
                aw = h
                avail = w - aw - 8
                s = text
                while s and d.textlength(s, font=f) > avail:
                    s = s[:-1]
                if s != text and len(s) > 3:
                    s = s[:-3] + "..."
                d.text((x + 4, y + (h - CW[fk] * 1.9) / 2), s, font=f, fill=(220, 220, 220, 255))
                cx, cy = x + w - aw / 2, y + h / 2
                d.polygon([(cx - 4, cy - 2), (cx + 4, cy - 2), (cx, cy + 3)], fill=(200, 200, 200, 255))
            elif wt == "entry":
                d.rectangle([x, y, x + w - 1, y + h - 1], fill=(15, 15, 15, 240), outline=(140, 140, 140, 255))
                fk = "Small" if h < 24 else ("Medium" if h < 32 else "Large")
                d.text((x + 4, y + (h - CW[fk] * 1.9) / 2), text, font=font(fk), fill=(220, 220, 220, 255))
            elif wt in ("portrait", "model"):
                # a stand-in for the 3D model: one whole figure, head to feet, inside the box
                d.rectangle([x, y, x + w - 1, y + h - 1], fill=(28, 30, 34, 255))
                u = h / 10.0
                cx = x + w / 2
                top = y + u * 0.6
                skin, shirt, trousers, boots = (176, 140, 112, 255), (78, 98, 76, 255), (58, 62, 74, 255), (40, 36, 32, 255)
                d.ellipse([cx - u * 0.55, top, cx + u * 0.55, top + u * 1.2], fill=skin)                      # head
                d.rectangle([cx - u * 0.2, top + u * 1.15, cx + u * 0.2, top + u * 1.45], fill=skin)            # neck
                d.rounded_rectangle([cx - u * 0.95, top + u * 1.4, cx + u * 0.95, top + u * 4.6], u * 0.3, fill=shirt)
                d.rounded_rectangle([cx - u * 1.35, top + u * 1.55, cx - u * 0.98, top + u * 4.4], u * 0.18, fill=shirt)
                d.rounded_rectangle([cx + u * 0.98, top + u * 1.55, cx + u * 1.35, top + u * 4.4], u * 0.18, fill=shirt)
                d.ellipse([cx - u * 1.36, top + u * 4.3, cx - u * 0.97, top + u * 4.7], fill=skin)            # hands
                d.ellipse([cx + u * 0.97, top + u * 4.3, cx + u * 1.36, top + u * 4.7], fill=skin)
                d.rectangle([cx - u * 0.9, top + u * 4.5, cx - u * 0.06, top + u * 8.2], fill=trousers)        # legs
                d.rectangle([cx + u * 0.06, top + u * 4.5, cx + u * 0.9, top + u * 8.2], fill=trousers)
                d.rounded_rectangle([cx - u * 1.0, top + u * 8.1, cx - u * 0.04, top + u * 8.7], u * 0.15, fill=boots)
                d.rounded_rectangle([cx + u * 0.04, top + u * 8.1, cx + u * 1.0, top + u * 8.7], u * 0.15, fill=boots)
        img = Image.alpha_composite(img, layer)
    return img.convert("RGB")


def main():
    args = [a for a in sys.argv[1:] if a != "--planner"]
    planner = "--planner" in sys.argv[1:]
    out_dir = args[0] if args else os.path.join(ROOT, "ui-previews")
    os.makedirs(out_dir, exist_ok=True)
    scenes = run_dump(planner)
    if not scenes:
        sys.exit("no scenes dumped: is fengari on NODE_PATH?")
    written = []
    if planner:
        for name, fname in PLANNER_PICKS.items():
            if name not in scenes:
                print("missing scene", name)
                continue
            path = os.path.join(out_dir, fname)
            paint(scenes[name], title="Best jobs").save(path)
            written.append(path)
        for p in written:
            print(p)
        return
    for name, fname in PICKS.items():
        if name not in scenes:
            print("missing scene", name)
            continue
        path = os.path.join(out_dir, fname)
        paint(scenes[name]).save(path)
        written.append(path)
    for name, fname in DETAILS:
        if name in scenes and "detail" in scenes[name]["panels"]:
            x, y, w, h = scenes[name]["panels"]["detail"]
            path = os.path.join(out_dir, fname)
            paint(scenes[name]).crop((x - 4, y - 4, x + w + 4, y + h + 4)).save(path)
            written.append(path)
        else:
            print("missing scene", name)
    for p in written:
        print(p)


if __name__ == "__main__":
    main()
