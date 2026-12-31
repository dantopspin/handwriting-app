"""Makes the unclear letters of the built-in hands clear. Run: python3 redraw.py
Starts from the recorded letters kept in originals/, so it can be run again and again."""
import json, math, os, random
HERE = os.path.dirname(os.path.abspath(__file__))
hands = {}
def hand(h):
    if h not in hands: hands[h] = json.load(open(f'{HERE}/{h}.json'))
    return hands[h]['glyphs']
os.makedirs(HERE + '/originals', exist_ok=True)
kept_path = HERE + '/originals/letters.json'
kept = json.load(open(kept_path)) if os.path.exists(kept_path) else {}
def original(h, c):
    if c not in kept.setdefault(h, {}): kept[h][c] = hand(h)[c]
    return json.loads(json.dumps(kept[h][c]))

def spline(points):
    """A smooth line through the points. A point given twice is a sharp corner."""
    out, part, parts = [], [points[0]], []
    for a, b in zip(points, points[1:]):
        if a == b: parts.append(part); part = [b]
        else: part.append(b)
    parts.append(part)
    for P in parts:
        Q = [P[0]] + P + [P[-1]]
        for i in range(1, len(Q) - 2):
            a, b, c, d = Q[i-1:i+3]
            n = max(3, int(math.hypot(c[0]-b[0], c[1]-b[1]) / .06))
            for k in range(n):
                t = k / n
                out.append([.5*(2*b[j]+(c[j]-a[j])*t+(2*a[j]-5*b[j]+4*c[j]-d[j])*t*t+(3*b[j]-a[j]-3*c[j]+d[j])*t**3) for j in (0, 1)])
        out.append(list(P[-1]))
    return out
def glyph(lines):
    t, strokes = 0, []
    for line in lines:
        s = []
        for x, y in line:
            if s: t += .012 + .05 * math.hypot(x - s[-1]['x'], y - s[-1]['y'])
            s.append(dict(x=round(x, 3), y=round(y, 3), t=round(t, 3)))
        strokes.append(s); t += .12
    return dict(strokes=strokes)
def moved(g, f): return dict(strokes=[[dict(x=round(f(p['x'], p['y'])[0], 3), y=round(f(p['x'], p['y'])[1], 3), t=p['t']) for p in s] for s in g['strokes']])
def another(g, seed):
    """The same letter written once more: a little wider or narrower, and leaning a little differently."""
    r = random.Random(seed); w, h, lean = r.choice([.92, 1.08]), r.uniform(.97, 1.03), r.choice([-.05, .05])
    sway = [r.uniform(-.02, .02) for _ in range(2)]
    return moved(g, lambda x, y: (x*w - y*lean + sway[0]*math.sin(3*y), y*h + sway[1]*math.sin(4*x)))
def reuse(h, c, good):
    v = original(h, c)
    v[1 - good] = another(v[good], h + c); hand(h)[c] = v
def draw(h, c, *lines):
    original(h, c)
    r = random.Random(h + c); g = []
    for v in range(2):
        k = 0 if v == 0 else .035
        shaken = {}
        def shake(p): return shaken.setdefault(p, (p[0]*(1 + 1.5*k) + r.uniform(-k, k), p[1] + r.uniform(-k, k)))
        g.append(glyph([spline([shake(p) for p in l]) for l in lines]))
    hand(h)[c] = g

# "k" with arms as tall as its stem is a "K". The recorded strokes stay; the arms become lower, the stem longer.
def k(h, versions, wide=1, base=0):
    out = []
    for g in versions:
        stem, rest = g['strokes'][0], [p for s in g['strokes'][1:] for p in s]
        low = max(range(len(stem)), key=lambda i: stem[i]['y'])
        arm_in_stem = h == 'quick'
        arms = rest + (stem[low:] if arm_in_stem else [])
        top, bottom = min(p['y'] for p in arms), max(p['y'] for p in arms)
        s_top, s_bottom = min(p['y'] for p in stem), stem[low]['y']
        left = min(p['x'] for p in stem)
        for si, s in enumerate(g['strokes']):
            for i, p in enumerate(s):
                if si == 0 and (i <= low or not arm_in_stem): p['y'] = round((p['y'] - s_bottom) / (s_bottom - s_top) * 1.95, 3)
                else:
                    p['y'] = round((p['y'] - bottom) / (bottom - top) * 1.0, 3)
                    p['x'] = round(left + (p['x'] - left) * wide, 3)
        out.append(g)
    hand(h)['k'] = out
