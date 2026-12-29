#!/usr/bin/env python3
"""Audit the runtime data without importing Godot or changing project assets."""
import array
import csv
import hashlib
import json
import math
import struct
import sys
import wave
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
GAME = ROOT / 'game'
WORLD = GAME / 'world'


def require(valid, message):
    if not valid:
        raise SystemExit('FAIL: ' + message)


def floats(raw):
    samples = array.array('f', raw)
    if sys.byteorder == 'big':
        samples.byteswap()
    return samples


def terrain(spec):
    m = spec['map']
    w, h, step = m['widthM'], m['depthM'], m['tileM']
    heights = floats((WORLD / 'surface.dat').read_bytes())
    require(len(heights) == (w+1)*(h+1), 'height sample count')
    for k, (x, z, level) in m['posts'].items():
        require(abs(heights[z*(w+1)+x] - level) < .001, f'wrong elevation at {k}')
    borders = {}
    tiles = matched = 0
    with (WORLD / 'tiles.dat').open('rb') as data:
        for z in range(0, h, step):
            for x in range(0, w, step):
                a, b, flipped = struct.unpack('<III', data.read(12))
                require((a, b, flipped) == (step+1, step+1, 0), f'tile {tiles} layout')
                pos = data.read(12*a*b)
                normals = data.read(12*a*b)
                require(len(normals) == 12*a*b, 'truncated normals')
                for i, (px, py, pz) in enumerate(struct.iter_unpack('<fff', pos)):
                    u, v = i % a, i // a
                    idx = (z+v)*(w+1) + x+u
                    require((px,py,pz) == (x+u-w/2,heights[idx],z+v-h/2), 'mesh/collision mismatch')
                    if u in (0,step) or v in (0,step):
                        n = normals[i*12:i*12+12]
                        if idx in borders:
                            require(n == borders[idx], f'normal seam at ({x+u},{z+v})')
                            matched += 1
                        borders[idx] = n
                tiles += 1
        for _ in range(4):
            a,b,flipped = struct.unpack('<III', data.read(12))
            require(flipped and len(data.read(a*b*24)) == a*b*24, 'mountain strip')
        require(not data.read(1), 'unexpected trailing tile data')
    print(f'{tiles} tiles and 4 rim strips; {len(heights)} height samples; {matched} matching border normals.')


def meshes():
    report = json.loads((ROOT / 'qa/topology.json').read_text())
    for key in ('scout','convoy','stone0','stone1','stone2'):
        path = GAME / 'models' / (key + '.glb')
        with path.open('rb') as stream:
            magic,version,length,size,kind = struct.unpack('<4sIII4s',stream.read(20))
            require((magic,version,length,kind) == (b'glTF',2,path.stat().st_size,b'JSON'),key + ' GLB format')
            glb = json.loads(stream.read(size))
        nodes = {n['name'] for n in glb['nodes']}
        if key=='scout':
            require({'Jacket','Rifle','SleeveL','SleeveR','GloveL','GloveR','ForearmL','ForearmR','Hood','ThighL','ThighR','ShinL','ShinR','BootL','BootR'} <= nodes,'scout pivots')
        if key=='convoy':
            require({'DoorNear','DoorFar','Wheel','Pickup','Emitter','Housing'} <= nodes,'vehicle pivots')
        for mesh in glb['meshes']:
            for prim in mesh['primitives']:
                attr = prim['attributes']
                require({'POSITION','NORMAL'} <= attr.keys(),key + ' attributes')
                require(('TEXCOORD_0' if key.startswith('stone') else 'COLOR_0') in attr,key + ' surface data')
        require(report[key]['review']['pass'],key + ' Blender report')
    print('5 GLB containers, material attributes, animation pivots and recorded mesh QA passed.')


