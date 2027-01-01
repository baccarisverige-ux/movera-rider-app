"""Rider HOME tab bar: today vs A (straight full-width bar) vs B (A without
the grey highlight). 402 x 874 pt, drawn by Chromium (Playwright).

Today's numbers: home_tab_bar.dart, lens_tab_bar.dart (white capsule,
#DEE0E6 0.7 pt line, RiderLook.barShadow, grey bubble rgba(60,70,90,.15),
Hem #0A84FF, others black, labels 9.5 sp semibold, drawn at 0.9), the
capsule's place measured on test/rider_look/goldens/home_low_sv.png
(x 50-352, y 781-840). Words from app_sv.arb; icons are the app's files.
The map is a plain placeholder (no map tiles here); it is the same in all
three, only the bar changes."""
import os, subprocess
ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), '../../..'))
OUT = os.path.join(ROOT, 'design/rider-home-tabbar/mockup')
A = 'file://' + ROOT + '/assets'
S = 0.84 * 1.07  # HomeSheetScroll.barScale


def icon(path, size, color=None):
    s = open(os.path.join(ROOT, path)).read()
    if color:
        s = s.replace('currentColor', color)
    return s.replace('<svg ', f'<svg width="{size}" height="{size}" ', 1)


TABS = [('assets/images/rider_look/tab_home_filled.svg', 'Hem', True),
        ('assets/icons/nav_card_outline.svg', 'Betalning', False),
        ('assets/images/rider_look/tab_clock_arrow_line.svg', 'Aktivitet', False),
        ('assets/images/rider_look/tab_person_line.svg', 'Konto', False)]


NEW_CARD = 'design/rider-home-tabbar/icons/nav_card_line.svg'


V2_CARD = 'design/rider-home-tabbar/icons/nav_card_v2.svg'
V2_PERSON = 'design/rider-home-tabbar/icons/person_v2.svg'
# Owner: Konto = "the personal icon" of the category screens: the app's own
# line_user.svg (Konto page, row Personuppgifter, RiderLineIcon.user);
# Betalning = the same family's card, line_help_card.svg (RiderLineIcon.helpCard).
# Best-quality set: one 1.5 stroke (Hem's outline is 1.6 x .925 = 1.48),
# round ends, optically sized; Konto keeps line_user's shape, Betalning and
# the clock drawn in its family.
Q = 'design/rider-home-tabbar/icons/q/'
Q_CARD, Q_TIME, Q_PERSON = Q + 'q_card.svg', Q + 'q_time.svg', Q + 'q_person.svg'
# Owner: "all the icons the same size": the q set + Hem's outline, each fitted
# so its larger side is 19 of the 24 box (stroke kept 1.5), centred.
EQ = 'design/rider-home-tabbar/icons/eq/'
EQ_ALL = [EQ + f'eq_{n}.svg' for n in ('home', 'card', 'time', 'person')]
V3_CARD = 'assets/images/rider_look/line_help_card.svg'
V3_PERSON = 'assets/images/rider_look/line_user.svg'


