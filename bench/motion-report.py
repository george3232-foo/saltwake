#!/usr/bin/env python3
"""Archive a native verification run and create the 0.2.0 movement review sheets."""
import gzip, hashlib, json, shutil, sys
from pathlib import Path
from PIL import Image, ImageFont, ImageDraw

root=Path(__file__).resolve().parents[1]
source=Path(sys.argv[1]).resolve()
dest=Path(sys.argv[2]).resolve() if len(sys.argv)>2 else root/'qa/motion'
dest.mkdir(exist_ok=True,parents=True)
frames=dest/'frames';frames.mkdir(exist_ok=True)
for name in ('gold','trace'):
    report=json.loads((source/name/'report.json').read_text())
    assert report['exit']==0 and not report['virtual'] and not report['failures']
    for item in ['Saltwake.x86_64','Saltwake.pck']:
        with (root/'dist'/item).open('rb') as f:
            assert hashlib.file_digest(f,'sha256').hexdigest()==report[item]
    final_name='verify' if name=='gold' else name
    shutil.copy(source/name/'report.json',dest/(final_name+'.json'))
    shutil.copy(source/name/'runtime.log',dest/(final_name+'.txt'))
for name,data in [('trace','timings'),('play','replay')]:
    obj=(source/name/(data+'.json')).read_bytes()
    assert json.loads(obj)['failures']==0
    (dest/(data+'.json.gz')).write_bytes(gzip.compress(obj,mtime=0))
shutil.copy(source/'play/runtime.log',dest/'replay.txt')
views=[('run_A','Scout in motion'),('scope18','Raising the rifle'),('scope22','View through the glass'),('scope26','Eye alignment'),('clean','Passengers moving to cover'),('lift','Rear wheels lift'),('blast','Pitch and roll'),('rolling','Overload on the move'),('knees','Guard losing balance'),('fallen','Ground contact')]
w=752;h=423;margin=24;row=479
bg='#0e191d';white='#f9f2e0';amber='#ffbb67'
font=ImageFont.truetype(str(root/'game/ui/Text.ttf'),23)
head=ImageFont.truetype(str(root/'game/ui/Titling.ttf'),50)
page=Image.new('RGB',(2*w+3*margin,5*row+106),bg)
pen=ImageDraw.Draw(page)
pen.text((margin,14),'SALTWAKE    /    THE VESPER CUT',fill=white,font=head)
pen.text((page.width-margin,48),'0.2.0   /   NATIVE LINUX   /   1920 × 1080',anchor='rm',fill=amber,font=font)
for i,(name,label) in enumerate(views):
    path=source/'gold'/(name+'.jpg');shutil.copy(path,frames/path.name)
    with Image.open(path) as im:
        assert im.size==(1920,1080)
        x=margin+(i%2)*(w+margin);y=95+(i//2)*row
        page.paste(im.resize((w,h),Image.Resampling.LANCZOS),(x,y))
        pen.text((x,y+h+7),f'{i+1:02d}    {label}',fill=white,font=font)
page.save(dest/'contact.jpg',quality=94,subsampling=0)
# Use identical crops from the frozen optical probe, with no sharpening or grading.
page=Image.new('RGB',(2*978+3*margin,856),bg);pen=ImageDraw.Draw(page)
pen.text((margin,12),'SALTWAKE    /    OPTICAL DISTORTION',fill=white,font=head)
pen.text((page.width-margin,46),'INSPECT    /    1.6°    /    SAME CAMERA AND FRAME',anchor='rm',fill=amber,font=font)
for i,(name,label) in enumerate([('reference','Distortion disabled for comparison'),('optics','In-game view   /   edge curvature and colour separation')]):
    path=source/'gold'/(name+'.png');shutil.copy(path,frames/path.name)
    with Image.open(path) as im:
        assert im.size==(1920,1080)
        x=margin+i*(978+margin)
        page.paste(im.crop((471,207,1449,899)),(x,93))
        pen.text((x,797),label,fill=white,font=font)
page.save(dest/'glass.jpg',quality=97,subsampling=0)
print('Verified measurements and frames from',source)
