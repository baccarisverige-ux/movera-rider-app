"""Before / after phone mockups of the rider menu page (402 x 874 pt).

Layout numbers are the ones in lib/features/home/presentation/menu_look.dart,
menu_fixed_search.dart and side_menu.dart; words are the Swedish strings of
lib/l10n/app_sv.arb, unchanged. Rendered with Playwright (Chromium)."""
import os, sys
ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), '../../..'))
D = os.path.join(ROOT, 'design/rider-home-calm')
A = 'file://' + ROOT + '/assets'


def svg(path, color, size):
    s = open(os.path.join(ROOT, path)).read().replace('currentColor', color)
    return s.replace('<svg ', f'<svg width="{size}" height="{size}" ', 1)


# The wallet card options (owner: "Wallet looks bad"). Today's colours
# only: RiderLook blueFill #E3F0FE, blueText #1F6FD6, ink, muted, the card
# grey; today's words only: "Plånbok" (menuWallet), "Fyll på" (addFunds).
def wallet_fill(size, color='#1F6FD6'):
    return (f'<svg width="{size}" height="{size}" viewBox="0 0 24 24">'
            f'<path fill="{color}" d="M10 4h3c3.77 0 5.66 0 6.83 1.17.81.81 1.06 1.96 1.14 3.83h-2.74C16.45 9 15 10.34 15 12s1.45 3 3.23 3h2.74c-.08 1.87-.33 3.02-1.14 3.83C18.66 20 16.77 20 13 20h-3c-3.77 0-5.66 0-6.83-1.17C2 17.66 2 15.77 2 12s0-5.66 1.17-6.83C4.34 4 6.23 4 10 4z"/>'
            f'<path fill="{color}" opacity=".55" d="M18.23 10.2h3.77v3.6h-3.77c-1.09 0-1.93-.8-1.93-1.8s.84-1.8 1.93-1.8z"/>'
            f'<path d="M6 8h4" stroke="#fff" stroke-width="1.6" stroke-linecap="round"/></svg>')


def badge(size, icon):
    return (f'<div style="width:{size}px;height:{size}px;border-radius:50%;background:#E3F0FE;'
            f'display:grid;place-items:center;flex:none">{wallet_fill(icon)}</div>')


def wallet_html(kind, today_pic, chev):
    amount = '0,00 kr'
    label = '<div style="font-size:13px;color:#676C77;letter-spacing:-.1px">Plånbok</div>'
    big = f'<div style="margin-top:2px;font-weight:700;font-size:24px;letter-spacing:-.6px;color:#1B1C20">{amount}</div>'
    if kind in ('c1', 'c2'):
        # Owner: "I said cleannnn". Today's title and amount styles, a
        # little more room between them; C2 adds today's thin wallet small
        # and light grey (#A9AEB8, the menu's own version grey).
        icon = ''
        if kind == 'c2':
            s = open(os.path.join(ROOT, 'assets/images/menu/menu_wallet_line.svg')).read()
            s = s.replace('#1C1E24', '#A9AEB8').replace('#4CD08F', '#A9AEB8').replace('#F7F8FB', '#F8F8FB')
            icon = s.replace('<svg ', '<svg width="26" height="22" style="flex:none;margin-right:6px" ', 1)
        return (f'<div class="card wide"><div class="w"><div class="a">Plånbok</div>'
                f'<div class="b" style="margin-top:4px">{amount}</div></div>{icon}</div>')
    if kind == 'w1':
        return (f'<div class="card wide"><div class="w">{label}{big}</div>{badge(48, 26)}</div>')
    if kind == 'w2':
        return (f'<div class="card wide" style="gap:14px">{badge(48, 26)}<div class="w">{label}{big}</div>'
                f'<div style="display:flex;align-items:center;gap:2px;font-weight:600;font-size:14px;color:#1F6FD6">'
                f'Fyll på<svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="#1F6FD6" stroke-width="2.2" '
                f'stroke-linecap="round" stroke-linejoin="round"><path d="M9 5L16 12L9 19"/></svg></div></div>')
    if kind == 'w3':
        return (f'<div class="card" style="height:58px;display:flex;align-items:center;gap:12px;padding:0 12px 0 12px">'
                f'{badge(36, 20)}<div style="flex:1;font-weight:500;font-size:16px;color:#1B1C20">Plånbok</div>'
                f'<div style="font-weight:600;font-size:16px;color:#1B1C20">{amount}</div>{chev}</div>')
    return (f'<div class="card wide"><div class="w"><div class="a">Plånbok</div><div class="b">{amount}</div></div>'
            f'<div class="pic">{today_pic}</div></div>')


