#!/usr/bin/env python3
"""Store frames for pmpprep, composed from captures of the running app.

Every screen here is a capture from tool/emulator_screens.sh. Nothing is drawn
from a widget test, which is what the review refused.

Sizes, per the issue: 10 iPhone frames at 1290x2796, the same 10 at 1179x2556,
10 iPad frames at 2048x2732, 8 phone frames at 1080x1920. The feature graphic,
icon, header and search image are the designed assets already in the repo and
are copied, not regenerated.

Usage:
  CAPTURES=<dir> python3 store/make_store_frames.py
"""
import glob
import os
import shutil
import sys

from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CAPTURES = os.environ.get("CAPTURES", "build/store-captures")
OUT = os.path.join(ROOT, "store", "art", "new")

# The board's own palette: a dark violet project board with amber accents.
BG_TOP = (22, 15, 46)
BG_BOT = (46, 27, 91)
VIOLET = (124, 92, 255)
AMBER = (255, 191, 59)
WHITE = (255, 255, 255)
SOFT = (203, 194, 232)
BEZEL = (12, 9, 24)

FONT_EN = "/usr/share/fonts/truetype/noto/NotoSans-ExtraBold.ttf"
FONT_EN_R = "/usr/share/fonts/truetype/noto/NotoSans-Medium.ttf"
FONT_AR = "/usr/share/fonts/truetype/noto/NotoNaskhArabic-Bold.ttf"
FONT_AR_R = "/usr/share/fonts/truetype/noto/NotoNaskhArabic-Regular.ttf"
FONT_ES = FONT_EN
FONT_ES_R = FONT_EN_R

# The ten frames, in the order the issue fixes: board first, then a question
# with its rationale, the 180 mock, practice by domain, the weakest area, stats,
# search, the daily plan, dark mode, settings.
SCREENS = [
    ("01_board", ["01_board"]),
    ("02_question", ["02_question"]),
    ("03_explanation", ["04_explanation"]),
    ("04_mock", ["05_mock"]),
    ("05_practice", ["06_practice"]),
    ("06_weak", ["07_weak"]),
    ("07_stats", ["08_stats"]),
    ("08_search", ["09_search"]),
    ("09_daily", ["10_daily"]),
    ("10_dark", ["11_dark"]),
]

# Copy is per screen and per language. No counts are written here: the numbers a
# reader checks - questions answered, the domain tallies, the free allowance -
# are in the capture, where the app computed them.
COPY = {
    "en": [
        ("Your exam, as a board", "Every domain on one timeline"),
        ("A question, then why", "The rationale for every option"),
        ("A full 180-question mock", "The clock you sit on exam day"),
        ("Practice by domain", "Only what you have not mastered"),
        ("Your weakest area first", "Named, with the accuracy behind it"),
        ("Readiness, measured", "An estimate, and it says so"),
        ("Find any question", "Search and bookmarks"),
        ("A daily plan", "A goal you set, and a streak"),
        ("Dark by default", "Easy on the eyes at night"),
        ("English, Arabic, Spanish", "Questions in English, always"),
    ],
    "ar": [
        ("اختبارك لوحة مشروع", "كل مجال على خط زمني واحد"),
        ("سؤال، ثم السبب", "شرح لكل خيار"),
        ("محاكاة كاملة بـ180 سؤالًا", "بنفس وقت يوم الاختبار"),
        ("تدريب حسب المجال", "فقط ما لم تتقنه بعد"),
        ("أضعف مجال أولًا", "مسمّى، مع نسبة الدقة"),
        ("جاهزية مقاسة", "تقدير، ويقول ذلك"),
        ("ابحث عن أي سؤال", "بحث ومحفوظات"),
        ("خطة يومية", "هدف تضبطه، وسلسلة أيام"),
        ("داكن افتراضيًا", "أريح للعين ليلًا"),
        ("الإنجليزية والعربية والإسبانية", "الأسئلة بالإنجليزية دائمًا"),
    ],
    "es": [
        ("Tu examen, como un tablero", "Cada dominio en una línea"),
        ("Una pregunta, y el porqué", "La razón de cada opción"),
        ("Simulacro completo de 180", "Con el reloj del día del examen"),
        ("Práctica por dominio", "Solo lo que no dominas"),
        ("Tu área más débil primero", "Con nombre y precisión"),
        ("Preparación medida", "Una estimación, y lo dice"),
        ("Encuentra cualquier pregunta", "Búsqueda y guardadas"),
        ("Un plan diario", "Una meta y una racha"),
        ("Oscuro por defecto", "Descansa la vista de noche"),
        ("Inglés, árabe y español", "Las preguntas, siempre en inglés"),
    ],
}

# The width a size is composed from. An iPad frame is built from a capture shot
# on a device reporting 800dp wide, never from a phone capture in a bigger
# canvas: that substitution is what the review refused for another app.
SIZES = [
    ("iphone", (1290, 2796), 10, "phone"),
    ("iphone-small", (1179, 2556), 10, "phone"),
    ("ipad", (2048, 2732), 10, "tablet"),
    ("play", (1080, 1920), 8, "phone"),
]


def font(lang, size, heavy=True):
    if lang == "ar":
        return ImageFont.truetype(FONT_AR if heavy else FONT_AR_R, size)
    if lang == "es":
        return ImageFont.truetype(FONT_ES if heavy else FONT_ES_R, size)
    return ImageFont.truetype(FONT_EN if heavy else FONT_EN_R, size)


