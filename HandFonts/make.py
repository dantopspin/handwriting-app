"""Turns the open fonts in fonts/ into the app's handwritings. Run: python3 make.py
Every hand has a name of our own: some fonts reserve theirs. Licences are next to the fonts."""
import json, math, os, subprocess, sys
from concurrent.futures import ThreadPoolExecutor
HERE = os.path.dirname(os.path.abspath(__file__)); OUT = HERE + '/../Escritoire/Hands'
JOINED = dict(allura='evening', borel='primer', calligraffitti='studio', cedarvillecursive='homestead', dancingscript='waltz',
    marckscript='gallery', parisienne='boulevard', playwriteustrad='academy', satisfy='ribbon')
APART = dict(badscript='reporter', caveat='notebook', grapenuts='breeze', nothingyoucoulddo='errand', ooohbaby='promise', kalam='journal',
    squarepeg='meadow', waitingforthesunrise='commuter', thegirlnextdoor='weekend', sedgwickave='downtown', giveyouglory='kitchen',
    shadowsintolight='margin',
    annieuseyourtelescope='observer', architectsdaughter='blueprint', comingsoon='postcard', coveredbyyourgrace='backpack',
    craftygirls='scrapbook', delius='storybook', fuzzybubbles='bubbly', gloriahallelujah='comic', gochihand='doodle', handlee='friendly',
    indieflower='garden', justmeagaindownhere='quirky', mynerve='engineer', neucha='classmate', patrickhand='teacher',
    playwritedegrund='standard', playwriteusmodern='modern', schoolbell='recess', shortstack='playful', sueellenfrancisco='skyline',
    swankyandmoomoo='wide')

def move(strokes, x=0, y=0, k=1): return [[round(v * k + (y if i % 2 else x)) for i, v in enumerate(s)] for s in strokes]
def box(strokes):
    xs = [v for s in strokes for v in s[::2]]; ys = [v for s in strokes for v in s[1::2]]
    return min(xs), min(ys), max(xs), max(ys)
def above(strokes, limit): return [s for s in strokes if max(s[1::2]) < limit]
def curve(points):
    out, Q = [], [points[0]] + points + [points[-1]]
    for a, b, c, d in zip(Q, Q[1:], Q[2:], Q[3:]):
        n = max(3, int(math.dist(b, c) / 60))
        for k in range(n):
            t = k / n
            out += [round(.5*(2*b[j]+(c[j]-a[j])*t+(2*a[j]-5*b[j]+4*c[j]-d[j])*t*t+(3*b[j]-a[j]-3*c[j]+d[j])*t**3)) for j in (0, 1)]
    return out + list(points[-1])
def accent(hand, base, source, letter):
    """`base` with the mark of `source`, in the same place as it has over `letter`."""
    s = hand['strokes']; body = [q for q in s[base] if base != 'i' or max(q[1::2]) > -1050]
    mark = above(s[source], -1050); m, b, l = box(mark), box(body), box(s[letter])
    x = (b[0] + b[2]) / 2 - (l[0] + l[2]) / 2 if base != 'i' else (b[0] + b[2]) / 2 - (m[0] + m[2]) / 2
    return body + move(mark, x=x)

def repair(font, hand):
    s, adv = hand['strokes'], hand['advances']
    if font == 'cedarvillecursive':  # the bowl of its D does not reach the stem
        s['D'] = [curve([(236, -1800), (228, -1300), (216, -700), (212, -90)]),
                  curve([(60, -1700), (300, -1850), (640, -1760), (960, -1430), (1110, -950), (1060, -480), (800, -160), (480, -50), (150, -70)])]
    if font == 'mynerve':  # its ë has the dots beside the letter
        s['ë'] = accent(hand, 'e', 'ö', 'o'); adv['ë'] = adv['e']
    if font == 'thegirlnextdoor':  # its 4 lost its corners and looked like a 9
        s['4'] = [[405, -890, 340, -822, 270, -750, 180, -655, 300, -648, 420, -640, 540, -632, 600, -640, 640, -690], [405, -890, 414, -740, 420, -560, 420, -330, 420, -60]]
    if font == 'justmeagaindownhere':  # its \ leans like /
        l, _, r, _ = box(s['\\']); s['\\'] = [[l + r - v if i % 2 == 0 else v for i, v in enumerate(q)] for q in s['\\']]
    if font == 'neucha':
        for new, base, source, letter in [('ì', 'i', 'è', 'e'), ('ò', 'o', 'è', 'e'), ('ã', 'a', 'ñ', 'n'), ('õ', 'o', 'ñ', 'n')]:
            s[new] = accent(hand, base, source, letter); adv[new] = adv[base]
    if font == 'coveredbyyourgrace':
        ring = s['0']; l, t, r, b = box(ring); k = 0.45; w, h = (r - l) * k, (b - t) * k
        slash = s['/']; sl, st, sr, sb = box(slash); f = (b - t) / (sb - st)
        s['%'] = [*move(ring, 80 - l * k, t - t * k, k), *move(slash, 80 + w * .75 - sl * f, b - sb * f, f),
                  *move(ring, 80 + w * .75 + (sr - sl) * f * .9 - l * k, b - b * k, k)]
        adv['%'] = round(box(s['%'])[2] + 90)

def make(item):
    font, name = item; path = f'{OUT}/{name}.json'; args = [f'{HERE}/trace', f'{HERE}/fonts/{font}.ttf', path]
    if len(sys.argv) > 1: args.append(f'{sys.argv[1]}/{font}.png')
    log = subprocess.run(args, capture_output=True, text=True, check=True).stdout.strip()
    hand = json.load(open(path)); repair(font, hand); hand['joined'] = font in JOINED and font != 'marckscript'  # its letters stand close, but apart
    json.dump(hand, open(path, 'w'), ensure_ascii=False, separators=(',', ':'), sort_keys=True)
    return f'{name:10} {len(hand["strokes"])} {log}'
if __name__ == '__main__':
    subprocess.run(['swiftc', '-O', f'{HERE}/trace.swift', '-o', f'{HERE}/trace'], check=True)
    with ThreadPoolExecutor(8) as pool: print('\n'.join(pool.map(make, {**JOINED, **APART}.items())))
