extends RefCounted
## Compact references to events within this flight. No actors or resources
## retained by the log. Old entries leave the timeline in chronological order.
const LIMIT:=64
const HIT:=0
const SYSTEM:=1
const LOSS:=2
const RESCUE:=3
const FIELD:=4
const BATTLE:=5
var events:Array[Dictionary]=[]
var g
var _id:=0
var repairs:=0
var emergency_landings:=0
var last_repair:=0
var last_hit:=0
var last_loss:=0
var _last_section:Dictionary={}
var logged:=false
var sortie_damage:=0
var paired:=false

func setup(context):
    g=context

func add(title:String,category:=SYSTEM,section:=-1,point:=Vector3.ZERO,actor:=-1,reason:=0)->int:
    if not g:return 0
    var sec:float=g.recorder.now
    # Merge repeated non-contact alerts, never merge hits on separate parts.
    if not events.is_empty() and category!=HIT:
        var prev:=events.back() as Dictionary
        if prev.actor==actor and prev.title==title and sec-prev.t<.55:return prev.id
    _id+=1
    var id:int=11 if actor==-2 else g.vehicle_id() if actor<0 else int(g.traffic.bots[actor].get_meta("vehicle_id",0)) if g.traffic else 0
    var control=g.sortie.live.rescue.mate if actor==-2 else g.player if actor<0 else g.traffic.bots[actor] if g.traffic else null
    var pos:Vector3=control.position if control else Vector3.ZERO
    var location:=Vector3i(actor,section,int(control.get_meta("life",0)) if control else 0)
    if reason==0 and section>=0:reason=_last_section.get(location,0)
    if section>=0:_last_section[location]=_id
    var e:={"id":_id,"t":sec,"title":title,"section":section,"point":point,"actor":actor,"category":category,"airframe":id,"cause":reason,"pos":pos,"height":int(g.altitude),"speed":roundi(g.player.speed*3.6)}
    if actor>=0 and g.traffic:
        e.speed=roundi(g.traffic._pilots[actor].speed*3.6)
        e.height=roundi(pos.y-g._ground(pos))
        e.who=g.traffic.callsign(control)
    elif actor==-2:
        e.speed=roundi(g.sortie.live.rescue.speed*3.6)
        e.height=roundi(pos.y-g._ground(pos))
        e.who="Борт 27"
    else:e.who=g.callsign
    e.load=g.sortie.live.crew.load_g if actor==-1 else 0.
    if events.size()>=LIMIT:
        var old:Dictionary=events.pop_front()
        var aged=_last_section.find_key(old.id)
        if aged!=null:_last_section.erase(aged)
    events.append(e)
    if actor==-1:
        if category==HIT:last_hit=_id
        if category==LOSS and section>=0:last_loss=_id
        if category in [HIT,LOSS] and section>=0:sortie_damage|=1<<section
    return _id

func find(id:int)->Dictionary:
    if id<=0:return {}
    for i in range(events.size()-1,-1,-1):
        if events[i].id==id:return events[i]
    return {}
