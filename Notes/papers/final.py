import sys
from sheet import *
cw,ch,cols=236,300,10; y=120; b=''; k=0
for gn,_ in G:
    items=[x for x in L if x[0]==gn]
    b+=f"<div class=h style='top:{y}px'>{gn}<span>{len(items)}</span></div>"; y+=52
    for i,(_,n,name,sc,kd) in enumerate(items):
        k+=1; X=30+(i%cols)*cw; Y=y+(i//cols)*ch
        b+=f"<div style='position:absolute;left:{X}px;top:{Y}px'>{page(n,sc,kd,f'q{n}',212,letter='abcd'[k%4])}<p><b>{k}</b> {name}</p></div>"
    y+=((len(items)-1)//cols+1)*ch+26
open(P+'final.html','w').write(f"<style>body{{margin:0;background:#EDEEF1;font:15px -apple-system;color:#14213D}}.h{{position:absolute;left:30px;font:600 25px 'New York',Georgia,serif}}.h span{{margin-left:10px;color:#5A5B63;font-size:18px}}p{{margin:9px 0 0}}h1{{position:absolute;left:30px;top:26px;margin:0;font:600 42px 'New York',Georgia,serif}}</style>{masks()}<h1>115 papers, written on with our pen</h1>{b}")
print(k,y,cols*cw+36)