k('easy', original('easy', 'k'), .85)
k('quick', original('quick', 'k'), .85)
k('upright', original('upright', 'k'), .85)
first = original('tidy', 'k')[0]
k('tidy', [first, another(first, 'tidy k')], .68)
draw('slender', 'k', [(.2, -1.75), (.12, -.9), (.02, .02)], [(.56, -.98), (.34, -.72), (.09, -.47), (.09, -.47), (.32, -.26), (.6, .02)])

# Written again from the writer's own clear version.
for h, c, good in [('flowing','9',1), ('flowing','1',0), ('flowing',')',0), ('quick','5',1), ('quick','8',1), ('quick',')',0),
                   ('slender','x',1), ('slender','X',0), ('small','D',1), ('small','g',1), ('small','X',0),
                   ('tidy','U',0), ('upright','o',1)]: reuse(h, c, good)

# Both versions were unclear.
draw('narrow', 's', [(.44, -.84), (.3, -.98), (.1, -.88), (.09, -.68), (.27, -.5), (.44, -.3), (.4, -.06), (.2, .03), (0, -.08)])
draw('narrow', 'r', [(.03, -.94), (.07, -.5), (.06, .02), (.06, .02), (.1, -.45), (.25, -.82), (.47, -.92)])
t = original('slender', 't')
for v, g in enumerate(t):
    s = g['strokes'][0]; low = max(range(len(s)), key=lambda i: s[i]['y'])
    end = next(i for i in range(low, len(s)) if s[i]['y'] < -.12); g['strokes'][0] = s[:end + 1]
hand('slender')['t'] = [t[0], another(t[1], 'slender t')]
draw('slender', '5', [(.2, -1.7), (.13, -.98), (.13, -.98), (.38, -1.06), (.62, -.76), (.58, -.24), (.3, .02), (.02, -.1)], [(.2, -1.7), (.45, -1.71), (.72, -1.76)])
draw('slender', '?', [(.02, -1.46), (.1, -1.7), (.34, -1.78), (.53, -1.56), (.45, -1.22), (.27, -.95), (.24, -.55)], [(.24, -.03), (.25, -.02)])
draw('slender', '€', [(.78, -1.52), (.6, -1.74), (.34, -1.6), (.14, -1.12), (.16, -.5), (.38, -.04), (.62, -.03), (.84, -.24)], [(-.06, -1.08), (.3, -1.1), (.62, -1.14)], [(-.08, -.74), (.28, -.77), (.55, -.79)])
hand('slender')[')'] = [moved(g, lambda x, y: (x * 1.25, -1.72 + (y + 1.35) * 1.32)) for g in original('slender', ')')]
draw('small', 'J', [(.68, -1.74), (.52, -.9), (.4, -.3), (.2, .02), (.02, -.08), (0, -.32)], [(.34, -1.7), (.66, -1.75), (1.0, -1.81)])
draw('small', 'K', [(.48, -1.8), (.26, -.95), (.02, .03)], [(1.12, -1.76), (.72, -1.26), (.27, -.84), (.27, -.84), (.55, -.5), (.84, .02)])
draw('small', '5', [(.42, -1.68), (.24, -.98), (.24, -.98), (.5, -1.06), (.68, -.78), (.58, -.24), (.28, .02), (0, -.12)], [(.42, -1.68), (.7, -1.7), (1.04, -1.77)])
draw('small', '7', [(.14, -1.62), (.5, -1.67), (.9, -1.74), (.9, -1.74), (.62, -1.0), (.32, .03)], [(.24, -.8), (.52, -.85), (.84, -.92)])
draw('small', '$', [(.94, -1.42), (.72, -1.62), (.42, -1.48), (.36, -1.14), (.56, -.86), (.64, -.5), (.42, -.12), (.14, -.1), (0, -.34)], [(.74, -1.98), (.48, -.86), (.22, .3)])
draw('small', '9', [(.7, -1.46), (.62, -1.74), (.34, -1.76), (.1, -1.42), (.16, -1.06), (.42, -1.08), (.7, -1.46), (.7, -1.46), (.56, -.86), (.3, .03)])
draw('small', '%', [(.36, -1.6), (.14, -1.46), (.12, -1.18), (.32, -1.16), (.46, -1.4), (.36, -1.6)], [(1.02, -1.62), (.62, -.86), (.12, .04)], [(.94, -.5), (.72, -.36), (.68, -.06), (.88, -.02), (1.04, -.26), (.94, -.5)])
draw('tidy', 'd', [(.6, -.8), (.36, -.98), (.1, -.74), (.01, -.34), (.14, -.02), (.36, -.08), (.56, -.42), (.66, -1.15), (.68, -1.95), (.68, -1.95), (.64, -1.0), (.64, -.18), (.82, -.02)])
draw('tidy', 'J', [(.6, -1.8), (.6, -.9), (.56, -.24), (.36, .03), (.12, -.04), (0, -.3)], [(.16, -1.77), (.55, -1.8), (.96, -1.82)])
draw('tidy', '%', [(.24, -1.62), (.06, -1.5), (.05, -1.22), (.24, -1.14), (.38, -1.36), (.24, -1.62)], [(.86, -1.6), (.5, -.84), (.1, 0)], [(.82, -.52), (.63, -.4), (.6, -.1), (.79, -.02), (.94, -.26), (.82, -.52)])
draw('upright', 'v', [(.08, -.94), (.2, -.45), (.33, .02), (.33, .02), (.52, -.42), (.68, -.82), (.92, -.92)])

