#!/usr/bin/env python3
"""Collate finished reports and screenshots. Leaves the raw measurement data intact."""
from pathlib import Path
import argparse
import csv
import gzip
import hashlib
import json
import shutil
from PIL import Image, ImageDraw, ImageFont

ROOT=Path(__file__).resolve().parents[1]
parser=argparse.ArgumentParser()
parser.add_argument('input',type=Path)
parser.add_argument('--dest',type=Path,default=ROOT/'qa/native')
args=parser.parse_args();dest=args.dest.resolve();dest.mkdir(parents=True,exist_ok=True)
names=['verify','replay','trace1','trace2','trace3']
files=['Saltwake.x86_64','Saltwake.pck']
expected={}
for name in files:
    with (ROOT/'dist'/name).open('rb') as f:expected[name]=hashlib.file_digest(f,'sha256').hexdigest()
results={}
for name in names:
    folder=args.input/name
    r=results[name]=json.loads((folder/'report.json').read_text())
    assert all(r[n]==expected[n] for n in files),f'Mixed builds: {name}'
    assert r['exit']==0 and r['failures']==0 and not r['virtual'],f'Check report: {name}'
    if name=='verify':assert r['title']['px']==[1920,1080]
    else:assert r['viewport']=='(1920.0, 1080.0)'
    data=list(csv.reader((folder/'device.csv').read_text().splitlines()))[1:]
    if data:
        r['peak_temperature_C']=max(float(x[1]) for x in data)
        r['peak_device_mib']=max(int(x[3].split()[0]) for x in data)
    (dest/(name+'.json')).write_text(json.dumps(r,indent=2)+'\n')
    for old,ext in [('runtime.log','.txt'),('device.csv','.csv')]:
        source=folder/old
        if source.exists():shutil.copy(source,dest/(name+ext))
    if name!='verify':
        src=folder/('replay.json' if name=='replay' else 'timings.json')
        (dest/(name+'-frames.json.gz')).write_bytes(gzip.compress(src.read_bytes(),mtime=0))
    print(name,r['ready_ms'],r['checks'],r.get('overall',''),r['rss_kib'],r.get('peak_temperature_C'),r.get('peak_device_mib'))
shots=dest/'frames';shots.mkdir(exist_ok=True)
for f in (args.input/'verify').glob('*.jpg'):shutil.copy(f,shots/f.name)
# Contact sheet: no grading, mockups, composited gameplay or UI replacements.
views=[('title','The Vesper Cut'),('run_A','The approach to Split'),('clean','R1  /  open core'),('east','R2  /  overload panel'),('blast','Overload'),('survives','View from Veil'),('run_C','Approach to the radio'),('result','Mission result')]
w=760;h=427;gap=22;row=h+55
sheet=Image.new('RGB',(w*2+gap*3,row*4+110),'#0d1a20');draw=ImageDraw.Draw(sheet)
font=ImageFont.truetype(str(ROOT/'game/ui/Text.ttf'),21)
head=ImageFont.truetype(str(ROOT/'game/ui/Titling.ttf'),54)
draw.text((gap,13),'SALTWAKE    /    THE VESPER CUT',font=head,fill='#fff6df')
draw.text((sheet.width-gap,50),'GODOT 4.7.2    /    NATIVE LINUX    /    1920 × 1080',anchor='rm',font=font,fill='#ffbc62')
for n,(name,caption) in enumerate(views):
    with Image.open(shots/(name+'.jpg')) as im:
        assert im.size==(1920,1080)
        x=gap+(n%2)*(w+gap);y=92+(n//2)*row
        sheet.paste(im.resize((w,h),Image.Resampling.LANCZOS),(x,y))
        draw.text((x,y+h+8),f'{n+1:02d}    {caption}',font=font,fill='#fff6df')
sheet.save(dest/'contact.jpg',quality=94,subsampling=0)