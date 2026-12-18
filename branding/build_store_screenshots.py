#!/usr/bin/env python3
"""Frames raw captures (build/store_shots, from capture_store_shots.sh) into
Play Store screenshots with captions: phone 1080x1920, tablets 1440x2560.
Needs ImageMagick (magick) and rsvg-convert."""
import os, subprocess, tempfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
RAW = os.path.join(ROOT, 'build/store_shots')
OUT = os.path.join(ROOT, 'branding/store')
ICON_SVG = os.path.join(ROOT, 'branding/kingtile_icon.svg')

# (raw file, headline line 1, headline line 2 (gold), small subline)
SHOTS = [
    ('01_hero_b', 'MERGE TILES', 'CROWN THE KING', 'Drag a tile onto its twin. Double up!'),
    ('02_combo_b', 'CHAIN COMBOS', 'FOR BIG SCORES', 'Merge again and again for bonus points'),
    ('03_levels', '36 LEVELS', 'WIN STREAKS', 'Win 5 in a row to unlock Streak Levels'),
    ('06_dark', 'PLAY OFFLINE', 'ANYWHERE', 'No Wi-Fi, no account, no login'),
    ('07_win', 'REACH THE GOAL', 'EARN 3 STARS', 'Plan every move to master each level'),
    ('05_themes', '5 STUNNING', 'THEMES', 'From candy gummy to neon glow'),
    ('04_hint', 'STUCK?', 'GET A FREE HINT', 'Free Undo and Hint on every level'),
]

W, H = 1080, 1920
tmp = tempfile.mkdtemp()
ICON = os.path.join(tmp, 'icon.png')
subprocess.run(['rsvg-convert', '-w', '400', '-h', '400', ICON_SVG, '-o', ICON], check=True)

def sh(*a):
    subprocess.run(a, check=True)

def screen_png(name):
    """Crop the Android status bar and round the corners."""
    src = os.path.join(RAW, name + '.png')
    out = os.path.join(tmp, name + '_screen.png')
    sh('magick', src, '-crop', '1080x2230+0+170', '+repage',
       '(', '-size', '1080x2230', 'xc:none', '-fill', 'white',
       '-draw', 'roundrectangle 0,0 1079,2229 70,70', ')',
       '-compose', 'DstIn', '-composite', out)
    return out

def svg_for(i, screen, l1, l2, sub):
    grid = ''.join(f'<rect x="{x}" y="{y}" width="112" height="112" rx="24"/>'
                   for x in range(-20, W, 128) for y in range(-40, H, 128))
    # Phone: 800 wide, screen inside a 22px bezel, bleeding off the bottom.
    pw, bez = 800, 22
    sw = pw - 2 * bez
    shh = sw * 2230 / 1080
    px, py = (W - pw) / 2, 520
    rays = ''.join(
        f'<path d="M540,900 L{540+1400*__import__("math").cos(a):.0f},{900+1400*__import__("math").sin(a):.0f} '
        f'L{540+1400*__import__("math").cos(a+0.09):.0f},{900+1400*__import__("math").sin(a+0.09):.0f} Z"/>'
        for a in [k * 0.3 for k in range(21)])
    badge = ''
    if False:  # app icon already sits next to screenshots on Play
        badge = (f'<image href="{ICON}" x="{W-245}" y="{py-80}" width="190" height="190" '
                 f'clip-path="url(#ic)"/>')
    return f'''<svg xmlns="http://www.w3.org/2000/svg" width="{W}" height="{H}" viewBox="0 0 {W} {H}">
<defs>
  <radialGradient id="bg" cx="540" cy="760" r="1250" gradientUnits="userSpaceOnUse">
    <stop offset="0" stop-color="#F23A4E"/><stop offset=".3" stop-color="#C8102E"/>
    <stop offset=".7" stop-color="#7A0620"/><stop offset="1" stop-color="#2E0010"/></radialGradient>
  <linearGradient id="gold" x1="0" y1="0" x2="0" y2="1">
    <stop offset="0" stop-color="#FFF1B0"/><stop offset=".5" stop-color="#FFD23D"/><stop offset="1" stop-color="#F5A11C"/></linearGradient>
  <radialGradient id="ray" cx="540" cy="900" r="1100" gradientUnits="userSpaceOnUse">
    <stop offset="0" stop-color="#FFD23D" stop-opacity=".22"/><stop offset="1" stop-color="#FFD23D" stop-opacity="0"/></radialGradient>
  <filter id="sh" x="-20%" y="-20%" width="140%" height="140%"><feGaussianBlur stdDeviation="22"/></filter>
  <clipPath id="ic"><rect x="{W-245}" y="{py-80}" width="190" height="190" rx="44"/></clipPath>
</defs>
<rect width="{W}" height="{H}" fill="url(#bg)"/>
<g fill="url(#ray)">{rays}</g>
<g fill="#fff" opacity=".04">{grid}</g>
<g font-family="Inter" text-anchor="middle" font-weight="900">
  <text x="540" y="190" font-size="104" fill="#2E0010" opacity=".4" transform="translate(4 8)">{l1}</text>
  <text x="540" y="190" font-size="104" fill="#fff">{l1}</text>
  <text x="540" y="310" font-size="{96 if len(l2) < 15 else 84}" fill="#2E0010" opacity=".4" transform="translate(4 8)">{l2}</text>
  <text x="540" y="310" font-size="{96 if len(l2) < 15 else 84}" fill="url(#gold)">{l2}</text>
  <text x="540" y="400" font-size="40" font-weight="700" fill="#fff" opacity=".88">{sub}</text>
</g>
<rect x="{px}" y="{py+30}" width="{pw}" height="{H}" rx="92" fill="#1A0008" opacity=".6" filter="url(#sh)"/>
<rect x="{px}" y="{py}" width="{pw}" height="{H}" rx="92" fill="#14090D"/>
<rect x="{px+3}" y="{py+3}" width="{pw-6}" height="{H}" rx="89" fill="none" stroke="#5A3A44" stroke-width="3"/>
<image href="{screen}" x="{px+bez}" y="{py+bez}" width="{sw}" height="{shh:.0f}"/>
{badge}
</svg>'''

def render(i, raw, l1, l2, sub):
    screen = screen_png(raw)
    svg = os.path.join(tmp, f'{i}.svg')
    open(svg, 'w').write(svg_for(i, screen, l1, l2, sub))
    n = f'{i+1:02d}_{raw.split("_")[1]}'
    for folder, w, h in [('phone', 1080, 1920), ('tablet_7in', 1440, 2560), ('tablet_10in', 1440, 2560)]:
        d = os.path.join(OUT, folder); os.makedirs(d, exist_ok=True)
        png = os.path.join(tmp, f'{i}_{w}.png')
        sh('rsvg-convert', '-w', str(w), '-h', str(h), svg, '-o', png)
        # Play wants no transparency; JPEG-quality PNG keeps files small.
        sh('magick', png, '-background', '#7A0620', '-alpha', 'remove', '-alpha', 'off',
           os.path.join(d, f'{n}.png'))

for i, s in enumerate(SHOTS):
    render(i, *s)
print('done')
