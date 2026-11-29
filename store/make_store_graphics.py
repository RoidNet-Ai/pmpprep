#!/usr/bin/env python3
"""Marketing frames (1080x1920) EN+AR + feature graphic (1024x500)."""
import os, sys
from PIL import Image, ImageDraw, ImageFilter, ImageFont

W, H = 1080, 1920
SH = "/tmp/shots4"
OUT = "/tmp/store/out"
os.makedirs(OUT, exist_ok=True)
NAVY = (8, 36, 94); BLUE = (21, 101, 192); BRIGHT = (41, 139, 255)
AMBER = (255, 191, 59); WHITE = (255, 255, 255); INK = (14, 30, 60)
GREEN = (27, 115, 64)

FONTS = {
    "en": ("/usr/share/fonts/truetype/noto/NotoSans-ExtraBold.ttf", "/usr/share/fonts/truetype/noto/NotoSans-Bold.ttf"),
    "ar": ("/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf", "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"),
}

def F(lang, size, heavy=True):
    return ImageFont.truetype(FONTS[lang][0 if heavy else 1], size)

def bg(top=NAVY, mid=BLUE, bot=BRIGHT):
    img = Image.new("RGB", (W, H)); d = ImageDraw.Draw(img)
    for y in range(H):
        t = y / H
        if t < .55:
            a, b, u = top, mid, t / .55
        else:
            a, b, u = mid, bot, (t - .55) / .45
        d.line([(0, y), (W, y)], fill=tuple(int(a[i] + (b[i] - a[i]) * u) for i in range(3)))
    img = img.convert("RGBA")
    # soft glow behind phone
    g = Image.new("RGBA", (W, H), (0, 0, 0, 0)); gd = ImageDraw.Draw(g)
    gd.ellipse([W / 2 - 520, 700, W / 2 + 520, 1700], fill=(120, 190, 255, 70))
    g = g.filter(ImageFilter.GaussianBlur(120))
    img.alpha_composite(g)
    return img

def fit(d, text, lang, maxw, size):
    while size > 24:
        f = F(lang, size)
        w = d.textbbox((0, 0), text, font=f, direction="rtl" if lang == "ar" else None, language="ar" if lang == "ar" else None)
        if w[2] - w[0] <= maxw: return f
        size -= 4
    return F(lang, size)

def tw(d, text, f, lang):
    b = d.textbbox((0, 0), text, font=f, direction="rtl" if lang == "ar" else None, language="ar" if lang == "ar" else None)
    return b[2] - b[0], b

