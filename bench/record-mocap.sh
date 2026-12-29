#!/usr/bin/env bash
# Capture a staged locomotion review using the release and a tracking camera.
set -eo pipefail
cd "$(dirname "$0")/.."
export LC_ALL=C.UTF-8
mkdir -p recordings
output=${1:-recordings/Saltwake-0.4.0-Field-Kit.mp4}
if [[ -e $output ]]; then echo "Refusing to overwrite $output" >&2; exit 1; fi
work=$(mktemp -d "$(dirname "$output")/.capture.XXXXXXXX")
work=$(realpath "$work")
trap 'rm -rf -- "$work"' EXIT
# The movie writer reads the project window size before fullscreen. Give
# this copy of the release a temporary recording resolution, leaving dist alone.
cp dist/{Play.sh,Saltwake.pck,Saltwake.x86_64} "$work/"
printf '[display]\nwindow/size/window_width_override=1920\nwindow/size/window_height_override=1080\n' >"$work/override.cfg"
prefix=()
if [[ ${SALTWAKE_PRIVATE_X:-0} == 1 ]]; then prefix=(xvfb-run -a -s '-screen 0 1920x1080x24 -nolisten tcp'); fi
"${prefix[@]}" "$work/Play.sh" --disable-vsync \
    --fullscreen --resolution 1920x1080 --fixed-fps 60 --write-movie "$work/take.avi" \
    --quit-after 1350 -- --replay --gait | tee "$work/movie.txt"
grep -q 'GAIT complete: crew capture weight .* guard out 1.0' "$work/movie.txt"
ffprobe -v error -show_entries stream=codec_name,width,height,avg_frame_rate,duration -of compact "$work/take.avi"
encoder=(-c:v libx264 -preset veryfast -crf 18 -threads 3)
if ffmpeg -nostdin -hide_banner -loglevel error -f lavfi -i color=size=1920x1080:rate=60 -frames:v 3 -c:v h264_nvenc -f null -; then
    encoder=(-c:v h264_nvenc -preset p6 -tune hq -profile:v high -rc vbr -cq 19 -b:v 9M -maxrate 18M -bufsize 30M -multipass qres -spatial-aq 1 -temporal-aq 1 -rc-lookahead 24 -bf 3 -g 120)
fi
ffmpeg -v error -nostdin -i "$work/take.avi" -map 0:v:0 -map 0:a:0 \
    -vf 'scale=in_range=full:out_range=tv:in_color_matrix=bt601:out_color_matrix=bt709,format=yuv420p' \
    -color_primaries bt709 -color_trc bt709 -colorspace bt709 -color_range tv "${encoder[@]}" \
    -af 'loudnorm=I=-19:TP=-3.4:LRA=11,aresample=48000,apad' -c:a aac -b:a 192k -ar 48000 -shortest \
    -metadata title='Saltwake 0.4.0 — Field kit and captured movement' \
    -metadata comment='Staged Saltwake camera study. Motion: Riglet et al. (CC0). Adapted models: DanlyVostok (Soldier Full Tactical Gear) and Yevhen Avramenko (FN Ballista Sniper Rifle), CC BY 4.0 https://creativecommons.org/licenses/by/4.0/ • https://sketchfab.com/models/850593a8c7114c188395ba1849a66eb9 • https://sketchfab.com/models/49aa8bfa6efb4f0798708540cd4c9f4a' \
    -movflags +faststart "$work/review.mp4"
ffmpeg -v error -xerror -nostdin -i "$work/review.mp4" -map 0:v -map 0:a -f null -
python3 - "$work/review.mp4" <<'PY'
import json,subprocess,sys
s=json.loads(subprocess.check_output(['ffprobe','-v','error','-show_streams','-of','json',sys.argv[1]]))['streams']
assert (s[0]['width'],s[0]['height'],s[0]['avg_frame_rate'])==(1920,1080,'60/1')
assert s[1]['channels']==2 and abs(float(s[0]['duration'])-float(s[1]['duration']))<.06
assert 19.9<float(s[0]['duration'])<21
print('Verified',s[0]['nb_frames'],'frames with audio')
PY
mv "$work/review.mp4" "$output"
ls -lh "$output"
