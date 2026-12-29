"""Crosswind: world-space key volumes for the first seconds of the thermal.

Usage: python3 art/crosswind.py [output.dat]. CPU only, no source imagery.
Axes on disk: key, depth (south), height, width (east), RGBA bytes.
R encodes signed distance across a narrow band around the turbulent surface;
G holds skylight plus key transmittance, B heat and A diffuse interior spill.
"""
from pathlib import Path
import struct
import sys
import numpy as np
from scipy.ndimage import gaussian_filter, shift, map_coordinates

TARGET = Path(__file__).resolve().parents[1]/'game/world/day/rolls.dat'
KEYS = (.06, .26, .50, .83, 1.21, 1.79, 2.64)
W, H, D = 160, 96, 96
# centre at maximum spread, radius, lift rate, lateral drift, time of emergence,
# and fuel reserve. The front line stays low while the leeward curls turn over.
ROLLS = [
    (-6.7, 6.4, -.3, 4.02, 2.18, -1.10, .06, .97),
    (-1.8, 5.7, -2.4, 3.51, 1.49, -.32, .01, .75),
    ( 4.8, 4.6, -1.7, 3.62, 1.93,  .87, .15, .84),
    ( 8.1, 2.4,  1.0, 2.59,  .74, 1.46, .18, .97),
    (-7.8, 2.1,  1.5, 3.28,  .24,-1.29, .00, .86),
    (-2.9, 2.5,  2.9, 3.32,  .46, -.50, .05, .95),
    ( 1.4, 2.7,  1.3, 3.20, 1.33,  .36, .03, .76),
    ( 4.4, 1.0,  3.4, 2.18,  .31,  .83, .23,1.19),
    (-.75,  .9, -4.6, 2.67,  .64,  .41, .04,1.11),
    (-10.6,1.0, -1.8, 1.99,  .37,-1.43, .26,1.08),
    ( -.5, 1.6,  4.9, 1.76,  .43,  .66, .21,1.13),
    ( 2.3, 5.8,  2.1, 2.02, 1.06,  .49, .22, .69),
    (-4.8, 7.8,  1.7, 1.86, 2.28, -.69, .35, .80),
]

def noise(seed, scale, coords):
    rng = np.random.default_rng(seed)
    a = rng.standard_normal((32, 32, 40), dtype='f')
    result = map_coordinates(a, coords*scale, order=1, mode='grid-wrap')
    return result/result.std()

def sat(a): return np.clip(a, 0., 1.)

