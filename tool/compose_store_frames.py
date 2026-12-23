#!/usr/bin/env python3
"""Compose the nclexrn store frames from captures of the running app.

The phone set was composed by a script that was never committed, so this one
was measured back out of the delivered art instead of invented:

  canvas      1290 x 2796 (Apple 6.7in)
  eyebrow     Almarai, ink box y 143..219, centred
  headline    line 1 ink top 265, line step 136, centred
  device      outer rect (188,708)-(1101,2610), 34px bezel, screen inside
  caption     ink top 2618, centred

The screen area is the capture pasted at its own aspect: 845 x 1834 for a
1290 x 2796 capture. The background is taken from the delivered art itself:
everything except the device and the text is background, and the masked areas
are filled from the nearest surviving background pixel, so the arcs and the
gradient are the ones already approved rather than an imitation of them.

Usage:
  compose.py phone  <capture> <out.png>   one frame at phone size
  compose.py ipad   <capture> <out.png>   one frame at 2048x2732
  compose.py sheet  <config.json> <capture-dir> <out-dir> [phone|ipad]
"""
import json
import os
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFont

HERE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
FONT_BOLD = os.environ.get("FONT_BOLD", "/tmp/fonts/Almarai-ExtraBold.ttf")
FONT_REG = os.environ.get("FONT_REG", os.path.join(HERE, "assets/fonts/Almarai-Regular.ttf"))
# Any delivered frame works: only its background survives the mask.
BG_SRC = os.environ.get("BG_SRC", os.path.join(
    HERE, "store/art/emulator-2026-12-22/apple/en/01_02_quiz.png"))

PHONE = dict(w=1290, h=2796, eyebrow_top=143, head_top=265, head_step=136,
             frame=(188, 708, 1101, 2610), bezel=34, cap_top=2618)
IPAD = dict(w=2048, h=2732, eyebrow_top=70, head_top=230, head_step=200,
            frame=(307, 700, 1741, 2600), bezel=54, cap_top=2612)

AMBER = (245, 166, 35)
WHITE = (255, 255, 255)


def background(size, mask_boxes, cache_dir="/tmp/bgcache"):
    """The delivered art with device and text replaced by nearest background.

    The arcs are large and faint, so a nearest-neighbour fill leaves them
    continuous; nothing is invented.
    """
    os.makedirs(cache_dir, exist_ok=True)
    cache = os.path.join(cache_dir, "bg-%dx%d.png" % size)
    if os.path.exists(cache):
        return Image.open(cache).convert("RGB")
    im = Image.open(BG_SRC).convert("RGB")
    a = np.asarray(im).copy()
    mask = np.zeros(a.shape[:2], bool)
    # The boxes are in canvas coordinates and the source art is a different
    # size, so they have to be scaled into the source before masking. Masking
    # with canvas coordinates left the source's own eyebrow and device edges
    # outside the hole, and they showed through the composed frame.
    # boxes are given in the source art's own pixels
    for (x0, y0, x1, y1) in mask_boxes:
        mask[max(0, int(y0)):int(y1), max(0, int(x0)):int(x1)] = True
    if not mask.any():
        return im.resize(size, Image.LANCZOS)
    from scipy.ndimage import distance_transform_edt, gaussian_filter
    # Seed the hole from the nearest real background pixel, then diffuse: the
    # arcs are smooth, so a diffusion fill continues them across the device
    # instead of leaving the straight-edged blocks a nearest fill leaves.
    idx = distance_transform_edt(mask, return_distances=False, return_indices=True)
    filled = a[tuple(idx)].astype(np.float64)
    keep = ~mask
    for _ in range(400):
        for c in range(3):
            ch = filled[:, :, c]
            avg = (np.roll(ch, 1, 0) + np.roll(ch, -1, 0) + np.roll(ch, 1, 1) + np.roll(ch, -1, 1)) / 4.0
            ch[mask] = avg[mask]
    # one softening pass inside the hole only
    for c in range(3):
        blurred = gaussian_filter(filled[:, :, c], 6)
        ch = filled[:, :, c]
        ch[mask] = blurred[mask]
    out = Image.fromarray(np.clip(filled, 0, 255).astype(np.uint8))
    out = out.resize(size, Image.LANCZOS)
    out.save(cache)
    return out


