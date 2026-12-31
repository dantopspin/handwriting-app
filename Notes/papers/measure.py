import sys,json
import sheet
from sheet import *
sheet.STRENGTH.clear()
PIC=[153,158,160,162,246,113,112,221,154,223,245,159]
jobs=[]
for gn,n,name,sc,kd in L:
    if kd=='F':
        s=page(n,sc,'F','p',500); a=s.index("<defs>"); b=s.index("</pattern>")+10
        jobs.append({'n':n,'t':'rms','svg':f"<svg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 1000 1180' width='1000' height='1180'><defs>{s[a+6:b]}</defs><rect width='1000' height='1180' fill='url(#p)'/></svg>",'w':1000,'h':1180})
for n in PIC:
    x=D[n]; z=400/x['height']
    jobs.append({'n':n,'t':'rows','svg':f"<svg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 {x['width']} {x['height']}' width='{round(x['width']*z)}' height='400'><defs>{pattern(x,'p',['#ffffff','#000','#000','#000','#000'],1,1)}</defs><rect width='100%' height='100%' fill='url(#p)'/></svg>",'w':round(x['width']*z),'h':400})
open(P+'measure.html','w').write("<body><pre id=o>wait</pre><script>const J="+json.dumps(jobs).replace('</','<\\/')+""";
(async()=>{const out={rms:{},rows:{}};for(const j of J){const i=new Image();i.src='data:image/svg+xml;charset=utf-8,'+encodeURIComponent(j.svg);await i.decode();const c=document.createElement('canvas');c.width=j.w;c.height=j.h;const x=c.getContext('2d',{willReadFrequently:true});x.drawImage(i,0,0);const d=x.getImageData(0,0,j.w,j.h).data;
if(j.t=='rms'){let s=0,q=0,n=j.w*j.h;for(let k=0;k<d.length;k+=4){const l=.2126*d[k]+.7152*d[k+1]+.0722*d[k+2];s+=l;q+=l*l}out.rms[j.n]=+Math.sqrt(q/n-(s/n)**2).toFixed(2)}
else{const e=[];let st=-1;for(let y=0;y<=j.h;y++){let ink=y==j.h;if(!ink)for(let u=0;u<j.w;u++)if(d[(y*j.w+u)*4]<200){ink=true;break}if(!ink&&st<0)st=y;if(ink&&st>=0){e.push([st/j.h,y/j.h].map(v=>+v.toFixed(3)));st=-1}}out.rows[j.n]=e}}
document.getElementById('o').textContent='RESULT'+JSON.stringify(out)+'END'})()</script>""")