def field_kit():
    credits=(GAME/'credits.txt').read_text()
    directory=GAME/'models/kit'
    artists=json.loads((ROOT/'art/field_kit/sources.json').read_text())
    require(len(artists)==2,'artist register')
    for name,artist in zip(('Operator','Ballista'),artists):
        require(artist['uid'] in credits and artist['author'] in credits and artist['license_url'] in credits,'missing attribution')
        info=json.loads((ROOT/'qa/kit'/(name+'.json')).read_text())
        require(info['review']['pass'] and info.get('rig',{'pass':True})['pass'],name+' Blender QA')
        require((ROOT/'art/field_kit'/(name+'.blend')).stat().st_size>100000,name+' master')
        binary=(directory/(name+'.glb')).read_bytes()
        magic,version,length,size,kind=struct.unpack_from('<4sIII4s',binary)
        require((magic,version,length,kind)==(b'glTF',2,len(binary),b'JSON'),name+' file header')
        model=json.loads(binary[20:20+size]);buf=memoryview(binary)[28+size:]
        require(len(model['meshes'])==1 and len(model['meshes'][0]['primitives'])==1,name+' surface count')
        prim=model['meshes'][0]['primitives'][0];attr=prim['attributes']
        require({'POSITION','NORMAL','TEXCOORD_0','TANGENT'}<=attr.keys(),name+' vertex attributes')
        pos=model['accessors'][attr['POSITION']]
        require(model['accessors'][prim['indices']]['count']==3*info['stats']['total_tris'],name+' triangle count')
        if name=='Operator':
            require(1.82<pos['max'][1]<1.84 and abs(pos['min'][1])<.001,'character scale and sole')
            rig=model['skins'][0]['joints'];names=[model['nodes'][i]['name'] for i in rig]
            require(len(names)==48 and {'HandL','HandR','Chest','Head','Pelvis','BootL','BootR'}<=set(names),'skeleton joints')
            for key,dtype,ctype in [('JOINTS_0','4B',5121),('WEIGHTS_0','4f',5126)]:
                acc=model['accessors'][attr[key]];view=model['bufferViews'][acc['bufferView']]
                start=view.get('byteOffset',0)+acc.get('byteOffset',0)
                require(acc['count']==pos['count'] and acc['componentType']==ctype and acc['type']=='VEC4',key)
                step=struct.calcsize('<'+dtype);require(view.get('byteStride',step)==step,key+' stride')
                for row in struct.iter_unpack('<'+dtype,buf[start:start+step*pos['count']]):
                    if key=='JOINTS_0':require(max(row)<len(names),'joint index')
                    else:require(min(row)>=0 and abs(sum(row)-1)<1.e-5,'weight sum')
        else:
            require(1.37<pos['max'][0]-pos['min'][0]<1.40,'weapon scale')
        for suffix in ['_base.jpg','_orm.png','_normal.png']:
            require((directory/(artist['role']+suffix)).stat().st_size>100000,'map '+suffix)
    print('Sketchfab credits, 48-joint skin, weights, dimensions, surfaces and Blender QA verified.')

def daylight():
    folder=WORLD/'day'
    data=(folder/'plume.dat').read_bytes()
    require(struct.unpack_from('<4sII',data)==(b'SWV1',128,64),'3D smoke fields')
    require(len(data)==12+4*(128**3+64**3),'volume byte count')
    for j in range(4):
        channel=data[12+j:12+4*128**3:4]
        require(min(channel)==0 and max(channel)>236 and len(set(channel))>=225,'volume channel '+str(j))
    fields=(folder/'rolls.dat').read_bytes()
    require(struct.unpack_from('<4sIIII',fields)==(b'SWR1',160,96,96,7),'thermal atlas extents')
    require(len(fields)==48+4*160*96*96*7,'thermal atlas byte count')
    keys=struct.unpack_from('<7f',fields,20)
    require(all(b>a for a,b in zip(keys,keys[1:])) and keys[0]>0 and keys[-1]>2.5,'thermal stages')
    step=160*96*96*4
    for i in range(7):
        start=48+step*i
        require(max(fields[start:start+step:4])==255,'billow density '+str(i))
        require(max(fields[start+1:start+step:4])>130,'billow solar transmission '+str(i))
    require(max(fields[50:50+step:4])==255 and max(fields[50+step*6::4])<48,'blast cools')
    bounds=(folder/'rolls-bounds.dat').read_bytes()
    require(len(bounds)==160*96*12*2 and min(bounds)==0 and max(bounds)==96,'thermal depth bounds')
    geometry=(folder/'plants.dat').read_bytes()
    require(struct.unpack_from('<4sI',geometry)==(b'SWP1',5),'vegetation format')
    at=8
    for i,expected in enumerate([2684,1193,147,128,268]):
        group,count,indices=struct.unpack_from('<III',geometry,at);at+=12
        require(group==int(i>1) and count>100 and indices==expected*3,'plant type and faces')
        vectors=struct.iter_unpack('<9f',geometry[at:at+count*36]);at+=count*36
        for v in vectors:
            require(all(math.isfinite(x) for x in v) and .96<math.hypot(*v[3:6])<1.04,'plant normals')
        refs=struct.unpack_from('<'+str(indices)+'I',geometry,at);at+=indices*4
        require(max(refs)<count,'plant vertex index')
    require(at==len(geometry),'vegetation layout')
    for name,size in [('radiance',(4096,1024)),('drainage',(1921,1441)),('plates',(512,1024)),('grass',(1024,1024)),('bush',(1024,1024))]:
        with (folder/(name+'.png')).open('rb') as f:require(struct.unpack_from('>II',f.read(24),16)==size,name+' size')
    for path in [*folder.glob('*.jpg'),*folder.glob('*.png')]:
        require('mipmaps/generate=true' in Path(str(path)+'.import').read_text(),path.name+' mipmaps')
    print('Daylight, terrain, volumetric plume, markings, plant geometry, normals and texture mip settings verified.')

