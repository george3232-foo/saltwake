"""Verify the thermal acceleration table against all occupied texels.
Usage: python3 bench/check-thermal.py. No Godot or GPU required.
"""
from pathlib import Path
import numpy as np
from scipy.ndimage import maximum_filter, minimum_filter

folder=Path(__file__).resolve().parents[1]/'game/world/day'
fields=np.memmap(folder/'rolls.dat', mode='r', dtype='u1',offset=48,shape=(7,96,96,160,4))
limits=np.fromfile(folder/'rolls-bounds.dat',dtype='u1').reshape(6,2,96,160,2)
# v.r >= .125 needs at least one corner with R >= 32. Independently
# rebuild required extents from the union of two keys. Sample centres are
# half a voxel from the edge. Warps in xyz <= (2.64, 2.592, 2.592) voxels.
# Footprint classes correspond to <3 and <10 voxels before the warp.
total=0;empty=0
for k in range(6):
    mask=np.maximum(fields[k,...,0],fields[k+1,...,0])>=32
    z,y,x=np.nonzero(mask)
    lower=np.full((96,160),96);upper=np.zeros((96,160),dtype=int)
    np.minimum.at(lower,(y,x),z);np.maximum.at(upper,(y,x),z+1)
    for j,pad in enumerate([7,14]):
        a,b=limits[k,j].transpose(2,0,1)
        assert np.all(a<=minimum_filter(lower,2*pad+1))
        assert np.all(b>=maximum_filter(upper,2*pad+1))
        total+=a.size;empty+=int((a>b).sum())
    print('stages',k,k+1,'occupied candidate texels',len(z))
print('Conservative projection bounds:',total,'footprints;',empty,'entirely empty; no clipped candidates.')
