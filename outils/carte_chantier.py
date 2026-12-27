#!/usr/bin/env python3
"""Fabrique la grande grotte du Grand chantier (scripts/carte_chantier.gd), toujours la même (graine fixe).
   python3 outils/carte_chantier.py            (puis relancer les essais)
Mêmes lettres que la carte de Donnees : # roche, ~ mer, 0 bas, 1 et 2 hauts, c/C cuivre, f/F fer, n nacre,
p fond du phare, k corail, H Cœur (2 × 2), G Grand Phare (3 × 3), « . » le reste de ces deux bâtiments."""
import math, random, os

L, H = 112, 90
CX, CY = 54, 45            # le Grand Phare
GRAINE = 20261227
SEUIL = 0.44
rnd = random.Random(GRAINE)


def bruit(echelle, graine):
    r = random.Random(graine)
    gw, gh = (L + 100) // echelle + 3, (H + 10) // echelle + 3
    g = [[r.random() for _ in range(gw)] for _ in range(gh)]
    def f(x, y):
        fx, fy = x / echelle, y / echelle
        x0, y0 = int(fx), int(fy)
        tx, ty = fx - x0, fy - y0
        tx, ty = tx * tx * (3 - 2 * tx), ty * ty * (3 - 2 * ty)
        a = g[y0][x0] * (1 - tx) + g[y0][x0 + 1] * tx
        b = g[y0 + 1][x0] * (1 - tx) + g[y0 + 1][x0 + 1] * tx
        return a * (1 - ty) + b * ty
    return f


n1, n2, n3 = bruit(11, GRAINE + 1), bruit(5, GRAINE + 2), bruit(14, GRAINE + 3)
grille = [['#'] * L for _ in range(H)]
for y in range(2, H - 2):
    for x in range(2, L - 2):
        dx, dy = (x - CX) / (L * 0.5), (y - CY) / (H * 0.5)
        forme = 1.0 - max(abs(dx) ** 3 + abs(dy) ** 3, 0.0) ** (1 / 3) * 0.95
        v = forme * 0.65 + n1(x, y) * 0.45 + n2(x, y) * 0.2
        if v > SEUIL:
            e = n3(x, y) * 0.8 + n2(x + 40, y) * 0.35
            # la mer : à l'est et au sud-est
            mer = (x - CX) / L * 1.7 + (y - CY) / H * 0.9 + n1(x + 70, y) * 0.5
            if mer > 1.0:
                grille[y][x] = '~'
            elif mer > 0.62 or e < 0.45:
                grille[y][x] = '0'
            elif e < 0.78:
                grille[y][x] = '1'
            else:
                grille[y][x] = '2'

# Le plateau du Grand Phare et du Cœur.
for y in range(CY - 5, CY + 6):
    for x in range(CX - 8, CX + 7):
        if (x - CX + 1) ** 2 / 64 + (y - CY - 1) ** 2 / 30 <= 1.0:
            grille[y][x] = '1'


def voisins(x, y):
    for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
        if 0 <= x + dx < L and 0 <= y + dy < H:
            yield x + dx, y + dy

# Pas de marche infranchissable : jamais une case 0 contre une case 2.
for _ in range(3):
    for y in range(H):
        for x in range(L):
            if grille[y][x] == '0' and any(grille[b][a] == '2' for a, b in voisins(x, y)):
                grille[y][x] = '1'

# Tout ce qu'on ne peut pas atteindre à pied depuis le phare devient de la roche (la mer reste si elle touche).
vu = {(CX, CY)}
pile = [(CX, CY)]
while pile:
    x, y = pile.pop()
    for a, b in voisins(x, y):
        if (a, b) not in vu and grille[b][a] in '012~':
            vu.add((a, b))
            pile.append((a, b))
for y in range(H):
    for x in range(L):
        ch = grille[y][x]
        if ch in '012' and (x, y) not in vu:
            grille[y][x] = '#'
        if ch == '~' and (x, y) not in vu:
            grille[y][x] = '#'
for y in range(H):
    for x in range(L):
        if x < 2 or y < 2 or x >= L - 2 or y >= H - 2:
            grille[y][x] = '#'

def dist(x, y):
    return math.hypot(x - CX, (y - CY) * 1.1)

libre = lambda x, y: grille[y][x] in '012' and abs(x - CX) + abs(y - CY) > 6

