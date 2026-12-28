extends RefCounted
## Local career in a separate section of pilot.cfg. Distances are airborne
## path lengths in metres, speed is km/h and altitude is above the terrain.
signal award(title:String, xp:int, gold:int)
signal figure(title:String)

const SECTION := "logbook"
const LIMIT := 8
const BADGES := [
    ["takeoff", "Первый взлёт", "Взлети с полосы и набери 50 м", 20, 50],
    ["high", "Над горами", "Поднимись на 4 500 м над землёй", 35, 75],
    ["route", "Маршрут", "Пролети 10 км без посадки", 35, 75],
    ["loop", "Петля", "Выполни полную петлю", 50, 100],
    ["roll", "Бочка", "Сделай полный оборот по крену", 30, 75],
    ["bell", "Колокол", "Выполни колокол Квочура", 80, 150],
    ["land", "Посадка", "Вернись на полосу с высоты 20 м", 60, 125],
    ["fleet", "Три крыла", "По 1 км на F-15E, Су-57 и Cornhusker", 100, 200],
]
const METRICS := ["distance","max_speed","max_altitude","loops","rolls","bells","landings"]

var recent:Array = []
var distance := 0.
var max_speed := 0.
var max_altitude := 0.
var loops := 0
var rolls := 0
var bells := 0
var landings := 0
var _earned := {}
var _fleet := [0.,0.,0.]
var _flight := {}
var _ground_start := false
var _leg := 0.
var _height := 0.
var _airtime := 0.
var _old := Basis.IDENTITY
var _loop := Rotation.new(Vector3.RIGHT, 45.)
var _roll := Rotation.new(Vector3.BACK, 18.)
var _bell := 0
var _timer := 0.

# Measure a continuous signed rotation in the original local plane. Do not
# sum absolute stick deflections, Euler angles or partial changes of bank.
class Rotation:
    var axis:Vector3
    var limit:float
    var reference:=Basis.IDENTITY
    var progress:=0.
    var last:=0.
    var peak:=0.
    var elapsed:=0.
    var still:=0.
    var inverted:=false
    var completed:=false

    func _init(local_axis:Vector3, timeout:float):
        axis=local_axis
        limit=timeout

    func reset():
        elapsed=0.
        still=0.
        progress=0.
        last=0.
        peak=0.
        inverted=false
        completed=false

    func sample(before:Basis, now:Basis, dt:float) -> bool:
        if elapsed==0.:
            if before.y.y<.72: return false
            reference=before
        var local:=reference.transposed()*now
        if axis.dot(local*axis)<.80:
            reset()
            return false
        var phase:=atan2(axis.dot(Vector3.UP.cross(local.y)),local.y.y)
        var step:=angle_difference(last,phase)
        if elapsed==0. and absf(step)<.00015: return false
        last=phase
        elapsed+=dt
        still=still+dt if absf(step)<.00015 else 0.
        progress+=step
        if absf(step)>.25 or elapsed>limit or still>1.5 or peak-absf(progress)>.17:
            reset()
            return false
        peak=maxf(peak,absf(progress))
        inverted=inverted or now.y.y<-.63
        # A few degrees of latitude allow for the stick decaying at neutral.
        # Keep the reference until zero crossing so back-to-back rotations
        # cannot accumulate that tolerance as extra progress.
        var counted:=false
        if not completed and inverted and peak>=deg_to_rad(357.) and local.y.y>.91:
            completed=true
            counted=true
        if peak>=TAU:
            progress-=signf(progress)*TAU
            # Rebase after one turn to allow gentle course drift between figures.
            reference=now*Basis(axis,-progress)
            last=progress
            peak=absf(progress)
            inverted=false
            completed=false
            elapsed=dt
        return counted

func _positive(v:Variant) -> float:
    return float(v) if (v is float or v is int) and is_finite(float(v)) and v>0 else 0.

func read(conf:ConfigFile):
    for key in METRICS:
        var value:=_positive(conf.get_value(SECTION,key,0))
        if get(key) is int: set(key,int(value))
        else: set(key,value)
    _earned.clear()
    var ids=conf.get_value(SECTION,"medals",[])
    if ids is Array:
        for badge in BADGES:
            if badge[0] in ids: _earned[badge[0]]=true
    var km=conf.get_value(SECTION,"fleet",[])
    for i in 3:
        _fleet[i]=_positive(km[i]) if km is Array and km.size()>i else 0.
    recent.clear()
    var saved=conf.get_value(SECTION,"recent",[])
    if saved is Array:
        for row in saved:
            if recent.size()>=LIMIT: break
            if row is not Dictionary or not row.get("kind") is int: continue
            if row.kind<0 or row.kind>=3 or _positive(row.get("seconds"))==0.: continue
            var item:={"kind":row.kind,"seconds":_positive(row.seconds),"won":row.get("won") is bool and row.won}
            var id=row.get("airframe",row.kind)
            if id is int and id>=0 and id<preload("res://fleet/catalog.gd").COUNT:item["airframe"]=id
            item.date=str(row.get("date","")).left(5)
            item.score=int(_positive(row.get("score")))
            for key in METRICS:
                var value:=_positive(row.get(key))
                if get(key) is int: item[key]=int(value)
                else: item[key]=value
            recent.append(item)

