#!/usr/bin/env python3
"""Does a frame contain words, or only the shapes where words should be?

Every other check we own compares bytes and structure, so a frame whose text rendered
as solid blocks passes all of them. This one looks at the picture: OCR the frame, and
separately look for runs of one flat colour the size of a label, which is what a glyph
drawn by the test binding's Ahem font looks like - a filled rectangle per character.

    python3 tools/glyph_check.py store/art/current/phone/en/*.png
    python3 tools/glyph_check.py --min-words 5 frame.png

Exit 0 when every frame carries words and no label-shaped flat bar; exit 1 naming the
frame, the word count and the regions, otherwise.

WHAT THIS CATCHES AND WHAT IT DOES NOT. It catches a frame whose text did not render at
all, and a frame carrying a bar where a label belongs. It does NOT catch one label among
many rendering as bars: the frame still returns plenty of words from the rest of the page,
which is exactly how pmpprep's search button shipped as two white bars with the rest of the
page perfect. Catching that needs region-level comparison - OCR each label-sized region and
compare it against the string the app would have drawn - which is a bigger job than this. A frame that legitimately carries no
text (an icon, a feature graphic) is passed with --no-text, which is a claim someone has
to make rather than a default.

Cost, measured on this box with tesseract 4.1.1 at full resolution: 1.2-3.1s per frame,
so 32 frames is roughly 40-100s single-threaded and about a quarter of that with four
workers. The flat-run scan is milliseconds.
"""
import argparse
import os
import re
import subprocess
import sys
import tempfile

from PIL import Image

WORD = re.compile(r"^[^\W\d_]{3,}$")  # a run of letters, at least three


def words_in(path):
    out = tempfile.mktemp()
    try:
        subprocess.run(["tesseract", path, out, "--psm", "6"],
                       check=True, capture_output=True)
        text = open(out + ".txt", encoding="utf-8", errors="replace").read()
    except (OSError, subprocess.CalledProcessError):
        return None
    return [w for w in re.split(r"\s+", text) if WORD.match(w)]


def solid_blocks(path, min_w=120, max_w=700, min_h=40, max_h=110):
    """Bars of one flat colour, surrounded by a different colour on every side.

    A glyph drawn by Ahem is a filled rectangle and adjacent ones merge into a bar;
    text in a real font never produces one. The "surrounded by a different colour"
    test is what keeps a gradient canvas from matching - an earlier version that
    looked for flat runs alone flagged 3,900 regions on every frame, because a
    gradient is locally flat too.
    """
    im = Image.open(path).convert("RGB")
    w, h = im.size
    px = im.load()
    seen, blocks = set(), []
    for y in range(2, h - min_h - 2, 2):
        for x in range(2, w - min_w - 2, 2):
            if (x, y) in seen:
                continue
            c = px[x, y]
            if px[x - 2, y] == c or px[x, y - 2] == c:
                continue
            x2 = x
            while x2 < w and px[x2, y] == c:
                x2 += 1
            y2 = y
            while y2 < h and px[x, y2] == c:
                y2 += 1
            if not (min_w <= x2 - x <= max_w and min_h <= y2 - y <= max_h):
                continue
            # the block must be closed on all four sides by something else
            if (px[min(x2, w - 1), y] != c and px[x, min(y2, h - 1)] != c):
                blocks.append((x, y, x2 - x, y2 - y, c))
                for yy in range(y, min(y2, h), 2):
                    for xx in range(x, min(x2, w), 2):
                        seen.add((xx, yy))
    return blocks


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("frames", nargs="+")
    ap.add_argument("--min-words", type=int, default=8)
    ap.add_argument("--no-text", action="store_true",
                    help="this frame is allowed to carry no words")
    ap.add_argument("--quiet", action="store_true")
    ap.add_argument("--no-blocks", action="store_true",
                    help="word count only; the block scan is not reliable enough to fail on")
    args = ap.parse_args()

    bad = 0
    for path in args.frames:
        if not os.path.exists(path):
            print("MISSING %s" % path)
            bad += 1
            continue
        words = words_in(path)
        runs = [] if args.no_blocks else solid_blocks(path)
        name = os.path.basename(path)
        if words is None:
            print("NO-OCR  %s (tesseract not available)" % name)
            bad += 1
            continue
        ok_words = len(words) >= (0 if args.no_text else args.min_words)
        ok_runs = not runs
        verdict = "PASS" if ok_words and ok_runs else "FAIL"
        if verdict == "FAIL":
            bad += 1
        if not args.quiet or verdict == "FAIL":
            print("%-6s %-28s words=%-3d flat_runs=%d%s"
                  % (verdict, name, len(words), len(runs),
                     "" if not runs else "  first at x=%d y=%d %dx%d rgb%s"
                     % runs[0]))
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
