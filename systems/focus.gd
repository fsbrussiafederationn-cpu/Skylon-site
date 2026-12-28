extends RefCounted
## Only operates on the finite list of scoreable actors in a solo round.
## A contact may be selected without a ready point, including while spectating.
const Rules=preload("res://systems/match_rules.gd")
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

func _inside(g,a:Node3D)->bool:
    if not a.visible or a.get_meta("team",1)==0 or a.get_meta("round_hp",3)<=0:return false
    var ops=g.sortie.live if g.get("sortie") else null
    if ops and not ops.enter_scan(a):return false
    var visor:bool=ops!=null and ops.cfg.visor>0 and g.distance_mode<=2
    var delta:Vector3=g.camera.to_local(a.position) if visor else g.player.to_local(a.position)
    if delta.z>=0. or delta.length_squared()>Rules.TAG_RANGE*Rules.TAG_RANGE:return false
    if Vector2(delta.x,delta.y).length()>-delta.z*Rules.FOCUS_RADIUS:return false
    if visor:return g._seen_by(g.camera,a)
    return g.can_score if a==g.nearest else g._seen_by(g.player,a)

func tick(g,dt:float):
    count=0
    var first:=-1
    var best:=INF
    flash=maxf(0.,flash-dt)
    for i in options.size():
        if rest[i]>0.:rest[i]=maxf(0.,rest[i]-dt)
        var a:Node3D=g.traffic.bots[i]
        in_view[i]=0
        if g.phase!="flight" or not _inside(g,a):continue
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

func begin_round_point(id:int):
    _reply=-1.
    if id<0 or rest[id]>0.:return
    if _roll.randf()<Rules.BREAK_CHANCE:_reply=Rules.BREAK_DELAY

func broken(g,dt:float)->bool:
    var id:int=g.tag_target
    var ops=g.sortie.live if g.get("sortie") else null
    if ops and ops.fired_type==1:
        if id<0 or not is_instance_valid(g.traffic.bots[id]) or not g.traffic.bots[id].visible:return true
        if not ops.radar_show(g.traffic.bots[id]) or g.traffic.bots[id].position.distance_to(g.player.position)>Rules.TAG_RANGE:return true
    elif id<0 or not in_view[id]:return true
    if _reply<0.:return false
    _reply-=dt
    if _reply>0.:return false
    rest[id]=Rules.BREAK_REST
    flash=.82
    reply_actor=g.traffic.bots[id]
    select(g.traffic,-1)
    g._say("Диполи  ·  Захват потерян" if ops and ops.fired_type==1 else "Ловушки  ·  Захват потерян")
    return true

func leave(traffic,i:int):
    rest[i]=0.
    in_view[i]=0
    if reply_actor==traffic.bots[i]:
        reply_actor=null
        flash=0.
    if i==index:select(traffic,-1)
