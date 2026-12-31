import sys,re,itertools
S_='/private/tmp/claude-501/s/234823456839/scratchpad/'
sys.path.insert(0,S_+'v6/')
import scr as C
from scr import TL,TD,Scr,Pad,ty,ic,glass,main,wood,paper,dep,NAVY,F,SER,P,sheet,tools,TOOLS,panel,m,at,pensvg
sys.path.insert(0,S_+'patterns/')
import importlib.util
def load(n,f):
    q=importlib.util.spec_from_file_location(n,f); k=importlib.util.module_from_spec(q); sys.modules[n]=k; q.loader.exec_module(k); return k
Q=load('sheetp',S_+'patterns/sheet.py')
NAMES={'Lines and waves':'Waves','Dots and small marks':'Dots','Flowers and leaves':'Flowers','Trellis':'Trellis','Woven':'Woven','Scallops and stars of Japan':'Japan','Tiles':'Tiles','Night sky and winter':'Stars and winter','Parties':'Parties'}
OUR={x[2]:x for x in Q.L}
old=dict(C.g.PG); GROUPS=[('Plain',[('old',)+i for i in old['Plain']]),('Lines and grids',[('old',)+i for i in old['Lines']+old['Grids']]),('Borders',[('old',)+i for i in old['Cards']])]
GROUPS+=[(NAMES[g],[('new',)+x for x in Q.L if x[0]==g]) for g,_ in Q.G]
def nm(p): return p[2] if p[0]=='old' else p[3]
ALL={nm(p):p for _,l in GROUPS for p in l}
TOTAL=sum(len(l) for _,l in GROUPS)
uid=itertools.count(); CARD={i[1] for i in old['Cards']}
def art(p,w,h,zoom=1.0):
    """The paper alone, filling w by h."""
    if p[0]=='old':
        _,kd,n,pt=p; k=w/78
        return f'<span style="position:absolute;inset:0;background-image:{C.g.PAPER[kd]}"></span><svg aria-hidden="true" width="{w}" height="{h}" viewBox="0 0 78 {98 if n in CARD else 78*h/w:.2f}" preserveAspectRatio="none" style="position:absolute;inset:0">{C.g.pat(pt,78,98 if n in CARD else round(78*h/w))}</svg>'
    _,_,n,name,sc,kd=p; Q.H=round(1000*h/w); s=Q.page(n,sc,kd,f'u{next(uid)}',w); Q.H=1180
    i=s.index(' fill=\'url(#sh)\'/>')+len(" fill='url(#sh)'/>"); s=s[:i]+'</svg>'
    s=s.replace('#sh)','#shx)').replace("id='sh'","id='shx'")
    vb=f"0 0 {1000*zoom:.0f} {1000*zoom*h/w:.0f}" if kd=='F' else f"0 0 1000 {round(1000*h/w)}"
    return re.sub(r"<svg [^>]*>",f"<svg aria-hidden='true' viewBox='{vb}' width='{w}' height='{h}' preserveAspectRatio='none' style='position:absolute;inset:0;display:block'>",s,1)
def dim(T): return f'<span style="position:absolute;inset:0;background:rgba(20,18,12,{1-T.dim:.2f})"></span>' if T.dim<1 else ''
def big(T,name,x,y,w,h):
    p=ALL[name]; H=h/w*1000; b=P.written('letter',c=NAVY,w=w,H=H); framed=p[0]=='new' and p[5]!='F'
    if name=='Ruled': a=f'<span style="position:absolute;inset:0;background-image:{C.g.PAPER["white"]}"></span>'+m.ruled('pageRuled',w,h); b=C.K.full('pageRuled',w)
    else: a=art(p,w,h)
    if p[0]=='new' and p[5]=='B': b=f'<div style="position:absolute;left:{.082*w:.1f}px;top:{.07*w:.1f}px;transform:scale(.836);transform-origin:0 0">{b}</div>'
    if p[0]=='new' and p[5]=='T': b=f'<div style="position:absolute;left:{.096*w:.1f}px;top:{.13*w:.1f}px;transform:scale(.8);transform-origin:0 0">{b}</div>'
    return f'<div style="position:absolute;left:{x}px;top:{y}px;width:{w}px;height:{h}px;border-radius:4px;overflow:hidden;box-shadow:{dep("lifted")}">{a}{C.m.grain(.25) if hasattr(C.m,"grain") else ""}{dim(T)}{b}</div>'
