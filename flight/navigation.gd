extends RefCounted
## Plan coordinates stay in the horizontal X/Z plane. The itinerary is
## persistent, while current leg and recent track belong to one sortie.
const MAX_POINTS:=8
const PASS_RADIUS:=450.
const MIN_GAP:=1000.
const EDGE:=preload("res://maps/registry.gd").HALF-600.
const STEP:=.75
const SAMPLES:=240
var cursor:=0
var trace:=PackedVector2Array()
var _sample:=0.
var _last:=Vector2.ZERO

var prefs:Dictionary={}
var notes:Array=[]
var full_trace:=PackedVector2Array()
var _undo:Array=[]
var _announced:=-1

func bind(data:Dictionary):
    prefs=data
    notes=Array(data.get("notes",[])).duplicate()

func begin(game):
    var raw:Array=game.nav_points
    game.nav_points=[]
    for v in raw:
        if v is Vector2 and v.is_finite() and valid(game,v):
            game.nav_points.append(v)
        if game.nav_points.size()>=MAX_POINTS:break
    cursor=0
    trace.clear()
    _sample=0.
    _last=location(game)
    trace.append(_last)
    full_trace=PackedVector2Array([_last])
    _undo.clear()
    _announced=-1
    var modules=game.get("up")
    if modules is Dictionary and modules.has("world"):bind(modules.world.prefs)
    _normalise(game)

func _normalise(game):
    notes.resize(game.nav_points.size())
    for i in notes.size():
        if not notes[i] is String:notes[i]=""
    prefs.notes=notes
    _announced=-1

func snapshot(game):
    _undo.push_back([game.nav_points.duplicate(),notes.duplicate(),cursor])
    if _undo.size()>12:_undo.pop_front()

func undo(game)->bool:
    if _undo.is_empty():return false
    var state:Array=_undo.pop_back()
    game.nav_points.assign(state[0])
    notes.assign(state[1])
    cursor=state[2]
    _normalise(game)
    game.save_state()
    return true

func insert(game,p:Vector2,index:int)->bool:
    if index<1 or index>=game.nav_points.size() or game.nav_points.size()>=MAX_POINTS:return false
    if not valid(game,p) or is_instance_valid(game.trial):return false
    snapshot(game)
    game.nav_points.insert(index,p)
    notes.insert(index,"")
    if index<cursor:cursor+=1
    _normalise(game)
    game.save_state()
    return true

func annotate(game,index:int,text:String):
    if index<0 or index>=notes.size():return
    snapshot(game)
    notes[index]=text.strip_edges().left(28)
    _normalise(game)
    game.save_state()

func replace(game,points:Array,labels:Array):
    if is_instance_valid(game.trial):return
    snapshot(game)
    game.nav_points.clear()
    notes.clear()
    for i in mini(points.size(),MAX_POINTS):
        if points[i] is Vector2 and valid(game,points[i]):
            game.nav_points.append(points[i])
            notes.append(labels[i] if i<labels.size() else "")
    cursor=0
    _normalise(game)
    game.save_state()

func leg(game,index:int)->float:
    var start:Vector2=location(game) if index==cursor or index<1 else game.nav_points[index-1]
    return start.distance_to(game.nav_points[index])

func location(game)->Vector2:
    var p:Vector3=game.player.position
    return Vector2(p.x,p.z)

func active(game)->bool:
    return game.get("director")==null and game.get("arena")==null and not is_instance_valid(game.trial) and cursor<game.nav_points.size()

func valid(game,point:Vector2,index:=-1)->bool:
    if point.abs().x>EDGE or point.abs().y>EDGE or not point.is_finite():return false
    for i in game.nav_points.size():
        if i!=index and point.distance_to(game.nav_points[i])<MIN_GAP:return false
    return true

func put(game,point:Vector2,index:int=-1)->bool:
    if index<(-1) or index>=game.nav_points.size() or is_instance_valid(game.trial):return false
    if not valid(game,point,index):return false
    if index<0:
        if game.nav_points.size()>=MAX_POINTS:return false
        snapshot(game)
        game.nav_points.append(point)
        notes.append("")
    else:
        snapshot(game)
        game.nav_points[index]=point
    _normalise(game)
    game.save_state()
    return true

func remove(game,index:int):
    if index<0 or index>=game.nav_points.size():return
    snapshot(game)
    game.nav_points.remove_at(index)
    notes.remove_at(index)
    _normalise(game)
    if index<cursor:cursor-=1
    game.save_state()

func clear(game):
    snapshot(game)
    cursor=0
    game.nav_points.clear()
    _normalise(game)
    game.save_state()

func reverse(game):
    snapshot(game)
    game.nav_points.reverse()
    notes.reverse()
    _normalise(game)
    cursor=0
    game.save_state()

func remaining(game)->float:
    var p:=location(game)
    var length:=0.
    for i in range(cursor,game.nav_points.size()):
        length+=p.distance_to(game.nav_points[i])
        p=game.nav_points[i]
    return length

func eta(game,meters:float)->String:
    var v:Vector3=game.player.velocity
    var speed:=Vector2(v.x,v.z).length()
    if speed<3.:return "—"
    var secs:=ceili(meters/speed)
    if secs>=3600:return "%d ч %02d м"%[secs/3600,(secs%3600)/60]
    return "%02d:%02d"%[secs/60,secs%60]

func tick(game,dt:float):
    if dt<=0 or game.paused:return
    var p:=location(game)
    var prev:=_last
    _last=p
    if not game.player.airborne:return
    _sample+=dt
    if _sample>=STEP:
        _sample=fmod(_sample,STEP)
        if trace.size()>=SAMPLES:trace.remove_at(0)
        trace.append(p)
        if full_trace[-1].distance_squared_to(p)>900.:
            if full_trace.size()>=2400:
                var short:=PackedVector2Array()
                for n in range(0,2400,2):short.append(full_trace[n])
                full_trace=short
            full_trace.append(p)
    if not active(game):return
    var point:Vector2=game.nav_points[cursor]
    # Check the whole movement segment, including a fast pass between frames.
    var closest:=p
    if p.distance_squared_to(prev)>.001:
        closest=Geometry2D.get_closest_point_to_segment(point,prev,p)
    if cursor!=_announced and cursor<notes.size() and notes[cursor] is String and not notes[cursor].is_empty() and closest.distance_to(point)<1750.:
        _announced=cursor
        game._say("№%d   ·   "%(cursor+1)+notes[cursor])
    if closest.distance_to(point)>PASS_RADIUS:return
    cursor+=1
    game._say("Точка %d пройдена"%cursor if active(game) else "Маршрут пройден")
