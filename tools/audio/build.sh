#!/bin/bash
# Builds assets/audio/*.ogg from the downloaded CC0 sources (raw/ = Freesound previews, dl/ = Kenney packs).
set -euo pipefail
S=${SND_WORK:-$(cd "$(dirname "$0")/../.." && pwd)/art_work/audio}   # downloaded sources live here (not committed)
R=$S/raw
K=$S/dl
OUT=$HOME/christmas-hackathon/assets/audio
T=$S/tmp
mkdir -p "$OUT" "$T"

stats() { ffmpeg -hide_banner -nostats -i "$1" -af volumedetect -f null - 2>&1 | grep -oE "(mean|max)_volume: [-0-9.]+" | awk '{print $2}' | tr '\n' ' '; }

# enc WAV NAME QUALITY MODE(peak|rms) : normalise and encode to ogg
enc() {
	local wav=$1 name=$2 q=$3 mode=$4 mean max gain
	read -r mean max <<<"$(stats "$wav")"
	if [ "$mode" = rms ]; then
		gain=$(python3 -c "print(min(-20-($mean), -2-($max)))")
	else
		gain=$(python3 -c "print(-3-($max))")
	fi
	ffmpeg -v error -y -i "$wav" -af "volume=${gain}dB" -c:a pcm_s16le "$T/n.wav"
	oggenc -Q -q "$q" -o "$OUT/$name.ogg" "$T/n.wav"
	# Vorbis can overshoot sharp transients (fire crackle): keep decoded peaks under -1 dBFS.
	read -r mean max <<<"$(stats "$OUT/$name.ogg")"
	if python3 -c "import sys; sys.exit(0 if $max > -1.0 else 1)"; then
		ffmpeg -v error -y -i "$T/n.wav" -af "volume=$(python3 -c "print(-1.5-($max))")dB" -c:a pcm_s16le "$T/m.wav"
		oggenc -Q -q "$q" -o "$OUT/$name.ogg" "$T/m.wav"
	fi
}

# shot SRC START DUR NAME [FADEOUT] [extra filter] : mono one-shot, peak -3 dBFS
shot() {
	local src=$1 st=$2 du=$3 name=$4 fo=${5:-0.08} ex=${6:-anull}
	ffmpeg -v error -y -ss "$st" -t "$du" -i "$src" -af "aformat=channel_layouts=mono,$ex,highpass=f=50,afade=t=in:d=0.004,afade=t=out:st=$(python3 -c "print(max(0,$du-$fo))"):d=$fo" -ar 44100 -c:a pcm_s16le "$T/a.wav"
	enc "$T/a.wav" "$name" 3 peak
}

# loop SRC START LEN XFADE NAME CH(mono|stereo) [RATE] : seamless loop, RMS -20 dBFS
loop() {
	local src=$1 st=$2 len=$3 xf=$4 name=$5 ch=$6 rate=${7:-44100}
	local tot end
	tot=$(python3 -c "print($len+$xf)")
	end=$(python3 -c "print($len)")
	ffmpeg -v error -y -ss "$st" -t "$tot" -i "$src" -filter_complex "[0]aformat=channel_layouts=$ch,aresample=$rate,highpass=f=40,asplit=3[a][b][c];\
[a]atrim=start=$xf:end=$end,asetpts=PTS-STARTPTS[body];\
[b]atrim=start=$end,asetpts=PTS-STARTPTS,afade=t=out:d=$xf:curve=qsin[tail];\
[c]atrim=end=$xf,asetpts=PTS-STARTPTS,afade=t=in:d=$xf:curve=qsin[head];\
[tail][head]amix=inputs=2:normalize=0[mix];[body][mix]concat=n=2:v=0:a=1" -c:a pcm_s16le "$T/l.wav"
	enc "$T/l.wav" "$name" 2 rms
}

IMP=$K/impact-sounds/Audio
INT=$K/interface-sounds/Audio
RPG=$K/rpg-audio/Audio
CAS=$K/casino-audio/Audio

# --- Player foley (Kenney Impact Sounds)
for i in 0 1 2 3 4; do
	shot "$IMP/footstep_snow_00$i.ogg" 0 1 "step_snow_$i" 0.05
	shot "$IMP/footstep_wood_00$i.ogg" 0 1 "step_wood_$i" 0.05
done
for i in 0 1 2; do
	shot "$IMP/impactSoft_medium_00$i.ogg" 0 1 "land_snow_$i" 0.05
	shot "$IMP/impactPlank_medium_00$i.ogg" 0 1 "land_wood_$i" 0.05
done
shot "$RPG/cloth1.ogg" 0 0.66 jump_0 0.15
shot "$RPG/cloth2.ogg" 0 0.42 jump_1 0.12

