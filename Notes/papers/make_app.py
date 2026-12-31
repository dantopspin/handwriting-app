"""Writes the app's Papers.json: every paper as colours and plain drawing commands (M, L, C, Z).
Run: python3 make_app.py ../../Escritoire/Papers.json"""
import sys,re,math,json,os
BASIC=json.load(open(os.path.dirname(os.path.abspath(__file__))+'/'+'basic.json'))
import sheet as Q
from choice import SC
NUM=re.compile(r'[-+]?(?:\d+\.?\d*|\.\d+)(?:[eE][-+]?\d+)?')
def arc(x0,y0,rx,ry,phi,fa,fs,x,y):
    if (x0,y0)==(x,y): return []
    rx,ry=abs(rx),abs(ry)
    if rx==0 or ry==0: return [('L',x,y)]
    p=math.radians(phi); c,s=math.cos(p),math.sin(p); dx,dy=(x0-x)/2,(y0-y)/2
    a,b=c*dx+s*dy,-s*dx+c*dy; l=a*a/rx/rx+b*b/ry/ry
    if l>1: rx*=math.sqrt(l); ry*=math.sqrt(l)
    q=max(0,(rx*rx*ry*ry-rx*rx*b*b-ry*ry*a*a)/(rx*rx*b*b+ry*ry*a*a)); q=math.sqrt(q)*(-1 if fa==fs else 1)
    u,v=q*rx*b/ry,-q*ry*a/rx; cx,cy=c*u-s*v+(x0+x)/2,s*u+c*v+(y0+y)/2
    t0=math.atan2((b-v)/ry,(a-u)/rx); t1=math.atan2((-b-v)/ry,(-a-u)/rx); d=t1-t0
    if fs and d<0: d+=2*math.pi
    if not fs and d>0: d-=2*math.pi
    n=max(1,math.ceil(abs(d)/(math.pi/2)-1e-9)); st=d/n; k=4/3*math.tan(st/4); out=[]
    pt=lambda e,f:(cx+c*rx*e-s*ry*f,cy+s*rx*e+c*ry*f)
    for i in range(n):
        g=t0+i*st; h=g+st
        out.append(('C',*pt(math.cos(g)-k*math.sin(g),math.sin(g)+k*math.cos(g)),*pt(math.cos(h)+k*math.sin(h),math.sin(h)-k*math.cos(h)),*pt(math.cos(h),math.sin(h))))
    out[-1]=out[-1][:5]+(x,y); return out
def commands(d):
    i=0; out=[]; x=y=sx=sy=0; cmd=''; last=None
    def num(flag=False):
        nonlocal i
        while d[i] in ' ,\n\t': i+=1
        if flag: i+=1; return int(d[i-1])
        m=NUM.match(d,i); i=m.end(); return float(m.group())
    while True:
        while i<len(d) and d[i] in ' ,\n\t': i+=1
        if i>=len(d): return out
        if d[i].isalpha(): cmd=d[i]; i+=1
        r=cmd.islower(); k=cmd.upper(); ox,oy=(x,y) if r else (0,0); ref=None
        if k=='Z': out.append(('Z',)); x,y=sx,sy
        elif k=='M': x,y=ox+num(),oy+num(); sx,sy=x,y; out.append(('M',x,y)); cmd='l' if r else 'L'
        elif k=='L': x,y=ox+num(),oy+num(); out.append(('L',x,y))
        elif k=='H': x=ox+num(); out.append(('L',x,y))
        elif k=='V': y=oy+num(); out.append(('L',x,y))
        elif k in 'CS':
            if k=='C': a,b=ox+num(),oy+num()
            else: a,b=(2*x-last[0],2*y-last[1]) if last else (x,y)
            e,f=ox+num(),oy+num(); x,y=ox+num(),oy+num(); out.append(('C',a,b,e,f,x,y)); ref=(e,f)
        elif k=='A':
            rx,ry,p=num(),num(),num(); fa,fs=num(True),num(True); nx,ny=ox+num(),oy+num(); out+=arc(x,y,rx,ry,p,fa,fs,nx,ny); x,y=nx,ny
        else: raise ValueError(k)
        last=ref
f=lambda v:('%.2f'%v).rstrip('0').rstrip('.').replace('-0.','-.') .replace('-.00','0') if abs(v)>=.005 else '0'
def flat(svg):
    t=[]
    for d in re.findall(r"\bd=['\"]([^'\"]*)",svg):
        for c in commands(d): t.append(' '.join([c[0]]+[f(v) for v in c[1:]]))
    return ' '.join(t)
slug=lambda n:n.lower().replace(' ','-')
GROUP={'Lines and waves':'Waves','Dots and small marks':'Dots','Flowers and leaves':'Flowers','Scallops and stars of Japan':'Japan','Night sky and winter':'Stars and winter'}
out=[]
for g,l in BASIC['PG']:
    for kind,name,mark in l:
        a,b=re.findall('#[0-9A-F]{6}',BASIC['PAPER'][kind]); p=dict(id=slug(name),name=name,group={'Lines':'Lines and grids','Grids':'Lines and grids','Cards':'Borders'}.get(g,g),top=a[1:],bottom=b[1:])
        if g in('Lines','Grids'): p['ruling']=mark
        if g=='Cards': p['border']=mark
        out.append(p)
for g,n,name,sc,kd in Q.L:
    x=Q.D[n]; gr,A,B,_=SC[sc]; k=Q.STRENGTH.get(n,1); mix=Q.mix
    a=((.42,.26) if x['mode']!='fill' else (.24,.15)) if kd=='F' else (.78,.5)
    col=[mix(gr,A,a[0]*k),mix(gr,B,(a[1]+.12)*k),mix(gr,A,a[1]*k),mix(gr,B,a[1]*.75*k)]
    s=max(.5,min(3,81/max(x['width'],x['height'])))*2.9*Q.SIZE.get(n,.8 if kd=='F' else .62)
    t=dict(width=x['width'],height=x['height'],scale=round(s,4),place={'F':'all','B':'frame','T':'rows'}[kd],layers=[dict(color=col[i%4][1:],path=flat(q)) for i,q in enumerate(x['path'].split('~'))])
    if x['mode']!='fill': t['stroke']='round' if x['mode']=='stroke-join' else 'butt'
    if kd=='B': t['line']=mix(gr,A,.75)[1:]
    if kd=='T': u,v=Q.STRIP[n]; t.update(from_=u,to=v,shift=round(Q.XSHIFT.get(n,0),5)); t['from']=t.pop('from_')
    out.append(dict(id=slug(name),name=name,group=GROUP.get(g,g),top=mix(gr,'#ffffff',.14)[1:],bottom=mix(gr,'#6b5a30',.05)[1:],pattern=t))
assert len({p['id'] for p in out})==139==len(out)
json.dump(out,open(sys.argv[1],'w'),separators=(',',':'))
print(len(out),sum(len(l['path']) for p in out if 'pattern' in p for l in p['pattern']['layers']))