def items(bubble, plain_clock=False, new_card=False, chosen=0, v2=False):
    out = []
    for i, (p, label, _) in enumerate(TABS):
        on = i == chosen
        if i == 0 and not on:
            p = 'assets/images/rider_look/tab_home_outline.svg'
        if new_card and 'nav_card' in p:
            # Owner: Betalning in the same line as Konto (1.35 stroke, round
            # ends and corners), black outline; chosen: the same line in blue.
            p = NEW_CARD
        if plain_clock and 'clock_arrow' in p:
            # Owner: Aktivitet as the clock of the recent addresses, no small
            # black arrow: the app's tab_clock_line.svg (the same drawing as
            # clock_line.svg on Home's Recent, fitted to a tab icon's box).
            p = 'assets/images/rider_look/tab_clock_line.svg'
        if v2 == 'eq' and not on:
            p = EQ_ALL[i]
        if v2 in ('q', 'qf'):
            p = {'nav_card': Q_CARD, 'clock': Q_TIME, 'tab_person': Q_PERSON}.get(
                next((k for k in ('nav_card', 'clock', 'tab_person') if k in p), ''), p)
        if v2 == 3 and 'nav_card' in p:
            p = V3_CARD
        if v2 == 3 and 'tab_person' in p:
            p = V3_PERSON
        if v2 is True and 'nav_card' in p:
            p = V2_CARD  # owner: Betalning redrawn, SF-like card outline
        if v2 is True and 'person' in p:
            p = V2_PERSON  # owner: Konto redrawn, SF-like person outline
        if v2 == 'qf' and on and p in (Q_CARD, Q_TIME, Q_PERSON):
            p = p.replace('.svg', '_filled.svg')  # owner: picked = filled blue, like Hem
        sz = 22 * S * (0.95 if 'clock' in p else 1)
        bub = '<div class="bub"></div>' if (on and bubble) else ''
        ink = '#0A84FF' if (on and p == NEW_CARD) else ('#1B1C20' if p == NEW_CARD else '#000000')
        if v2 and p in (V2_CARD, V2_PERSON, V3_CARD, V3_PERSON, Q_CARD, Q_TIME, Q_PERSON, *EQ_ALL):
            ink = '#0A84FF' if on else '#1B1C20'
        svg = icon(p, round(sz, 2), ink)
        if v2 and on and 'clock' in p:
            svg = svg.replace('#1B1C20', '#0A84FF')  # picked: same line, blue
        svg = svg.replace('#35383F', ink)
        out.append(f'<div class="it">{bub}<div class="ic">{svg}</div>'
                   f'<div class="lb" style="color:{"#0A84FF" if on else "#000"}">{label}</div></div>')
    return ''.join(out)


def bar(kind):
    if kind == 'clean_a_clock':
        return f'<div class="cap">{items(True, plain_clock=True)}</div>'
    if kind.startswith('eq'):
        return f'<div class="cap">{items(True, True, False, 0, v2="eq")}</div>'
    if kind.startswith('qf_'):
        n = ['hem', 'betalning', 'aktivitet', 'konto'].index(kind[3:])
        return f'<div class="cap">{items(True, True, False, n, v2="qf")}</div>'
    if kind in ('icons_q', 'icons_q_konto'):
        return f'<div class="cap">{items(True, True, False, 3 if kind == "icons_q_konto" else 0, v2="q")}</div>'
    if kind in ('icons_v3', 'icons_v3_konto'):
        return f'<div class="cap">{items(True, True, False, 3 if kind == "icons_v3_konto" else 0, v2=3)}</div>'
    if kind in ('icons_v2', 'icons_v2_konto'):
        return f'<div class="cap">{items(True, True, False, 3 if kind == "icons_v2_konto" else 0, v2=True)}</div>'
    if kind in ('card_line', 'card_line_on'):
        return f'<div class="cap">{items(True, True, True, 1 if kind == "card_line_on" else 0)}</div>'
    if kind in ('today', 'square', 'clean_a', 'clean_b'):
        return f'<div class="cap">{items(True)}</div>'
    # Straight: full width, square corners, one thin top line, no shadow.
    return f'<div class="flat">{items(kind == "a")}</div>'


# Owner 2027-01-01: "straight border" = every rounded corner in the bottom
# part square (0 radius), no shadows; sizes, places, colours as today.
# Start over (owner): "Make only the border of the sheet straight."
# Earlier correction (owner): "No, the bottom bar, Apple keep it as today." So only
# the sheet's top corners, the Where to box and Later are square; the tab
# bar, the handle and every shadow stay as today.
SQUARE = """
.sheet { border-radius: 0 !important; }
"""

# Owner: "clean the sheet" (on the straight sheet, ed11b207). A: no shadow
# on the sheet and the search box. B: A and no handle. Tab bar as today.
CLEAN_A = """
.sheet, .field { box-shadow: none !important; }
"""
CLEAN_B = """
.handle { display: none; }
"""

