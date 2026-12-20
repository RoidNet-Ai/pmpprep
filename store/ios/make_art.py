#!/usr/bin/env python3
"""Re-cut the App Store product-page header and search-results art from art.json.

    python3 store/ios/make_art.py            # every locale declared in art.json
    python3 store/ios/make_art.py en ar      # only these locales

art.json is the app's own copy plus the raw capture each locale shows:

    name      {lang: str}      the store name, drawn whole (never cut)
    tagline   {lang: str}
    claims    {lang: [str]}    three short chips; a claim that states a price,
                               a discount or the word "free" is refused
    captures  {lang: {path, raw}}  a device capture with no bezel and no
                               marketing headline of its own; `raw` must be true
    fonts     {bold: {lang: path}, regular: {lang: path}}
    icon      path or null
    bg        [top, bottom]    arc/accent/tagline_colour as before

Why this file exists: the header and search images were cut once by hand, so a
count that changed in the app left the image saying the old number and a name
that grew ran off the canvas. Both shipped. The copy and the numbers now live in
art.json and every line is measured before it is drawn, so the name is fitted to
the canvas, the device is placed whole, and a claim that states a price or a
free tier stops the render instead of reaching a store.
"""
import json
import os
import re
import sys

from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), '..', '..'))
ART = os.path.join(ROOT, 'store', 'ios', 'art.json')
OUT = os.path.join(ROOT, 'store', 'ios')

HEADER = (3840, 1646)
SEARCH = (3840, 2560)

BANNED = ('free', 'gratis', 'gratuit', 'ücretsiz', 'ucretsiz', 'مجاني', 'مجانا',
          'مجانًا', 'خصم', 'سعر', 'discount', 'price', '%', 'off')

ARABIC = re.compile(r'[\u0600-\u06FF\u0750-\u077F\u08A0-\u08FF\uFB50-\uFDFF\uFE70-\uFEFF]')


def fail(msg):
    print('REFUSED: ' + msg)
    sys.exit(1)


def colour(value, fallback=None):
    if value is None:
        return fallback
    return tuple(int(value[i:i + 2], 16) for i in (1, 3, 5))


def font(path, size):
    full = path if os.path.isabs(path) else os.path.join(ROOT, path)
    if not os.path.exists(full):
        fail('font missing: ' + full)
    return ImageFont.truetype(full, size)


def segments(text):
    """Split a line where the Arabic face runs out: at Latin letters only.

    Digits and punctuation stay in the Arabic run, so the line is shaped once
    and its width is the width the shaper reports.
    """
    out = []
    for ch in text:
        is_latin = not ARABIC.match(ch)
        if out and out[-1][1] == is_latin:
            out[-1][0] += ch
        else:
            out.append([ch, is_latin])
    return [(s, a) for s, a in out]


def run_width(draw, text, is_latin, f_ar, f_lat):
    f = f_lat if is_latin else f_ar
    return draw.textlength(text, font=f,
                           direction=None if is_latin else 'rtl',
                           language=None if is_latin else 'ar')


def line_width(draw, text, f_ar, f_lat):
    return sum(run_width(draw, s, a, f_ar, f_lat) for s, a in segments(text))


def draw_line(draw, edge_x, y, text, f_ar, f_lat, fill, rtl):
    """Draw one line from its leading edge: left for LTR, right for RTL."""
    if rtl:
        cursor = edge_x
        for seg, is_latin in segments(text):
            f = f_lat if is_latin else f_ar
            w = run_width(draw, seg, is_latin, f_ar, f_lat)
            draw.text((cursor - w, y), seg, font=f, fill=fill, anchor='la',
                      direction=None if is_latin else 'rtl',
                      language=None if is_latin else 'ar')
            cursor -= w
    else:
        cursor = edge_x
        for seg, is_latin in segments(text):
            f = f_lat if is_latin else f_ar
            w = run_width(draw, seg, is_latin, f_ar, f_lat)
            draw.text((cursor, y), seg, font=f, fill=fill, anchor='la',
                      direction=None if is_latin else 'rtl',
                      language=None if is_latin else 'ar')
            cursor += w


def wrap(draw, text, f_ar, f_lat, max_w):
    words = text.split()
    lines, line = [], ''
    for word in words:
        trial = (line + ' ' + word).strip()
        if line_width(draw, trial, f_ar, f_lat) <= max_w or not line:
            line = trial
        else:
            lines.append(line)
            line = word
    if line:
        lines.append(line)
    for item in lines:
        if line_width(draw, item, f_ar, f_lat) > max_w:
            fail('a word does not fit the canvas: ' + item)
    return lines


