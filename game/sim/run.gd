extends RefCounted
## The reducer owns all deadlines, ammunition, re-arm and terminal decisions.
var spec: Dictionary
var t := -1
var result := ''
var hp := 100
var mag := 3
var reserve := 15
var guard := 0
var cycle := 0
var reload := 0
var transmit := 0
var refill := 0
var shots := 0
var impacts := [0,0]
var state := ['live','live']
var stopped := [-1,-1]
var variant := 0
var events := []
var active:bool:
    get:return t>=0 and result.is_empty()
var complete:bool:
    get:return state[0]!='live' and state[1]!='live'

func _init(data:Dictionary,order:=0):
    spec=data;variant=order
    hp=spec.actor.health;mag=spec.actor.magazine;reserve=spec.actor.reserve

func begin():
    if t<0:t=0

func distance_at(arc:PackedFloat32Array,stamp:int) -> float:
    var time:=maxi(stamp,0)/60.
    var schedule:Array=spec.timing.scheduleSecNode
    for i in range(1,schedule.size()):
        var start:Array=schedule[i-1];var finish:Array=schedule[i]
        if time<=finish[0]:
            var x:=inverse_lerp(start[0],finish[0],time)
            if x<.10:x=x*x/.2
            elif x>.90:x=.9-(1.-x)*(1.-x)/.2
            else:x=x-.05
            return lerpf(arc[int(start[1])],arc[int(finish[1])],x/.9)
    return arc[-1]

func up(i:int) -> bool:
    return t>=(0 if i==0 else int(spec.convoy.relay.deployTick.R2))

func open_at(i:int) -> bool:
    var relay:Dictionary=spec.convoy.relay
    return up(i) and posmod(t-i*int(relay.phaseDelayTicks.R2),int(relay.periodTicks))<int(relay.openTicks)

func tick():
    if not active:return
    t+=1
    if t>=int(spec.timing.sendExclusiveTick):result='Channel closed';return
    if t>=int(spec.timing.uplinkExclusiveTick) and not complete:result='Uplink reached';return
    cycle=maxi(0,cycle-1);guard=maxi(0,guard-1)
    if reload>0:
        reload-=1
        if reload==0:
            var fill:=mini(reserve,int(spec.actor.magazine)-mag)
            reserve-=fill;mag+=fill

func harm() -> bool:
    if not active or guard>0:return false
    hp-=int(spec.actor.damage);guard=int(spec.actor.graceTicks);transmit=0;refill=0
    if hp<=0:result='Signal lost'
    return true

func begin_reload() -> bool:
    if not active or reload>0 or mag>=spec.actor.magazine or reserve<=0:return false
    reload=spec.actor.reloadTicks
    return true

func spend() -> bool:
    if not active or cycle>0 or reload>0 or mag<1:return false
    shots+=1;mag-=1;cycle=spec.actor.cycleTicks
    return true

func hit(i:int,part:String) -> String:
    if not active or i<0 or i>=2:return 'No signal'
    if state[i]!='live':return 'Already offline'
    if not up(i):return 'Folded  /  wait for deployment'
    if part=='core':
        if not open_at(i):return 'Shield closed'
        state[i]='silent'
    elif part=='panel':
        impacts[i]+=1
        if impacts[i]<spec.convoy.relay.panelHits:return 'Panel fractured  /  hit again'
        state[i]='overload';stopped[i]=t
    else:return 'Hull'
    events.append([t,i,state[i]])
    return 'R%d offline  /  '%(i+1)+('overload' if state[i]=='overload' else 'clean disable')

func interact(sending:bool,supplying:bool) -> String:
    if not active:return ''
    transmit=transmit+1 if sending and complete else 0
    refill=refill+1 if supplying and not sending and reserve<spec.actor.reserve else 0
    if transmit>=spec.timing.sendHoldTicks:result='Rescue confirmed';return result
    if refill>=spec.actor.cacheHoldTicks:reserve=spec.actor.reserve;refill=0;return 'Reserve replenished'
    return ''