# --- Digging: metal shovel into icy snow (jobel0092), scraper pushes (XiiiSamples)
i=0
for t in 3.12 7.04 10.71 14.28 18.02; do shot "$R/dig_jobel.ogg" "$t" 0.5 "dig_shovel_$i" 0.22; i=$((i+1)); done
i=0
for t in 67.94 64.13 50.52; do shot "$R/dig_xiii.ogg" "$t" 0.8 "dig_scraper_$i" 0.3; i=$((i+1)); done
# Snow lumps dropped (kyles, Ryding)
shot "$R/snow_kyles.ogg" 0 0.6 snow_drop_0 0.15
shot "$R/snow_throw.ogg" 0 0.6 snow_drop_1 0.2
shot "$R/snow_throw.ogg" 2.9 0.6 snow_drop_2 0.2
# Machines scoop into the hopper: short crunches (Vrymaa)
i=0
for t in 51.28 52.82 49.90; do shot "$R/dig_vrymaa.ogg" "$t" 0.32 "hopper_$i" 0.12; i=$((i+1)); done
# Unload at the hatch: a run of snow lumps (Ryding)
shot "$R/snow_throw.ogg" 2.85 2.5 unload 0.8
# Bucket full: a short shake of sleigh bells (se2001)
shot "$R/sleigh.ogg" 9.0 1.3 bucket_full 0.6
shot "$IMP/impactWood_medium_000.ogg" 0 1 bucket_place_0 0.05
shot "$IMP/impactWood_medium_001.ogg" 0 1 bucket_place_1 0.05
shot "$RPG/doorOpen_1.ogg" 0 0.92 door_0 0.2
shot "$RPG/doorOpen_2.ogg" 0 1.2 door_1 0.3

# --- Workshop
shot "$R/whoosh1.ogg" 0 2.6 furnace_whoosh_0 1.0
shot "$R/whoosh2.ogg" 0 2.6 furnace_whoosh_1 1.0
for i in 1 2 3; do shot "$CAS/dice-throw-$i.ogg" 0 0.7 "acorns_$((i-1))" 0.12; done
for i in 0 1 2; do shot "$IMP/impactWood_light_00$i.ogg" 0 0.14 "acorn_tick_$i" 0.06 "asetrate=66150,aresample=44100"; done
loop "$R/belt_crank.ogg" 2 12 1.0 belt_loop mono
loop "$R/fireplace.ogg" 10 20 2.0 fire_loop mono
loop "$R/clock_old.ogg" 0.64 11.71 0.02 clock_loop mono
loop "$R/roomtone.ogg" 10 30 3.0 amb_room mono 32000

# --- Machines and sled
loop "$R/windup_gyz.ogg" 5.2 8 1.0 plow_loop mono
ffmpeg -v error -y -i "$R/steam_loop.ogg" -af "aformat=channel_layouts=mono,highpass=f=40" -c:a pcm_s16le "$T/l.wav"; enc "$T/l.wav" dozer_loop 2 rms
loop "$R/sled_toy.ogg" 0 9 1.5 sled_loop mono
shot "$RPG/metalLatch.ogg" 0 0.26 get_in 0.06
shot "$RPG/metalClick.ogg" 0 0.45 get_out 0.1
ffmpeg -v error -y -i "$R/windup_brev.ogg" -i "$R/windup_brev.ogg" -filter_complex "[1]adelay=560|560,asetrate=42000,aresample=44100[b];[0][b]amix=inputs=2:normalize=0:duration=longest" -c:a pcm_s16le "$T/w.wav"
shot "$T/w.wav" 0 1.4 plow_wind 0.15
shot "$R/hiss_bruno.ogg" 6.3 2.2 dozer_hiss 1.0

# --- UI (Kenney Interface Sounds, RPG Audio)
shot "$RPG/bookOpen.ogg" 0 0.15 ui_open 0.04
shot "$RPG/bookClose.ogg" 0 0.23 ui_close 0.05
shot "$RPG/bookFlip1.ogg" 0 0.5 ui_tab_0 0.15
shot "$RPG/bookFlip2.ogg" 0 0.43 ui_tab_1 0.12
shot "$RPG/bookFlip3.ogg" 0 0.23 ui_tab_2 0.06
shot "$INT/tick_002.ogg" 0 0.02 ui_move 0.005
ffmpeg -v error -y -i "$RPG/handleCoins.ogg" -i "$INT/confirmation_004.ogg" -filter_complex "[1]volume=-9dB,adelay=120|120[b];[0][b]amix=inputs=2:normalize=0:duration=longest" -c:a pcm_s16le "$T/b.wav"
shot "$T/b.wav" 0 0.9 ui_buy 0.15
shot "$INT/error_008.ogg" 0 0.14 ui_deny 0.04
shot "$RPG/beltHandle1.ogg" 0 0.28 ui_equip 0.06
shot "$INT/pluck_002.ogg" 0 0.16 ui_notify 0.05

# --- Ambience and music
loop "$R/wind_polar.ogg" 1 35 4.0 amb_wind stereo 32000
ffmpeg -v error -y -ss 0 -t 25.3 -i "$R/bells_town.ogg" -af "highpass=f=60,afade=t=in:d=1.5,afade=t=out:st=21.3:d=4" -ar 32000 -c:a pcm_s16le "$T/a.wav"; enc "$T/a.wav" town_bells 2 peak
ffmpeg -v error -y -ss 8.0 -t 74.5 -i "$R/globe.ogg" -af "aformat=channel_layouts=mono,highpass=f=60,afade=t=in:d=0.3,afade=t=out:st=72.5:d=2" -ar 44100 -c:a pcm_s16le "$T/a.wav"; enc "$T/a.wav" music_box 2 peak
rm -rf "$T"
echo done