# An "n" that starts with a line up from the writing line has three legs, like an "m". It starts at the top now.
def from_top(h, c, versions):
    v = original(h, c)
    for i in versions:
        s = v[i]['strokes'][0]; ys = [p['y'] for p in s]
        turn = next(k for k in range(1, len(s)) if ys[k] < -.4 and max(ys[k:k + 25]) > ys[k] + .12 and ys[k] == min(ys[:k + 6]))
        v[i]['strokes'][0] = [dict(p, t=round(p['t'] - s[turn]['t'], 3)) for p in s[turn:]]
    hand(h)[c] = v
from_top('narrow', 'n', (0, 1)); from_top('slender', 'n', (0, 1)); from_top('small', 'n', (1,))

# Slender's "y" closed at the top like its "g"; Small's "m" was a zigzag with a flat last hump.
draw('slender', 'y', [(.02, -.92), (.05, -.5), (.18, -.22), (.38, -.3), (.56, -.62), (.62, -.94), (.62, -.94), (.56, -.3), (.44, .45), (.26, .92), (.06, .86), (.04, .62)])
draw('small', 'm', [(.14, -.86), (.1, -.42), (.02, .02), (.02, .02), (.14, -.5), (.32, -.84), (.45, -.76), (.42, -.4), (.36, .02), (.36, .02), (.48, -.5), (.68, -.84), (.82, -.74), (.78, -.35), (.78, -.06), (.98, -.04)])
# A bare slanted "I" is a slash; a "J" without a top is a "v"; a round "i" is a "u".
draw('slender', 'I', [(.32, -1.68), (.29, -.9), (.25, -.02)], [(.08, -1.66), (.32, -1.69), (.56, -1.73)], [(0, .01), (.25, -.02), (.5, -.05)])
draw('flowing', 'I', [(.62, -1.72), (.44, -.9), (.27, -.02)], [(.36, -1.68), (.62, -1.72), (.9, -1.77)], [(0, .01), (.27, -.02), (.56, -.06)])
draw('slender', 'J', [(.6, -1.74), (.57, -.9), (.5, -.22), (.3, .03), (.08, -.06), (0, -.32)], [(.26, -1.71), (.58, -1.74), (.92, -1.79)])
draw('small', 'i', [(.12, -.8), (.06, -.4), (.05, -.08), (.16, .02), (.3, -.08)], [(.25, -1.34), (.24, -1.3)])

for h, d in hands.items(): json.dump(d, open(f'{HERE}/{h}.json', 'w'), ensure_ascii=False)
json.dump(kept, open(kept_path, 'w'), ensure_ascii=False)
print(sum(len(v) for v in kept.values()), 'letters changed')
