#!/usr/bin/env python3
"""Retarget four optical trials to the 15-part Saltwake character, offline.
Usage: python3 art/mocap/bake.py [output.dat]. See art/mocap/README.md.
"""
import gzip, hashlib, json, sys
from pathlib import Path
import numpy as np
from scipy.ndimage import gaussian_filter1d
from scipy.interpolate import CubicSpline

HERE=Path(__file__).resolve().parent
BANK=HERE.parents[1]/'game/models/locomotion.dat'
CYCLES=4
N=96
CHANNELS=32
# Stride (m), contact fraction and mean ankle reach in the game. The faster
# controller needs more flight time than the treadmill jog. Map strike, release
# and the next strike separately instead of speeding up the entire foot path.
TARGET={'walk':(1.19,.615,.345),'brisk':(1.57,.536,.402),
        'jog':(2.18,.372,.406),'run':(3.16,.271,.433)}

def mean(a,b):return (a+b)*.5
def length(a):return np.linalg.norm(a,axis=1)
def yaw(across):return np.arctan2(-across[:,2],across[:,0])
def roll(across):return np.arcsin(across[:,1]/length(across))
def centered(a):return a-gaussian_filter1d(a,56,axis=0)

def bake(name):
    raw=gzip.decompress((HERE/(name+'.json.gz')).read_bytes())
    src=json.loads(raw);events=src['events']
    frame=np.array(src['frames']);t=frame[:,0];n=len(t)
    assert frame.shape==(1301,67) and np.isfinite(frame).all() and np.allclose(np.diff(t),.01)
    # Vicon mm -> model metres: +X right, +Y up, -Z forward.
    xyz=frame[:,1:].reshape(n,-1,3)[:,:,[0,2,1]]*[-.001,.001,.001]
    p=dict(zip(src['markers'],xyz.swapaxes(0,1)))
    hip=mean(p['LHJC'],p['RHJC']);chest=mean(p['LSJC'],p['RSJC'])
    leg=np.mean([length(p[s+'HJC']-p[s+'KJC'])+length(p[s+'KJC']-p[s+'AJC']) for s in 'LR'])
    scale=.83/leg
    pelvis=p['RHJC']-p['LHJC'];shoulders=p['RSJC']-p['LSJC']
    head=mean(p['RFHD']-p['LFHD'],p['RBHD']-p['LBHD'])
    gaze=mean(p['RFHD']-p['RBHD'],p['LFHD']-p['LBHD'])
    # Preserve body rotation, drift-free lateral shift and vertical excursion.
    torso=chest-hip;root=centered(hip)*scale
    tracks=[*root.T,centered(yaw(pelvis)),centered(roll(pelvis)),
            centered(np.arctan2(torso[:,2],torso[:,1])),centered(yaw(shoulders)),centered(roll(shoulders)),
            centered(np.arctan2(gaze[:,1],-gaze[:,2])),centered(yaw(head)),centered(roll(head))]
    for s in 'LR':
        elbow=p[s+'EJC']-p[s+'SJC'];wrist=mean(p[s+'WRA'],p[s+'WRB'])-chest
        tracks.extend((centered(elbow[:,2])*scale,centered(wrist[:,1])*scale))
    tracks.append(centered((chest-hip)[:,1])*scale)
    left=np.array(events['Left_Foot_Strike']);start=np.searchsorted(left,58.)
    left=left[start-1:start+CYCLES+2]
    right=np.array([min(x for x in events['Right_Foot_Strike'] if x>a) for a in left[:-1]])
    assert np.all(right<left[1:]) and len(left)==CYCLES+3
    # Piecewise map each measured half-step; both legs keep their own trajectories.
    half=np.r_[np.stack([left[:-1],right],axis=1).ravel(),left[-1]]
    half_phase=np.arange(len(half))*.5-1.
    phase=np.arange(-N//4,CYCLES*N+N//4)/N
    stamp=np.interp(phase,half_phase,half)
    sample=lambda values,at:CubicSpline(t,np.column_stack(values),axis=0)(at)
    values=[sample(tracks,stamp)]
    stride,contact,reach=TARGET[name];duty=[]
    for j,s in enumerate('LR'):
        strikes=left if j==0 else right
        releases=np.array([min(x for x in events[('Left' if not j else 'Right')+'_Foot_Off'] if x>a) for a in strikes[:-1]])
        fractions=(releases-strikes[:-1])/np.diff(strikes)
        assert np.all((fractions>.32)&(fractions<.72))
        duty.append(round(float(np.mean(fractions)),4))
        shank=p[s+'AJC'];heel=p[s+'HEE'];toe=p[s+'TOE'];axis=toe-heel
        rel=(shank-hip)*scale
        knee=p[s+'KJC']-mean(shank,p[s+'HJC'])
        pitch=np.arctan2(axis[:,1],-axis[:,2]);flat=np.percentile(shank[:,1],2)
        # Markers are mounted at different heights. Reference their mid-stance angle.
        zero=np.median(np.interp(strikes[:-1]+.35*(releases-strikes[:-1]),t,pitch))
        pitch-=zero
        raw_phase=phase-j*.5
        phase_map=np.arange(len(strikes))-1.
        target=np.r_[np.stack([phase_map[:-1],phase_map[:-1]+contact],axis=1).ravel(),phase_map[-1]]
        times=np.r_[np.stack([strikes[:-1],releases],axis=1).ravel(),strikes[-1]]
        foot_t=np.interp(raw_phase,target,times)
        foot=sample([rel[:,0],(shank[:,1]-flat)*scale,-rel[:,2],pitch,
                     np.arctan2(-axis[:,0],-axis[:,2]),knee[:,0]*scale,knee[:,2]*scale,
                     (toe[:,1]-np.percentile(toe[:,1],2))*scale],foot_t)
        # Match reach at contact while preserving the measured backswing and arc.
        zeros=np.interp(strikes[1:-1],t,-rel[:,2]);backs=np.interp(releases[1:],t,-rel[:,2])
        foot[:,2]=(foot[:,2]-.5*(zeros.mean()+backs.mean()))*(2*reach/(zeros.mean()-backs.mean()))
        values.append(foot)
    values=np.column_stack(values)
    # Blend adjacent real samples over a short interval around the wrap. The
    # internal three strides remain distinct. No duplicate last frame.
    n=N*CYCLES;pad=N//4;r=values[pad:pad+n].copy()
    for k in range(-pad,pad):
        blend=.5+.5*np.sin((k/pad)*np.pi/2.)
        r[k%n]=(1.-blend)*values[pad+n+k]+blend*values[pad+k]
    r=gaussian_filter1d(r,1.15,axis=0,mode='wrap')
    assert r.shape==(n,CHANNELS) and np.isfinite(r).all() and np.max(np.abs(r))<2.5
    r=np.round(r,6)
    print(name, 'left strikes',left[1:-1].tolist(),'duty',duty,'scale',round(scale,3),
          'loop error / peak step', round(length(r[[0]]-r[[-1]])[0]/max(length(np.diff(r,axis=0))),3))
    return r

def bank():
    return np.r_[[3,N,CYCLES,CHANNELS],*[bake(name).ravel() for name in TARGET]].astype('<f4').tobytes()
if __name__=='__main__':
    output=Path(sys.argv[1]) if len(sys.argv)>1 else BANK
    data=bank();output.write_bytes(data);print(output,len(data),hashlib.sha256(data).hexdigest())