def envelope(t):
    rng = np.random.default_rng(601)
    z, y, x = grid = (np.indices((D,H,W), dtype='f')+.5)*(.1875)
    z -= 9; y -= 2; x -= 15
    # Warp in material space. The larger wrinkles move continuously between
    # frames; shorter wavelengths are transported independently at run time.
    coords=grid.copy(); coords[0]+=.34*t; coords[1]-=1.62*t; coords[2]-=.51*t
    def warp(seed):
        return .339*noise(seed, .62, coords)+.181*noise(seed+1, 1.51, coords)+.076*noise(seed+2, 3.3, coords)
    X=x+warp(20); Y=y+warp(23); Z=z+warp(26)
    d=np.full_like(X, -10.); fuel=np.zeros_like(X)
    # Work in small tiles around each core. Outside the tile the truncated
    # signed-distance field is already saturated.
    def sphere(a,b,c,r,heat):
        if r<.036: return
        reach=r+2.6
        box=tuple(slice(max(0,int((p-reach)/.1875)),max(0,int((p+reach)/.1875)+2)) for p in (c+9,b+2,a+15))
        dist=r-np.sqrt((X[box]-float(a))**2+(Y[box]-float(b))**2+(Z[box]-float(c))**2)
        close=dist>d[box]
        fuel[box][close]=heat
        np.maximum(d[box],dist,out=d[box])
    for j,(a,b,c,r,lift,drift,delay,heat) in enumerate(ROLLS):
        age=max(0., t-delay)
        grow=1.-np.exp(-age*8.1)
        centre_x=a+drift*(t-.49)*.92
        centre_y=b+lift*(t-.49)+.3*np.sin(age*2.1+j)
        centre_z=c+.63*np.sin(j*1.7+.94*t)
        radius=r*(.43+.56*grow+.037*t)
        if delay>0.: radius*=sat(age*9.7)
        sphere(centre_x,centre_y,centre_z,radius*.94,heat)
        for k in range(26):
            angle=k*2.39996+j*3.1
            roll=np.arccos(1.-(k+.5)/13.)-age*(.43+.18*np.cos(j))
            radial=radius*rng.uniform(.63,.95); small=radius*rng.uniform(.227,.476)
            lobule=heat*rng.uniform(.76,1.2)
            v=radial*np.sin(roll)
            ax=centre_x+v*np.cos(angle);by=centre_y+radial*np.cos(roll);cz=centre_z+v*np.sin(angle)
            sphere(ax, by, cz, small, lobule)
            for _ in range(3):
                dx,dy,dz=rng.uniform(-.83,.83,3)*small
                sphere(ax+dx,by+dy,cz+dz,small*rng.uniform(.31,.57),lobule*rng.uniform(.85,1.15))
    d+=.108*noise(36,2.6,coords)+.066*noise(37,4.8,coords)
    edge=np.minimum(np.minimum(14.85-abs(x),8.85-abs(z)),np.minimum(15.73-y,y+1.86))
    d=np.minimum(d,edge-.87)
    smoke=sat((d+.13)*1.6)
    optical=np.zeros_like(d)
    for i in range(1,W):
        optical[:,:,i]=shift(optical[:,:,i-1]+.32*smoke[:,:,i-1],(-.404,-.39),order=1,mode='constant')
    direct=np.exp(-optical)
    sky=1.-gaussian_filter(smoke,4.9)
    light=sat(.53*direct+.32*gaussian_filter(direct,2.5)+.365*sky-.11)
    # Hot pockets illuminate neighbouring smoke beyond the flame boundary.
    # Low rolls burn for longer. Filaments in the shader modulate this field.
    fuel=gaussian_filter(fuel,1.84)
    patch=noise(43,.74,coords)*.075+noise(44,1.77,coords)*.045
    heat=sat(.51*fuel+.50+patch+.108*sat(d*.56)-(.48+.186*sat(y*.14))*t-.089*t*t)
    spill=gaussian_filter(smoke*heat**3,3.35)
    data=np.stack([sat(.5+.51*d),light,heat,sat(1.96*spill)],axis=-1)
    data[d<-.98]=0.
    return np.rint(data*255).astype('u1')


def bake_bounds(keys):
    """Conservative front/back depth of each adjacent pair along Z.

    All keys are normalised in the same box. The shader selects a projected
    footprint class from the actual path, inflated by 2.64 voxels of warp and
    half a voxel of trilinear support. Empty footprints carry reversed bounds.
    """
    from scipy.ndimage import minimum_filter, maximum_filter
    prev=None
    for k in range(len(KEYS)):
        occupied=keys[k,...,0]>=31
        if prev is not None:
            union=occupied|prev
            here=union.any(axis=0)
            lo=np.where(here,union.argmax(axis=0),D).astype('u1')
            hi=np.where(here,D-union[::-1].argmax(axis=0),0).astype('u1')
            for pad in (7,14):
                yield np.stack([minimum_filter(lo,2*pad+1),maximum_filter(hi,2*pad+1)],axis=-1)
        prev=occupied
if __name__=='__main__':
    dest=Path(sys.argv[1]) if len(sys.argv)>1 else TARGET
    with dest.open('wb') as f:
        f.write(struct.pack('<4sIIII',b'SWR1',W,H,D,len(KEYS)))
        f.write(struct.pack('<7f',*KEYS))
        for age in KEYS:
            image=envelope(age);image.tofile(f)
            print(f'{age:.2f} s: {(image[...,0]>127).sum()} occupied samples', flush=True)
    keys=np.memmap(dest, mode='r', offset=48,dtype='u1',shape=(len(KEYS),D,H,W,4))
    bounds=dest.with_name(dest.stem+'-bounds.dat')
    with bounds.open('wb') as f:
        for tile in bake_bounds(keys): tile.tofile(f)
    print(bounds.name, bounds.stat().st_size,'bytes')