# Owner: "Show me different color" for the search box (base: eq). Only the
# box changes; on a white box the white "Senare" chip gets today's box grey
# so it stays visible.
SEARCH = {
    'eq_s1': ".field { background: #fff !important; box-shadow: 0 0 0 .5px rgba(50,60,85,.10), 0 1px 1px rgba(50,60,85,.06), 0 3px 9px rgba(50,60,85,.14) !important; } .later { background: #EFEEF1; }",
    'eq_s2': ".field { background: #fff !important; border: 1px solid #DEE0E6; } .later { background: #EFEEF1; }",
    'eq_s3': ".field { background: #DDF3E2 !important; }",
    'eq_s4': ".field { background: #F6F6F8 !important; }",
}


def page(kind):
    return f'''<!DOCTYPE html><html><head><meta charset="utf-8"><style>
@font-face {{ font-family: Inter; src: url({A}/fonts/inter/Inter-Regular.ttf); font-weight: 400; }}
@font-face {{ font-family: Inter; src: url({A}/fonts/inter/Inter-Medium.ttf); font-weight: 500; }}
@font-face {{ font-family: Inter; src: url({A}/fonts/inter/Inter-SemiBold.ttf); font-weight: 600; }}
* {{ box-sizing: border-box; margin: 0; }}
body {{ width: 402px; height: 874px; overflow: hidden; position: relative; font-family: Inter; color: #1B1C20; background: #EEF0E8; -webkit-font-smoothing: antialiased; }}
.map {{ position: absolute; inset: 0; }}
.status {{ position: absolute; top: 18px; left: 0; width: 100%; display: flex; justify-content: space-between; padding: 0 34px 0 52px; font-weight: 600; font-size: 17px; }}
.island {{ position: absolute; top: 11px; left: 140px; width: 122px; height: 36px; border-radius: 20px; background: #000; }}
.pill {{ position: absolute; left: 292px; top: 54px; width: 92px; height: 45px; border-radius: 23px; background: #fff; box-shadow: 0 2px 8px rgba(50,60,85,.14); display: flex; align-items: center; justify-content: space-around; padding: 0 8px; }}
.dot {{ position: absolute; left: 192px; top: 364px; width: 18px; height: 18px; border-radius: 50%; background: #1F6FD6; border: 3px solid #fff; box-shadow: 0 0 0 9px rgba(31,111,214,.14); }}
.sheet {{ position: absolute; left: 0; top: 683px; width: 402px; height: 300px; background: #fff; border-radius: 22px 22px 0 0; box-shadow: 0 -2px 14px rgba(50,60,85,.06); }}
.handle {{ position: absolute; left: 179px; top: 8px; width: 44px; height: 4px; border-radius: 2px; background: #DEE0E6; }}
.field {{ position: absolute; left: 20px; right: 20px; top: 23px; height: 62px; border-radius: 9px; background: #EFEEF1; box-shadow: 0 1.5px 4.5px rgba(50,60,85,.09); display: flex; align-items: center; padding: 0 13px 0 21px; gap: 14px; }}
.field .q {{ flex: 1; font-weight: 600; font-size: 18px; letter-spacing: -.4px; }}
.later {{ height: 37px; padding: 0 11px; border-radius: 6.5px; background: #fff; display: flex; align-items: center; gap: 7px; font-weight: 600; font-size: 11px; }}
.cap {{ position: absolute; left: 50px; top: 781px; width: 302px; height: 59px; border-radius: 30px; background: #fff; border: .7px solid #DEE0E6; box-shadow: 0 3px 4.5px -.5px rgba(50,60,85,.09); display: flex; padding: 4px; }}
.flat {{ position: absolute; left: 0; bottom: 0; width: 402px; height: 83px; background: #fff; border-top: .7px solid #DEE0E6; display: flex; padding: 0 6px 34px; }}
.it {{ flex: 1; position: relative; display: flex; flex-direction: column; align-items: center; justify-content: center; gap: {3*S:.2f}px; }}
.flat .it {{ padding-top: 2px; }}
.bub {{ position: absolute; inset: 0; border-radius: 26px; background: rgba(60,70,90,.15); }}
.flat .bub {{ inset: 4px 8px 2px; border-radius: 22px; }}
.ic {{ position: relative; height: {22*S:.2f}px; display: grid; place-items: center; }}
.lb {{ position: relative; font-weight: 600; font-size: {9.5*S:.2f}px; line-height: 1; }}
.indicator {{ position: absolute; left: 134px; bottom: 8px; width: 134px; height: 5px; border-radius: 3px; background: #000; }}
{SQUARE if kind in ('square', 'clean_a', 'clean_b', 'clean_a_clock', 'card_line', 'card_line_on', 'icons_v2', 'icons_v2_konto', 'icons_v3', 'icons_v3_konto', 'icons_q', 'icons_q_konto') or kind.startswith('qf_') or kind.startswith('eq') else ''}{CLEAN_A if kind in ('clean_a', 'clean_b', 'clean_a_clock', 'card_line', 'card_line_on', 'icons_v2', 'icons_v2_konto', 'icons_v3', 'icons_v3_konto', 'icons_q', 'icons_q_konto') or kind.startswith('qf_') or kind.startswith('eq') else ''}{CLEAN_B if kind == 'clean_b' else ''}{SEARCH.get(kind, '')}</style></head><body>
<svg class="map" width="402" height="874" viewBox="0 0 402 874">
  <rect width="402" height="874" fill="#EEF0E8"/>
  <path d="M-10 250 C120 270 260 230 420 260" stroke="#fff" stroke-width="14" fill="none"/>
  <path d="M-10 520 C140 500 280 560 420 530" stroke="#fff" stroke-width="10" fill="none"/>
  <path d="M120 -10 C110 200 150 500 130 900" stroke="#fff" stroke-width="12" fill="none"/>
  <path d="M300 -10 C320 300 270 600 310 900" stroke="#fff" stroke-width="9" fill="none"/>
  <path d="M-10 380 L420 420" stroke="#fff" stroke-width="6" fill="none"/>
  <rect x="160" y="440" width="110" height="60" rx="14" fill="#DCE9D5"/>
  <path d="M0 640 C100 610 240 660 402 620 L402 700 L0 700Z" fill="#DDE8F2"/>
</svg>
<div class="dot"></div>
<div class="island"></div><div class="status"><span>9:41</span><span>●●●● ▭</span></div>
<div class="pill"><svg width="18" height="18" viewBox="0 0 24 24" stroke="#1B1C20" stroke-width="2" stroke-linecap="round"><path d="M4 7h16M4 12h16M4 17h16"/></svg><svg width="22" height="22" viewBox="0 0 24 24"><path d="M12 2a7 7 0 0 0-7 7c0 5 7 13 7 13s7-8 7-13a7 7 0 0 0-7-7z" fill="#E8553E"/><circle cx="12" cy="9" r="2.6" fill="#fff"/></svg></div>
<div class="sheet"><div class="handle"></div>
  <div class="field"><svg width="23" height="23" viewBox="0 0 24 24" fill="none" stroke="#1B1C20" stroke-width="2.4" stroke-linecap="round"><circle cx="10.5" cy="10.5" r="6.5"/><path d="M15.5 15.5L20 20"/></svg>
  <div class="q">Vart vill du åka?</div><div class="later"><svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="#1B1C20" stroke-width="2" stroke-linecap="round"><rect x="3" y="4.5" width="18" height="17" rx="4"/><path d="M3 10H21M8 2.5V6M16 2.5V6"/></svg>Senare</div></div>
</div>
{bar(kind)}
<div class="indicator"></div>
</body></html>'''


