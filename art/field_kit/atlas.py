"""Prepare colour, normal and metallic-roughness maps from the original packed images."""
from pathlib import Path
import json,sys
from PIL import Image, ImageOps
import numpy as np
ROOT=Path(__file__).resolve().parents[2]
KIT=ROOT/'game/models/kit'
SIZE=4096
# Grid x,y from top left, square size. 1 = 1024 pixels.
BODY={'Mark_Helmet1':(0,0,2),'Mark_Kitel_1':(2,0,2),'Mark_Pouches_1':(0,2,1),
      'Mark_Plate_1':(1,2,1),'Mark_HeadMasked':(2,2,1),'Mark_Gloves_1':(3,2,1),
      'Mark_Pants_1':(0,3,1),'Mark_Boots_2':(1,3,1),'Mark_Eye':(2,3,1),'Mark_SunGlusses_Glus':(3,3,1)}
RIFLE={'scope':(0,0,2),'lens_low2':(2,0,1),'pikatini_trigger_grip1':(3,0,1),'frame_pt1':(2,1,1),'frame_pt2':(3,1,1),
       'frame_pt3':(0,2,1),'frame_pt4':(1,2,1),'frame_pt5':(2,2,1),'supressor':(3,2,1),'bipod_bolts1':(0,3,1),
       'barrel1':(1,3,1),'magazine1':(2,3,1),'mount_lp':(3,3,.5),'glass':(3.5,3,.5)}

# Saltwake's fictional ridge unit. Paint inside the two existing patch islands
# in the helmet atlas (one rotated) so the detail stays fixed during skinning.
def badge(patch,role):
    from PIL import ImageDraw
    canvas=Image.new('RGB',(310,192),{'base':(34,33,28),'normal':(128,128,255),'orm':(255,195,0)}[role]);d=ImageDraw.Draw(canvas)
    if role=='base':
        d.rounded_rectangle((5,5,304,186),radius=7,outline=(140,124,90),width=6)
        for x in [20,242]:
            for y in [74,102]:d.rectangle((x,y,x+48,y+11),fill=(155,136,98))
        d.polygon([(73,43),(108,43),(155,118),(202,43),(237,43),(169,150),(141,150)],fill=(182,156,105))
        d.polygon([(128,43),(182,43),(155,87)],fill=(216,107,37))
        for y in range(10,183,5):d.line((13,y,296,y),(51,45,32),width=1)
    for x,y,w,h in [(610,426,69,46),(47,577,46,75)]:
        tile=canvas if w>h else canvas.transpose(Image.Transpose.ROTATE_90)
        scale=patch.width/680.
        patch.paste(tile.resize((round(w*scale),round(h*scale)),Image.Resampling.LANCZOS),(round(x*scale),round(y*scale)))
    return patch