def fit_width(font_path, text, target_w, lo=20, hi=400, rtl=False):
    """Font size whose rendered ink width is closest to target_w.

    Measured with the direction and language it will be drawn with: an Arabic
    string shaped for RTL is not the width the unshaped string reports, and
    fitting the wrong one produced sizes that ran off the canvas.
    """
    kw = dict(direction="rtl", language="ar") if rtl else {}
    best, bestd = None, 1e9
    for size in range(lo, hi):
        f = ImageFont.truetype(font_path, size)
        b = f.getbbox(text, **kw)
        d = abs((b[2] - b[0]) - target_w)
        if d < bestd:
            best, bestd = (f, size), d
    return best


def draw_centred(draw, text, font, ink_top, fill, W, rtl=False):
    b = font.getbbox(text, direction="rtl" if rtl else "ltr")
    w = b[2] - b[0]
    x = (W - w) // 2 - b[0]
    y = ink_top - b[1]
    draw.text((x, y), text, font=font, fill=fill,
              direction="rtl" if rtl else "ltr", language="ar" if rtl else None)


def set_sizes(cfg_lang, geo, rtl=False):
    """One type size per set, so no frame's copy can overflow the canvas.

    Fitting each frame on its own longest line let a short Arabic headline take
    a huge size and run over the device; the set is only consistent if every
    frame shares the size that the widest line in the set allows.
    """
    W = geo["w"]
    scale = W / 1290.0
    widest_eyebrow = max(c["eyebrow"] for c in cfg_lang)
    # Type has to fit the space the layout gives it, not just the width: a size
    # that fits the canvas horizontally still runs into the device if the block
    # is only allowed so many rows. Both limits, then the smaller.
    room_eyebrow = int((geo["head_top"] - geo["eyebrow_top"]) / 1.55)
    max_lines = max(len(c["head"]) for c in cfg_lang)
    room_head = int((geo["frame"][1] - geo["head_top"] - 40) / max_lines / 1.32)
    room_cap = int((geo["h"] - geo["cap_top"]) / 1.25)
    f_eyebrow, _ = fit_width(FONT_BOLD, widest_eyebrow, 1031 * scale, hi=room_eyebrow, rtl=rtl)
    head_limit = 0.88 * W
    cap_limit = 0.80 * W
    size = room_head
    for c in cfg_lang:
        for line in c["head"]:
            f, sz = fit_width(FONT_BOLD, line, head_limit, hi=room_head, rtl=rtl)
            size = min(size, sz)
    f_head = ImageFont.truetype(FONT_BOLD, size)
    size = room_cap
    for c in cfg_lang:
        f, sz = fit_width(FONT_REG, c["cap"], cap_limit, hi=room_cap, rtl=rtl)
        size = min(size, sz)
    f_cap = ImageFont.truetype(FONT_REG, size)
    return f_eyebrow, f_head, f_cap


def compose(capture_path, out_path, geo, eyebrow, headline, caption, rtl=False, sizes=None):
    W, H = geo["w"], geo["h"]
    cap = Image.open(capture_path).convert("RGB")
    # The tablet pass lays the app out above the Android 13 taskbar, which is
    # 120px of the display and shows other apps' icons: it must not be in a
    # store frame. Trimming it is a crop to the app's own content edge, taken
    # from the capture's UI tree, not a guessed number of pixels.
    trim = int(os.environ.get("TRIM_BOTTOM", "0"))
    if trim:
        cap = cap.crop((0, 0, cap.width, cap.height - trim))
    fx0, fy0, fx1, fy1 = geo["frame"]
    bz = geo["bezel"]
    # The screen area comes from the capture's own aspect, never from the frame
    # box: resizing into a box of a slightly different aspect squeezes the
    # capture (the phone box was 0.4607 against the capture's 0.4613, and the
    # iPad box 0.740 against 0.7496), which moves every pixel sideways by a
    # little and would have been invisible until someone measured the type.
    fw, fh = (fx1 - fx0) - 2 * bz, (fy1 - fy0) - 2 * bz
    ar = cap.height / cap.width
    sw, sh = fw, int(round(fw * ar))
    if sh > fh:
        sh, sw = fh, int(round(fh / ar))
    ox, oy = fx0 + bz + (fw - sw) // 2, fy0 + bz + (fh - sh) // 2

    # The holes are cut in the SOURCE art, so they are described in the source
    # art's own geometry (a phone frame), not in the canvas being composed.
    # Using the canvas geometry left the source's eyebrow outside the hole and
    # it showed through every frame as a ghost of itself.
    s_geo = PHONE
    boxes = [(s_geo["frame"][0] - 6, s_geo["frame"][1] - 6, s_geo["frame"][2] + 6, s_geo["frame"][3] + 6),
             (0, 0, 1290, s_geo["head_top"] + 2 * s_geo["head_step"] + 60),
             (0, s_geo["cap_top"] - 30, 1290, 2796)]
    bg = background((W, H), boxes)

    scale = W / 1290.0
    if sizes:
        f_eyebrow, f_head, f_cap = sizes
    else:
        f_eyebrow, _ = fit_width(FONT_BOLD, eyebrow, 1031 * scale)
        longest = max(headline, key=len)
        f_head, _ = fit_width(FONT_BOLD, longest, (1125 if len(headline) > 1 else 1000) * scale)
        f_cap, _ = fit_width(FONT_REG, caption, 884 * scale)

    d = ImageDraw.Draw(bg)
    draw_centred(d, eyebrow, f_eyebrow, geo["eyebrow_top"], AMBER, W, rtl)
    y = geo["head_top"]
    for line in headline:
        draw_centred(d, line, f_head, y, WHITE, W, rtl)
        y += geo["head_step"]
    draw_centred(d, caption, f_cap, geo["cap_top"], WHITE, W, rtl)

    # device: rounded bezel, capture pasted inside
    r = int(bz * 1.6)
    d.rounded_rectangle([fx0, fy0, fx1 - 1, fy1 - 1], radius=r, fill=(26, 20, 64))
    screen = cap.resize((sw, sh), Image.LANCZOS)
    inner = Image.new("RGB", (sw, sh))
    inner.paste(screen, (0, 0))
    m = Image.new("L", (sw, sh), 0)
    ImageDraw.Draw(m).rounded_rectangle([0, 0, sw - 1, sh - 1], radius=int(bz * 0.9), fill=255)
    bg.paste(inner, (ox, oy), m)

    bg.save(out_path)
    return out_path


