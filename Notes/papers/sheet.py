import sys,os,base64; P=os.path.dirname(os.path.abspath(__file__))+'/'; sys.path.insert(0,P)
from lib import *; from choice import *
def rgb(h): return [int(h[i:i+2],16) for i in (1,3,5)]
def mix(g,p,k): return '#%02x%02x%02x'%tuple(round(a+(b-a)*k) for a,b in zip(rgb(g),rgb(p)))
W,H=1000,1180
try: from tune import STRENGTH,SIZE,STRIP,DROP,XSHIFT
except ImportError: STRENGTH,SIZE,STRIP,DROP={},{},{},()
def page(n,scheme,kind,pid,w=300,plain=False,letter='a'):
    x=D[n]; g,A,B,ink=SC[scheme]; k=STRENGTH.get(n,1)
    layers=len(x['path'].split('~'))
    if kind=='F':
        a=(.42,.26) if x['mode']!='fill' else (.24,.15)
    else: a=(.78,.5)
    col=[g,mix(g,A,a[0]*k),mix(g,B,(a[1]+.12)*k),mix(g,A,a[1]*k),mix(g,B,a[1]*.75*k)]
    sc=max(.5,min(3,81/max(x['width'],x['height'])))*2.9*SIZE.get(n,.8 if kind=='F' else .62)
    whole=lambda length,tile: length/max(1,round(length/tile))
    lay=''; txt=''; fit=None; shift=(0,0)
    if kind=='B':
        fit=(whole(W,x['width']*sc)/x['width'],whole(H,x['height']*sc)/x['height'])
        m=74; lay=f"<rect x='{m}' y='{m}' width='{W-2*m}' height='{H-2*m}' fill='{g}'/><rect x='{m+11}' y='{m+11}' width='{W-2*m-22}' height='{H-2*m-22}' fill='none' stroke='{mix(g,A,.75)}' stroke-width='2.5'/>"
        txt='translate(82 94) scale(.836)'
    if kind=='T':
        u,v=STRIP[n]; band=132; sy=band/((v-u)*x['height']); sx=whole(W,x['width']*sy)/x['width']; fit=(sx,sy); pad=26
        shift=(W*XSHIFT.get(n,0),pad-u*x['height']*sy); lay=f"<use href='#{pid}t'/>"; txt='translate(96 112) scale(.8)'
        back=H-pad-band-(pad)
    pat=pattern(x,pid,col,sc,2.6/sc,0,fit,shift)
    s=f"<svg viewBox='0 0 {W} {H}' width='{w}' height='{w*H/W:.1f}' style='display:block;border-radius:3px;box-shadow:0 1px 2px #0002,0 5px 12px #0000001c'><defs>{pat}<linearGradient id='sh' x1='0' y1='0' x2='0' y2='1'><stop offset='0' stop-color='#fff' stop-opacity='.14'/><stop offset='1' stop-color='#6b5a30' stop-opacity='.05'/></linearGradient></defs>"
    if kind=='T':
        s+=f"<rect width='{W}' height='{H}' fill='{g}'/><rect y='{pad}' width='{W}' height='{band}' fill='url(#{pid})'/><g transform='translate(0 {back})'><rect y='{pad}' width='{W}' height='{band}' fill='url(#{pid})'/></g>"
    else: s+=f"<rect width='{W}' height='{H}' fill='{g if plain else f'url(#{pid})'}'/>"+lay
    s+=f"<rect width='{W}' height='{H}' fill='url(#sh)'/><g transform='{txt}'><rect width='{W}' height='{H}' fill='{ink}' mask='url(#m{letter})'/></g></svg>"
    return s
def masks():
    m="<svg width='0' height='0' style='position:absolute'><defs>"
    for l in 'abcd': m+=f"<mask id='m{l}' maskUnits='userSpaceOnUse' x='0' y='0' width='{W}' height='{H}' style='mask-type:alpha'><image width='{W}' height='{H}' href='data:image/png;base64,{base64.b64encode(open(P+'w/'+l+'.png','rb').read()).decode()}'/></mask>"
    return m+'</defs></svg>'
L=[(gn,)+x for gn,g in G for x in g if x[0] not in DROP]
if __name__=='__main__':
    print(len(L))
    for k,l in enumerate('abcd'):
        for part in range(4):
            h=f"<body style='margin:0;background:#fff'>{masks()}"; idx=[]
            cells=L[part*32:part*32+32]
            for i,(gn,n,name,sc,kd) in enumerate(cells): h+=f"<div style='position:absolute;left:{(i%8)*340+10}px;top:{(i//8)*410+4}px'>{page(n,sc,kd,f'q{n}',320,letter=l)}</div><div style='position:absolute;left:{(i%8)*340+12}px;top:{(i//8)*410+386}px;font:600 14px Helvetica'>{part*32+i+1} {name} {n}</div>"
            open(P+f'pages/t{l}{part}.html','w').write(h)
    h=f"<body style='margin:0;background:#fff'>{masks()}"
    for i,l in enumerate('abcd'): h+=f"<div style='position:absolute;left:{i*340+10}px;top:4px'>{page(10,'ivory','F',f'z{l}',320,True,l)}</div>"
    open(P+'pages/base.html','w').write(h)