def field_dye(patch,slot,role):
    if role=='orm':
        if slot=='Mark_SunGlusses_Glus':return patch
        # The source glTF multiplies the packed channels by material factors.
        # No metal response for textile/leather, including white placeholder B.
        r,g,b=patch.split()
        if slot.startswith('Mark_'):
            b=b.point(lambda v:0)
            if slot=='Mark_Helmet1':b=g.point(lambda v:160 if v<100 else 0)
            g=g.point(lambda v:max(50,min(236,v)))
        return Image.merge('RGB',(r,g,b))
    if role!='base':return patch
    a=np.array(patch,dtype=np.float32)
    if slot in ['Mark_Pants_1','Mark_Kitel_1','Mark_HeadMasked']:
        rng=np.random.default_rng(27+len(slot));size=a.shape[0]
        field=np.zeros((size,size),np.float32)
        for n,w in [(19,.75),(41,.49),(89,.29),(202,.16),(450,.10)]:
            tile=Image.fromarray(rng.standard_normal((n,round(n*.81))).astype('f'))
            field+=np.asarray(tile.resize((size,size),Image.Resampling.BICUBIC))*w
        if slot=='Mark_HeadMasked':
            # Keep a strip of skin around the eyes. Darken the mask and neck
            # fabric, preserve the seam highlight and the fabric weave.
            mask=(a[:,:,0]>a[:,:,1]*1.21)&(a[:,:,0]>70)
            grey=a.mean(2,keepdims=True)
            a=grey*np.array([.59,.594,.545],np.float32)*(1+.068*field[...,None])
            # The tight balaclava has a stitched opening and a darker, finely
            # perforated knit panel across the lower face, following its UVs.
            py,px=np.mgrid[:size,:size]/float(size)
            panel=((px-.683)/.157)**2+((py-.717)/.079)**2
            seam=np.exp(-np.square((panel-1.)*25))
            cells=np.cos((px+py)*2*np.pi*102.)*np.cos((py-px)*2*np.pi*102.)
            weave=1+.046*np.cos(2*np.pi*py*296.)+.052*np.cos(2*np.pi*px*312.)
            a*=(weave*(1.+.48*seam-(panel<1.)*(.12+.36*np.clip(2.75*(cells-.24),0.,1.))))[:,:,None]
            a[mask]=np.asarray(patch)[mask]*[.61,.55,.50]
        else:
            # Four irregular dye values under the original textile detail.
            tone=np.array([[.84,.83,.78],[1.10,1.05,.96],[1.41,1.305,1.13],[1.73,1.556,1.36]],'f')
            bands=np.digitize(field,[-.76,.32,1.17]);a*=tone[bands]
    elif slot.startswith('Mark_') and slot!='Mark_Eye':
        a*=np.array([1.03,1.01,.96],np.float32)
    elif slot=='glass':a*=np.array([.30,.43,.51],np.float32)
    elif not slot.startswith('Mark_'):
        a*=np.array([.828,.836,.866],np.float32)
    return Image.fromarray(np.rint(a.clip(0,255)).astype('uint8'))
def prepare(src):
    KIT.mkdir(parents=True,exist_ok=True)
    positions={}
    for kind,layout in [('soldier',BODY),('rifle',RIFLE)]:
        for postfix,role,bg in [('baseColor','base',(75,72,65)),('normal','normal',(128,128,255)),('metallicRoughness','orm',(255,165,0))]:
            out=Image.new('RGB',(SIZE,SIZE),bg)
            for slot,(col,row,step) in layout.items():
                x,y,w=[int(i*1024) for i in (col,row,step)]
                pad=216 if slot=='Mark_Eye' else (28 if slot in ['Mark_Plate_1','Mark_Helmet1'] else 10)
                sz=w-2*pad; positions[slot]=[(x+pad)/SIZE,1-(y+w-pad)/SIZE,sz/SIZE]
                source=next((src/'maps').glob(slot+'_'+postfix+'.*'),None)
                if slot=='Mark_SunGlusses_Glus':
                    fill={'base':(31,41,45),'normal':(128,128,255),'orm':(255,52,158)}[role]
                    patch=Image.new('RGB',(sz,sz),fill)
                elif source:
                    with Image.open(source) as im:
                        patch=im.convert('RGB').resize((sz,sz),Image.Resampling.LANCZOS)
                    if role=='orm':
                        # The GLTF metallicRoughness red channel is unused.
                        patch=Image.merge('RGB',(Image.new('L',patch.size,255),patch.getchannel(1),patch.getchannel(2)))
                    if role=='normal':
                        a=np.asarray(patch,dtype=np.float32)/127.5-1
                        a/=np.maximum(np.linalg.norm(a,axis=2,keepdims=True),.001)
                        patch=Image.fromarray(np.rint((a+1)*127.5).clip(0,255).astype(np.uint8))
                else:
                    assert slot in ['Mark_HeadMasked','Mark_Eye'] and role!='base',slot
                    patch=Image.new('RGB',(sz,sz),bg)
                patch=field_dye(patch,slot,role)
                if slot=='Mark_Helmet1':patch=badge(patch,role)
                out.paste(Image.fromarray(np.pad(np.asarray(patch),((pad,pad),(pad,pad),(0,0)),mode='wrap')),(x,y))
            fn=KIT/(kind+'_'+role+('.jpg' if role=='base' else '.png'))
            out.save(fn,quality=96,subsampling=0,compress_level=4); print(fn.name,fn.stat().st_size,flush=True)
    (src/'layout.json').write_text(json.dumps(positions,indent=1))
if __name__=='__main__':prepare(Path(sys.argv[1]))