def exported_kit():
    """Check the resource names in the Godot 4.7 Linux PCK directory."""
    pack=ROOT/'dist/Saltwake.pck'
    with pack.open('rb') as f:
        header=f.read(40)
        require(header[:4]==b'GDPC' and struct.unpack_from('<I',header,4)[0]==4,'expected Godot 4.7 pack')
        offset=struct.unpack_from('<Q',header,32)[0]
        require(40<offset<pack.stat().st_size,'invalid pack directory offset')
        f.seek(offset)
        index=f.read()
    require(b'models/scout.glb' not in index,'prototype mesh leaked into the release')
    for path in (GAME/'models/kit').iterdir():
        if path.suffix in ('.glb','.jpg','.png'):
            require(('models/kit/'+path.name+'.import').encode() in index,'missing from export: '+path.name)
    for name in (b'models/kit/field_rig.gdc',b'models/kit/surface.gdshader',b'models/locomotion.dat',b'world/day/smoke.gdc',b'world/day/skirt.gdshader',b'world/day/rolls.dat',b'models/kit/scrim.gdc',b'models/kit/scrim.gdshader',b'tests/field_film.gdc'):
        require(name in index,'missing from export: '+name.decode())
    for path in (WORLD/'day').iterdir():
        if path.suffix in ('.jpg','.png','.dat','.gdshader'):
            key='world/day/'+path.name+('.import' if path.suffix in ('.png','.jpg') else '')
            require(key.encode() in index,'missing from release: '+key)
    print('Release includes the skinned operator, rifle, maps, shader, solver and movement data. Prototype excluded.')

def sounds():
    audio = list((GAME / 'audio').glob('*.wav'))
    require(len(audio)==10,'sound count')
    for wav in audio:
        with wave.open(str(wav),'rb') as src:
            require(src.getparams()[:3] == (1,2,24000),wav.name+' format')
            data = array.array('h',src.readframes(src.getnframes()))
            if sys.byteorder=='big':data.byteswap()
            peak = max(abs(min(data)),abs(max(data)))
            require(1000 < peak < 32767,wav.name+' peak')
        if wav.stem in ('wind','motor','crackle'):
            require('edit/loop_mode=2' in Path(str(wav)+'.import').read_text(),wav.name+' loop')
    print('10 mono sound sources at 24 kHz; all have signal and headroom. Three loop settings verified.')


def motion():
    import gzip
    data=floats((GAME/'models/locomotion.dat').read_bytes())
    require(list(data[:4])==[3,96,4,32] and len(data)==49156,'motion format')
    require(all(math.isfinite(v) and abs(v)<2.5 for v in data[4:]),'motion channel bounds')
    info=json.loads((ROOT/'art/mocap/sources.json').read_text())
    require(info['license']['name']=='CC0' and info['doi'] in (GAME/'credits.txt').read_text(),'motion licence and credit')
    require([item['clip'] for item in info['trials']]==['walk','brisk','jog','run'],'motion clip order')
    for idx,item in enumerate(info['trials']):
        excerpt=gzip.decompress((ROOT/'art/mocap'/(item['clip']+'.json.gz')).read_bytes())
        require(hashlib.sha256(excerpt).hexdigest()==item['excerpt_sha256'],item['clip']+' source excerpt')
        clip=data[4+idx*12288:4+(idx+1)*12288]
        require(len(set(clip[1::32]))>300 and min(clip[18::32])<-.25 and max(clip[26::32])>.25,'pelvis and two swing paths')
        jumps=[math.dist(clip[k:k+32],clip[k-32:k] if k else clip[-32:]) for k in range(0,len(clip),32)]
        require(jumps[0]<1.2*max(jumps[1:]),'motion loop discontinuity')
    print('Four optical trials, 16 strides and the licence record verified.')


def ledger():
    credits = (GAME/'credits.txt').read_text()
    with (ROOT/'art/sources.csv').open() as f:
        items = list(csv.DictReader(f))
    require(len(items)==13,'source register')
    for item in items:
        require(item['page'] in credits,'missing credit: '+item['id'])
        for file in item['files'].split(';'):
            require((GAME/file).is_file(),file)
    for line in (ROOT/'art/runtime.sha256').read_text().splitlines():
        digest,file=line.split('  ',1)
        with (GAME/file).open('rb') as f:
            require(hashlib.file_digest(f,'sha256').hexdigest()==digest,file+' changed since asset review')
    print('All thirteen Poly Haven credits, generated asset paths and release asset checksums verified.')


if __name__=='__main__':
    master=(ROOT/'mission.json').read_bytes()
    require(master==(GAME/'sim/mission.json').read_bytes(),'mission settings differ; sync before export')
    terrain(json.loads(master))
    meshes()
    field_kit()
    daylight()
    sounds()
    motion()
    ledger()
    if '--export' in sys.argv:exported_kit()