def draw_center(d, y, text, f, fill, lang, cx=W // 2):
    w, b = tw(d, text, f, lang)
    d.text((cx - w / 2 - b[0], y), text, font=f, fill=fill,
           direction="rtl" if lang == "ar" else None, language="ar" if lang == "ar" else None)

def headline(base, lines, lang, y=96, size=124):
    d = ImageDraw.Draw(base)
    sz = size
    fonts = [fit(d, l, lang, 940, sz) for l in lines]
    sz = min(f.size for f in fonts)
    f = F(lang, sz)
    lh = int(sz * (1.28 if lang == "ar" else 1.1))
    draw_center(d, y, lines[0], f, WHITE, lang)
    draw_center(d, y + lh, lines[1], f, AMBER, lang)
    return y + lh * 2

def shadow_rr(base, box, rad, alpha=120, blur=26, off=(0, 18)):
    sh = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    ImageDraw.Draw(sh).rounded_rectangle([box[0] + off[0], box[1] + off[1], box[2] + off[0], box[3] + off[1]], rad, fill=(0, 10, 40, alpha))
    base.alpha_composite(sh.filter(ImageFilter.GaussianBlur(blur)))

def phone(base, shot, pw=880, py=470, src_top=0, px=None):
    """Screenshot in a dark bezel, cropped by the canvas bottom."""
    s = Image.open(os.path.join(SH, shot)).convert("RGB")
    s = s.crop((0, src_top, s.width, s.height))
    r = pw / s.width
    s = s.resize((pw, int(s.height * r)), Image.LANCZOS)
    px = (W - pw) // 2 if px is None else px
    bz = 18
    outer = [px - bz, py - bz, px + pw + bz, py + s.height + bz + 400]
    shadow_rr(base, outer, 84)
    d = ImageDraw.Draw(base)
    d.rounded_rectangle(outer, 84, fill=(12, 18, 32))
    d.rounded_rectangle([outer[0] + 3, outer[1] + 3, outer[2] - 3, outer[3] - 3], 81, outline=(70, 86, 120), width=3)
    m = Image.new("L", (pw, s.height), 0)
    ImageDraw.Draw(m).rounded_rectangle([0, 0, pw, s.height + 200], 66, fill=255)
    base.paste(s, (px, py), m)
    return px, py

def card(base, x, y, big, small, lang, accent=BLUE, w=None, bigsize=64, smallsize=36, icon=None):
    d = ImageDraw.Draw(base)
    bl = 'en' if not any('\u0600' <= ch <= '\u06ff' for ch in big) else lang   # Latin/number-only big text drawn LTR with the Latin font
    fb, fs = F(bl, bigsize), F(lang, smallsize, heavy=False)
    wb, bb = tw(d, big, fb, bl); ws, bs = tw(d, small, fs, lang)
    pad = 36
    cw = (w or max(wb, ws) + pad * 2)
    ch = bigsize + smallsize + pad * 2 + (14 if lang == "ar" else 6)
    if x <= 0:
        x = 1052 + x - cw  # x=-k means right edge at 1052-k
    box = [x, y, x + cw, y + ch]
    shadow_rr(base, box, 38, alpha=140, blur=22, off=(0, 14))
    d = ImageDraw.Draw(base)
    d.rounded_rectangle(box, 38, fill=WHITE)
    d.rounded_rectangle([x, y + 26, x + 12, y + ch - 26], 6, fill=accent)
    cx = x + cw / 2
    ty = y + pad - 8
    draw_center(d, ty, big, fb, accent, bl, cx=cx)
    draw_center(d, ty + bigsize + (22 if lang == "ar" else 14), small, fs, (60, 72, 96), lang, cx=cx)
    return box

def save(base, name):
    p = os.path.join(OUT, name)
    base.convert("RGB").save(p, "PNG"); print("wrote", p)

T = {
 "en": {
  "h": [("Pass your", "CDL exam"), ("Every answer", "explained"), ("Practice like", "exam day"), ("Track your", "readiness"), ("Real sources.", "Real prep.")],
  "c1": [("190+", "original questions"), ("Class A · B", "and all endorsements")],
  "c2": [("49 CFR §383.91", "official source shown")],
  "c3": [("80% to pass", "like the real test")],
  "c4": [("74%", "accuracy"), ("42/50", "exam passed")],
  "t5": [("190+", "original practice questions"), ("49 CFR · FMCSA", "a source for every answer"), ("Works offline", "no account needed"), ("Class A · B", "plus all endorsements")],
  "note": "Original practice questions. Not official exam questions.",
  "fg1": "Pass your CDL exam", "fg2": "190+ original questions",
 },
 "ar": {
  "h": [("اجتز اختبار", "CDL بثقة"), ("كل إجابة", "مع شرحها"), ("تدرّب كأنه", "يوم الامتحان"), ("تابع", "جاهزيتك"), ("مصادر حقيقية.", "تحضير حقيقي.")],
  "c1": [("190+", "سؤال تدريب أصلي"), ("A · B", "الفئتان وكل الاختصاصات")],
  "c2": [("49 CFR §383.91", "المصدر الرسمي لكل إجابة")],
  "c3": [("80%", "نسبة النجاح مثل الامتحان")],
  "c4": [("74%", "نسبة الدقة"), ("42/50", "اجتزت الامتحان")],
  "t5": [("190+", "سؤال تدريب أصلي"), ("49 CFR · FMCSA", "مصدر لكل إجابة"), ("بدون إنترنت", "ولا حاجة لحساب"), ("A · B", "الفئتان وكل الاختصاصات")],
  "note": "أسئلة تدريب أصلية وليست أسئلة الامتحان الرسمية.",
  "fg1": "اجتز اختبار CDL", "fg2": "190+ سؤال تدريب أصلي",
 },
}

def frames(lang):
    t = T[lang]; sfx = lang
    # 1 hook: home
    b = bg(); headline(b, t["h"][0], lang)
    phone(b, "01_home.png", py=470)
    card(b, 0, 1250, *t["c1"][0], lang, accent=BLUE, bigsize=78)
    save(b, f"{sfx}_1_hook.png")
    # 2 explanation
    b = bg(); headline(b, t["h"][1], lang)
    phone(b, "02_quiz_answered.png", py=450, src_top=285)
    save(b, f"{sfx}_2_explained.png")
    # 3 exam
    b = bg(); headline(b, t["h"][2], lang)
    phone(b, "04_exam.png", py=470, src_top=0)
    card(b, 0, 1330, *t["c3"][0], lang, accent=BLUE, bigsize=70)
    save(b, f"{sfx}_3_exam.png")
    # 4 progress
    b = bg(); headline(b, t["h"][3], lang)
    phone(b, "05_stats.png", py=470, src_top=0)
    card(b, 0, 1180, *t["c4"][0], lang, accent=BLUE, bigsize=78)
    card(b, 0, 1580, *t["c4"][1], lang, accent=GREEN, bigsize=70)
    save(b, f"{sfx}_4_progress.png")
    # 5 trust (no phone): 4 trust tiles
    b = bg(); y = headline(b, t["h"][4], lang)
    d = ImageDraw.Draw(b)
    colors = [BLUE, GREEN, BLUE, GREEN]
    yy = 480
    for (big, small), col in zip(t["t5"], colors):
        box = card(b, 90, yy, big, small, lang, accent=col, w=900, bigsize=92, smallsize=46)
        yy = box[3] + 56
    d = ImageDraw.Draw(b)
    draw_center(d, 1780, t["note"], F(lang, 34, heavy=False), (225, 238, 255), lang)
    save(b, f"{sfx}_5_trust.png")

def feature(lang):
    t = T[lang]
    FW, FH = 1024, 500
    img = Image.new("RGB", (FW, FH)); d = ImageDraw.Draw(img)
    for x in range(FW):
        u = x / FW
        d.line([(x, 0), (x, FH)], fill=tuple(int(NAVY[i] + (BRIGHT[i] - NAVY[i]) * u) for i in range(3)))
    img = img.convert("RGBA")
    # phone on the right (LTR) or left (AR)
    s = Image.open(os.path.join(SH, "02_quiz_answered.png")).convert("RGB").crop((0, 285, 1170, 2532))
    pw = 330; r = pw / s.width; s = s.resize((pw, int(s.height * r)), Image.LANCZOS)
    px = FW - 70 - pw - 14 if lang == "en" else 70 + 14
    py = 60
    layer = Image.new("RGBA", (FW, FH), (0, 0, 0, 0)); ld = ImageDraw.Draw(layer)
    ld.rounded_rectangle([px - 14 + 0, py - 14 + 14, px + pw + 14, py + 900], 54, fill=(0, 10, 40, 150))
    img.alpha_composite(layer.filter(ImageFilter.GaussianBlur(18)))
    d = ImageDraw.Draw(img)
    d.rounded_rectangle([px - 14, py - 14, px + pw + 14, py + 900], 54, fill=(12, 18, 32))
    m = Image.new("L", (pw, s.height), 0); ImageDraw.Draw(m).rounded_rectangle([0, 0, pw, s.height + 100], 40, fill=255)
    img.paste(s, (px, py), m)
    # clip phone overflow below canvas automatically
    d = ImageDraw.Draw(img)
    tx0, tx1 = (60, px - 40) if lang == "en" else (px + pw + 54, FW - 60)
    cx = (tx0 + tx1) / 2; mw = tx1 - tx0
    f1 = fit(d, t["fg1"], lang, mw, 92)
    f2 = fit(d, t["fg2"], lang, mw, 38)
    draw_center(d, 150, t["fg1"], f1, WHITE, lang, cx=cx)
    draw_center(d, 150 + f1.size + 40, t["fg2"], f2, AMBER, lang, cx=cx)
    d.rounded_rectangle([cx - 60, 150 + f1.size + 40 + f2.size + 40, cx + 60, 150 + f1.size + 40 + f2.size + 48], 4, fill=AMBER)
    save(img, f"{lang}_feature_graphic.png")

if __name__ == "__main__":
    for l in ("en", "ar"):
        frames(l); feature(l)
