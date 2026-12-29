"""Create a short overload excerpt and the synchronized release comparison.
Run with the Daylight and Crosswind movies in recordings/. No optical flow.
"""
from pathlib import Path
import subprocess as sp, sys, json
from PIL import Image, ImageDraw, ImageFont
import tempfile

root=Path(__file__).resolve().parents[1];movies=root/'recordings'
old=movies/'Saltwake-0.5.0-Daylight.mp4';new=movies/'Saltwake-0.6.0-Crosswind.mp4'
smoke=movies/'Saltwake-0.6.0-Smoke.mp4';comparison=movies/'Saltwake-0.6.0-Comparison.mp4'
ff=['ffmpeg','-nostdin','-v','error','-threads','3','-filter_threads','2','-filter_complex_threads','2']

def info(src):
    return json.loads(sp.check_output(['ffprobe','-v','error','-of','json','-show_entries','stream=codec_name,codec_type,width,height,avg_frame_rate,nb_frames,duration,sample_rate,channels:format=duration,size:format_tags=title,comment',src]))

def encode(dest,cmd,title,frames):
    comment=info(new)['format']['tags']['comment']
    if dest==comparison:
        comment=comment.replace('0.6.0,','0.5.0 and 0.6.0,').replace(' Final shot followed by its simultaneous half-speed camera. Original audio.',' Silent comparison of native captures.')
    else:comment=comment.replace(' Final shot followed by its simultaneous half-speed camera.','')
    sp.run([*ff,'-n',*cmd,'-map_metadata','-1','-color_primaries','bt709','-color_trc','bt709','-colorspace','bt709','-color_range','tv','-r','60','-c:v','libx264','-threads','4','-crf','16','-preset','veryfast','-g','60','-pix_fmt','yuv420p','-metadata','title='+title,'-metadata','comment='+comment,'-movflags','+faststart',dest],check=True)
    data=info(dest)['streams'];assert int(data[0]['nb_frames'])==frames and data[0]['avg_frame_rate']=='60/1'
    if dest==smoke:assert abs(float(data[0]['duration'])-float(data[1]['duration']))<.025
    sp.run([*ff,'-xerror','-i',dest,'-f','null','-'],check=True)
    print(dest.name,frames,round(dest.stat().st_size/1048576,1),'MiB',flush=True)

if __name__=='__main__':
    encode(smoke,['-ss','11','-i',new,'-t','7.5','-af','afade=t=in:st=0:d=0.064,afade=t=out:st=7.33:d=0.16','-c:a','aac','-b:a','192k'],'Saltwake 0.6.0 / Overload',450)
    # Uninterrupted halves from both releases at the same source ticks.
    # The full game films are independently aligned to the live shot. Each
    # segment uses original frames, with a labelled half-speed repeat.
    with tempfile.TemporaryDirectory() as t:
        folder=Path(t);w=1920;h=740;video_y=104
        parts=[(52,270,1,'01   /   Sprint, weight transfer and recovery'),(546,654,1,'02   /   Prone and eye approach'),(677,759,1,'03   /   Convoy at the west hold'),(765,903,1,'04   /   Overload at normal speed'),(782,880,2,'05   /   Same flash, half speed'),(904,1076,1,'06   /   Airborne smoke')]
        run=[];cmd=['-i',old,'-i',new];duration=0
        for j,(lo,hi,speed,heading) in enumerate(parts):
            page=Image.new('RGB',(w,h),'#0f191e');d=ImageDraw.Draw(page)
            def label(x,y,text,sz,col,align='lm',family='Text'):
                d.text((x,y),text,anchor=align,font=ImageFont.truetype(str(root/'game/ui'/f'{family}.ttf'),sz),fill=col)
            label(31,46,'SALTWAKE   /   CROSSWIND',35,'#f4eee3',family='Titling')
            label(1886,47,heading,31,'#edf2ed','rm')
            for i,(key,col) in enumerate([('0.5.0     /     DAYLIGHT','#aad4d4'),('0.6.0     /     CROSSWIND','#ffbc70')]):
                x=24+i*944;d.rectangle((x,video_y-4,x+927,video_y),fill=col)
                label(x,video_y+569,key,27,col,family='Titling')
                label(x+925,video_y+569,'0.5x   REPLAY' if speed==2 else '1x   PLAYBACK',20,'#c7d2d6','rm')
            path=folder/f'card-{j}.png';page.save(path);cmd+=['-framerate','60','-i',path];duration+=(hi-lo)*speed
        for i in range(2):
            run.append(f'[{i}:v]scale=928:522:flags=lanczos,setsar=1,split={len(parts)}'+''.join(f'[v{i}_{j}]' for j in range(len(parts))))
        for j,(lo,hi,speed,_) in enumerate(parts):
            n=(hi-lo)*speed
            for i in range(2):
                # Duplicate exactly twice at half speed, including the last sample.
                slow=',tpad=stop_mode=clone:stop=1,setpts=2*(PTS-STARTPTS),fps=60:round=up,trim=end_frame='+str(n) if speed==2 else ''
                run.append(f'[v{i}_{j}]trim=start_frame={lo}:end_frame={hi},setpts=PTS-STARTPTS{slow}[p{i}_{j}]')
            run.append(f'[{j+2}:v]loop=loop=-1:size=1:start=0,setpts=N/(60*TB),fps=60,trim=end_frame={n},setsar=1,format=yuv420p[card{j}]')
            run.append(f'[card{j}][p0_{j}]overlay=24:{video_y}:eof_action=repeat[t{j}]')
            run.append(f'[t{j}][p1_{j}]overlay=968:{video_y}:eof_action=repeat,trim=end_frame={n},setpts=PTS-STARTPTS[c{j}]')
        run.append(''.join(f'[c{j}]' for j in range(len(parts)))+f'concat=n={len(parts)}:v=1:a=0,format=yuv420p[out]')
        encode(comparison,cmd+['-filter_complex',';'.join(run),'-map','[out]','-an'],'Saltwake / Daylight and Crosswind',duration)
    for target,sec in [(new,13.85),(smoke,3.1),(comparison,8.48)]:
        sp.run([*ff,'-ss',str(sec),'-i',target,'-frames:v','1','-q:v','2','-y',target.with_suffix('.jpg')],check=True)
