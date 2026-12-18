# Fond de la fenêtre du DMG (660 × 400 points) aux couleurs de l'icône :
# nuit bleu canard, étoiles, flèche dorée de l'app vers Applications.
import random, sys
W, H = 660, 400
APP, APPS, Y = 170, 490, 200   # centres des icônes (mêmes valeurs que creer-dmg.sh)
random.seed(7)
etoiles = []
while len(etoiles) < 70:
    x, y = random.uniform(8, W - 8), random.uniform(8, H - 8)
    # loin des icônes et des textes
    if any((x - cx) ** 2 + (y - Y) ** 2 < 95 ** 2 for cx in (APP, APPS)):
        continue
    if 30 < y < 92 and 150 < x < 510:
        continue
    if 310 < y < 380 and 90 < x < 570:
        continue
    r = random.choice([0.7, 0.9, 1.1, 1.4])
    o = random.uniform(0.25, 0.85)
    c = '#ffffff' if random.random() < 0.75 else '#f6d98a'
    etoiles.append(f'<circle cx="{x:.1f}" cy="{y:.1f}" r="{r}" fill="{c}" opacity="{o:.2f}"/>')

def scintille(x, y, r, o):
    k = r * 0.22
    d = (f'M{x},{y-r} Q{x+k},{y-k} {x+r},{y} Q{x+k},{y+k} {x},{y+r} '
         f'Q{x-k},{y+k} {x-r},{y} Q{x-k},{y-k} {x},{y-r} Z')
    return f'<path d="{d}" fill="#e8b84b" opacity="{o}"/>'

# Flèche : un arc doré en pointillés, entre les deux icônes, et sa pointe
x0, x1 = APP + 92, APPS - 92
fleche = (f'<path d="M{x0},{Y} Q{(x0 + x1) / 2},{Y - 34} {x1 - 6},{Y - 4}" fill="none" stroke="url(#or)" '
          f'stroke-width="4" stroke-linecap="round" stroke-dasharray="1 11"/>'
          f'<path d="M{x1 - 20},{Y - 16} L{x1},{Y - 2} L{x1 - 22},{Y + 6}" fill="none" stroke="url(#or)" '
          f'stroke-width="4" stroke-linecap="round" stroke-linejoin="round"/>')

svg = f'''<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {W} {H}" width="{W}" height="{H}">
  <defs>
    <radialGradient id="nuit" cx="{W/2}" cy="150" r="460" gradientUnits="userSpaceOnUse">
      <stop offset="0" stop-color="#17505b"/>
      <stop offset="0.6" stop-color="#0c3038"/>
      <stop offset="1" stop-color="#051419"/>
    </radialGradient>
    <linearGradient id="or" x1="0" y1="0" x2="1" y2="0">
      <stop offset="0" stop-color="#fbe7a6"/>
      <stop offset="1" stop-color="#e8b84b"/>
    </linearGradient>
    <radialGradient id="halo" cx="0" cy="0" r="1">
      <stop offset="0" stop-color="#2b8c9c" stop-opacity="0.35"/>
      <stop offset="1" stop-color="#2b8c9c" stop-opacity="0"/>
    </radialGradient>
  </defs>
  <rect width="{W}" height="{H}" fill="url(#nuit)"/>
  <ellipse cx="{APP}" cy="{Y}" rx="110" ry="110" fill="url(#halo)"/>
  <ellipse cx="{APPS}" cy="{Y}" rx="110" ry="110" fill="url(#halo)"/>
  {''.join(etoiles)}
  {scintille(118, 70, 9, 0.9)}{scintille(560, 92, 7, 0.75)}{scintille(612, 300, 6, 0.6)}{scintille(52, 318, 6, 0.6)}
  <text x="{W/2}" y="62" text-anchor="middle" font-family="Fira Sans" font-weight="600" font-size="26" fill="#f4efe2" letter-spacing="0.5">O.V.E.R. Insomnie</text>
  <text x="{W/2}" y="86" text-anchor="middle" font-family="Fira Sans" font-size="13" fill="#e8b84b" letter-spacing="2">GARDE TON MAC ÉVEILLÉ</text>
  {fleche}
  <!-- Sous les noms des icônes : une pastille bleu canard moyen, lisible avec
       le texte noir du mode clair comme avec le texte blanc du mode sombre. -->
  <rect x="{APP - 78}" y="{Y + 66}" width="156" height="28" rx="14" fill="#5f8d93" opacity="0.95"/>
  <rect x="{APPS - 62}" y="{Y + 66}" width="124" height="28" rx="14" fill="#5f8d93" opacity="0.95"/>
  <text x="{W/2}" y="338" text-anchor="middle" font-family="Fira Sans" font-weight="500" font-size="15" fill="#f4efe2">Glisse l’app dans le dossier Applications</text>
  <text x="{W/2}" y="362" text-anchor="middle" font-family="Fira Sans" font-size="12" fill="#9fc3c8">Au premier lancement, macOS te demandera ton mot de passe une seule fois.</text>
</svg>
'''
open(sys.argv[1], 'w').write(svg)
