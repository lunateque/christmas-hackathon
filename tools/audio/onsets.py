# onsets.py file [max] : prints loud events (time, peak dB, length) from a mono 22.05k decode
import sys, subprocess, array, math
f=sys.argv[1]; mx=int(sys.argv[2]) if len(sys.argv)>2 else 30
raw=subprocess.run(["ffmpeg","-v","error","-i",f,"-ac","1","-ar","22050","-f","s16le","-"],capture_output=True).stdout
a=array.array("h"); a.frombytes(raw)
W=220  # 10 ms
fr=[]
for i in range(0,len(a)-W,W):
    s=0
    for v in a[i:i+W:4]: s+=v*v
    fr.append(10*math.log10(s/(W/4)/32768**2+1e-12))
# noise floor = 20th percentile
srt=sorted(fr); floor=srt[len(srt)//5]; top=srt[-1]
print(f"dur {len(a)/22050:.2f}s floor {floor:.1f} dB top {top:.1f} dB")
ev=[];i=0;th=floor+12
while i<len(fr):
    if fr[i]>th and (i==0 or fr[i-1]<=th):
        j=i
        while j<len(fr) and fr[j]>floor+6: j+=1
        pk=max(fr[i:j+1]); ev.append((i/100,pk,(j-i)/100)); i=j
    i+=1
for e in sorted(ev,key=lambda e:-e[1])[:mx]: print(f"  t={e[0]:7.2f}  pk={e[1]:6.1f}  len={e[2]:.2f}")
