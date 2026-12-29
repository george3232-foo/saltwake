"""Cut the staged take and append a simultaneous 0.5x replay. No grading."""
import json,sys,subprocess as sp
from pathlib import Path
import numpy as np
from PIL import Image,ImageDraw,ImageFont

stage=Path(sys.argv[1]).resolve();out=Path(sys.argv[2]).resolve()
source=stage/'live.avi';root=Path(__file__).resolve().parents[1]
if out.exists():raise FileExistsError(out)
ff=['ffmpeg','-nostdin','-v','error','-threads','3']

def streams(path):
    return json.loads(sp.check_output(['ffprobe','-v','error','-show_streams','-of','json',str(path)]))['streams']

live=streams(source)
assert (live[0]['width'],live[0]['height'],live[0]['avg_frame_rate'])==(1920,1080,'60/1')
assert len(list(stage.glob('close-*.jpg')))==183
assert 'valid=true' in (stage/'film.log').read_text()
# The road pulse is unambiguous. The last shot at tick 1120+192 can instead
# darken the view during recoil, so measure the initial jump at the second
# panel hit. The final camera fires exactly 510 simulation ticks later.
ref=1312
frames=sp.check_output([*ff,'-ss','13.1','-i',str(source),'-an','-frames:v','34','-vf','scale=128:72,format=rgb24','-f','rawvideo','-'])
a=np.frombuffer(frames,dtype='u1').reshape(-1,72,128,3).astype('f')
mean=a.mean((1,2,3));ignition=int(np.argmax(np.diff(mean))+1)+786
visible=ignition+510
assert abs(ignition-802)<=2 and np.diff(mean).max()>3., 'road flash not found'
print('first ignition frame',ignition,flush=True)
raw=sp.check_output([*ff,'-i',str(source),'-vn','-ac','1','-ar','48000','-f','f32le','-'])
samples=np.frombuffer(raw,'<f4');rms=np.sqrt((samples[:len(samples)//240*240].reshape(-1,240)**2).mean(1))
lo,hi=int((ref-13)*200/60),int((ref+17)*200/60)
loud=rms[lo:hi];assert loud.max()>.008
sound=(lo+int(np.flatnonzero(loud>=loud.max()*.28)[0]))*60/200
print('shot on screen',visible,'audio',round(sound,2),'relative to tick',ref,'luma',np.round(mean,1).tolist(),flush=True)
assert abs(visible-ref)<9 and abs(visible-sound)<10
start=visible-1302
base=(sound-1302)/60
replay=(sound-31)/60
assert start>=0 and base>=0
label=Image.new('RGBA',(292,48));draw=ImageDraw.Draw(label)
font=ImageFont.truetype(str(root/'game/ui/Text.ttf'),21)
draw.rounded_rectangle((0,0,286,46),radius=3,fill=(13,20,22,163));draw.rectangle((0,1,3,45),fill='#ffbc62')
draw.text((22,8),'0.5×   /   SAME SHOT',font=font,fill='#fff1d3')
label.save(stage/'replay.png')
# 23.5 s = 1410 frames. The second view uses 132 original frames at 30 Hz.
scale='scale=in_range=full:out_range=tv:in_color_matrix=bt601:out_color_matrix=bt709,format=yuv420p,setsar=1'
filters=f'''[0:v]trim=start_frame={start}:end_frame={start+1410},setpts=PTS-STARTPTS,{scale},fps=60[v0];
[1:v]trim=end_frame=132,setpts=PTS-STARTPTS,{scale},fps=60[v1];
[v1][2:v]overlay=x=48:y=44:eof_action=repeat:format=yuv420,fade=t=out:st=4.133333:d=0.266667[v2];
[v0][v2]concat=n=2:v=1:a=0,format=yuv420p[v];
[0:a]aresample=48000,asplit=2[first][second];
[first]atrim=start={base}:duration=23.5,asetpts=PTS-STARTPTS,afade=t=in:st=0:d=0.06,afade=t=out:st=23.44:d=0.06[a0];
[second]atrim=start={replay}:duration=2.2,asetpts=PTS-STARTPTS,asetrate=24000,aresample=48000,volume=-4dB,afade=t=in:st=0:d=0.09,afade=t=out:st=4.06:d=0.34[a1];
[a0][a1]concat=n=2:v=0:a=1,loudnorm=I=-18:TP=-3:LRA=11,aresample=48000,apad,atrim=duration=27.9[a]'''
enc='-c:v libx264 -preset veryfast -threads 4 -crf 17 -g 120'
if sp.run([*ff,'-f','lavfi','-i','color=size=1920x1080:rate=60','-frames:v','3','-c:v','h264_nvenc','-f','null','-'],capture_output=True).returncode==0:
    enc='-c:v h264_nvenc -preset p6 -tune hq -profile:v high -rc vbr -cq 17 -b:v 14M -maxrate 31M -bufsize 42M -multipass qres -spatial-aq 1 -temporal-aq 1 -rc-lookahead 24 -bf 3 -g 120'
credit='Staged in Saltwake 0.6.0, Godot 4.7.2. Discontinuous mission times. Final shot followed by its simultaneous half-speed camera. Original audio. Adapted models: DanlyVostok, Soldier Full Tactical Gear https://sketchfab.com/models/850593a8c7114c188395ba1849a66eb9 and Yevhen Avramenko, FN Ballista Sniper Rifle https://sketchfab.com/models/49aa8bfa6efb4f0798708540cd4c9f4a · CC BY 4.0 https://creativecommons.org/licenses/by/4.0/ · Motion: Riglet et al. (CC0).'
sp.run([*ff,'-filter_complex_threads','3','-i',source,'-framerate','30','-start_number','161','-threads','2','-i',stage/'close-%03d.jpg','-i',stage/'replay.png','-filter_complex',filters,'-map','[v]','-map','[a]','-map_metadata','-1','-color_primaries','bt709','-color_trc','bt709','-colorspace','bt709','-color_range','tv','-r','60',*enc.split(),'-force_key_frames','23.5','-c:a','aac','-b:a','192k','-ar','48000','-movflags','+faststart','-metadata','title=Saltwake 0.6.0 · Crosswind','-metadata','comment='+credit,stage/'film.mp4'],check=True)
sp.run([*ff,'-xerror','-i',stage/'film.mp4','-map','0:v','-map','0:a','-f','null','-'],check=True)
video,audio=streams(stage/'film.mp4')
assert (video['width'],video['height'],video['avg_frame_rate'],video['nb_frames'])==(1920,1080,'60/1','1674')
assert audio['channels']==2 and abs(float(video['duration'])-float(audio['duration']))<.04
(stage/'film.mp4').rename(out)
print(out.name,video['nb_frames'],'frames',audio['duration'],'s stereo')
