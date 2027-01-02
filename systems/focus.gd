extends RefCounted
## Only operates on the finite list of scoreable actors in a solo round.
## A contact may be selected without a ready point, including while spectating.
const Rules=preload("res://systems/match_rules.gd")
const Stores=preload("res://systems/air_stores.gd")
const HANDOVER:=1380.
const GRACE:=.72
var selected_key:=-1
var fired_key:=0
var autonomous:=false
var _resume:=0.
var _blind:=0.
var _ground_roll:=1.
var _ground_time:=0.
var _reach:=0.
var _kind:=0
var options:=PackedInt32Array()
var in_view:=PackedByteArray()
var rest:=PackedFloat32Array()
var count:=0
var current:Node3D
var index:=-1
var time:=0.
var ready:=false
var _roll:=RandomNumberGenerator.new()
var _reply:=-1.
var reply_actor:Node3D
var flash:=0.

func setup(number:int):
    options.resize(number)
    rest.resize(number)
    in_view.resize(number)
    _roll.randomize()

func select(traffic,id:int):
    if index==id:return
    current=traffic.bots[id] if id>=0 else null
    index=id
    time=0.
    ready=false

func cycle(g):
    if count<2:return
    for i in count:
        if options[i]!=index:continue
        select(g.traffic,options[(i+1)%count])
        g.sound.cue("select")
        return

func _inside(g,a:Node3D,id:int,ops)->bool:
    if _reach<=0. or not a.visible or a.get_meta("team",1)==0 or a.get_meta("round_hp",3)<=0:return false
    var distance:=a.position.distance_squared_to(g.player.position)
    if distance>_reach*_reach:return false
    var visor:bool=preload("res://cockpit/helmet.gd").enabled(g,ops)
    if visor and ops.cfg.realism>0 and ops.sensors.sampled:
        var last=ops.sensors.read(a)
        if not last or last.stale or not (last.optical or (last.return_seen and ops.health.radar_on())):return false
    var delta:Vector3=g.camera.to_local(a.position) if visor else g.player.to_local(a.position)
    if delta.z>=0. or delta.x*delta.x+delta.y*delta.y>delta.z*delta.z*Rules.FOCUS_RADIUS*Rules.FOCUS_RADIUS:return false
    if ops:
        if _kind!=Stores.IR and not ops.enter_scan(a):return false
        if _kind==Stores.IR and Stores.linked(selected_key) and distance>HANDOVER*HANDOVER:
            if ops.health._jammed or not ops.can_track(a) or distance>ops.radar_range()*ops.radar_range():return false
    if _kind==Stores.IR and not Stores.linked(selected_key):
        var aspect:=a.basis.z.dot((g.player.position-a.position).normalized())
        var group:=selected_key/100
        if group==7 and aspect<.32:return false
        if aspect<0.:
            var gain:=.80
            if group==8 or group==15 or selected_key==1301:gain=.49
            elif group==3 or group==20:gain=.92
            var pilot=g.traffic._pilots[id]
            if pilot.speed>g.traffic.BASE_SPEED[pilot.kind]*1.05:gain+=.08
            if distance>_reach*_reach*gain*gain:return false
    if visor:return g._seen_by(g.camera,a)
    return g.can_score if a==g.nearest else g._seen_by(g.player,a)

func tick(g,dt:float):
    var ops=g.sortie.live if g.get("sortie") else null
    var key:int=ops.round_id() if ops else 902
    if selected_key!=key:
        selected_key=key
        _kind=Stores.mode(key)
        _reach=Stores.reach(key)
        select(g.traffic,-1)
    var empty:bool=(g.craft.wing and g.craft.wing.count==0) or (g.player.is_rotor() and g.comet_view and g.comet_view.remaining==0)
    count=0
    var first:=-1
    var best:=INF
    flash=maxf(0.,flash-dt)
    for i in options.size():
        if rest[i]>0.:rest[i]=maxf(0.,rest[i]-dt)
        var a:Node3D=g.traffic.bots[i]
        in_view[i]=0
        if empty or g.phase!="flight" or not _inside(g,a,i,ops):continue
        in_view[i]=1
        options[count]=i
        count+=1
        var distance:=a.position.distance_squared_to(g.player.position)
        if distance<best:
            best=distance
            first=i
    if index<0 or not in_view[index]:select(g.traffic,first)
    if index<0 or ready:return
    time=minf(time+dt,Rules.CHARGE)
    if time>=Rules.CHARGE-.00001:
        ready=true
        time=Rules.CHARGE
        g.sound.cue("chime",.78,1.42)