def top_colour(url):
    """The picture's first line, stretched up as the app does (a gradient)."""
    from PIL import Image
    im = Image.open(url.replace('file://', '')).convert('RGB')
    stops = []
    for i in range(0, 21):
        x = min(im.width - 1, i * im.width // 20)
        r, g, b = im.getpixel((x, 0))
        stops.append(f'rgb({r},{g},{b}) {i * 5}%')
    return 'linear-gradient(90deg, ' + ', '.join(stops) + ')'


def page(after, pic='city', tone=None, wallet_card=None):
    inset, W = 62, 402
    pic_top, pic_h = 30, W * 720 / 1206
    sheet = pic_top + pic_h - 20
    px = W / 1206
    C = dict(
        sheet='#FFFFFF', card='#F8F8FB', field='#EFEEF1', btn='#5056E8', btnText='#FFFFFF',
        blue='#1B65C5', icon='#35383F', cardShadow='none', fieldShadow='0 1.5px 4.5px rgba(50,60,85,.09)',
        line='#ECEDF1', title='#1F2639', body='#3D4456', ink='#1B1C20', muted='#676C77',
        later='#FFFFFF', btnShadow='0 2px 6px rgba(0,0,0,.18)', rowsBg='transparent', rowsMargin='12px -16px 0',
        rowsRadius='0',
    )
    if after:
        # Owner 2026-12-31 (iOS grouped-list look): flat light grey page,
        # plain white content, no shadows, no tints, hairlines, neutral
        # greys; accents, corners, icons and words unchanged.
        C.update(sheet='#F2F2F7', card='#FFFFFF', field='#FFFFFF', cardShadow='none', fieldShadow='none',
                 btnShadow='none', line='#E5E5EA', ink='#1C1C1E', muted='#8E8E93', later='#F2F2F7',
                 rowsBg='#FFFFFF', rowsMargin='12px 0 0', rowsRadius='12px')
    # Today's pictures and icons on both sides (owner 2026-12-31: only the
    # header picture changes later, and he makes it himself).
    banner = f'{A}/images/menu/menu_banner_evening.jpg'
    if after and pic == 'waves':
        # The owner's second picture ("And try this"): light, today's words.
        banner = 'file://' + D + '/owner/header_glass_waves_1206x720.jpg'
        C['onPic'] = '#1B1C20'
    elif after:
        # The owner's picture (2026-12-31, "Try this"): dark, so the words,
        # the back arrow and the phone's bar are white and the button light.
        banner = 'file://' + D + '/owner/header_paper_city_1206x720.jpg'
        C.update(title='#FFFFFF', body='rgba(255,255,255,.86)', btn='#FFFFFF', btnText='#3F45B5', onPic='#FFFFFF')
    C.setdefault('btnIcon', C['btnText'])
    C.setdefault('laterIcon', '#1B1C20')
    C.setdefault('sheetBg', C['sheet'])
    C.setdefault('handle', '#DEE0E6')
    if tone == 'clean':
        # Owner: "I didn't said change color or design !! Only clean".
        # Picture A with white words on it; below, today's colours, fonts
        # and icons exactly. Only shadows, glows, tints and gradients go.
        C.update(sheet='#FFFFFF', sheetBg='#FFFFFF', card='#F8F8FB', field='#EFEEF1', btn='#5056E8',
                 btnText='#FFFFFF', btnIcon='#FFFFFF', blue='#1B65C5', line='#ECEDF1', ink='#1B1C20',
                 muted='#676C77', later='#FFFFFF', laterIcon='#1B1C20', handle='#DEE0E6',
                 cardShadow='none', fieldShadow='none', btnShadow='none',
                 rowsBg='transparent', rowsMargin='12px -16px 0', rowsRadius='0')
    elif tone:
        # Owner picked A ("try clean screen more and make it better
        # matching"): the colours come from his picture. Night navy
        # #2B3352, its lavender grey, the moon's warm gold; fewer colours.
        NAVY, INDIGO, GOLD = '#2B3352', '#4A5080', '#B8924F'
        C.update(ink='#1E2338', muted='#6E7086', blue=INDIGO, btn='#FFFFFF', btnText=NAVY,
                 btnIcon=GOLD, laterIcon=GOLD, card='#FFFFFF', field='#FFFFFF',
                 cardShadow='none', fieldShadow='none', btnShadow='none', rowsBg='#FFFFFF')
        if tone == 'light':
            C.update(sheet='#F5F5F8', sheetBg='#F5F5F8', line='#E6E6EE', later='#F5F5F8', handle='#DCDCE6')
        else:
            # Softly tinted: the sheet's top takes a breath of the night
            # lavender and settles into the page within 140 pt.
            C.update(sheet='#EFEEF5', sheetBg='linear-gradient(180deg, #E2E1EE 0px, #EFEEF5 140px)',
                     line='#E2E1EC', later='#EFEEF5', handle='#CFCDE0')
    else:
        C['onPic'] = '#1B1C20'
    tile_icon = lambda n, f: svg(f'assets/icons/{f}.svg', C['icon'], 25)
    wallet = f'<img src="{A}/images/menu/menu_wallet_line.svg" style="width:35px;margin-right:8px">'
    robot = f'<img src="{A}/images/menu/menu_support_robot.png" style="width:54px;height:54px">'
    shield = f'<img src="{A}/images/menu/menu_safety_shield.png" style="width:38px">'
    leaf = f'<img src="{A}/images/menu/menu_greener_leaf.png" style="width:34px">'
    cal = f'''<svg width="{24*px*1.0:.2f}" height="{26*px:.2f}" viewBox="0 0 24 26" fill="none" stroke="{C['btnIcon']}" stroke-width="2.6" stroke-linecap="round"><rect x="1.3" y="4.5" width="21.4" height="20.2" rx="4.5"/><path d="M1.3 11H22.7M7.5 1.3V6.5M16.5 1.3V6.5"/></svg>'''
    small_cal = f'<svg width="14.5" height="14.5" viewBox="0 0 24 24" fill="none" stroke="{C['laterIcon']}" stroke-width="2" stroke-linecap="round"><rect x="3" y="4.5" width="18" height="17" rx="4"/><path d="M3 10H21M8 2.5V6M16 2.5V6"/></svg>'
    search = '<svg width="22.7" height="22.7" viewBox="0 0 24 24" fill="none" stroke="#1B1C20" stroke-width="2.4" stroke-linecap="round"><circle cx="10.5" cy="10.5" r="6.5"/><path d="M15.5 15.5L20 20"/></svg>'
    back = f'<svg width="22" height="22" viewBox="0 0 24 24" fill="none" stroke="{C['onPic']}" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"><path d="M15 5L8 12L15 19"/></svg>'
    chev = '<svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="#A9AEB8" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M9 5L16 12L9 19"/></svg>'
    rows = [('solar_user_rounded', 'Personuppgifter', None), ('solar_global', 'Språk', 'Svenska'),
            ('solar_shield_check', 'Säkerhet', None), ('solar_lock', 'Integritet', None)]
    rows_html = ''.join(f'''<div class="row"><div class="ri">{svg(f"assets/icons/{i}.svg", C["icon"], 25)}</div>
      <div class="rt">{t}</div>{f'<div class="rv">{v}</div>' if v else ''}{chev}</div>''' for i, t, v in rows)
    tiles = [('menu_history_3d', 'solar_history', 'Resehistorik'), ('menu_bell_3d', 'solar_bell', 'Aviseringar'),
             ('menu_saved_pin_3d', 'solar_map_point', 'Sparade platser')]
    tiles_html = ''.join(f'<div class="card tile">{tile_icon(n, f)}<div class="tl">{t}</div></div>' for n, f, t in tiles)
    return f'''<!DOCTYPE html><html><head><meta charset="utf-8"><style>
@font-face {{ font-family: Inter; src: url({A}/fonts/inter/Inter-Regular.ttf); font-weight: 400; }}
@font-face {{ font-family: Inter; src: url({A}/fonts/inter/Inter-Medium.ttf); font-weight: 500; }}
@font-face {{ font-family: Inter; src: url({A}/fonts/inter/Inter-SemiBold.ttf); font-weight: 600; }}
@font-face {{ font-family: Inter; src: url({A}/fonts/inter/Inter-Bold.ttf); font-weight: 700; }}
* {{ box-sizing: border-box; margin: 0; }}
body {{ width: {W}px; height: 874px; overflow: hidden; font-family: Inter; color: {C['ink']}; background: #fff; position: relative; -webkit-font-smoothing: antialiased; }}
.top {{ position: absolute; left: 0; top: 0; width: {W}px; height: {pic_top + 1}px; background: {top_colour(banner)}; }}
.ban {{ position: absolute; left: 0; top: {pic_top}px; width: {W}px; height: {pic_h}px; }}
.status {{ color: {C['onPic']}; fill: {C['onPic']}; position: absolute; top: 18px; left: 0; width: 100%; display: flex; justify-content: space-between; padding: 0 34px 0 52px; font-weight: 600; font-size: 17px; }}
.island {{ position: absolute; top: 11px; left: 140px; width: 122px; height: 36px; border-radius: 20px; background: #000; }}
.back {{ position: absolute; left: 3px; top: {inset + 23 - 22}px; width: 44px; height: 44px; display: grid; place-items: center; }}
.words {{ position: absolute; left: {72*px}px; top: {pic_top + (211 - 12.5)*px}px; }}
.t1 {{ font-weight: 700; font-size: {74*px}px; line-height: {80/74}; letter-spacing: {-1.8*px}px; color: {C['title']}; }}
.t2 {{ margin-top: {18.7*px}px; font-size: {33*px}px; line-height: 1.2; letter-spacing: {-.5*px}px; color: {C['body']}; }}
.btn {{ margin-top: {41.2*px}px; display: inline-flex; align-items: center; gap: {17*px}px; height: {64*px}px; padding: 0 {30*px}px 0 {32*px}px; border-radius: 99px; background: {C['btn']}; color: {C['btnText']}; font-weight: 600; font-size: {24.5*px}px; letter-spacing: {-.5*px}px; box-shadow: {C['btnShadow']}; }}
.sheet {{ position: absolute; left: 0; top: {sheet}px; width: {W}px; height: 2000px; background: {C['sheetBg']}; border-radius: {47/3}px {47/3}px 0 0; }}
.handle {{ position: absolute; left: {W/2 - 40/3}px; top: {16/3}px; width: {80/3}px; height: {11/3}px; border-radius: 4px; background: {C['handle']}; }}
.field {{ position: absolute; left: 20px; right: 20px; top: 20px; height: {176/3}px; border-radius: 9px; background: {C['field']}; box-shadow: {C['fieldShadow']}; display: flex; align-items: center; padding: 0 9.5px 0 17px; gap: 12px; }}
.field .q {{ flex: 1; font-weight: 600; font-size: 18px; letter-spacing: -.4px; }}
.later {{ height: 34px; padding: 0 10.5px; border-radius: 6.5px; background: {C['later']}; display: flex; align-items: center; gap: 6px; font-weight: 600; font-size: 10.5px; }}
.body {{ position: absolute; left: 16px; right: 16px; top: {20 + 176/3 + 34/3}px; display: flex; flex-direction: column; gap: {28/3}px; }}
.card {{ background: {C['card']}; border-radius: 12px; box-shadow: {C['cardShadow']}; }}
.wide {{ min-height: {236/3}px; display: flex; align-items: center; padding: 10px 15px 10px 16px; }}
.wide .w {{ flex: 1; }}
.wide .a {{ font-weight: 500; font-size: 17px; letter-spacing: -.3px; }}
.wide .b {{ margin-top: 1px; font-size: {43/3}px; color: {C['muted']}; min-height: 17px; }}
.wide .pic {{ width: 56px; height: 56px; display: flex; align-items: center; justify-content: flex-end; }}
.tiles {{ display: flex; gap: {28/3}px; }}
.tile {{ flex: 1; min-height: {226/3}px; padding: 12px 6px 10px 12px; display: flex; flex-direction: column; justify-content: space-between; gap: 8px; }}
.tl {{ font-weight: 500; font-size: 14px; letter-spacing: -.2px; }}
.halves {{ display: flex; gap: {28/3}px; }}
.half {{ flex: 1; min-height: {392/3}px; padding: 13px 10px 8px 13px; display: flex; flex-direction: column; justify-content: space-between; }}
.half .a {{ font-weight: 500; font-size: {47/3}px; letter-spacing: -.25px; }}
.half .b {{ margin-top: 1px; font-size: {38/3}px; line-height: {49/38}; color: {C['muted']}; }}
.half .pic {{ align-self: flex-end; }}
.rows {{ margin-top: 12px; }}
.row {{ height: {176/3}px; display: flex; align-items: center; padding: 0 16px; gap: 12px; position: relative; }}
.row::after {{ content: ''; position: absolute; left: {16 + 25 + 46/3}px; right: 16px; bottom: 0; height: 1px; background: {C['line']}; }}
.ri {{ width: 25px; height: 25px; margin-right: {46/3 - 12}px; }}
.rt {{ flex: 1; font-weight: 500; font-size: 16px; }}
.rv {{ font-size: 14px; color: {C['muted']}; }}
</style></head><body>
<div class="top"></div><img class="ban" src="{banner}">
<div class="island"></div><div class="status"><span>9:41</span><span style="display:flex;gap:6px;align-items:center"><svg width="18" height="12"><rect x="0" y="8" width="3" height="4" rx="1"/><rect x="5" y="5" width="3" height="7" rx="1"/><rect x="10" y="2" width="3" height="10" rx="1"/><rect x="15" y="0" width="3" height="12" rx="1"/></svg><svg width="27" height="13"><rect x="0.5" y="0.5" width="23" height="12" rx="3.5" fill="none" stroke="currentColor" opacity=".4"/><rect x="2" y="2" width="19" height="9" rx="2"/><rect x="24.5" y="4.5" width="2" height="4" rx="1" opacity=".4"/></svg></span></div>
<div class="back">{back}</div>
<div class="words"><div class="t1">Planera din kväll</div><div class="t2">Boka din resa i förväg</div>
  <div class="btn">{cal}<span>Boka en resa i förväg</span></div></div>
<div class="sheet"><div class="handle"></div>
  <div class="field">{search}<div class="q">Vart vill du åka?</div><div class="later">{small_cal}Senare</div></div>
  <div class="body">
    {wallet_html(wallet_card, wallet, chev)}
    <div class="tiles">{tiles_html}</div>
    <div class="card wide"><div class="w"><div class="a">Support</div><div class="b" style="color:{C['blue']}">Starta chatt</div></div><div class="pic">{robot}</div></div>
    <div class="halves">
      <div class="card half"><div><div class="a">Säkerhetskoll</div><div class="b">Lägg till en betrodd kontakt och ställ in dina säkerhetsval.</div></div><div class="pic">{shield}</div></div>
      <div class="card half"><div><div class="a">Grönare resor</div><div class="b">Välj Electric för fossilfria resor.</div></div><div class="pic">{leaf}</div></div>
    </div>
    <div class="rows" style="margin:{C['rowsMargin']};background:{C['rowsBg']};border-radius:{C['rowsRadius']};overflow:hidden">{rows_html}</div>
  </div>
</div>
</body></html>'''


if __name__ == '__main__':
    import subprocess
    out = os.path.join(D, 'mockup')
    pages = (('before', False, 'city', None), ('after_a_city', True, 'city', None),
             ('after_b_waves', True, 'waves', None), ('after_a1_light', True, 'city', 'light'),
             ('after_a2_tinted', True, 'city', 'tinted'), ('after_a_clean', True, 'city', 'clean'),
             ('wallet_w1', True, 'city', 'clean', 'w1'), ('wallet_w2', True, 'city', 'clean', 'w2'),
             ('wallet_w3', True, 'city', 'clean', 'w3'),
             ('wallet_c1', True, 'city', 'clean', 'c1'), ('wallet_c2', True, 'city', 'clean', 'c2'))
    for name, after, pic, tone, *w in pages:
        open(os.path.join(out, f'menu_{name}.html'), 'w').write(page(after, pic, tone, *w))
    subprocess.run(['node', os.path.join(os.path.dirname(__file__), 'shot.js'), out] + [p[0] for p in pages], check=True)
    from PIL import Image, ImageDraw, ImageFont
    font = ImageFont.truetype(os.path.join(ROOT, 'assets/fonts/inter/Inter-SemiBold.ttf'), 40)

    def board(names_labels, path):
        ims = [Image.open(os.path.join(out, f'menu_{n}_402x874@3x.png')) for n, _ in names_labels]
        ims = [im.resize((im.width * 2 // 3, im.height * 2 // 3), Image.LANCZOS) for im in ims]
        w, h = ims[0].size
        pad, head = 60, 110
        canvas = Image.new('RGB', (w * len(ims) + pad * (len(ims) + 1), h + head + pad), '#EEF0F4')
        d = ImageDraw.Draw(canvas)
        for i, (im, (_, label)) in enumerate(zip(ims, names_labels)):
            x = pad + i * (w + pad)
            d.text((x, 40), label, fill='#1B1C20', font=font)
            mask = Image.new('L', im.size, 0)
            ImageDraw.Draw(mask).rounded_rectangle([0, 0, im.width - 1, im.height - 1], 90, fill=255)
            canvas.paste(im, (x, head), mask)
        canvas.save(os.path.join(out, path))

    board([('wallet_c1', 'C1: utan ikon'), ('wallet_c2', 'C2: liten grå ikon')], 'menu_wallet_clean.png')
    board([('wallet_w1', 'W1: stort belopp'), ('wallet_w2', 'W2: med Fyll på'),
           ('wallet_w3', 'W3: smal rad')], 'menu_wallet_options.png')
    board([('before', 'Före (i dag)'), ('after_a_clean', 'Efter: bild A, bara renare')], 'menu_before_after.png')
    board([('after_a_city', 'A: natt-stad (vit text)'), ('after_b_waves', 'B: glasvågor (mörk text)')], 'menu_a_vs_b.png')
    board([('after_a1_light', 'A1: ljust ark'), ('after_a2_tinted', 'A2: svagt tonat ark')], 'menu_a1_vs_a2.png')
    print('ok')
