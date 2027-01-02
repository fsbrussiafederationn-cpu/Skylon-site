extends RefCounted
## Pair births are sampled at the dispenser. After birth all motion is in
## world coordinates, independent of the pilot, the camera and later shots.
const LIFE:=4.8
const PAIRS:=8
const STRIDE:=.115
const LIMIT:=48
const BANKS:=3
const SIDES:=[-1.,1.]

class Burst:
    var owner:Node3D
    var generation:=0
    var elapsed:=0.
    var next:=0
    var silver:=false
    var local:=false

var age:=LIFE
var bursts:Array[Burst]=[]
var pos:=PackedVector3Array()
var launch:=PackedVector3Array()
var drift:=PackedVector3Array()
var wind:=PackedVector3Array()
var seconds:=PackedFloat32Array()
var lifespan:=PackedFloat32Array()
var silver:=PackedByteArray()
var active:=0
var _head:=0
var _bank:=0

func _init():
    for k in BANKS:bursts.append(Burst.new())
    pos.resize(LIMIT)
    launch.resize(LIMIT)
    drift.resize(LIMIT)
    wind.resize(LIMIT)
    seconds.resize(LIMIT)
    seconds.fill(LIFE)
    lifespan.resize(LIMIT)
    lifespan.fill(LIFE)
    silver.resize(LIMIT)

func open(actor:Node3D,local:bool,metal:=false):
    if not is_instance_valid(actor):return
    var b:=bursts[_bank]
    _bank=(_bank+1)%BANKS
    b.owner=actor
    b.generation=int(actor.get_meta("life",0))
    b.elapsed=0.
    b.next=0
    b.local=local
    b.silver=metal
    _fire(b)
    age=0.

func _fire(b:Burst):
    var actor:=b.owner
    var motion:Vector3
    if b.local:
        motion=actor.velocity
    else:
        var team=actor.get_parent()
        var id:int=team.bots.find(actor) if team and team.get("bots")!=null else -1
        if id>=0:
            var pilot=team._pilots[id]
            motion=pilot.course*pilot.speed
    var axis:=actor.basis.orthonormalized()
    var i:=b.next
    for side in SIDES:
        var k:=_head
        _head=(_head+1)%LIMIT
        seconds[k]=0.
        # Stagger the fading lights inside one 4.8 s dispenser cycle.
        # Do not keep the fan alive for another full cycle after the last pair.
        lifespan[k]=LIFE-STRIDE*(i*.82+.07*(k%2))
        silver[k]=int(b.silver)
        launch[k]=actor.position+axis*Vector3(1.7*side,1.04,3.8)
        pos[k]=launch[k]
        drift[k]=motion+axis*Vector3(side*(18.+float(i%4)*4.),sin(2.6*i)*9.-3.,12.+4.*cos(float(i)))
        wind[k]=Vector3.ZERO
    b.next+=1

func _at(k:int,t:float)->Vector3:
    var carry:float=(1.-exp(-1.35*t))*.74074074
    return launch[k]+drift[k]*carry+wind[k]*(t-carry)+Vector3.DOWN*(3.25*t*t)

func draw(frame,dt:float,player:Node3D,eye:Basis,compact:bool):
    if age>=LIFE:return
    var pending:=false
    for b in bursts:
        if not is_instance_valid(b.owner):continue
        if int(b.owner.get_meta("life",0))!=b.generation or b.owner.get_meta("round_hp",1)<=0:
            b.owner=null
            continue
        b.elapsed+=dt
        var n:=(5 if compact else PAIRS) if b.local else (3 if compact else 5)
        while b.next<n and b.elapsed>=b.next*STRIDE:_fire(b)
        if b.next>=n:b.owner=null
        else:pending=true
    active=0
    for k in LIMIT:
        if seconds[k]>=lifespan[k]:continue
        if seconds[k]==0.:wind[k]=frame.breeze
        seconds[k]+=dt
        var t:=seconds[k]
        if t>=lifespan[k]:continue
        active+=1
        var to:=_at(k,t)
        pos[k]=to
        var d:=player.position.distance_to(to)
        if d>6800.:continue
        var fade:=1.-smoothstep(2.55,lifespan[k],t)
        var size:=clampf(.23+d*.0014,.23,5.)*fade
        var back:=_at(k,maxf(0.,t-.066))
        var right:=(back-to).cross(eye.z).normalized()*size
        if silver[k]:
            var blink:=.55+.45*cos(k*4.7+t*24.)
            frame.line(to,back,right*.5,Color(.7,.84,1.,fade*(.46+.47*blink)),4.)
            frame.star(to,size*.72,Color(.78,.93,1.,blink*fade),eye)
        else:
            if not compact:
                frame.line(to,_at(k,maxf(0.,t-.24)),right*1.1,Color(.78,.69,.58,.23*fade),4.)
            frame.line(to,back,right*.51,Color(1.,.51,.18,fade*.9),4.)
            frame.star(to,size*(1.12+.14*cos(17.*t+k)),Color(1.,.83,.56,fade),eye)
    age=LIFE if active==0 and not pending else minf(LIFE-.001,age+dt)