def thumb(T,p,x,y,w,h,on):
    n=nm(p); rg=f'0 0 0 2px {"#FDFDFE" if T is TL else "#232428"},0 0 0 4px {T.tint}' if on else dep('rest')
    return f'<button aria-pressed="{str(on).lower()}" style="position:absolute;left:{x:.1f}px;top:{y:.1f}px;width:{w:.1f}px;border:0;background:transparent;padding:0"><span style="display:block;position:relative;height:{h}px;border-radius:4px;overflow:hidden;box-shadow:{rg}">{art(p,round(w),h,.56)}{dim(T)}</span><span style="display:block;margin-top:8px;white-space:nowrap;{ty("fine",T.tint if on else T.t).replace(F,SER)}{"font-weight:600" if on else ""}">{n}</span></button>'
def cells(T,ps,x,y,w,chosen,cols=3,gap=12,h=128):
    cw=(w-(cols-1)*gap)/cols; o=''
    for k,p in enumerate(ps): o+=thumb(T,p,x+(k%cols)*(cw+gap),y+(k//cols)*(h+42),cw,h,nm(p)==chosen)
    return o,((len(ps)+cols-1)//cols)*(h+42)
def head(T,t,x,y): return f'<h2 style="position:absolute;left:{x}px;top:{y}px;margin:0;{ty("name",T.t)}">{t}</h2>'
def listing(T,secs,x,y,w,chosen,cols=3,h=128):
    o=''
    for t,ps in secs:
        o+=head(T,t,x,y); q,d=cells(T,ps,x,y+34,w,chosen,cols,h=h); o+=q; y+=34+d+8
    return o
CH=['For a thank you']+[g for g,_ in GROUPS]
def chips(T,on,x,y,w,start=0,pad=16):
    o=''.join(f'<button aria-pressed="{str(c==on).lower()}" style="flex:none;height:44px;padding:0 16px;border:0;border-radius:22px;background:{T.btn if c==on else T.card};box-shadow:{"none" if c==on else T.nbs};white-space:nowrap;{ty("body",T.bt if c==on else T.t).replace(F,SER)}">{c}</button>' for c in CH[start:])
    return f'<div style="position:absolute;left:{x}px;top:{y}px;width:{w}px;height:46px;overflow:hidden;"><div style="display:flex;gap:8px;padding:1px {pad}px;margin-left:{0 if not start else -28}px">{o}</div></div>'
THANKS=['Laurel','Lattice bloom','Navy','Jasmine','Fern','Honeycomb','Petal','Picnic','Tide']
G=dict(GROUPS); pick=lambda l:[ALL[n] for n in l]
def base(T,paper_,top,pageh=430):
    s=Scr(T,wood(T)); s.bar('Margaret',glass(T,'back','Back'),glass(T,'send','Send')); s.add(big(T,paper_,16,112,358,pageh)); s.add(sheet(T,top,'')); return s
def clip(b,top,h=844): return f'<div style="position:absolute;left:0;right:0;top:{top}px;height:{h-top}px;overflow:hidden"><div style="position:absolute;left:0;right:0;top:{-top}px;height:{h}px">{b}</div></div>'
def one(T):
    s=base(T,'Laurel',352); s.add(chips(T,CH[0],0,384,390)); s.add(clip(listing(T,[(CH[0],pick(THANKS))],16,446,358,'Laurel'),436)); return s
def two(T):
    s=base(T,'Primrose',352); s.add(chips(T,'Flowers',0,384,390,3)); s.add(clip(listing(T,[('Flowers',G['Flowers'])],16,446,358,'Primrose'),436)); return s
def three(T):
    s=base(T,'Ruled',352); s.add(chips(T,'Lines and grids',0,384,390,1)); s.add(clip(listing(T,[('Lines and grids',G['Lines and grids'])],16,446,358,'Ruled'),436)); return s
def four(T):
    s=base(T,'Lisbon',104); s.add('<div style="position:absolute;inset:0 0 740px;background:rgba(20,12,4,.0)"></div>'); s.add(chips(T,'Tiles',0,136,390,9)); s.add(clip(listing(T,[('Tiles',G['Tiles']),('Stars and winter',G['Stars and winter'])],16,198,358,'Lisbon'),188)); return s
def five(T):
    s=Scr(T,wood(T)); s.bar('Margaret',glass(T,'back','Back'),glass(T,'send','Send')); s.add(big(T,'Argyle',16,112,358,506)); s.add(tools(T,16,746,358,TOOLS)); return s
def padL(T):
    s=Pad(T,1194,834); s.bar('Margaret',glass(T,'back','Back'),glass(T,'send','Send')); pw,ph=462,598; px=24+(722-pw)/2
    s.add(big(T,'Fern',px,100,pw,ph)); s.add(tools(T,24+(722-440)/2,746,440,TOOLS,'Paper'))
    b=chips(T,'Flowers',0,28,424,3)+clip(listing(T,[('Flowers',G['Flowers'])],16,-304,392,'Fern',3,140),80,710)
    s.add(panel(T,746,100,424,710,b)); return s
def padU(T):
    s=Pad(T,834,1194); s.bar('Margaret',glass(T,'back','Back'),glass(T,'send','Send')); pw,ph=560,724; s.add(big(T,'Highland',(834-pw)/2,100,pw,ph))
    b=chips(T,'Woven',0,16,786,5); w=112
    ps=[ALL[n] for n in ['Highland','Lodge','Picnic','Argyle','Club','Gingham','Chevron tweed']]
    for k,p in enumerate(ps): b+=thumb(T,p,16+k*(w+12),84,w,116,nm(p)=='Highland')
    s.add(panel(T,24,848,786,250-10,b).replace('border-radius:32px','border-radius:24px',1)); s.add(tools(T,197,1106,440,TOOLS,'Paper')); return s
def frame(b,T,w,h,t): return f'<div><div style="{ty("label","#2B1F12")}padding:0 0 12px">{t}</div><div style="position:relative;width:{w}px;height:{h}px;overflow:hidden;background:{T.bg};color:{T.t};font-family:{F}">{b}</div></div>'
hd='<meta charset="utf-8">'+C.v.FONT+'<style>button{font:inherit;text-align:left}</style><body style="margin:0;background:#E9E4D8"><div style="display:flex;gap:40px;padding:40px;align-items:flex-start">'
if __name__=='__main__':
    print(TOTAL,[(g,len(l)) for g,l in GROUPS],len(ALL)); assert len(ALL)==TOTAL
    PH=[(one,'Good for this letter'),(two,'Flowers'),(three,'Lines and grids'),(four,'Pulled up to see more'),(five,'The page again')]
    for T in (TL,TD):
        n=T.n; open(f'phone{n}.html','w').write(hd+''.join(frame(f(T).html(),T,390,844,t) for f,t in PH)+'</div>')
        open(f'pad{n}.html','w').write(hd+frame(padL(T).html(),T,1194,834,'iPad, sideways')+frame(padU(T).html(),T,834,1194,'iPad, upright')+'</div>')
    # every paper, group by group, in five columns as wide as the phone
    cols=[['Plain','Lines and grids','Borders','Waves'],['Dots','Flowers'],['Trellis'],['Woven','Japan'],['Tiles','Stars and winter','Parties']]; T=TL; o=''
    for c in cols:
        hgt=sum(34+((len(G[g])+2)//3)*170+8 for g in c)
        mx=max(globals().get('mx',0),hgt); o+=f'<div style="position:relative;flex:none;width:390px;height:{hgt+16}px;background:{T.sheet};border-radius:32px">{listing(T,[(g,G[g]) for g in c],16,20,358,"")}</div>'
    open('all.html','w').write(hd+o+'</div>'); open('all.h','w').write(str(mx+96))
