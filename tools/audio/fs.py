# usage: fs.py search "query" [n]   |  fs.py page <user> <id>
import sys, re, html, urllib.request, urllib.parse
UA={"User-Agent":"Mozilla/5.0"}
def get(u):
    return urllib.request.urlopen(urllib.request.Request(u,headers=UA),timeout=30).read().decode("utf8","replace")
if sys.argv[1]=="search":
    q=urllib.parse.quote_plus(sys.argv[2]); n=int(sys.argv[3]) if len(sys.argv)>3 else 12
    s=get(f'https://freesound.org/search/?q={q}&f=license%3A%22Creative+Commons+0%22&s=Downloads+%28most+first%29')
    cards=re.split(r'(?=<div class="bw-search__result)',s)[1:]
    if not cards: cards=re.split(r'(?=data-sound-id=)',s)[1:]
    out=[]
    for c in cards:
        m=re.search(r'/people/([^/]+)/sounds/(\d+)/',c)
        if not m: continue
        t=re.search(r'title="([^"]+)"',c)
        d=re.search(r'(\d+:\d+(?:\.\d+)?)',c)
        lic=re.search(r'(Creative Commons 0|Attribution NonCommercial|Attribution|Sampling\+)',c)
        key=(m.group(1),m.group(2))
        if key in [o[:2] for o in out]: continue
        out.append((m.group(1),m.group(2),html.unescape(t.group(1)) if t else "?",d.group(1) if d else "?",lic.group(1) if lic else "?"))
    for o in out[:n]: print(*o,sep=" | ")
else:
    u,i=sys.argv[2],sys.argv[3]
    s=get(f'https://freesound.org/people/{u}/sounds/{i}/')
    lic=re.findall(r'creativecommons\.org/[a-z/.0-9-]+',s)
    t=re.search(r'<title>([^<]+)',s)
    prev=re.search(r'previews/(\d+/\d+_\d+)-',s)
    dur=re.search(r'data-duration="([^"]+)"',s)
    tags=re.findall(r'/browse/tags/([^/"]+)/',s)
    print(html.unescape(t.group(1)).strip() if t else "?", "|", sorted(set(lic)), "|", dur.group(1) if dur else "?", "|", "https://cdn.freesound.org/previews/"+prev.group(1)+"-hq.ogg" if prev else "?", "|", " ".join(tags[:8]))
