"""Measure the two releases in picture space. Requires the separate captures.
Run from the root with: python3 bench/compare-rolls.py path/to/output/directory
"""
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont
import subprocess as sp, sys, json
import numpy as np

root=Path(__file__).resolve().parents[1]
out=Path(sys.argv[1]);out.mkdir(exist_ok=True,parents=True)
movies=[root/'recordings'/('Saltwake-'+suffix+'.mp4') for suffix in ('0.5.0-Daylight','0.6.0-Crosswind')]
# The cut aligns the final single shot at 1312. Verify ignition against the
# preceding frames and publication log before interpreting the bright span.
first=792

def decode(src,start,count):
    cmd=['ffmpeg','-nostdin','-v','error','-threads','3','-ss',str(start/60),'-i',str(src),'-an','-frames:v',str(count),'-filter_threads','2','-vf','scale=960:540:flags=lanczos:in_color_matrix=bt709:out_range=pc,format=rgb24','-f','rawvideo','pipe:1']
    p=sp.Popen(cmd,stdout=sp.PIPE)
    for _ in range(count):
        frame=p.stdout.read(960*540*3)
        yield np.frombuffer(frame,'u1').reshape(540,960,3)
    assert p.wait()==0

def read_blast(src):
    selected={};data=[]
    for k,im in enumerate(decode(src,first-2,102)):
        r,g,b=im.astype('f').transpose(2,0,1)
        y=(.2126*r+.7152*g+.0722*b)[125:385,270:690]
        fire=(g>=100)&(r-g>6)&(g-b>20)&(r-b>=76)
        spans=[]
        for cutoff in [230,235,240]:
            hot=fire & (r>=cutoff)
            xs=np.flatnonzero(hot[20:360].sum(axis=0)>10)
            spans.append(int(xs[-1]-xs[0]+1) if len(xs) else 0)
        data.append(dict(frame=k-2+first,relative=k-2,above_245=int((y>245).sum()),luma=float(round(float(y.mean()),2)),span=spans))
        if k-2 in [-1,0,6,12,24,36,48,60,72,96]: selected[k-2]=Image.fromarray(im)
    summary=dict(white_on_ignition=data[2]['above_245'],peak_white_frame=max(data[2:76],key=lambda row:row['above_245'])['relative'],peak_white=max(row['above_245'] for row in data[2:76]),span_0_4=data[26]['span'],span_0_8=data[50]['span'])
    print(src.stem,summary,flush=True)
    return selected,dict(summary=summary,measurements=data)

def text(d,pos,s,n,heavy=False,tint='#f2eae0',anchor='lm'):
    font=ImageFont.truetype(str(root/'game/ui'/('Titling.ttf' if heavy else 'Text.ttf')), n)
    d.text(pos,s,font=font,fill=tint,anchor=anchor)

def panel(dest,heading,rows,sub):
    w=864;h=486;gap=12;p=26;top=176;step=h+65
    page=Image.new('RGB',(w*2+gap+2*p,top+step*len(rows)+26),'#101b21');d=ImageDraw.Draw(page)
    text(d,(p,43),heading,43,True)
    text(d,(p,97),sub,24,False,'#b9c9c9')
    columns=[('0.5.0    /    DAYLIGHT','#abc9ce'),('0.6.0    /    CROSSWIND','#ffbe74')]
    if dest=='volume.jpg':columns=[('0.6.0    /    CAMERA 1 + 3','#ffbe74'),('0.6.0    /    CAMERA 2 + 4','#ffbe74')]
    for j,(label,col) in enumerate(columns):
        x=p+j*(w+gap);text(d,(x,143),label,23,True,col)
        d.rectangle((x,top-5,x+w-1,top-2),fill=col)
    for i,(note,left,right) in enumerate(rows):
        y=top+i*step
        for j,src in enumerate([left,right]):
            if isinstance(src,Path):src=Image.open(src)
            page.paste(src.resize((w,h),Image.Resampling.LANCZOS),(p+j*(w+gap),y))
        text(d,(p,y+h+30),note,25)
    page.save(out/dest,quality=95,subsampling=0)

if __name__=='__main__':
    (old,day),(new,wind)=map(read_blast,movies)
    (out/'flash.json').write_text(json.dumps(dict(daylight=day,crosswind=wind),indent=1)+'\n')
    panel('blast.jpg','SALTWAKE    /    IGNITION TO SMOKE',[(note,old[n],new[n]) for n,note in [
        (0,'00.00 s     /     First visible flash on the road'),
        (24,'+0.40 s     /     Lateral spread of the flame'),
        (48,'+0.80 s     /     Darkening edges and interior light'),
        (72,'+1.20 s     /     Where the smoke meets the ground')]],'Both takes use the same field of view and event clock. Each row compares one instant at 60 fps.')
    old_frames=root/'qa/daylight/frames';new_frames=out/'frames'
    def pair(key,note):return note,old_frames/(key+'.jpg'),new_frames/(key+'.jpg')
    panel('landscape.jpg','SALTWAKE    /    THE RIDGE',[
        pair('trail','Approach to Split     /     Broken shelves, shrubs and loose stone'),
        pair('basin','Across the road     /     Warm sand near the valley floor and cooler haze at altitude'),
        pair('pickup','West stop     /     Flared guards, formed bonnet, sealed lamps and doors'),
        pair('guard','On foot     /     Look direction and stance at the same stop')], 'Unmodified release captures, reduced to fit. Matching viewpoints in the two versions.')
    panel('motion.jpg','SALTWAKE    /    MOVEMENT AND GLASS',[
        pair('run_A','Sprint     /     Shoulder response, rifle carry and motion at the edge of the frame'),
        pair('prone','Prone     /     Camera closer to the shoulders after settling'),
        pair('scope30','Raise     /     The eye approaches the field stop'),
        pair('scan','Full view     /     A clear centre and the original 12° scan')], 'Gameplay cameras at the same checkpoints. Camera placement changes with stance and movement.')
    panel('volume.jpg','SALTWAKE    /    AROUND THE THERMAL',[
        ('Camera 1 and 2',new_frames/'thermal-0.jpg',new_frames/'thermal-1.jpg'),
        ('Camera 3 and 4',new_frames/'thermal-2.jpg',new_frames/'thermal-3.jpg')], 'Crosswind, 86 simulation steps after ignition. The thermal clock stays fixed as the camera moves.')
