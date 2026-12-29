"""Offline daylight, drainage and vegetation bakes. No service is used in game."""
import json,struct,hashlib,subprocess,sys
from pathlib import Path
import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter, distance_transform_edt, map_coordinates
ROOT=Path(__file__).resolve().parents[1]
SRC=ROOT/'art/source';WORLD=ROOT/'game/world';DEST=WORLD/'day'
DEST.mkdir(exist_ok=True)

def save(name,a):
    im=Image.fromarray((np.clip(a,0,1)*255+.5).astype('uint8'))
    im.save(DEST/name,compress_level=6)
    print(name,im.size,flush=True)

def sky():
    # Scale only after decoding float pixels, or the bright scatter clips to white.
    raw=subprocess.check_output(['ffmpeg','-v','error','-threads','2','-i',str(SRC/'citrus_orchard_puresky.hdr'),'-vf','format=gbrpf32le','-frames:v','1','-f','rawvideo','-'])
    im=np.frombuffer(raw,dtype='<f4').reshape(3,2048,4096)[:,0:1024].transpose(1,2,0)[:,:,[2,0,1]].copy();del raw
    assert np.isfinite(im).all() and im.max()>8.
    # Small, well-separated highlights use the shoulder of the encoding curve.
    # The Godot sampler is data-linear; sqrt encoding preserves the dark blues.
    lum=im[:,:,1:2]
    tint=np.clip((im[:,:,2:3]-im[:,:,0:1])/(lum+.01),-.35,.82)
    neutral=np.clip((im-lum)*1.37+lum,.001,None)
    light=.48*np.power(lum,1.38)*np.exp(-.76*tint)
    sky=neutral/(lum+.005)*light
    sky*=np.array([.90,1.,1.07],'f')
    sky=sky/(1+light*.13)
    save('radiance.png',np.sqrt(sky*.20))

def earth():
    elev=np.fromfile(WORLD/'surface.dat','<f4').reshape(721,961)
    z,x=np.mgrid[:721,:961].astype('f');dy,dx=np.gradient(elev)
    concavity=np.zeros_like(elev);shade=np.zeros_like(elev)
    for d,w in ((1,.40),(4,.24),(16,.21),(42,.15)):
        concavity+=w*(gaussian_filter(elev,d)-elev)/d
    # Visibility towards the sun. This keeps eroded gullies shaded beyond
    # the active directional shadow cascades. The world has one time of day.
    for dist in (2.,4.,7.,10.,14.,19.,25.,32.,41.,54.,70.,92.,120.):
        up=map_coordinates(elev,[z+.374*dist,x-.927*dist],order=1,mode='nearest')
        shade=np.maximum(shade,np.clip((up-elev-.300*dist)/(dist*.045+.16),0,1))
    # Accumulate drainage from the high ground to the steepest lower sample.
    best=elev.copy();receiver=np.arange(elev.size).reshape(elev.shape)
    for a in [-1,0,1]:
        for b in [-1,0,1]:
            if a==b==0:continue
            u=np.clip(z.astype(int)+a,0,720);v=np.clip(x.astype(int)+b,0,960)
            low=elev+(elev[u,v]-elev)/np.hypot(a,b); take=low<best
            best[take]=low[take];receiver[take]=(u*961+v)[take]
    reach=receiver.ravel();flow=np.ones(elev.size,dtype='f')
    for k in np.argsort(elev.ravel())[::-1]:
        if k!=reach[k]:flow[reach[k]]+=flow[k]
    wash=gaussian_filter(np.log1p(flow.reshape(elev.shape)),.94)
    relief=.88-.29*shade-.93*np.maximum(concavity,0)-.06*np.maximum(0,wash-1.4)
    scour=.12+wash*.123+concavity*.76
    z,x=np.ogrid[:720.01:.5,:960.01:.5];z=z.astype('f');x=x.astype('f')
    def lane(pts):
        d=999.
        for (a,b),(c,e) in zip(pts,pts[1:]):
            t=np.clip(((x-a)*(c-a)+(z-b)*(e-b))/((c-a)**2+(e-b)**2),0,1)
            d=np.minimum(d,np.hypot(x-a-t*(c-a),z-b-t*(e-b)))
        return d
    m=json.loads((ROOT/'mission.json').read_text())['map']; trail=lane([m['posts'][s][:2] for s in 'SABC'])
    road=lane(m['roadES'])
    result=np.empty(road.shape+(4,),'f')
    for j,f in enumerate((relief,scour)):result[:,:,j]=map_coordinates(f,np.broadcast_arrays(z,x),order=1)
    result[:,:,2]=road/6.;result[:,:,3]=trail/6.
    save('drainage.png',result)

