#!/usr/bin/env python3
"""Self-hosted v002: local fonts + Tabler icons, remove Google Fonts / jsDelivr links. Exact edits."""
import os, re, shutil, sys
R = sys.argv[1].rstrip('/') + '/src/'
F = '/home/claude/build/fonts274/'
OUT_DIR = R + 'Public/assets/fonts/'
os.makedirs(OUT_DIR + 'files', exist_ok=True)

# family -> (package dir, file prefix, weights, styles, subsets)
FAMILIES = [
    ('Public Sans',    'fontsource-public-sans',    'public-sans',    [300, 400, 500, 600, 700], ['normal', 'italic'], ['latin', 'latin-ext']),
    ('Chakra Petch',   'fontsource-chakra-petch',   'chakra-petch',   [400, 500, 600, 700],      ['normal'],           ['latin', 'latin-ext']),
    ('Share Tech Mono','fontsource-share-tech-mono','share-tech-mono',[400],                     ['normal'],           ['latin']),
    ('Cairo',          'fontsource-cairo',          'cairo',          [300, 400, 500, 600, 700, 800], ['normal'],      ['arabic', 'latin', 'latin-ext']),
    ('JetBrains Mono', 'fontsource-jetbrains-mono', 'jetbrains-mono', [400, 500, 600, 700],      ['normal'],           ['latin', 'latin-ext']),
    ('Open Sans',      'fontsource-open-sans',      'open-sans',      [400, 600],                ['normal'],           ['latin', 'latin-ext']),
    ('Ubuntu',         'fontsource-ubuntu',         'ubuntu',         [300, 400, 500, 700],      ['normal'],           ['latin', 'latin-ext']),
]
css, missing = [], []
for fam, pkg, pre, weights, styles, subsets in FAMILIES:
    for w in weights:
        for st in styles:
            for sub in subsets:
                name = f'{pre}-{sub}-{w}-{st}.woff2'
                src = F + pkg + '/files/' + name
                if not os.path.exists(src):
                    missing.append(name); continue
                shutil.copy2(src, OUT_DIR + 'files/' + name)
                css.append(f"@font-face{{font-family:'{fam}';font-style:{st};font-weight:{w};font-display:swap;src:url(files/{name}) format('woff2');}}")
open(OUT_DIR + 'fonts.css', 'w').write('/* Local copies of the fonts the panel used to load from Google Fonts (OFL / Ubuntu Font Licence). */\n' + '\n'.join(css) + '\n')
for pkg in ('fontsource-public-sans', 'fontsource-cairo', 'fontsource-ubuntu'):
    if os.path.exists(F + pkg + '/LICENSE'):
        shutil.copy2(F + pkg + '/LICENSE', OUT_DIR + 'LICENSE-' + pkg.replace('fontsource-', '') + '.txt')
print(f"fonts.css: {len(css)} faces; missing: {missing[:8]}{'...' if len(missing) > 8 else ''}")

# Tabler icons 2.44.0 (MIT)
TD = R + 'Public/assets/admin/vendor/fonts/tabler/'
os.makedirs(TD + 'fonts', exist_ok=True)
shutil.copy2(F + 'tabler-icons-webfont/tabler-icons.min.css', TD + 'tabler-icons.min.css')
for ext in ('woff2', 'woff', 'ttf'):
    shutil.copy2(F + f'tabler-icons-webfont/fonts/tabler-icons.{ext}', TD + f'fonts/tabler-icons.{ext}')
shutil.copy2(F + 'tabler-icons-webfont/LICENSE', TD + 'LICENSE.txt')
print('tabler icons copied')

LOCAL = '<link rel="stylesheet" href="/assets/fonts/fonts.css">'
def sub_file(path, expect_min=1):
    p = R + path
    s = open(p, encoding='utf-8').read()
    o = s
    # drop preconnect hints to Google Fonts
    s = re.sub(r'[ \t]*<link rel="preconnect" href="https://fonts\.(googleapis|gstatic)\.com"[^>]*>\n', '', s)
    # stylesheet links (single- or multi-line) -> local
    s, n = re.subn(r'<link\s+rel="stylesheet"\s+href="https://fonts\.googleapis\.com/[^"]*"\s*/?>', LOCAL, s, flags=re.S)
    s, n2 = re.subn(r'<link\s*\n\s*href="https://fonts\.googleapis\.com/[^"]*"\s*\n\s*rel="stylesheet"\s*/?>', LOCAL, s, flags=re.S)
    if 'fonts.googleapis.com' in s or 'fonts.gstatic.com' in s or (n + n2) < expect_min:
        sys.exit(f'MISMATCH {path}: replaced {n + n2}, remaining refs: {s.count("fonts.googleapis.com")}')
    open(p, 'w', encoding='utf-8').write(s)
    print('ok', path, n + n2)

for v in ['Public/Views/admin/header.php', 'Public/Views/admin/login.php', 'Public/Views/layouts/reseller/header.php',
          'Public/Views/reseller/login.php', 'Public/Views/layouts/player_v2/header.php', 'Public/Views/player_v2/login.php',
          'Public/Views/portal/index.php']:
    sub_file(v)

def exact(path, old, new):
    p = R + path; s = open(p, encoding='utf-8').read()
    if s.count(old) != 1:
        sys.exit(f'MISMATCH {path}: {s.count(old)}')
    open(p, 'w', encoding='utf-8').write(s.replace(old, new)); print('ok', path)

exact('Public/assets/player/css/main.css',
      '@import url("https://fonts.googleapis.com/css2?family=Open+Sans:wght@400;600&family=Ubuntu:wght@300;400;500;700&display=swap");',
      '@import url("/assets/fonts/fonts.css");')
exact('Public/Views/portal/index.php',
      'href="https://cdn.jsdelivr.net/npm/@tabler/icons-webfont@2.44.0/tabler-icons.min.css"',
      'href="/assets/admin/vendor/fonts/tabler/tabler-icons.min.css"')
# error page: drop the Google Fonts link (falls back to system fonts)
p = R + 'Core/Error/ErrorResponder.php'; s = open(p, encoding='utf-8').read()
s2 = re.sub(r'<link href="https://fonts\.googleapis\.com/css\?family=Montserrat:200,400,700" rel="stylesheet">', '', s)
if s2 == s:
    sys.exit('MISMATCH ErrorResponder')
open(p, 'w', encoding='utf-8').write(s2); print('ok Core/Error/ErrorResponder.php')
print('ALL OK')
