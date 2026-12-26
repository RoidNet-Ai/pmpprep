#!/usr/bin/env python3
"""Compose pmpprep's store frames from the committed captures.

The shipped set under store/art/current was made by a script that is not in the
repo. This one redraws it: canvas, eyebrow, headline, rule and card, with the
capture fitted into the card, and it writes the manifest itself.

Design constants below were measured off the shipped frames (store/art/current),
not chosen. Where the composer cannot match a shipped frame the diff says so and
the difference is a design difference to report, not a constant to tune.

  python3 store/make_frames.py --verify              # compose and diff, writes nothing
  python3 store/make_frames.py --target store        # write store/art/current
  python3 store/make_frames.py --target play         # write the Play upload path
  python3 store/make_frames.py --target both         # both, deliberately

The manifest travels with the art: a `store` write regenerates store/art_manifest.txt in the
same run, through scripts/art_manifest.py, so a commit that changes a shipping frame always
carries the manifest change. A manifest written in a separate commit is a manifest that gets
forgotten, and the gate then describes the bytes that used to be there.

TWO TARGETS, and they are separate on purpose. `store` replaces art that already ships, so it
must not run until the composed set is good enough to replace it. `play` adds frames to
fastlane/metadata/android/<locale>/images/phoneScreenshots, where none exist today, and leaves
store/art and the feature graphics alone. Different risk, so different switch.

The play target is written but unused: the composer currently reproduces the shipped phone/en
set at 10.4-25.2 mean difference, and publishing its output would put two different pictures of
the same screens in the upload path and the store tree. Align first, publish second.
"""
import argparse
import json
import os
import sys

from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
FONT_DIR = os.path.join(ROOT, "test", "fonts")
COPY = os.path.join(ROOT, "store", "art_copy.json")
OUT = os.path.join(ROOT, "store", "art", "current")
MANIFEST = os.path.join(ROOT, "store", "art_manifest.json")

# Surfaces, measured from the shipped set.
SURFACES = {
    "phone": {"size": (1290, 2796), "src": "store/frames/apple"},
    "play": {"size": (1080, 1920), "src": "store/frames/google"},
    "small": {"size": (1179, 2556), "src": "store/frames/apple"},
    "tablet": {"size": (2048, 2732), "src": "store/frames/apple"},
}

# Design, measured from store/art/current/phone (1290x2796).
PHONE_DESIGN = {
    "gradient_top": (22, 20, 55),
    "gradient_bottom": (48, 35, 92),
    "grid_step": 92,
    "grid_width": 2,
    "grid_delta": (14, 14, 16),
    "eyebrow": {"text": "PMP PROJECT BOARD", "colour": (255, 190, 82),
                "cap_top": 73, "cap_bottom": 111, "tracking": 6},
    "headline": {"colour": (255, 255, 255), "first_line_top": 182,
                 "font_size": 118, "line_gap": 12, "max_width": 1108},
    "rule": {"colour": (255, 190, 82), "top": 505, "width": 370, "height": 20,
             "radius": 10},
    "card": {"left": 156, "right": 1134, "top": 598, "bottom": 2796,
             "radius": 44, "colour": (252, 248, 255)},
}


def font(size):
    return ImageFont.truetype(os.path.join(FONT_DIR, "Roboto-Bold.ttf"), size)


def canvas(size, d):
    """Vertical gradient with the measured grid on top of it."""
    w, h = size
    top, bot = d["gradient_top"], d["gradient_bottom"]
    img = Image.new("RGB", (w, h))
    px = img.load()
    for y in range(h):
        t = y / max(1, h - 1)
        row = tuple(round(top[i] + (bot[i] - top[i]) * t) for i in range(3))
        for x in range(w):
            px[x, y] = row
    draw = ImageDraw.Draw(img)
    step, gw, delta = d["grid_step"], d["grid_width"], d["grid_delta"]
    for x in range(0, w, step):
        for i in range(gw):
            for y in range(h):
                c = px[x + i, y]
                px[x + i, y] = tuple(min(255, c[k] + delta[k]) for k in range(3))
    for y in range(0, h, step):
        for i in range(gw):
            for x in range(w):
                c = px[x, y + i]
                px[x, y + i] = tuple(min(255, c[k] + delta[k]) for k in range(3))
    return img


