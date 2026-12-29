"""Bake two 128³ density and sunlight fields with a shared periodic curl texture.

Axes in the file are z,y,x; x increases east and y points up. The second
field tiles vertically to feed a steady plume after the first thermal rises.
No image from the reference is used. Run from the repository with Python 3.
"""
from pathlib import Path
import numpy as np
from scipy.ndimage import gaussian_filter, shift, map_coordinates
import struct

DEST=Path(__file__).resolve().parents[1]/'game/world/day/plume.dat'
N=128
rng=np.random.default_rng(313353)

def noise(n,size=N):
    coords=np.indices((size,)*3,dtype='f')*(n/size)
    a=map_coordinates(rng.standard_normal((n,n,n),dtype='f'),coords,mode='grid-wrap',order=3)
    return a/a.std()

def shape(column):
    z,y,x=np.indices((N,)*3,dtype='f')*(2./N)-1.
    def warp():return .077*noise(5)+.033*noise(12)+.016*noise(25)+.006*noise(57)
    X=x+warp();Y=y+warp();Z=z+warp()
    d=np.full_like(x,-2.)
    if column:
        spheres=[]
        for i in range(32):
            a=i*2.399963;b=i/16.-1;w=rng.uniform(.21,.438)
            spheres.append((np.cos(a)*w,b,np.sin(a)*w,rng.uniform(.216,.411)))
        d=.382-np.sqrt(X**2+Z**2)
    else:
        spheres=[(0.,.032,-.03,.565),(.21,.245,.09,.43),(-.38,.167,-.02,.415)]
        # Three irregular rings of lobes, and small rising rolls near the cap.
        for count,y0,rad,small,big in [(13,-.292,.494,.223,.355),(11,.032,.49,.274,.395),(7,.356,.331,.262,.41),(4,.507,.159,.2,.305)]:
            for j in range(count):
                a=(j+rng.random()*.57)*2*np.pi/count;w=rad*rng.uniform(.77,1.16)
                spheres.append((np.cos(a)*w,y0+rng.uniform(-.092,.097),np.sin(a)*w,rng.uniform(small,big)))
    for a,b,c,r in spheres:
        dy=Y-b
        if column:dy-=2*np.rint(dy*.5)
        dist=r-np.sqrt((X-a)**2+dy**2+(Z-c)**2)
        np.maximum(d,dist,out=d)
    del X,Y,Z
    fade=np.clip((.996-np.maximum(abs(x),abs(z)))*10.,0.,1.)
    if not column:fade*=np.clip((.994-abs(y))*10.,0.,1.)
    d+=.029*noise(17)+.013*noise(44)+.008*noise(87)
    smoke=np.clip((d+.049)*5.84,0.,1.)*fade*fade
    # Direct transmittance along the key direction, then broader sky fill.
    # Sweep from -x to +x. Distant smoke is shadowed by earlier slices.
    optical=np.zeros_like(d)
    for i in range(1,N):
        upstream=optical[:,:,i-1]+.325*smoke[:,:,i-1]
        ext=shift(upstream,(-.40,-.56),mode='grid-wrap',order=1)
        ext[-1,:]=0
        if not column:ext[:,-1]=0
        optical[:,:,i]=ext
    direct=np.exp(-optical)
    soft=gaussian_filter(direct,3.05,mode='wrap')
    sky=1.-gaussian_filter(smoke,6.1,mode='wrap')
    scattering=np.clip(.604*direct+.32*soft+.269*sky-.093,0,1)
    return smoke,scattering

def pack(*fields):
    return np.rint(np.clip(np.stack(fields,axis=-1),0.,1.)*255).astype('uint8').tobytes()

if __name__=='__main__':
    clouds=pack(*shape(False),*shape(True))
    def mix():return .50+.141*noise(5,64)+.076*noise(11,64)+.041*noise(23,64)+.022*noise(38,64)
    flow=pack(mix(),mix(),mix(),mix())
    DEST.write_bytes(struct.pack('<4sII',b'SWV1',N,64)+clouds+flow)
    print(DEST.name,DEST.stat().st_size,'bytes')