if __name__ == '__main__':
    import sys
    names = sys.argv[1:] or ['today', 'a', 'b']
    for n in names:
        open(os.path.join(OUT, f'home_{n}.html'), 'w').write(page(n))
    subprocess.run(['node', os.path.join(os.path.dirname(__file__), 'shot.js'), OUT] + names, check=True)
    from PIL import Image, ImageDraw, ImageFont
    font = ImageFont.truetype(os.path.join(ROOT, 'assets/fonts/inter/Inter-SemiBold.ttf'), 40)
    labels = {'today': 'Före (i dag)', 'a': 'A: rak list', 'b': 'B: rak list, utan grå markering',
              'square': 'Efter: arket med raka hörn', 'clean_a': 'A: utan skuggor',
              'clean_b': 'B: utan skuggor och handtag', 'clean_a_clock': 'Efter: Aktivitet utan pil',
              'card_line': 'Efter: ny Betalning', 'card_line_on': 'Efter: Betalning vald',
              'icons_v2': 'Efter: nya Betalning + Konto', 'icons_v2_konto': 'Efter: Konto vald',
              'icons_v3': 'Efter: Personlig-ikonen', 'icons_v3_konto': 'Efter: Konto vald',
              'icons_q': 'Efter (bästa kvalitet)', 'icons_q_konto': 'Efter: Konto vald',
              'qf_hem': 'Hem vald', 'qf_betalning': 'Betalning vald',
              'qf_aktivitet': 'Aktivitet vald', 'qf_konto': 'Konto vald', 'eq': 'Efter: alla ikoner lika stora',
              'eq_s1': '1  Vit, 3D-kant', 'eq_s2': '2  Vit, tunn kant', 'eq_s3': '3  Ljusgrön',
              'eq_s4': '4  Ljusare grå'}
    if 'eq_s1' in names:
        labels['eq'] = 'I dag'
    if 'icons_v2' in names or 'icons_v3' in names:
        labels['clean_a_clock'] = 'Före'
    if names == ['clean_a_clock', 'card_line', 'card_line_on']:
        labels['clean_a_clock'] = 'Före'
    if names == ['clean_a', 'clean_a_clock']:
        labels['clean_a'] = 'Före (rent ark A)'
    if names == ['square', 'clean_a', 'clean_b']:
        labels['square'] = 'Före (rakt ark)'
    labels = [labels[n] for n in names]
    ims = [Image.open(os.path.join(OUT, f'home_{n}_402x874@3x.png')) for n in names]
    ims = [im.resize((im.width * 2 // 3, im.height * 2 // 3), Image.LANCZOS) for im in ims]
    w, h = ims[0].size
    pad, head = 60, 110
    c = Image.new('RGB', (w * len(ims) + pad * (len(ims) + 1), h + head + pad), '#EEF0F4')
    d = ImageDraw.Draw(c)
    for i, (im, lab) in enumerate(zip(ims, labels)):
        x = pad + i * (w + pad)
        d.text((x, 40), lab, fill='#1B1C20', font=font)
        mask = Image.new('L', im.size, 0)
        ImageDraw.Draw(mask).rounded_rectangle([0, 0, w - 1, h - 1], 90, fill=255)
        c.paste(im, (x, head), mask)
    board = ('home_search_box_colours.png' if 'eq_s1' in names else
             'home_picked_filled_4_tabs.png' if 'qf_hem' in names else
             'home_icons_best_quality.png' if 'icons_q' in names else
             'home_konto_personal_icon_before_after.png' if 'icons_v3' in names else
             'home_card_person_before_after.png' if 'icons_v2' in names else
             'home_payment_icon_before_after.png' if 'card_line' in names else
             'home_activity_icon_before_after.png' if 'clean_a_clock' in names else
             'home_clean_sheet_before_a_b.png' if 'clean_a' in names else
             'home_square_before_after.png' if 'square' in names else 'home_tabbar_before_a_b.png')
    c.save(os.path.join(OUT, board))
    for n in names:
        os.remove(os.path.join(OUT, f'home_{n}.html'))
    print('ok')
