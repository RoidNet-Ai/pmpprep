#!/usr/bin/env python3
"""Marketing frames from real app renders (test/screenshots/<lang>/NN_*.png).
Google Play: 1080x1920 x8 per language. Apple: 1290x2796 x10 per language.
Usage: python3 store/make_frames.py   (run flutter screenshot test first)
Headlines: 2-4 words, no ranking/price/download/"free"/"new" claims."""
import os
from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = os.path.join(ROOT, "test", "screenshots")
OUT = os.path.join(ROOT, "store", "frames")
NAVY, BLUE, BRIGHT = (13, 20, 50), (26, 35, 126), (63, 81, 181)
AMBER, WHITE = (255, 202, 40), (255, 255, 255)
FONT = {
    "en": "/usr/share/fonts/truetype/noto/NotoSans-ExtraBold.ttf",
    "ar": "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf",
}
SCREENS = ["01_home", "02_quiz", "04_exam", "05_stats", "06_practice",
           "07_dark_quiz", "08_dark_home", "09_search", "10_settings", "11_daily"]
# Quiz screens are tall: fit the whole screen so the explanation and source show.
FIT = {"02_quiz", "07_dark_quiz", "11_daily"}
# (line 1 white, line 2 amber)
HEAD = {
    "en": {"01_home": ("Know Your", "Readiness"), "02_quiz": ("Full Rationales", "Every Question"), "04_exam": ("180-Question", "Mock Exams"), "05_stats": ("Track Your", "Progress"), "06_practice": ("Practice", "Your Way"), "07_dark_quiz": ("Study In", "Dark Mode"), "08_dark_home": ("Light Or", "Dark"), "09_search": ("Search Any", "Topic"), "10_settings": ("Daily Study", "Reminders"), "11_daily": ("Question Of", "The Day")},
    "ar": {"01_home": ("اعرف", "جاهزيتك"), "02_quiz": ("مبررات كاملة", "لكل سؤال"), "04_exam": ("اختبارات", "بوقت محدد"), "05_stats": ("تابع", "تقدمك"), "06_practice": ("تدرّب", "بطريقتك"), "07_dark_quiz": ("ادرس في", "الوضع الداكن"), "08_dark_home": ("فاتح", "أو داكن"), "09_search": ("ابحث في", "أي موضوع"), "10_settings": ("تذكير", "يومي"), "11_daily": ("سؤال", "اليوم")},
}
GOOGLE = ["01_home", "02_quiz", "04_exam", "05_stats",
          "06_practice", "07_dark_quiz", "11_daily", "10_settings"]


def gradient(W, H):
    img = Image.new("RGB", (W, H)); d = ImageDraw.Draw(img)
    for y in range(H):
        t = y / H
        a, b, u = (NAVY, BLUE, t / .55) if t < .55 else (BLUE, BRIGHT, (t - .55) / .45)
        d.line([(0, y), (W, y)], fill=tuple(int(a[i] + (b[i] - a[i]) * u) for i in range(3)))
    return img.convert("RGBA")


def text_w(d, t, f, lang):
    b = d.textbbox((0, 0), t, font=f, direction="rtl" if lang == "ar" else None,
                   language="ar" if lang == "ar" else None)
    return b[2] - b[0], b


