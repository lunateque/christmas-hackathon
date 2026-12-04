# env.py file [step_s]: RMS dB per step
import sys, subprocess, array, math
f=sys.argv[1]; st=float(sys.argv[2]) if len(sys.argv)>2 else 1.0
raw=subprocess.run(["ffmpeg","-v","error","-i",f,"-ac","1","-ar","11025","-f","s16le","-"],capture_output=True).stdout
a=array.array("h"); a.frombytes(raw); W=int(11025*st); out=[]
for i in range(0,len(a)-W+1,W):
    s=sum(v*v for v in a[i:i+W:2])/(W/2); out.append(f"{10*math.log10(s/32768**2+1e-12):.0f}")
print(" ".join(out))