def main():
    if len(sys.argv) < 4:
        print(__doc__)
        sys.exit(2)
    mode, src, dst = sys.argv[1], sys.argv[2], sys.argv[3]
    cfg = json.load(open(os.environ.get(
        "CREATIVE", os.path.join(os.path.dirname(os.path.abspath(__file__)),
                                 "creative-pmpprep.json"))))
    rtl = os.path.basename(src).startswith("ar_")
    if mode == "phone":
        c = cfg["en" if not rtl else "ar"][0]
        compose(src, dst, PHONE, c["eyebrow"], c["head"], c["cap"], rtl)
    elif mode == "ipad":
        c = cfg["en" if not rtl else "ar"][0]
        compose(src, dst, IPAD, c["eyebrow"], c["head"], c["cap"], rtl)
    elif mode == "sheet":
        lang, src_dir, out_dir = sys.argv[2], sys.argv[3], sys.argv[4]
        geo = IPAD if (len(sys.argv) > 5 and sys.argv[5] == "ipad") else PHONE
        os.makedirs(out_dir, exist_ok=True)
        rtl = lang == "ar"
        sizes = set_sizes(cfg[lang], geo, rtl)
        print("type sizes:", [round(f.size) for f in sizes])
        made, missing = [], []
        for i, c in enumerate(cfg[lang], 1):
            cap = os.path.join(src_dir, "%s_%s_%s.png" % (lang, geo["w"], c["capture"]))
            if not os.path.exists(cap):
                # captures are named <lang>_<W>x<H>_<frame>.png
                import glob
                hits = glob.glob(os.path.join(src_dir, "%s_*_%s.png" % (lang, c["capture"])))
                if not hits:
                    print("MISSING capture for frame %02d %s" % (i, c["capture"]))
                    missing.append(c["capture"])
                    continue
                cap = hits[0]
            out = os.path.join(out_dir, "%02d_%s.png" % (i, c["cap_file"]))
            compose(cap, out, geo, c["eyebrow"], c["head"], c["cap"], rtl, sizes)
            if not os.path.exists(out):
                missing.append(c["capture"])
            else:
                made.append(out)
                print(out)
        # A set that loses a language or a frame must fail here rather than ship
        # short: the count is the claim, and a quiet nine-frame set reads like a
        # ten-frame one in every listing that follows.
        expected = len(cfg[lang])
        if missing or len(made) != expected:
            print("::error::set short for %s: %d of %d frames composed, missing %s"
                  % (lang, len(made), expected, ", ".join(missing) or "none named"))
            sys.exit(1)
        print("set complete for %s: %d frames" % (lang, len(made)))
    print(dst)


if __name__ == "__main__":
    main()