def foliage():
    with (DEST/'plants.dat').open('wb') as out:
        out.write(struct.pack('<4sI',b'SWP1',5))
        for kind,name,choices in [('bush','wild_rooibos_bush',[3,4]),('grass','grass_bermuda_01',[9,11,12])]:
            folder=SRC/name; model=json.loads((folder/(name+'.gltf')).read_text());data=(folder/(name+'.bin')).read_bytes()
            diffuse=np.array(Image.open(folder/'textures'/(name+'_diff_1k.jpg')).convert('RGB'),dtype='f')/255
            alpha=np.array(Image.open(folder/'alpha.png').convert('L'),dtype='f')/255
            # Fill transparent gutters so alpha test edges have leaf-coloured mipmaps.
            inside=alpha>.48
            if kind=='bush':inside[:,670:]=True
            nearest=distance_transform_edt(~inside,return_distances=False,return_indices=True)
            diffuse[~inside]=diffuse[tuple(nearest[:,~inside])]
            save(kind+'.png',np.dstack([diffuse,alpha]))
            def attr(k):
                a=model['accessors'][k];v=model['bufferViews'][a['bufferView']];dtype={5126:'<f4',5125:'<u4',5123:'<u2',5121:'u1'}[a['componentType']]
                width={'VEC3':3,'VEC2':2,'SCALAR':1}[a['type']];assert not v.get('byteStride')
                return np.frombuffer(data,dtype,count=a['count']*width,offset=v.get('byteOffset',0)+a.get('byteOffset',0)).reshape(-1,width)
            for choice in choices:
                pts=[];idx=[];count=0
                for sub in model['meshes'][choice]['primitives']:
                    at=sub['attributes'];p=attr(at['POSITION']);uv=attr(at['TEXCOORD_0']);norm=attr(at['NORMAL'])
                    tags=np.full((len(p),1),1. if sub['material']==2 else 0.,'f')
                    pts.append(np.hstack([p,norm,uv,tags]))
                    idx.append(attr(sub['indices']).reshape(-1,3)[:,[0,2,1]].astype('<u4')+count);count+=len(p)
                mesh=np.vstack(pts).astype('<f4');indices=np.vstack(idx).astype('<u4')
                assert indices.max()<len(mesh) and np.isfinite(mesh).all()
                print(kind,choice,len(mesh),len(indices),mesh[:,:3].min(0),mesh[:,:3].max(0))
                out.write(struct.pack('<III',int(kind=='grass'),len(mesh),indices.size));out.write(mesh.tobytes());out.write(indices.tobytes())

def markings():
    from PIL import ImageDraw,ImageFont
    atlas=Image.new('RGBA',(512,1024),(28,34,34,0));d=ImageDraw.Draw(atlas)
    f=ImageFont.truetype(str(ROOT/'game/ui/Titling.ttf'),193)
    small=ImageFont.truetype(str(ROOT/'game/ui/Text.ttf'),32)
    for i in range(4):
        top=i*256;d.rounded_rectangle((9,top+9,502,top+246),radius=16,fill=(38,44,42,238),outline=(198,190,157,220),width=8)
        d.text((256,top+106),'V  '+['17','42','28','35'][i],font=f,fill=(230,222,195,242),anchor='mm')
        d.line((46,top+181,466,top+181),fill=(201,170,122,244),width=6)
        d.text((256,top+211),'B A S I N    /    F L E E T',font=small,fill=(220,213,175,236),anchor='mm')
        for x in (42,470):d.ellipse((x-5,top+113,x+5,top+123),fill=(157,149,140,255))
    atlas.save(DEST/'plates.png')
if __name__=='__main__':
    for fn in (sky,earth,foliage,markings):
        if len(sys.argv)==1 or fn.__name__ in sys.argv[1:]:fn()
