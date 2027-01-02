extends RefCounted
## Match visibility. Every track has a last *observed* position and generation.
## The radar, map and name cards use the same samples. Never project a lost
## actor's transform. All values below are game balance, not sensor data.
const Fleet=preload("res://fleet/catalog.gd")
const Stores=preload("res://systems/air_stores.gd")
const LINGER:=5.6
const VISUAL:=[5100.,4300.,3700.,1840.,880.,3650.,2090.,1450.,2430.,3800.]
const STAGE:=["","ПОИСК","СОПРОВОЖДЕНИЕ","ПУСК"]
const EQUIPPED:=[0,1,3,4,11,12,13,14]
const RECEIVER:=[0,1,3,4,11,12,13,14]
class Track:
    var at:=Vector3.ZERO
    var course:=0.
    var age:=INF
    var life:=-1
    var optical:=false
    var return_seen:=false
    var confidence:=0.
    var stale:=false

    func observe(actor:Node3D,seen:bool,echo:bool,period:float):
        var generation:=int(actor.get_meta("life",0))
        if life!=generation:
            age=INF
            confidence=0.
            life=generation
        optical=seen
        return_seen=echo
        if seen or echo:
            age=0.
            at=actor.position
            course=atan2(-actor.basis.z.x,actor.basis.z.z)
        else:age+=period
        stale=age>0. and age<LINGER

var tracks:Array[Track]=[]
var sampled:=false
var stage:=0
var emitter:Node3D
var incoming_key:=0
var inbound_roll:=1.
var inbound_time:=0.
var _g
var _grade:=0
var _rng:=RandomNumberGenerator.new()
var _ops

func setup(g):
    _g=g
    _ops=g.sortie.live
    _grade=g.sortie.active.realism
    _rng.randomize()
    if not g.traffic:return
    for i in g.traffic.bots.size():
        g.traffic.bots[i].set_meta("air_index",i)
        tracks.append(Track.new())

static func surface_open(terrain:Node,a:Vector3,b:Vector3)->bool:
    if minf(a.y,b.y)>5550.:return true
    var delta:=b-a
    var cells:=clampi(ceili(maxf(absf(delta.x),absf(delta.z))/56.),2,90)
    for k in range(1,cells):
        var point:=a+delta*(float(k)/cells)
        if terrain.ground_height(point.x,point.z)>point.y+.05:return false
    return true

static func silhouette(actor:Node3D,id:int,origin:Vector3,stores:int)->float:
    var front:=clampf(actor.basis.z.dot((actor.position-origin).normalized()),-1.,1.)
    var outline:float=.93 if Fleet.jet(id) else 1.18 if id in [15,16] else .74
    if id==1:outline=.57
    return clampf(outline*(1.-maxf(front,0.)*.29+.08*(1.-absf(front)))+.038*stores,.36,1.43)

static func interference(terrain:Node,actor:Node3D,key:int)->float:
    if not Stores.radio(key):return 0.
    var a:=actor.position
    var floor_y:float=terrain.ground_height(a.x,a.z)
    var chance:=1.-smoothstep(1.,57.,a.y-maxf(-12.,floor_y))
    if chance<=0.:return 0.
    var ridge:float=absf(terrain.ground_height(a.x-66.,a.z)-terrain.ground_height(a.x+66.,a.z))
    ridge+=absf(terrain.ground_height(a.x,a.z-66.)-terrain.ground_height(a.x,a.z+66.))
    var material:=lerpf(1.,.51,smoothstep(3.,130.,ridge))
    var band:=.79 if Stores.mode(key)==Stores.SEMI else .52
    return chance*material*band

func equipment()->bool:
    return _ops.vehicle in EQUIPPED

func receiver()->bool:
    return _ops.vehicle in RECEIVER and not _ops.health._jammed and _ops.health.parts[2]>5.

func warning_available()->bool:
    if not receiver():return false
    if _ops.threat_type==1:return true
    # In the game only some fitted aircraft have an extra optical alert.
    return _ops.vehicle in [1,3,4,12] or _grade==0

func own_stores()->int:
    var n:int=_g.craft.wing.count if _g.craft.wing else 0
    if _g.sector:n+=_g.sector.stock
    if _ops.health._external:n+=2
    return n

func sight_range(a:Vector3,b:Vector3)->float:
    var weather:int=clampi(_g.weather,0,9)
    var range_m:float=VISUAL[weather]
    if weather==4 and minf(a.y,b.y)>1800.:range_m=4220.
    if weather in [5,6,7,8] and minf(a.y,b.y)<2290. and maxf(a.y,b.y)>1540.:
        range_m*=.29
    if weather==9 and _g.climate and _g.climate._cycle>100.:range_m*=.7
    return range_m

func read(actor:Node3D)->Track:
    var index:=int(actor.get_meta("air_index",-1))
    if index<0 or index>=tracks.size():return null
    var record:=tracks[index]
    if record.life!=actor.get_meta("life",0) or record.age>=LINGER:return null
    return record

func scan(period:=.16):
    sampled=true
    var observer:Vector3=_g.player.position
    var best:=INF
    var rank:=0
    emitter=null
    for i in tracks.size():
        var record:=tracks[i]
        var actor:Node3D=_g.traffic.bots[i]
        if not actor.visible or actor.get_meta("round_hp",0)<=0:
            record.age=INF
            record.confidence=0.
            continue
        var distance:=observer.distance_to(actor.position)
        var echo:=false
        var visual:=false
        if distance<9600. and _g.clear_view(observer+_g.player.basis.y*1.8,actor.position+actor.basis.y*1.8):
            var id:=int(actor.get_meta("vehicle_id",0))
            var rival=_g.traffic._pilots[i]
            var rack:int=rival.wing.count if rival.wing else 0
            var head:Vector3=_g.camera.to_local(actor.position)
            var seen:bool=head.z<0. and absf(head.x)<-head.z*1.42 and absf(head.y)<-head.z
            visual=(_grade==0 and distance<3300.) or (seen and distance<sight_range(observer,actor.position)*(.85 if id==2 else 1.))
            if _ops.radar_show(actor) and distance<=_ops.radar_range():
                var weight:=silhouette(actor,id,observer,rack)
                var quality:=clampf(weight*1.56-distance/_ops.radar_range(),.08,1.)
                if _ops.cfg.radar==2:quality=minf(1.,quality+.19)
                if _rng.randf()<quality or distance<850.:record.confidence=1.
                else:record.confidence=maxf(0.,record.confidence-period*1.9)
                echo=record.confidence>.15
            if receiver() and actor.get_meta("team",1)!=0 and id in EQUIPPED and rack>0 and _g.player.airborne:
                var loc:=actor.to_local(observer)
                if loc.z<0. and absf(loc.x)<-loc.z*1.4 and distance<6300.:
                    var state:=2 if rival.chasing and distance<3100. and _g.alert_time<3. else 1
                    if state>rank or (state==rank and distance<best):
                        emitter=actor
                        rank=state
                        best=distance
        else:record.confidence=0.
        record.observe(actor,visual,echo,period)
    if _g.warning>0. and warning_available():
        rank=3
        emitter=_g.sparks.opponent
    if rank!=stage and rank==2:_g.sound.cue("chime",.26,.94)
    stage=rank

func launched(key:int):
    incoming_key=key
    inbound_roll=_rng.randf()
    inbound_time=0.

func bent(dt:float)->bool:
    if not Stores.radio(incoming_key):return false
    var loss:=interference(_g.ground_map,_g.player,incoming_key)
    inbound_time=move_toward(inbound_time,1. if inbound_roll<loss else 0.,dt)
    return inbound_time>=.29
