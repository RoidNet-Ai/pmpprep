#!/usr/bin/env python3
"""Compose the final pmpprep store set from real emulator captures.
Almarai ExtraBold headlines, navy grid board, whole screen inside a device
frame, nothing clipped. Output: store/art/final-2026-12-26/<locale>/<set>/NN_name.jpg
"""
import os, re, sys, glob
import requests
from PIL import Image, ImageDraw, ImageFont, ImageFilter
import arabic_reshaper
from bidi.algorithm import get_display

CAP = sys.argv[1] if len(sys.argv) > 1 else 'captures'
OUT = 'store/art/final-2026-12-26'
NAVY = (30, 27, 75); NAVY2 = (23, 20, 58); AMBER = (245, 158, 11); WHITE = (255,255,255)

def font_file(weight):
    # Full Almarai variable font (all Arabic presentation forms + Latin).
    name = 'Almarai-ExtraBold.ttf' if weight >= 800 else 'Almarai-Bold.ttf'
    path = f'/tmp/{name}'
    if not os.path.exists(path):
        url = f'https://raw.githubusercontent.com/google/fonts/main/ofl/almarai/{name}'
        open(path,'wb').write(requests.get(url, timeout=120).content)
    return path

def font(path, size, weight):
    f = ImageFont.truetype(path, size, layout_engine=ImageFont.Layout.RAQM)
    try: f.set_variation_by_axes([weight])
    except Exception: pass
    return f

FB = font_file(800); FBD = font_file(700)

def shape(text, lang):
    return text  # libraqm shapes Arabic from base codepoints
def kw(lang):
    return {'direction':'rtl','language':'ar'} if lang=='ar' else {}

SCREENS = [
 ('question',   'session_question', {'en':'2,000 questions, 4 domains','ar':'2000 سؤال في 4 مجالات','es':'2000 preguntas, 4 dominios'}),
 ('answered',   'session_answered', {'en':'See why an answer works','ar':'اعرف لماذا الإجابة صحيحة','es':'Entiende cada respuesta'}),
 ('exam',       'exam',             {'en':'180-question mock exam','ar':'محاكاة اختبار من 180 سؤالًا','es':'Simulacro de 180 preguntas'}),
 ('practice',   'practice',         {'en':'Practise the 4 domains','ar':'تدرّب على المجالات الأربعة','es':'Practica los 4 dominios'}),
 ('onboarding', 'onboarding',       {'en':'Start with your goal','ar':'ابدأ بهدفك','es':'Empieza con tu meta'}),
 ('guides',     'guides',           {'en':'Guides for every domain','ar':'أدلة لكل مجال','es':'Guías para cada dominio'}),
 ('guide',      'guides_detail',    {'en':'Plain words, real tactics','ar':'شرح بسيط وخطوات واضحة','es':'Palabras claras, tácticas reales'}),
 ('results',    'session_results',  {'en':'See your score at once','ar':'شاهد نتيجتك فورًا','es':'Tu resultado al instante'}),
 ('stats',      'session_stats',    {'en':'Progress in every domain','ar':'تقدمك في كل مجال','es':'Tu avance por dominio'}),
 ('review',     'session_review',   {'en':'Review what you missed','ar':'راجع ما فاتك','es':'Repasa lo que fallaste'}),
]
EYEBROW = {'en':'PMP PROJECT BOARD','ar':'لوحة مشروع PMP','es':'TABLERO DE PROYECTO PMP'}
SETS = {  # set name -> (canvas px, screen indexes)
 'apple-iphone': ('1290x2796', list(range(10))),
 'apple-ipad':   ('2048x2732', list(range(10))),
 'play-phone':   ('1080x1920', [0,1,2,3,7,8,9,4]),
 'play-7in':     ('1200x1920', [0,1,2,3,7,8,9,4]),
 'play-10in':    ('1600x2560', [0,1,2,3,7,8,9,4]),
}
LOCALES = {'en':'en-US','ar':'ar-SA','es':'es-MX'}

def find_capture(lang, px, key):
    hits = glob.glob(os.path.join(CAP,'**',f'{lang}_{px}_{key}.png'), recursive=True)
    return hits[0] if hits else None