def background(W, H, seed=0):
    img = Image.new("RGB", (W, H))
    d = ImageDraw.Draw(img)
    for y in range(H):
        t = y / max(1, H - 1)
        d.line([(0, y), (W, y)], fill=tuple(
            int(BG_TOP[i] + (BG_BOT[i] - BG_TOP[i]) * t) for i in range(3)))
    img = img.convert("RGBA")
    glow = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    gd = ImageDraw.Draw(glow)
    cx = W // 2
    gd.ellipse([cx - W * 0.45, H * 0.42, cx + W * 0.45, H * 0.95],
               fill=(VIOLET[0], VIOLET[1], VIOLET[2], 70))
    img.alpha_composite(glow.filter(ImageFilter.GaussianBlur(W // 12)))
    return img


def draw_line(d, cx, y, text, f, fill, lang, anchor="ma"):
    rtl = lang == "ar"
    d.text((cx, y), text, font=f, fill=fill, anchor=anchor,
           align="center", direction="rtl" if rtl else "ltr",
           language="ar" if rtl else ("es" if lang == "es" else "en"))


def device(canvas, screen, cx, top, width):
    """The capture, whole, in a bezel of its own aspect."""
    W, H = canvas.size
    aspect = screen.width / screen.height
    tablet = aspect > 0.55
    bez = max(6, int(width * (0.012 if tablet else 0.018)))
    inner_w = width - 2 * bez
    inner_h = int(inner_w * screen.height / screen.width)
    outer_h = inner_h + 2 * bez
    rad = int(width * (0.045 if tablet else 0.11))

    shadow = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    sd = ImageDraw.Draw(shadow)
    dy = int(width * 0.02)
    sd.rounded_rectangle([cx - width // 2, top + dy, cx + width // 2,
                          top + outer_h + dy], radius=rad, fill=(0, 0, 0, 160))
    canvas.alpha_composite(shadow.filter(
        ImageFilter.GaussianBlur(max(6, int(width * 0.035)))))

    d = ImageDraw.Draw(canvas, "RGBA")
    d.rounded_rectangle([cx - width // 2, top, cx + width // 2, top + outer_h],
                        radius=rad, fill=BEZEL + (255,))
    scr = screen.convert("RGB").resize((inner_w, inner_h), Image.LANCZOS)
    mask = Image.new("L", (inner_w, inner_h), 0)
    ImageDraw.Draw(mask).rounded_rectangle(
        [0, 0, inner_w, inner_h], radius=max(4, rad - bez), fill=255)
    canvas.paste(scr, (cx - width // 2 + bez, top + bez), mask)
    return outer_h


def frame(W, H, headline, sub, screen, lang):
    s = W / 1290.0
    im = background(W, H)
    d = ImageDraw.Draw(im, "RGBA")
    cx = W // 2

    size = int(96 * s)
    f = font(lang, size)
    # shrink the headline until it fits the width it is given
    while size > 40 * s:
        w = d.textlength(headline, font=f)
        if w <= W * 0.88:
            break
        size -= int(4 * s)
        f = font(lang, size)
    draw_line(d, cx, int(120 * s), headline, f, WHITE, lang)
    sub_f = font(lang, int(42 * s), heavy=False)
    draw_line(d, cx, int(120 * s) + int(size * 1.45), sub, sub_f, SOFT, lang)

    top = int(120 * s) + int(size * 1.45) + int(120 * s)
    avail = H - top - int(40 * s)
    aspect = screen.width / screen.height
    dev_w = int(min(W * 0.9, avail * aspect))
    bez = max(6, int(dev_w * (0.012 if aspect > 0.55 else 0.018)))
    dev_h = int(dev_w * screen.height / screen.width + 2 * bez)
    device(im, screen, cx, top + max(0, (avail - dev_h) // 2), dev_w)
    return im.convert("RGB")


# The emulator's own navigation bar is not part of the app, and a store frame
# that carries Android's buttons is not a screenshot of this app. policy_control
# immersive is ignored on API 34, so the strip is measured out of the capture.
SYSTEM_BAR_PX = int(os.environ.get("SYSTEM_BAR_PX", "126"))


def capture(lang, names, width="phone"):
    """The capture for this language and this width only.

    There is deliberately no fallback to another language: an English capture in
    a Spanish frame is the same lie as a phone capture in a tablet frame, and it
    is exactly the kind of substitution that looks right at a glance.
    """
    for name in names:
        hits = sorted(glob.glob(
            os.path.join(CAPTURES, f"{width}_{lang}_{name}.png")))
        if hits:
            im = Image.open(hits[0])
            if im.height > SYSTEM_BAR_PX * 4:
                im = im.crop((0, 0, im.width, im.height - SYSTEM_BAR_PX))
            return im
    return None


def main():
    made = {}
    for width in ("phone", "tablet"):
        for lang in ("en", "ar", "es"):
            for key, names in SCREENS:
                img = capture(lang, names, width)
                if img is None:
                    print(f"missing capture: {width} {lang} {key}",
                          file=sys.stderr)
                    continue
                made[(width, lang, key)] = img

    for label, (W, H), count, width in SIZES:
        for lang in ("en", "ar", "es"):
            pairs = [(k, made[(width, lang, k)]) for k, _ in SCREENS
                     if (width, lang, k) in made]
            pairs = pairs[:count]
            if not pairs:
                continue
            folder = os.path.join(OUT, label, lang)
            os.makedirs(folder, exist_ok=True)
            for old in glob.glob(os.path.join(folder, "*.png")):
                os.remove(old)
            for i, (key, screen) in enumerate(pairs, 1):
                idx = [k for k, _ in SCREENS].index(key)
                headline, sub = COPY[lang][idx]
                im = frame(W, H, headline, sub, screen, lang)
                path = os.path.join(folder, f"{i:02d}_{key.split('_', 1)[1]}.png")
                im.save(path, "PNG")
                print("wrote", path, im.size)


if __name__ == "__main__":
    main()