func write(conf:ConfigFile):
    for key in METRICS: conf.set_value(SECTION,key,get(key))
    conf.set_value(SECTION,"medals",_earned.keys())
    conf.set_value(SECTION,"fleet",_fleet.duplicate())
    conf.set_value(SECTION,"recent",recent.duplicate(true))

func medals() -> Array:
    var result:=[]
    for b in BADGES:
        result.append({"title":b[1],"description":b[2],"xp":b[3],"gold":b[4],"earned":_earned.has(b[0])})
    return result

func _give(i:int, repeat_title:=""):
    var badge:Array=BADGES[i]
    if not _earned.has(badge[0]):
        _earned[badge[0]]=true
        award.emit(badge[1],badge[3],badge[4])
    elif repeat_title!="":
        figure.emit(repeat_title)

func _reset_leg():
    _airtime=0.
    _height=0.
    _leg=0.
    _loop.reset()
    _roll.reset()
    _bell=0
    _timer=0.

func begin(kind:int):
    _flight={"kind":clampi(kind,0,2),"seconds":0.,"distance":0.,"max_speed":0.,"max_altitude":0.,"loops":0,"rolls":0,"bells":0,"landings":0}
    _ground_start=false
    _reset_leg()

func finish(score:int, won:bool):
    if _flight.is_empty(): return
    if _flight.seconds>0.:
        var date:=Time.get_date_dict_from_system()
        _flight.date="%02d.%02d"%[date.day,date.month]
        _flight.score=score
        _flight.won=won
        recent.push_front(_flight)
        if recent.size()>LIMIT: recent.pop_back()
    _flight={}
    _reset_leg()

func tick(player, altitude:float, dt:float):
    if _flight.is_empty() or dt<=0. or player.crashed: return
    if not player.airborne:
        if _airtime>0.:
            if _height>=20. and _airtime>=3.:
                landings+=1
                _flight.landings+=1
                _give(6,"Посадка")
            _reset_leg()
        _ground_start=true
        return
    var speed:float=player.speed
    var ds:=speed*dt
    var frame:Basis=player.basis
    if _airtime==0.: _old=frame
    _airtime+=dt
    _height=maxf(_height,altitude)
    _leg+=ds
    _flight.seconds+=dt
    _flight.distance+=ds
    _flight.max_speed=maxf(_flight.max_speed,speed*3.6)
    _flight.max_altitude=maxf(_flight.max_altitude,altitude)
    distance+=ds
    max_speed=maxf(max_speed,_flight.max_speed)
    max_altitude=maxf(max_altitude,altitude)
    if _ground_start and altitude>=50.:
        _ground_start=false
        _give(0)
    if altitude>=4500. and not _earned.has("high"): _give(1)
    if _leg>=10000. and not _earned.has("route"): _give(2)
    if _loop.sample(_old,frame,dt):
        loops+=1
        _flight.loops+=1
        _give(3,"Петля")
    if _roll.sample(_old,frame,dt):
        rolls+=1
        _flight.rolls+=1
        _give(4,"Бочка")
    _old=frame
    _track_bell(-frame.z.y,player.velocity.y,speed,dt)
    # This medal refers to the three original models. Sharing a physics
    # slot with one of them must not advance the old medal counter.
    var k:int=_flight.get("airframe",_flight.kind)
    if k>=0 and k<_fleet.size() and _fleet[k]<1000.:
        _fleet[k]+=ds
        if _fleet[k]>=1000. and _fleet.min()>=1000.: _give(7)

# Require a vertical climb, near standstill, tail slide, then nose drop.
func _track_bell(nose:float, climb:float, speed:float, dt:float):
    _timer+=dt
    match _bell:
        0:
            if nose<.94 or climb<12.: _timer=0.
            elif _timer>.22:
                _bell=1
                _timer=0.
        1:
            if nose<.88 or _timer>18.: _bell=0
            elif speed<5.:
                _bell=2
                _timer=0.
        2:
            if nose<.85 or _timer>4.: _bell=0
            elif climb< -5.:
                _bell=3
                _timer=0.
        3:
            if climb>=0. or _timer>8.: _bell=0
            elif nose<-.25:
                _bell=0
                bells+=1
                _flight.bells+=1
                _give(5,"Колокол")
    if _bell==0 and nose<.94: _timer=0.
