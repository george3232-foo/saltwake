"""Deterministic ground cover, particle sprites, binary terrain strips and original Foley."""
import numpy as np, math, random, wave, struct, json
from pathlib import Path
from scipy.ndimage import gaussian_filter, zoom, map_coordinates
from scipy.signal import butter, sosfilt
from PIL import Image, ImageDraw
p=Path(__file__).resolve().parents[1]/'game'; w=p/'world'; a=p/'audio'
g=np.random.default_rng(705)

def bake_meshes():
    y=np.fromfile(p.parent/'art/source/basin.dat','<f4').reshape(1441,1921)[::2,::2]
    gy,gx=np.gradient(y)
    normals=np.stack((-gx,np.ones_like(y),-gy),axis=2);normals/=np.linalg.norm(normals,axis=2,keepdims=True)
    def tile(f,pts,ns,rev=False):
        z,x,_=pts.shape
        f.write(struct.pack('<III',x,z,int(rev))); f.write(pts.astype('<f4').tobytes());f.write(ns.astype('<f4').tobytes())
    # 60 m tiles, one metre samples in the basin. Edges are identical, including their normals.
    with open(w/'tiles.dat','wb') as f:
        for k in range(0,720,60):
            for j in range(0,960,60):
                sl=np.s_[k:k+61,j:j+61];z,x=np.mgrid[k:k+61,j:j+61];tile(f,np.stack((x-480,y[sl],z-360),axis=2),normals[sl])
        with open(p.parent/'art/source/rim.dat','rb') as source:
            for side in range(4):
                x,z=struct.unpack('<2I',source.read(8));pos=np.frombuffer(source.read(x*z*12),'<f4').reshape(z,x,3).copy()
                pos[0,:,1]-=1.5
                dy,dx=np.gradient(pos,axis=(0,1));ns=np.cross(dx,dy);ns/=np.maximum(np.linalg.norm(ns,axis=2,keepdims=True),.00001)
                tile(f,pos,ns,True)
    y.astype('<f4').tofile(w/'surface.dat')

def grass():
    # Draw dry twigs, fractured panicles and individual arched blades at 2x.
    # Keep clear borders so the tips never end on a vertical card edge.
    rng=random.Random(40485);rand=rng.uniform
    for i in range(3):
        im=Image.new('RGBA',(1024,1024));dr=ImageDraw.Draw(im)
        def colour(v):
            rgb=[(164,133,83),(195,159,99),(154,133,94)][i]
            return tuple(int(min(253,k*v)) for k in rgb)+(255,)
        def blade(x,y,lean,h,w,light,seed):
            x1=x+lean*.18;y1=y-h*rand(.85,1.2)
            x2=x+lean;y2=y-h*(1-abs(lean)*.00103)
            old=x,y
            for j in range(1,9):
                t=j/8;pt=((1-t)**2*x+2*(1-t)*t*x1+t*t*x2,(1-t)**2*y+2*(1-t)*t*y1+t*t*y2)
                dr.line([old,pt],colour(light*(.63+.56*t)),width=max(1,int(w*(1-t*.81))))
                old=pt
            if seed:
                for j in range(8):
                    d=rand(-10,11); yy=y2-j*5
                    dr.line([(x2,yy),(x2+d+lean*.022,yy-rand(10,24))],colour(light*1.18),width=3)
        def branch(x,y,angle,h,w,n,light):
            a=angle+rand(-.25,.22);bx=x+h*math.sin(a);by=y-h*math.cos(a)
            if bx<22 or bx>1002 or by<26:return
            dr.line([(x,y),(bx,by)],colour(light),width=max(1,int(w)))
            if n>0:
                branch(bx,by,a,h*rand(.60,.93),w*.73,n-1,light*1.08)
                t=rand(.41,.93)
                branch(x*(1-t)+bx*t,y*(1-t)+by*t,a+rng.choice([1,-1])*rand(.34,1.),h*rand(.52,.86),w*.63,n-1,light*1.12)
            else:
                for j in range(4):
                    xx=bx+rand(-11,11);yy=by+rand(-12,13)
                    dr.line([(xx,yy),(xx+rand(-10,12),yy-rand(5,23))],colour(light*rand(.84,1.3)),width=rng.randint(2,6))
        if i!=1:
            for j in range(27 if i==0 else 21):
                branch(rand(439,571),994,rand(-1.30,1.27),rand(101,204),rand(5,13),5 if i==0 else 4,rand(.41,.88))
        for j in range([64,234,32][i]):
            x=rand(447,578);y=rand(942,986);lean=rand(-410,399)
            length=rand(243,727) if i==1 else rand(87,265)
            blade(x,y,lean,length,rand(2.8,9.1),rand(.49,1.24),i==1 and rng.random()<.13)
        im=im.resize((512,512),Image.Resampling.LANCZOS);im.save(w/('brush%d.png'%i))