def fit(draw, text, f_ar, f_lat, max_w, size, min_size=40, max_lines=1):
    """Largest size at which the line fits max_w in at most max_lines lines."""
    while size >= min_size:
        f_ar = f_ar(size)
        f_lat = f_lat(size)
        if len(wrap(draw, text, f_ar, f_lat, max_w)) <= max_lines:
            return f_ar, f_lat
        size -= 4
    fail('text does not fit even at %dpx: %s' % (min_size, text))


def gradient(size, top, bottom):
    img = Image.new('RGB', size)
    d = ImageDraw.Draw(img)
    w, h = size
    for y in range(h):
        t = y / max(h - 1, 1)
        d.line([(0, y), (w, y)],
               fill=tuple(int(top[i] + (bottom[i] - top[i]) * t) for i in range(3)))
    return img


def arc(img, accent):
    w, h = img.size
    layer = Image.new('RGBA', (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    for i, r in enumerate((int(w * 0.42), int(w * 0.52))):
        d.arc([-r, int(h * 0.15), r, int(h * 0.15) + 2 * r], 300, 40,
              fill=accent + (46 - i * 14,), width=6)
    img.alpha_composite(layer)


def device(canvas, capture_path, x, y, width):
    """One bezel, one screen, bleeding off the bottom edge only."""
    shot = Image.open(capture_path).convert('RGB')
    ratio = shot.height / shot.width
    if ratio < 1.8:
        fail('capture is not a phone screen (h/w %.2f): %s' % (ratio, capture_path))
    pad = 26
    inner_w = width - pad * 2
    inner_h = int(inner_w * ratio)
    shot = shot.resize((inner_w, inner_h), Image.LANCZOS)
    bezel = Image.new('RGBA', (width, inner_h + pad * 2), (10, 12, 16, 255))
    mask = Image.new('L', bezel.size, 0)
    ImageDraw.Draw(mask).rounded_rectangle([0, 0, bezel.width - 1, bezel.height - 1],
                                           radius=78, fill=255)
    canvas.paste(bezel, (x, y), mask)
    canvas.paste(shot, (x + pad, y + pad))


def render(kind, cfg, lang):
    W, H = HEADER if kind == 'header' else SEARCH
    rtl = lang == 'ar'
    bg_top = colour(cfg['bg'][0])
    bg_bottom = colour(cfg['bg'][1])
    accent = colour(cfg.get('arc'), (255, 255, 255))
    accent_word = colour(cfg.get('accent'), accent)
    tag_colour = colour(cfg.get('tagline_colour'), (235, 235, 235))

    img = gradient((W, H), bg_top, bg_bottom).convert('RGBA')
    arc(img, accent)
    d = ImageDraw.Draw(img)

    margin = int(W * 0.052)
    copy_w = int(W * 0.50)
    bold_path = cfg['fonts']['bold'].get(lang) or cfg['fonts']['bold']['en']
    regular_path = cfg['fonts']['regular'].get(lang) or cfg['fonts']['regular']['en']
    # Latin letters come from the Latin face: the Arabic face carries no A-Z.
    latin_bold_path = cfg['fonts']['bold'].get('en', bold_path)
    latin_regular_path = cfg['fonts']['regular'].get('en', regular_path)

    def bold(size):
        return font(bold_path, size)

    def regular(size):
        return font(regular_path, size)

    def bold_lat(size):
        return font(latin_bold_path, size)

    def regular_lat(size):
        return font(latin_regular_path, size)

    dev_w = int(W * 0.315)
    dev_x = W - dev_w - int(W * 0.045) if not rtl else int(W * 0.045)
    dev_y = int(H * 0.10)
    device(img, cfg['captures'][lang]['path'], dev_x, dev_y, dev_w)

    text_x = margin if not rtl else W - margin
    y = int(H * 0.075)

    icon_path = cfg.get('icon')
    if icon_path:
        icon_file = os.path.join(ROOT, icon_path)
        if os.path.exists(icon_file):
            s = int(W * 0.085)
            icon = Image.open(icon_file).convert('RGBA').resize((s, s), Image.LANCZOS)
            mask = Image.new('L', (s, s), 0)
            ImageDraw.Draw(mask).rounded_rectangle([0, 0, s, s], radius=int(s * 0.23), fill=255)
            img.paste(icon, (text_x if not rtl else text_x - s, y), mask)
            y += s + int(H * 0.035)

    name = cfg['name'][lang]
    nf_ar, nf_lat = fit(d, name, bold, bold_lat, copy_w, int(W * 0.042), max_lines=2)
    for line in wrap(d, name, nf_ar, nf_lat, copy_w):
        draw_line(d, text_x, y, line, nf_ar, nf_lat, (255, 255, 255), rtl)
        y += int(nf_ar.size * 1.24)

    y += int(H * 0.014)
    tag = cfg['tagline'][lang]
    tf_ar, tf_lat = fit(d, tag, regular, regular_lat, copy_w, int(W * 0.019), max_lines=2)
    for line in wrap(d, tag, tf_ar, tf_lat, copy_w):
        draw_line(d, text_x, y, line, tf_ar, tf_lat, tag_colour, rtl)
        y += int(tf_ar.size * 1.36)

    y += int(H * 0.042)
    claims = cfg['claims'][lang]
    for claim in claims:
        low = claim.lower()
        if any(word in low for word in BANNED):
            fail('%s: claim states a price, discount or free tier: %s' % (lang, claim))

    if kind == 'header':
        chip_ar = bold(int(W * 0.0155))
        chip_lat = bold_lat(int(W * 0.0155))
        pad_x, pad_y, gap = int(W * 0.016), int(W * 0.011), int(W * 0.008)
        limit = copy_w + int(W * 0.05)
        rows, row, row_w = [], [], 0
        for claim in claims:
            cw = int(line_width(d, claim, chip_ar, chip_lat)) + pad_x * 2
            if row and row_w + gap + cw > limit:
                rows.append(row)
                row, row_w = [], 0
            row.append((claim, cw))
            row_w += cw + (gap if len(row) > 1 else 0)
        if row:
            rows.append(row)
        for row in rows:
            row_h = chip_ar.size + pad_y * 2
            cursor = text_x
            for claim, cw in row:
                box = ([cursor, y, cursor + cw, y + row_h] if not rtl else
                       [cursor - cw, y, cursor, y + row_h])
                d.rounded_rectangle(box, radius=row_h // 2, outline=(255, 255, 255, 140), width=3)
                edge = box[0] + pad_x if not rtl else box[2] - pad_x
                draw_line(d, edge, y + pad_y, claim, chip_ar, chip_lat,
                          (255, 255, 255), rtl)
                cursor = cursor + cw + gap if not rtl else cursor - cw - gap
            y += row_h + gap
        if y > H * 0.96:
            fail('the copy runs past the canvas; shorten a claim or the tagline')
    else:
        bullet_ar = bold(int(W * 0.021))
        bullet_lat = bold_lat(int(W * 0.021))
        r = int(W * 0.0055)
        for claim in claims:
            cy = y + bullet_ar.size // 2
            cx = text_x + r if not rtl else text_x - r
            d.ellipse([cx - r, cy - r, cx + r, cy + r], fill=accent_word)
            tx = text_x + 2 * r + int(W * 0.012) if not rtl else text_x - 2 * r - int(W * 0.012)
            draw_line(d, tx, y, claim, bullet_ar, bullet_lat, (255, 255, 255), rtl)
            y += int(bullet_ar.size * 1.85)

    path = os.path.join(OUT, kind, '%s_%s.png' % (kind, lang))
    os.makedirs(os.path.dirname(path), exist_ok=True)
    img.convert('RGB').save(path, 'PNG', compress_level=3)
    print('%s  %dx%d' % (path, W, H))


def main():
    with open(ART, encoding='utf-8') as fh:
        cfg = json.load(fh)
    wanted = sys.argv[1:] or sorted(cfg['captures'])
    if not wanted:
        fail('no capture is declared in art.json, so nothing can be cut')
    for lang in wanted:
        capture = cfg['captures'].get(lang)
        if not capture:
            print('%s: no capture declared, skipped' % lang)
            continue
        if not capture.get('raw'):
            fail('%s: the capture is a composed frame, not a raw screen: %s'
                 % (lang, capture.get('path')))
        capture['path'] = os.path.join(ROOT, capture['path'])
        if not os.path.exists(capture['path']):
            fail('%s: capture missing: %s' % (lang, capture['path']))
        for kind in ('header', 'search'):
            render(kind, cfg, lang)


if __name__ == '__main__':
    main()
