extends RefCounted
## Phase-matched optical motion from art/mocap/bake.py. All characters share
## the four trial buffers. Each actor has its own phase, blend and output pose.
const N:=96
const CYCLES:=4
const SIZE:=N*CYCLES
const WIDTH:=32
const STRIDES:=[1.19,1.57,2.18,3.16]
const CONTACT:=[.615,.536,.372,.271]
const NOMINAL:=[1.14,2.10,3.62,6.20]
const BANK='res://models/locomotion.dat'
static var bank:=PackedFloat32Array()
var values:=PackedFloat32Array()
var phase:=0.
var band:=0.
var contact:=0.
var stride:=0.
var weight:=0.

func _init():
    if bank.is_empty():
        bank=FileAccess.get_file_as_bytes(BANK).to_float32_array()
        assert(bank.size()==4+SIZE*WIDTH*4 and bank[0]==3. and bank[1]==N and bank[2]==CYCLES and bank[3]==WIDTH)
    values.resize(WIDTH)

func reset(seed_phase:float):
    phase=fposmod(seed_phase,CYCLES);band=0.;contact=CONTACT[0];stride=STRIDES[0]
    weight=0.;values.fill(0.)

func advance(speed:float,dt:float,low:float,seat:float,rhythm:float):
    var index:=0 if speed<NOMINAL[1] else (1 if speed<NOMINAL[2] else 2)
    var desired:=index+smoothstep(NOMINAL[index],NOMINAL[index+1],speed)
    band=lerpf(band,desired,1.-exp(-dt*18.))
    weight=lerpf(weight,smoothstep(.045,.88,speed)*(1.-seat),1.-exp(-dt*17.))
    if speed<.04 and weight<.001:
        weight=0.;return
    var a:=mini(2,floori(band))
    var k:=band-a
    contact=lerpf(CONTACT[a],CONTACT[a+1],k)
    var measured:=lerpf(STRIDES[a],STRIDES[a+1],k)
    # Shorten slow steps. Cap the cadence error while crossing gait bands.
    var effective:=clampf(measured,.49*speed,maxf(.77,speed*1.24))
    stride=effective*rhythm*(1.-.21*low)
    phase=fposmod(phase+speed*dt/stride,CYCLES)
    var cursor:=phase*N
    var i:=floori(cursor);var f:=cursor-i
    var left:=4+(a*SIZE+i)*WIDTH
    var right:=4+(a*SIZE+(i+1)%SIZE)*WIDTH
    const OFFSET=SIZE*WIDTH
    for c in WIDTH:
        var u:=lerpf(bank[left+c],bank[right+c],f)
        var v:=lerpf(bank[left+OFFSET+c],bank[right+OFFSET+c],f)
        values[c]=lerpf(u,v,k)