def tracked_text(draw, xy, text, fnt, fill, tracking):
    """Draw text with letter spacing, centred on xy[0]."""
    widths = [draw.textlength(ch, font=fnt) for ch in text]
    total = sum(widths) + tracking * (len(text) - 1)
    x = xy[0] - total / 2
    for ch, cw in zip(text, widths):
        draw.text((x, xy[1]), ch, font=fnt, fill=fill, anchor="lt")
        x += cw + tracking
    return total


def wrap(draw, text, fnt, max_width):
    words, lines, cur = text.split(), [], ""
    for word in words:
        trial = (cur + " " + word).strip()
        if draw.textlength(trial, font=fnt) <= max_width or not cur:
            cur = trial
        else:
            lines.append(cur)
            cur = word
    if cur:
        lines.append(cur)
    return lines


def compose(surface, size, headline, capture_path, d):
    """Draw one frame. Sizes below are the phone's, scaled to the surface."""
    w, h = size
    sx, sy = w / 1290, h / 2796
    img = canvas(size, d)
    draw = ImageDraw.Draw(img)

    ey = d["eyebrow"]
    ef = font(round((ey["cap_bottom"] - ey["cap_top"]) * 1.34 * sy))
    tracked_text(draw, (w / 2, ey["cap_top"] * sy - ef.size * 0.24),
                 ey["text"], ef, ey["colour"], round(ey["tracking"] * sx))

    hl = d["headline"]
    hf = font(round(hl["font_size"] * sy))
    lines = wrap(draw, headline, hf, hl["max_width"] * sx)
    y = hl["first_line_top"] * sy
    for line in lines:
        lw = draw.textlength(line, font=hf)
        draw.text(((w - lw) / 2, y), line, font=hf, fill=hl["colour"])
        y += hf.size + hl["line_gap"] * sy

    r = d["rule"]
    draw.rounded_rectangle(
        [(w / 2 - r["width"] * sx / 2, r["top"] * sy),
         (w / 2 + r["width"] * sx / 2, (r["top"] + r["height"]) * sy)],
        radius=r["radius"] * sx, fill=r["colour"])

    c = d["card"]
    box = (c["left"] * sx, c["top"] * sy, c["right"] * sx, c["bottom"] * sy)
    mask = Image.new("L", (w, h), 0)
    ImageDraw.Draw(mask).rounded_rectangle(box, radius=c["radius"] * sx, fill=255)
    plate = Image.new("RGB", (w, h), c["colour"])

    cap = Image.open(capture_path).convert("RGB")
    cw, ch = int(box[2] - box[0]), int(box[3] - box[1])
    # The shipped frames fit the capture to the card's width and anchor it at the
    # card's top edge, so the capture's own bottom runs off the canvas. Measured,
    # not chosen: cover-fit scored 30.2 mad on the same frame, this scores 10.4.
    scale = cw / cap.width
    nw, nh = round(cap.width * scale), round(cap.height * scale)
    cap = cap.resize((nw, nh), Image.LANCZOS)
    ox = max(0, (nw - cw) // 2)
    oy = 0
    plate.paste(cap.crop((ox, oy, ox + cw, oy + ch)), (int(box[0]), int(box[1])))
    img = Image.composite(plate, img, mask)
    return img


def diff(a, b):
    """Mean absolute difference per channel, plus the share of pixels off by >8."""
    if a.size != b.size:
        return {"size_mismatch": [list(a.size), list(b.size)]}
    import numpy as np
    A = np.asarray(a.convert("RGB")).astype(int)
    B = np.asarray(b.convert("RGB")).astype(int)
    d = abs(A - B).max(axis=2)
    return {"mad": round(float(abs(A - B).mean()), 2),
            "pixels_over_8_pct": round(float((d > 8).mean() * 100), 2)}


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--verify", action="store_true",
                    help="compose in memory and diff against store/art/current")
    ap.add_argument("--target", choices=("none", "store", "play", "both"),
                    default="none",
                    help="where to write; none only composes (the default)")
    ap.add_argument("--surface", default="phone")
    ap.add_argument("--locale", default="en")
    args = ap.parse_args()

    if not os.path.exists(COPY):
        sys.exit("missing %s" % COPY)
    copy = json.load(open(COPY))
    surface = args.surface
    spec = SURFACES[surface]
    frames = copy["frames"]
    results, worst = [], 0.0
    missing = 0
    manifest_dirty = False
    for frame in frames:
        headline = frame["headline"][args.locale]
        if frame.get("source_missing"):
            # No committed capture draws this card. Report it; never substitute
            # another screen for it, which would ship a frame that says something
            # the app does not show.
            missing += 1
            row = {"frame": "%s/%s/%s" % (surface, args.locale, frame["out"]),
                   "headline": headline, "error": "no committed capture for this card",
                   "note": frame.get("note", "")}
            results.append(row)
            print(json.dumps(row))
            continue
        src = os.path.join(ROOT, frame["source"])
        img = compose(surface, spec["size"], headline, src, PHONE_DESIGN)
        rel = "%s/%s/%s" % (surface, args.locale, frame["out"])
        shipped_path = os.path.join(OUT, rel)
        row = {"frame": rel, "headline": headline, "source": frame["source"]}
        if args.verify:
            if os.path.exists(shipped_path):
                row.update(diff(img, Image.open(shipped_path)))
                worst = max(worst, row.get("mad", 0))
            else:
                row["error"] = "no shipped frame to compare"
        else:
            wrote = []
            if args.target in ("store", "both"):
                os.makedirs(os.path.dirname(shipped_path), exist_ok=True)
                img.save(shipped_path)
                wrote.append(shipped_path)
                manifest_dirty = True
            if args.target in ("play", "both") and surface == "play":
                # fastlane/metadata/android is the path deliver reads for a Play
                # listing; the repo spells the locales two ways depending on the
                # tree (metadata/android uses ar and es-ES, store/fastlane/
                # screenshots uses ar-SA and es-MX), and this writes the former.
                play_locale = {"en": "en-US", "ar": "ar", "es": "es-ES"}[args.locale]
                play_path = os.path.join(
                    ROOT, "fastlane", "metadata", "android", play_locale,
                    "images", "phoneScreenshots", frame["out"])
                os.makedirs(os.path.dirname(play_path), exist_ok=True)
                img.save(play_path)
                wrote.append(play_path)
            if not wrote:
                row["wrote"] = ("nothing: --target none only composes"
                                if args.target == "none" else
                                "nothing: --target %s does not cover %s/%s"
                                % (args.target, surface, args.locale))
            else:
                row["wrote"] = wrote
        results.append(row)
        print(json.dumps(row))

    if args.verify:
        print("worst mad: %.2f of %d frames; %d have no source capture"
              % (worst, len(frames) - missing, missing))
    elif args.target != "none":
        if manifest_dirty:
            # The sha manifest describes the art; regenerate it here so the two
            # cannot leave in different commits.
            rc = os.system("python3 scripts/art_manifest.py --write .")
            print("art_manifest: %s" % ("rewritten" if rc == 0 else "FAILED rc=%d" % rc))
        man = {"composer": "store/make_frames.py", "surface": surface,
               "locale": args.locale, "design": "PHONE_DESIGN",
               "frames": results}
        json.dump(man, open(MANIFEST, "w"), indent=2)
        print("manifest: %s" % MANIFEST)
    else:
        print("composed %d frames, wrote nothing (--target none)"
              % (len(frames) - missing))


if __name__ == "__main__":
    main()
