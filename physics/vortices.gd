extends RefCounted
## A short fixed history in world space. A wake is left where an aircraft
## WAS, even after it rolls or turns. Only sample nearby traffic.
const Fleet=preload("res://fleet/catalog.gd")
const LENGTH:=21
const PERIOD:=.18
const AGE:=3.6
const MAX_TRAILS:=32
class Ribbon:
    var actor:Node3D
    var weight:=1.
    var id:=0
    var cursor:=0
    var length:=0
    var until:=0.
    var points:=PackedVector3Array()
    var rights:=PackedVector3Array()
    var ages:=PackedFloat32Array()
    func _init():
        points.resize(LENGTH)
        rights.resize(LENGTH)
        ages.resize(LENGTH)
    func write(clock:float,pt:Vector3,right:Vector3,life:int):
        var previous:=posmod(cursor-1,LENGTH)
        if life!=id or length and (points[previous].distance_squared_to(pt)>260.*260. or clock-ages[previous]>.53):
            length=0
        id=life
        points[cursor]=pt
        rights[cursor]=right
        ages[cursor]=clock
        cursor=(cursor+1)%LENGTH
        length=mini(length+1,LENGTH)
        until=clock+AGE

var records:Array[Ribbon]=[]
var strength:=0.
var side:=0.
var elapsed:=0.
var _sample:=0.
var _check:=0.
var intensity:=1.

static func sensitivity(id:int)->float:
    if id in [15,16]:return .52
    if Fleet.prop(id):return 1.76
    return 1.15 if Fleet.rotor(id) else 1.

func register(actor:Node3D,weight:float):
    if not is_instance_valid(actor) or records.size()>=MAX_TRAILS:return
    for line in records:
        if line.actor==actor:return
    var r:=Ribbon.new()
    r.actor=actor
    r.weight=weight
    records.append(r)

func setup(g):
    intensity=sensitivity(g.vehicle_id())
    if g.escort:register(g.escort.liner,1.93)
    if g.traffic:
        if g.traffic.civil:register(g.traffic.civil.liner,1.75)
        for actor in g.traffic.bots:
            var id:=int(actor.get_meta("vehicle_id",0))
            register(actor,.44 if Fleet.prop(id) else 1.)
    if g.formation:
        for actor in g.formation.members:register(actor,1.05)

func update(dt:float,point:Vector3,listen:bool,breeze:Vector3):
    elapsed+=dt
    strength=0.
    if records.is_empty():return
    _check-=dt
    _sample-=dt
    var capture:=_sample<=0.
    var hear:=listen and _check<=0.
    if not capture and not hear:return
    if hear:_check=.06
    if capture:_sample=PERIOD
    for r in records:
        if capture:
            var o:=r.actor
            if is_instance_valid(o) and o.is_visible_in_tree() and o.get_meta("round_hp",3)>0 and o.global_position.distance_squared_to(point)<3300.*3300.:
                r.write(elapsed,o.global_position,o.global_basis.x,int(o.get_meta("life",0)))
        if not hear or r.until<elapsed or r.length<2:continue
        var prev:=posmod(r.cursor-1,LENGTH)
        var span:=19.+r.weight*9.
        var wind:=breeze*.41
        wind.y-=r.weight*1.65
        for j in range(1,r.length):
            var idx:=posmod(prev-1,LENGTH)
            var t:=elapsed-r.ages[idx]
            if t>AGE:break
            if r.points[idx].distance_squared_to(point)<320.*320. and t>.14:
                var a:=r.points[idx]+wind*t
                var b:=r.points[prev]+wind*(elapsed-r.ages[prev])
                var speed2:=a.distance_squared_to(b)
                if speed2>9.:
                    var rel:=point-Geometry3D.get_closest_point_to_segment(point,a,b)
                    if rel.length_squared()<span*span:
                        var effect:=r.weight*(1.-smoothstep(.26,AGE,t))*(1.-smoothstep(span*.22,span,rel.length()))
                        if effect>strength:
                            strength=effect
                            side=signf(rel.dot(r.rights[idx])+.01)
            prev=idx
    strength*=intensity
