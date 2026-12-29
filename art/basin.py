"""Generate Vesper Basin's shared heightfield, splat map and geometry. Coordinates in metres."""
import numpy as np, struct, math, json
from scipy.ndimage import map_coordinates,gaussian_filter,zoom
from PIL import Image
from pathlib import Path
base=Path(__file__).resolve().parent.parent
out=base/'game/world'
(base/'art/source').mkdir(exist_ok=True)
mission=json.loads((base/'mission.json').read_text()); posts=mission['map']['posts']; road=np.array(mission['map']['roadES'])
rng=np.random.default_rng(3197)
field=rng.standard_normal((512,512),dtype='f')
def noise(x,z,f,offset=0):
    x,z=np.broadcast_arrays(x,z)
    return map_coordinates(field,[x/f+offset*17,z/f+offset*7],order=1,mode='grid-wrap')
def sat(t):return np.clip(t,0,1)
def smooth(t):
    q=sat(t);return q*q*(3-2*q)
def linedist(x,z,pts):
    d=1e8
    for (a,b),(c,r) in zip(pts,pts[1:]):
        t=sat(((x-a)*(c-a)+(z-b)*(r-b))/((c-a)**2+(r-b)**2))
        d=np.minimum(d,np.hypot(x-(a+t*(c-a)),z-(b+t*(r-b))))
    return d
def shape(x,z,extra=False):
    rd=linedist(x,z,road)
    sw=linedist(x,z,[posts[k][:2] for k in 'SABC'])
    b=noise(x,z,68,1); d=noise(x,z,23,2); e=noise(x,z,6,3);f=noise(x,z,1.85,7);q=noise(x,z,.6,5)
    micro=.065*f+.018*q
    und=3.6*b+1.25*d+.30*e+micro
    pan=np.hypot((x-561)/235,(z-400)/52)+d*.12
    ground=und*(.18+.82*smooth((pan-.75)*2.5))+.4
    # Keep a clear, shallow road cut and graded shoulders.
    ground=ground*smooth((rd-5)/45)+.13*np.exp(-((rd-5.5)/1.2)**2)
    lip=570+np.sin(x*.034)*5+1.4*d
    rim=smooth((z-lip+109)/109)*smooth((x-30)/121)*smooth((557-x)/135)
    local=44-.02273*(x-230)-.103*np.maximum(z-580,0)
    local+=.16*np.sin((x-230)*.11)+.10*e+micro*.52
    natural=42+und*1.24+np.maximum(z-620,0)*.11
    ridge=local+(natural-local)*smooth((sw-4)/35)
    ground=ground*(1-rim)+ridge*rim
    ground+=smooth((110-z)/132)*(27+und*2.2)+smooth((x-865)/140)*(28+und*2.5)
    # A and B need a falling foreground. Limit spurious bumps only inside the two view corridors.
    apron=smooth((z-498)/22)*smooth((603-z)/17)*smooth((x-138)/47)*smooth((487-x)/51)
    ceiling=44-.02273*(x-230)+.12-.23*np.maximum(0,578-z)+.12*e
    ground-=apron*np.maximum(ground-ceiling,0.)
    # Stepped, faulted sandstone. Keep a clear diagonal across the eastern end.
    edge=np.hypot(np.maximum(np.abs(x-363.5)-29.,0),np.maximum(np.abs(z-468)-4.,0))
    rag=1.1*noise(x,z,3.85,8)+.35*f+.06*q
    jagged=np.abs(noise(x,z,8.4,4))*2.7+.80*rag
    cap=36.+np.minimum(2.6,jagged)-smooth((x-383.)/10)*9.-smooth((347.-x)/21)*3.
    edge+=rag*1.18
    # Erosion deposits on the blind side stay behind the eastern sightline.
    A=sat((x-375)/21.)
    talus=smooth(1.-np.maximum(edge,0.)/(26.-21.*A))
    shelf=smooth(1.-np.maximum(edge-.4,0.)/(7.75-4.*A))
    ground+=(cap-ground)*(.47*talus+.53*shelf)
    for xx,zz,yy in posts.values():ground+= (yy-ground)*smooth(1-np.hypot(x-xx,z-zz)/4.5)
    if extra:return ground,rd,sw,pan
    return ground
# 0.5 m canonical source. Game bilinear queries and tile geometry share the samples.
z,x=np.ogrid[0:720.1:.5,0:960.1:.5];x=x.astype('f');z=z.astype('f')
y,rd,trail,pan=shape(x,z,True);y=y.astype('<f4');y.tofile(base/'art/source/basin.dat')
# Macro/track mask in linear data. Some fine detail continues in shader.
mt=noise(x,z,15,6);small=noise(x,z,2.4,8);ambient=noise(x,z,55,13)
track=smooth((4.1+small*.20-rd)/1.0)
t=smooth((2.8+small*.36-trail)/2.45)
exported=np.stack((track, sat(.49+.19*mt+.09*small+.19*ambient +.30*t),sat((1.2-pan)*3),.5+sat((2.-trail)/2)*.5),axis=-1)
Image.fromarray((255*exported[:,:,:3]).astype('uint8')).save(out/'basin.png')
# Low-frequency ripples and tiling atmospheric noise.
def tile(n=1024,scale=1):
    y,x=np.ogrid[:n,:n];r=0.
    for j in range(8):
        div=scale*(4<<j);d=rng.standard_normal((div,div)).astype('f');r+=map_coordinates(d,np.broadcast_arrays(x*div/n,y*div/n),order=3,mode='grid-wrap')*(.65**j)
    return sat(.5+r*.153)
Image.fromarray(np.uint8(np.stack((tile(),tile(scale=2),tile()),axis=-1)*255)).save(out/'noise.png')
# Distant mountain belt on four receding sides. Continuous at the rectangular inner boundary.
fd=open(base/'art/source/rim.dat','wb')
for side in range(4):
    samples=[480,360,480,360][side];h=np.linspace(0,1,samples+1,dtype='f')[None,:];depth=np.linspace(0,1,113,dtype='f')[:,None]**1.3
    x0,z0=[(960*h,h*0),(960+0*h,720*h),(960*(1-h),720+0*h),(0*h,720*(1-h))][side]
    X=(x0-480)*(1+depth*4.6)+480;Z=(z0-360)*(1+depth*5.95)+360
    p=noise(X,Z,212,14);a=noise(X,Z,62,5);g=noise(X,Z,23,8);ss=noise(X,Z,9,9)
    k=np.hypot((X-480)/1.3,Z-360)
    h1=50+18*np.sin(.014*k)+23*p+9*a+3*g+1.7*ss
    factor=smooth((depth-.15)*4)
    ridges=1.2-np.abs(noise(X+15*a,Z+12*g,138,15))*.52-np.abs(.26*a)-np.abs(g*.15)-np.abs(ss*.076)
    h2=65+np.maximum(0,2.05+p+1.35*ridges)*40+51*ridges+11*g+21*np.sin(.012*Z+.024*X)
    hill=h1*(1-factor)*.68+h2*factor*.48+depth*25
    heights=shape(x0,z0)*(1-smooth(depth*9))+hill*smooth(depth*9)
    pos=np.stack([X-480,heights,Z-360],axis=-1).astype('<f4');fd.write(struct.pack('<2I',pos.shape[1],pos.shape[0]));fd.write(pos.tobytes())
fd.close()
print('heights',y.min(),y.max(),[y[v[1]*2,v[0]*2] for v in posts.values()])