def effects():
    N=512;y,x=np.mgrid[-1:1:complex(N),-1:1:complex(N)];r=np.sqrt(y*y+x*x)
    def noise():
        t=np.zeros_like(x)
        for i in range(7):
            sz=5*2**i;t+=zoom(g.normal(size=(sz,sz)),N/sz,order=3)*.64**i
        return t
    def write(name,rgb,alpha): Image.fromarray(np.clip(255*np.dstack((rgb,alpha)),0,255).astype('uint8')).save(w/(name+'.png'))
    for i in range(3):
        f=noise();rad=r+.105*f;h=np.maximum(0,.79-rad);opacity=np.clip(h*5,0,1)*np.clip(5-5*r,0,1)**1.4
        ny,nx=np.gradient(gaussian_filter(h,2.6));light=np.clip(.49-ny*27-nx*20+.05*f-.29*y,.09,.96)
        write('soot%d'%i,np.stack([light*1.05,light,light*.94],axis=2),opacity)
        fire=np.clip(.92-r*.8+f*.28,0,1);write('flame%d'%i,np.stack((fire*1.9,fire**2,.45*fire**4),axis=2),opacity)
    write('dust',np.ones((N,N,3)),np.clip(1.-r*1.1+noise()*.145,0,1)**1.3*np.clip((1-r)*4,0,1))
    write('shadow',np.ones((N,N,3)),np.clip((1-r)*1.6,0,1)**1.4)

def noise_audio():
    sr=24000
    # Preserve these recorded synthesis parameters independently of the foliage seed.
    times=json.loads(Path(__file__).with_name('foley.json').read_text())
    def render(name,length,events,tail=.02,loop=False):
        t=np.arange(round(length*sr))/sr;out=np.zeros_like(t)
        for start,dur,low,hi,gain,decay in events:
            wave0=sosfilt(butter(3,[low,hi],btype='bandpass',fs=sr,output='sos'),g.normal(size=len(t)))
            X=np.maximum(0,(t-start)/dur);env=np.exp(-decay*X)*np.minimum(X*390,1)*np.clip((1-X)*25,0,1)
            out+=env*gain*wave0/max(.00001,np.std(wave0))
        if loop:
            out*=.63+.15*np.sin(t*math.tau/length*3)+.13*np.sin(t*math.tau/length*5)
            a0=1200;fade=np.linspace(0,1,a0);out[:a0]=out[:a0]*fade+out[-a0:]*(1-fade);out=out[:-a0]
        else:out*=np.clip((length-t)/tail,0,1)
        out=np.tanh(out*2/max(abs(out)))*.96
        with wave.open(str(a/(name+'.wav')),'wb') as file:
            file.setparams((1,2,sr,0,'NONE',''));file.writeframes((32760*out).astype('<i2').tobytes())
    render('wind',6.05,[(0,7,80,260,.72,.0),(0,7,260,1040,.45,.0),(0,7,1900,4500,.095,.0)],loop=True)
    render('step',.38,[(0,.23,70,194,.84,5),(.02,.14,320,2260,.7,5),(.042,.27,2100,8250,.41,4)]+[(t,.025,f,6700,.28,4) for t,f in times['steps']])
    render('cloth',.57,[(0,.53,620,2300,.41,2),(.11,.32,950,4990,.48,2)])
    render('action',.53,[(.02,.1,1700,7900,.76,6),(.09,.23,510,1900,.71,7),(.24,.12,940,3500,.79,6),(.256,.22,3600,7150,.57,5)])
    render('shot',2.0,[(0,.11,490,9190,1.7,6),(0,.41,47,373,1.65,7),(.03,.48,136,985,.8,4),(.156,1.76,70,260,.33,5)]+[(.20+i*.09,1.19,140,1610,.29*.72**i,5) for i in range(6)])
    render('blast',3.8,[(.001,1,35,110,2,3),(.01,.7,112,650,1,5),(.014,.6,1030,6100,.7,6),(.16,3,40,370,1.34,4),(.47,3.2,125,339,.55,5)])
    render('impact',.56,[(0,.16,600,4200,1,6),(.01,.48,133,1200,.45,4),(.048,.41,2300,7360,.39,3)])
    render('radio',.61,[(0,.16,550,3150,1.,3),(.026,.19,1410,1440,.84,4),(.17,.38,250,1250,.17,3)])
    render('motor',3.05,[(0,4,54,64,1,0),(0,4,93,114,.45,0),(0,4,50,570,.38,0)],loop=True)
    render('crackle',2.15,[(0,3,63,463,.28,0)]+[(t,.084,270,4020,.31,7) for t in times['crackle']],loop=True)
if __name__=='__main__':bake_meshes();grass();effects();noise_audio()