def bg(w,h):
    img = Image.new('RGB',(w,h),NAVY)
    d = ImageDraw.Draw(img)
    step = max(48, w//18)
    for x in range(0,w,step): d.line([(x,0),(x,h)], fill=(44,40,95), width=2)
    for y in range(0,h,step): d.line([(0,y),(w,y)], fill=(44,40,95), width=2)
    d.rectangle([0,h-int(h*0.012),w,h], fill=AMBER)
    return img

def wrap(draw, text, font, maxw, lang):
    words = text.split(); lines=[]; cur=''
    for wd in words:
        trial = (cur+' '+wd).strip()
        if draw.textlength(shape(trial,lang), font=font, **kw(lang)) <= maxw or not cur: cur=trial
        else: lines.append(cur); cur=wd
    if cur: lines.append(cur)
    return lines

def compose(lang, px, screen):
    name, key, heads = screen
    cap = find_capture(lang, px, key)
    if not cap: raise SystemExit(f'MISSING capture {lang} {px} {key}')
    shot = Image.open(cap).convert('RGB')
    W,H = [int(x) for x in px.split('x')]
    assert shot.size[0] == W and shot.size[1] <= H, (cap, shot.size, px)
    if shot.size != (W,H):
        # Emulator surface excludes the system nav area on some canvases;
        # extend the app's own bottom-edge colour, screen itself untouched.
        padded = Image.new('RGB', (W,H), shot.getpixel((4, shot.size[1]-4)))
        padded.paste(shot, (0,0)); shot = padded
    img = bg(W,H); d = ImageDraw.Draw(img)
    # headline zone
    head_h = int(H*(0.205 if W/H > 0.6 else 0.185))
    ef = font(FBD, max(28,int(W*0.032)), 700)
    et = shape(EYEBROW[lang], lang)
    d.text(((W-d.textlength(et,font=ef,**kw(lang)))/2, int(H*0.028)), et, font=ef, fill=AMBER, **kw(lang))
    size = int(min(W*0.088, H*0.046))
    while size > 30:
        hf = font(FB, size, 800)
        lines = wrap(d, heads[lang], hf, int(W*0.88), lang)
        if len(lines) <= 2 and all(d.textlength(shape(l,lang),font=hf,**kw(lang)) <= W*0.9 for l in lines): break
        size -= 6
    lh = int(size*1.18); y = int(H*0.028)+int(W*0.032)+int(H*0.018)
    for l in lines:
        t = shape(l,lang)
        d.text(((W-d.textlength(t,font=hf,**kw(lang)))/2, y), t, font=hf, fill=WHITE, **kw(lang)); y += lh
    bar_w = int(W*0.11); d.rounded_rectangle([(W-bar_w)//2, y+int(H*0.008),(W+bar_w)//2, y+int(H*0.008)+max(8,int(H*0.006))], radius=6, fill=AMBER)
    # device: whole screen, fits under headline zone
    avail_h = H - head_h - int(H*0.035)
    dev_w = min(int(W*0.84), int(avail_h * W / H))
    dev_h = int(dev_w * H / W)
    x0 = (W-dev_w)//2; y0 = head_h + (avail_h-dev_h)//2
    shadow = Image.new('RGBA',(W,H),(0,0,0,0)); sd = ImageDraw.Draw(shadow)
    sd.rounded_rectangle([x0,y0+14,x0+dev_w,y0+dev_h+14], radius=int(W*0.045), fill=(0,0,0,120))
    img.paste(Image.alpha_composite(img.convert('RGBA'), shadow.filter(ImageFilter.GaussianBlur(18))).convert('RGB'),(0,0))
    d = ImageDraw.Draw(img)
    frame = shot.resize((dev_w,dev_h), Image.LANCZOS)
    mask = Image.new('L',(dev_w,dev_h),0); md = ImageDraw.Draw(mask)
    md.rounded_rectangle([0,0,dev_w,dev_h], radius=int(W*0.045), fill=255)
    img.paste(frame,(x0,y0),mask)
    d.rounded_rectangle([x0,y0,x0+dev_w,y0+dev_h], radius=int(W*0.045), outline=(150,145,200), width=max(3,W//400))
    return img

def feature(lang):
    cap = find_capture(lang,'1080x1920','session_question')
    if not cap: raise SystemExit(f'MISSING feature capture {lang}')
    shot = Image.open(cap).convert('RGB')
    W,H = 1024,500; img = bg(W,H); d = ImageDraw.Draw(img)
    titles = {'en':('PMP Board','2000 questions · 4 domains','180-question mock exam'),
              'ar':('لوحة PMP','2000 سؤال · 4 مجالات','محاكاة اختبار من 180 سؤالًا'),
              'es':('Tablero PMP','2000 preguntas · 4 dominios','Simulacro de 180 preguntas')}
    t1,t2,t3 = titles[lang]
    x = 56 if lang!='ar' else W-56
    anchor = 'la' if lang!='ar' else 'ra'
    f1 = font(FB,74,800); f2 = font(FBD,40,700); f3 = font(FBD,36,700)
    d.text((x,120), shape(t1,lang), font=f1, fill=WHITE, anchor=anchor, **kw(lang))
    d.text((x,225), shape(t2,lang), font=f2, fill=AMBER, anchor=anchor, **kw(lang))
    d.text((x,295), shape(t3,lang), font=f3, fill=(220,218,240), anchor=anchor, **kw(lang))
    # phone on the opposite side
    ph = 440; pw = int(ph*1080/1920)
    px0 = W-pw-70 if lang!='ar' else 70; py0 = 42
    frame = shot.resize((pw,ph), Image.LANCZOS)
    mask = Image.new('L',(pw,ph),0); ImageDraw.Draw(mask).rounded_rectangle([0,0,pw,ph],radius=26,fill=255)
    img.paste(frame,(px0,py0),mask)
    d.rounded_rectangle([px0,py0,px0+pw,py0+ph],radius=26,outline=(150,145,200),width=3)
    return img

total=0
for lang,loc in LOCALES.items():
    for setname,(px,idxs) in SETS.items():
        outdir = os.path.join(OUT,loc,setname); os.makedirs(outdir,exist_ok=True)
        for n,i in enumerate(idxs,1):
            img = compose(lang,px,SCREENS[i])
            p = os.path.join(outdir,f'{n:02d}_{SCREENS[i][0]}.jpg')
            img.save(p,quality=90); total+=1; print(p,img.size,os.path.getsize(p))
    fdir = os.path.join(OUT,loc,'play-feature'); os.makedirs(fdir,exist_ok=True)
    fp = os.path.join(fdir,'feature.png'); feature(lang).save(fp); total+=1
    print(fp,(1024,500),os.path.getsize(fp))
print('TOTAL',total)
assert total==135,total