func begin_round_point(id:int,key:=902,nearby:=false):
    fired_key=key
    _ground_roll=_roll.randf()
    _ground_time=0.
    autonomous=Stores.mode(key)!=Stores.SEMI and (not Stores.linked(key) or nearby)
    _resume=0.
    _blind=0.
    _reply=-1.
    if id<0 or rest[id]>0.:return
    if _roll.randf()<Stores.break_chance(key):_reply=Rules.BREAK_DELAY

func _supported(g,a:Node3D)->bool:
    # The next pylon may be a different type. Check this shot against
    # the carrier, never against the next candidate list or the watch camera.
    var ops=g.sortie.live
    if ops and (ops.health._jammed or not ops.can_track(a)):return false
    if ops and ops.cfg.radar==2 and ops.tracking!=a:return false
    if index>=0 and current!=a:return false
    var d:Vector3=g.player.to_local(a.position)
    var reach:=Stores.reach(fired_key)
    if ops:reach=minf(reach,ops.radar_range())
    if d.z>=0. or d.length_squared()>reach*reach:return false
    if d.x*d.x+d.y*d.y>d.z*d.z*Rules.FOCUS_RADIUS*Rules.FOCUS_RADIUS:return false
    return g.can_score if a==g.nearest else g._seen_by(g.player,a)

func _obscured(g,a:Node3D,clip)->bool:
    # No point may be awarded through scenery. The independent camera and
    # distance scaling of the artwork must never change this visibility test.
    var delta:Vector3=a.position-clip.point
    if delta.length_squared()<.0001:return false
    if clip.facing.dot(delta.normalized())<(.46 if fired_key/100==7 else -.04):return true
    return not g.clear_view(clip.point,a.position+a.basis.y*1.8)

func broken(g,dt:float)->bool:
    var id:int=g.tag_target
    if id<0:return true
    var a:Node3D=g.traffic.bots[id]
    var clip=g.sparks.clip
    if not is_instance_valid(a) or not a.visible or a.get_meta("round_hp",0)<=0 or a.get_meta("team",1)==0:return true
    if int(a.get_meta("life",0))!=clip.life:return true
    var near_goal:bool=clip.point.distance_squared_to(a.position)<HANDOVER*HANDOVER
    if _blind>0.:
        _blind=maxf(0.,_blind-dt)
        if _blind>0.:return false
        if clip.point.distance_squared_to(a.position)<64. or _obscured(g,a,clip):return true
        clip.coasting=false
    if not autonomous:
        if not _supported(g,a):
            _resume+=dt
            clip.coasting=true
            if not (Stores.linked(fired_key) or fired_key/100==0) or _resume>GRACE:return true
            return false
        _resume=0.
        clip.coasting=false
        if Stores.linked(fired_key) and near_goal:autonomous=true
    if autonomous and _obscured(g,a,clip):return true
    if Stores.radio(fired_key) and g.get("ground_map"):
        var risk:=preload("res://sortie/awareness.gd").interference(g.ground_map,a,fired_key)
        _ground_time=move_toward(_ground_time,1. if _ground_roll<risk else 0.,dt)
        if _ground_time>.29:
            g._say("РЛ   ·   Отражение от поверхности")
            return true
    if _reply<0.:return false
    _reply-=dt
    if _reply>0.:return false
    # With delayed acquisition, a decoy belongs to the terminal phase.
    if Stores.linked(fired_key) and not autonomous:
        _reply=0.
        return false
    _reply=-1.
    var rival=g.traffic._pilots[id]
    if rival.get("patrol") and not rival.patrol.consume(fired_key):return false
    rest[id]=Rules.BREAK_REST
    flash=.82
    reply_actor=a
    if g.get("sortie") and g.sortie.live:
        var book=g.sortie.live.logbook
        book.add("Выпуск · "+("Диполи" if Stores.radio(fired_key) else "ЛТЦ"),book.BATTLE,-1,Vector3.ZERO,id)
    if fired_key==401:
        _blind=.34
        clip.coasting=true
        return false
    if index==id:select(g.traffic,-1)
    g._say("Диполи  ·  Захват потерян" if Stores.radio(fired_key) else "Ловушки  ·  Захват потерян")
    return true

func channel()->String:
    if _blind>0.:return "ПОВТОРНЫЙ ПОИСК"
    if _resume>0.:return "ВЕРНИ ЦЕЛЬ В ПРИЦЕЛ"
    if not autonomous:return "ПЕРЕДАЧА ДАННЫХ" if Stores.linked(fired_key) else "ПОДСВЕТКА РЛС"
    return "АРЛ  ·  АВТОНОМНО" if Stores.radio(fired_key) else "ИК  ·  АВТОНОМНО"

func leave(traffic,i:int):
    rest[i]=0.
    in_view[i]=0
    if reply_actor==traffic.bots[i]:
        reply_actor=null
        flash=0.
    if i==index:select(traffic,-1)
