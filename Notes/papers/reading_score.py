import sys,re,difflib,collections
A="Dear Margaret, Thank you for the lovely sweater. I wear it every weekend, and it's perfect for our walks by the lake. We hope to visit you on 14 January. Shall I bring the apple cake? With love, Sam"
B=' '.join(["Plants turn light, water and carbon dioxide into sugar and oxygen. It happens in the green parts of the leaves. Light reactions store energy first. The second cycle uses it to build sugar for the winter."]*3)
w=lambda s:re.findall(r"[a-z0-9']+",s.lower().replace('’',"'"))
bad=collections.Counter(); wrong=collections.Counter(); tot=0; pages=collections.defaultdict(str)
for l in open(sys.argv[1]):
    f,_,t=l.rstrip('\n').partition('\t')
    m=re.match(r'(\w)-(.*?)(?: (\d+))?\.jpg',f)
    if m: pages[m[1],m[2]]+=' '+t
base={}
for (c,p),t in pages.items():
    e=w(B if c=='b' else A); g=w(t); tot+=len(e)
    n,m=len(e),len(g); d=[list(range(m+1))]
    for i in range(1,n+1):
        r=[i]
        for j in range(1,m+1): r.append(min(d[-1][j]+1,r[j-1]+1,d[-1][j-1]+(e[i-1]!=g[j-1])))
        d.append(r)
    i,j=n,m
    while i or j:
        if i and j and d[i][j]==d[i-1][j-1]+(e[i-1]!=g[j-1]):
            if e[i-1]!=g[j-1]: bad[c+' '+p]+=1; wrong[c+' '+e[i-1]+'>'+g[j-1]]+=1
            i-=1; j-=1
        elif i and d[i][j]==d[i-1][j]+1: bad[c+' '+p]+=1; wrong[c+' '+e[i-1]+'>']+=1; i-=1
        else: j-=1
print(len(pages),'pages',tot,'words',sum(bad.values()),'misread'); print(bad.most_common(14)); print(wrong.most_common(14)); print({c:bad[c+' white'] for c in 'abcd'})