def amas(lettre_bas, lettre_haut, nombre, dmin, dmax, taille=(1, 3), bas_seul=False):
    poses = 0
    essais = 0
    while poses < nombre and essais < 20000:
        essais += 1
        x, y = rnd.randrange(3, L - 3), rnd.randrange(3, H - 3)
        if not (dmin <= dist(x, y) <= dmax) or not libre(x, y):
            continue
        if bas_seul and grille[y][x] != '0':
            continue
        if any(grille[b][a] in 'cCfFnkp' for a in range(x - 3, x + 4) for b in range(y - 3, y + 4)):
            continue
        n = rnd.randint(*taille)
        cx, cy = x, y
        for _ in range(n):
            if libre(cx, cy) and (not bas_seul or grille[cy][cx] == '0'):
                grille[cy][cx] = lettre_bas if grille[cy][cx] == '0' else lettre_haut
            cx, cy = rnd.choice(list(voisins(cx, cy)))
        poses += 1

amas('c', 'C', 20, 6, 26)
amas('f', 'F', 18, 26, 60)
amas('n', 'n', 16, 24, 70, (1, 2), bas_seul=True)
# Les fonds du phare : des cuvettes basses, loin, avec du corail-lumière au milieu.
poses = 0
essais = 0
while poses < 9 and essais < 20000:
    essais += 1
    x, y = rnd.randrange(4, L - 4), rnd.randrange(4, H - 4)
    if dist(x, y) < 32:
        continue
    zone = [(a, b) for a in range(x - 1, x + 2) for b in range(y - 1, y + 2)]
    if not all(grille[b][a] == '0' for a, b in zone):
        continue
    for a, b in zone:
        grille[b][a] = 'p'
    grille[y][x] = 'k'
    if rnd.random() < 0.5:
        grille[y][x + 1] = 'k'
    poses += 1

# Le Grand Phare (3 × 3) et le Cœur (2 × 2), à l'ouest du phare.
for b in range(3):
    for a in range(3):
        grille[CY - 1 + b][CX - 1 + a] = '.'
grille[CY - 1][CX - 1] = 'G'
for b in range(2):
    for a in range(2):
        grille[CY + b][CX - 6 + a] = '.'
grille[CY][CX - 6] = 'H'

lignes = [''.join(r) for r in grille]

# La pureté de chaque amas de gisement (1 pauvre, 2 normal, 3 pur) : pauvre près du phare, pur loin.
# Tirée avec son propre hasard, après la carte : la carte reste la même qu'au lot 1.
rp = random.Random(GRAINE + 99)
purete = [['.'] * L for _ in range(H)]
for y in range(H):
    for x in range(L):
        ch = grille[y][x]
        if ch not in 'cCfFnk' or purete[y][x] != '.':
            continue
        sorte = ch.lower()
        amas = [(x, y)]
        pile = [(x, y)]
        purete[y][x] = '?'
        while pile:
            a, b = pile.pop()
            for u, v in voisins(a, b):
                if grille[v][u].lower() == sorte and purete[v][u] == '.':
                    purete[v][u] = '?'
                    amas.append((u, v))
                    pile.append((u, v))
        d = dist(x, y)
        t = rp.random()
        if d < 18:
            q = '1' if t < 0.6 else '2'
        elif d < 35:
            q = '1' if t < 0.2 else ('2' if t < 0.85 else '3')
        else:
            q = '2' if t < 0.55 else '3'
        for a, b in amas:
            purete[b][a] = q
lignes_purete = [''.join(r).replace('?', '.') for r in purete]
compte = {k: sum(l.count(k) for l in lignes) for k in '0123cCfFnpk~#'}
dest = os.path.join(os.path.dirname(__file__), '..', 'scripts', 'carte_chantier.gd')
with open(dest, 'w') as f:
    f.write('## La grande grotte du Grand chantier (%d × %d), fabriquée par outils/carte_chantier.py : ne pas modifier à la main.\n' % (L, H))
    f.write('class_name CarteChantier\nextends RefCounted\n\nconst CARTE := [\n')
    for l in lignes:
        f.write('\t"%s",\n' % l)
    f.write(']\n\n## La pureté des gisements : 1 pauvre (2 fois plus lent), 2 normal, 3 pur (2 fois plus rapide).\nconst PURETE := [\n')
    for l in lignes_purete:
        f.write('\t"%s",\n' % l)
    f.write(']\n')
print('pureté', {k: sum(l.count(k) for l in lignes_purete) for k in '123'})
print(compte, 'ouvert', sum(compte[k] for k in compte if k != '#'))
print('\n'.join(lignes))