def frame(lang, name, W, H, path):
    base = gradient(W, H); d = ImageDraw.Draw(base)
    l1, l2 = HEAD[lang][name]
    size = int(W * 0.115)
    while size > 30:
        f = ImageFont.truetype(FONT[lang], size)
        if max(text_w(d, l1, f, lang)[0], text_w(d, l2, f, lang)[0]) <= W * 0.88: break
        size -= 4
    lh = int(size * (1.35 if lang == "ar" else 1.15))
    y = int(H * 0.05)
    for i, (t, col) in enumerate(((l1, WHITE), (l2, AMBER))):
        w, b = text_w(d, t, f, lang)
        d.text((W / 2 - w / 2 - b[0], y + i * lh), t, font=f, fill=col,
               direction="rtl" if lang == "ar" else None, language="ar" if lang == "ar" else None)
    top = y + 2 * lh + int(H * 0.04)
    bz = int(W * 0.016)
    pw = int(W * 0.80)
    if name in FIT:
        pw = int((H - top - bz) * 1170 / 2532)
    s = Image.open(os.path.join(SRC, lang, name + ".png")).convert("RGB")
    s = s.resize((pw, int(s.height * pw / s.width)), Image.LANCZOS)
    px = (W - pw) // 2
    # shadow
    sh = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    ImageDraw.Draw(sh).rounded_rectangle([px - bz, top - bz + 20, px + pw + bz, H + 200], int(W * .07), fill=(0, 10, 40, 130))
    base.alpha_composite(sh.filter(ImageFilter.GaussianBlur(26)))
    d = ImageDraw.Draw(base)
    d.rounded_rectangle([px - bz, top - bz, px + pw + bz, H + 200], int(W * .07), fill=(14, 20, 36))
    mask = Image.new("L", s.size, 0)
    ImageDraw.Draw(mask).rounded_rectangle([0, 0, s.width, s.height + 200], int(W * .055), fill=255)
    base.paste(s, (px, top), mask)
    os.makedirs(os.path.dirname(path), exist_ok=True)
    base.convert("RGB").save(path, optimize=True)


for lang in ("en", "ar"):
    for i, n in enumerate(GOOGLE, 1):
        frame(lang, n, 1080, 1920, f"{OUT}/google/{lang}/{i:02d}_{n[3:]}.png")
    for i, n in enumerate(SCREENS, 1):
        frame(lang, n, 1290, 2796, f"{OUT}/apple/{lang}/{i:02d}_{n[3:]}.png")
print("done")


# ---- Google Play feature graphic 1024x500 (per language) ----
FG_TEXT = {
    "en": ("PMP Exam Prep 2027", "Practice questions with sources"),
    "ar": ("PMP 2027", "أسئلة تدريب مع مصادرها"),
}
def feature(lang, path):
    W, H = 1024, 500
    base = gradient(W, H); d = ImageDraw.Draw(base)
    icon = Image.open(os.path.join(ROOT, "assets", "icon", "icon.png")).convert("RGBA").resize((110, 110))
    m = Image.new("L", (110, 110), 0); ImageDraw.Draw(m).rounded_rectangle([0, 0, 110, 110], 24, fill=255)
    rtl = lang == "ar"
    tx = W - 60 if rtl else 60
    size1 = 64 if lang != "es" else 58
    f1 = ImageFont.truetype(FONT[lang], size1)
    while size1 > 34 and text_w(d, FG_TEXT[lang][0], f1, lang)[0] > 560:
        size1 -= 2
        f1 = ImageFont.truetype(FONT[lang], size1)
    f2 = ImageFont.truetype(FONT[lang], 34)
    for txt, f, y, col in ((FG_TEXT[lang][0], f1, 220, WHITE), (FG_TEXT[lang][1], f2, 320, AMBER)):
        w, b = text_w(d, txt, f, lang)
        x = tx - w - b[0] if rtl else tx - b[0]
        d.text((x, y), txt, font=f, fill=col, direction="rtl" if rtl else None, language="ar" if rtl else None)
    base.paste(icon, (W - 60 - 110 if rtl else 60, 70), m)
    s = Image.open(os.path.join(SRC, lang, "01_home.png")).convert("RGB")
    pw = 300; s = s.resize((pw, int(s.height * pw / s.width)), Image.LANCZOS)
    px = 60 if rtl else W - pw - 70; top = 60; bz = 8
    d.rounded_rectangle([px - bz, top - bz, px + pw + bz, H + 300], 36, fill=(14, 20, 36))
    mk = Image.new("L", s.size, 0); ImageDraw.Draw(mk).rounded_rectangle([0, 0, s.width, s.height + 300], 28, fill=255)
    base.paste(s, (px, top), mk)
    os.makedirs(os.path.dirname(path), exist_ok=True)
    base.convert("RGB").save(path)

for lang in ("en", "ar"):
    feature(lang, f"{OUT}/google/{lang}/feature_graphic.png")
