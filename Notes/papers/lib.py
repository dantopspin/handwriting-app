import json,os
P=os.path.dirname(os.path.abspath(__file__))+'/'
D=json.load(open(P+'all.json')); BY={x['slug']:x for x in D}
def pattern(x,pid,colors,scale,stroke=1.0,angle=0,fit=None,shift=(0,0)):
    """colors: ground plus one colour per layer."""
    paths=x['path'].split('~'); g=''
    for i,p in enumerate(paths):
        c=colors[1+i%(len(colors)-1)]
        a=f"stroke='{c}' fill='none' stroke-width='{stroke}'" if x['mode']!='fill' else f"stroke='none' fill='{c}'"
        if x['mode']=='stroke-join': a+=" stroke-linecap='round' stroke-linejoin='round'"
        g+=p.replace('/>',f' {a}/>')
    return f"<pattern id='{pid}' patternUnits='userSpaceOnUse' width='{x['width']}' height='{x['height']}' patternTransform='translate({shift[0]:.2f} {shift[1]:.2f}) scale({(fit or (scale,scale))[0]:.4f} {(fit or (scale,scale))[1]:.4f})'><rect width='100%' height='100%' fill='{colors[0]}'/>{g}</pattern>"
