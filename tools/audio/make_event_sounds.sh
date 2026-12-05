#!/bin/bash
# Sounds of the Mouse King's events, made in code from noise (own work, CC0):
#   avalanche_rumble  a deep rumble that swells and rolls away, 5 s (the avalanche)
#   storm_loop        howling wind with gusts, a seamless 12 s loop (the blizzard)
#   mouse_squeak_0/1  a toy mouse squeak, two rising chirps (the thieves)
#   mouse_bonk        a wooden knock with a squeak on top (a thief hit by the shovel)
# Needs ffmpeg and oggenc.  bash tools/audio/make_event_sounds.sh
set -euo pipefail
OUT="$(cd "$(dirname "$0")/../.." && pwd)/assets/audio"
T=$(mktemp -d)

# rumble: brown noise, low-passed, a slow swell and a long fade, a little crackle of snow on top
ffmpeg -v error -y \
	-f lavfi -i "anoisesrc=color=brown:amplitude=0.9:duration=5:seed=7" \
	-f lavfi -i "anoisesrc=color=white:amplitude=0.12:duration=5:seed=11" \
	-filter_complex "[0]lowpass=f=140,lowpass=f=140,volume=6[a];[1]highpass=f=2500,lowpass=f=6000,volume=0.6[b];\
[a][b]amix=inputs=2:normalize=0,afade=t=in:st=0:d=1.2:curve=qsin,afade=t=out:st=2.4:d=2.6:curve=exp,\
alimiter=limit=0.8" -ar 32000 -ac 1 "$T/rumble.wav"
oggenc -Q -q 3 -o "$OUT/avalanche_rumble.ogg" "$T/rumble.wav"

# storm: pink noise through a wandering band (the howl) with a slow tremolo (the gusts); the ends are
# cross-faded so the loop has no seam
ffmpeg -v error -y -f lavfi -i "anoisesrc=color=pink:amplitude=0.8:duration=14:seed=3" \
	-af "bandpass=f=520:width_type=o:w=1.6,tremolo=f=0.35:d=0.55,lowpass=f=2400,volume=2.2,alimiter=limit=0.7" \
	-ar 32000 -ac 1 "$T/storm_raw.wav"
ffmpeg -v error -y -i "$T/storm_raw.wav" -filter_complex \
	"[0]atrim=0:12,asetpts=N/SR/TB[body];[0]atrim=12:14,asetpts=N/SR/TB[tail];\
[body]atrim=0:2,asetpts=N/SR/TB[head];[body]atrim=2:12,asetpts=N/SR/TB[rest];\
[tail][head]acrossfade=d=2:c1=tri:c2=tri[seam];[seam][rest]concat=n=2:v=0:a=1" "$T/storm.wav"
oggenc -Q -q 3 -o "$OUT/storm_loop.ogg" "$T/storm.wav"

# squeaks: two short rising sine chirps with a little vibrato, like a rubber toy
for i in 0 1; do
	F=$((1700 + i * 350))
	ffmpeg -v error -y -f lavfi -i "aevalsrc='0.5*sin(2*PI*($F*t+1800*t*t+14*sin(2*PI*38*t)))*exp(-14*t)':s=32000:d=0.16" \
		-f lavfi -i "aevalsrc='0.45*sin(2*PI*(($F+300)*t+2600*t*t))*exp(-16*t)':s=32000:d=0.14" \
		-filter_complex "[1]adelay=150[b];[0][b]concat=n=2:v=0:a=1,afade=t=in:d=0.005,highpass=f=600" -ac 1 "$T/sq$i.wav"
	oggenc -Q -q 3 -o "$OUT/mouse_squeak_$i.ogg" "$T/sq$i.wav"
done
# bonk: a short low knock (filtered noise burst on a falling tone) and the squeak after it
ffmpeg -v error -y -f lavfi -i "aevalsrc='(0.8*sin(2*PI*(260*t-500*t*t))+0.3*(random(0)*2-1))*exp(-30*t)':s=32000:d=0.18" \
	-i "$T/sq1.wav" -filter_complex "[0]lowpass=f=1800[k];[1]volume=0.8,adelay=60[s];[k][s]amix=inputs=2:normalize=0:duration=longest,alimiter=limit=0.85" \
	-ac 1 "$T/bonk.wav"
oggenc -Q -q 3 -o "$OUT/mouse_bonk.ogg" "$T/bonk.wav"

rm -rf "$T"
echo "made avalanche_rumble, storm_loop, mouse_squeak_0/1 and mouse_bonk in $OUT"
