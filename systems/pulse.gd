extends Node3D
## Single-player arcade shots. The legacy action id "pulse" belongs to saved
## layouts, including the three custom touch profiles.
const Pop=preload("res://systems/burst_audio.gd")
const Stock=preload("res://systems/stock.gd")
const GAP:=Stock.GAP
var stock=Stock.new()
var _query:=PhysicsRayQueryParameters3D.new()
const Rules=preload("res://systems/match_rules.gd")
const GAME_STEP:=Rules.PULSE_SPEED
const LIFE:=Rules.PULSE_RANGE/GAME_STEP
const TONES:=[1.,.972,1.041,.99,1.012]
const SOCKETS:=[Vector3(1.48,2.1,-6.8),Vector3(-1.55,2.15,-7.),Vector3(.84,1.58,-4.1)]
const INK:=Color("ffba62")
const CORE:=Color("fff1c4")
const HP:=3
class Shot:
    var pos:Vector3
    var axis:Vector3
    var age:=0.
    var alive:=false
    var show_tracer:=true

var _game
var belt:=0
var _shots:Array[Shot]=[]
var _players:Array[AudioStreamPlayer]=[]
var _ink:=ImmediateMesh.new()
var _mat:=StandardMaterial3D.new()
var _visual:=MeshInstance3D.new()
class Puff:
    var age:=0.
    var point:=Vector3.ZERO
    var big:=false
    var actor:Node3D
var _sparks:Array[Puff]=[]
var _puffs:Array[Puff]=[]
var _next:=0
var _pending:=false
var _gap:=0.
var _spark:=0.
var _count:=0
var held:=false
# A short thumb drag trims the arcade gun without disturbing flight or
# free look. Never use the selected opponent or the missile camera as aim.
var trim:=Vector2.ZERO
var _wanted:=Vector2.ZERO
const ARC:=.185

func aim(request:Vector2):
    _wanted=request.limit_length()
    if request==Vector2.ZERO:trim=Vector2.ZERO

func relax():
    _pending=false
    held=false
    aim(Vector2.ZERO)

func direction()->Vector3:
    return _game.player.basis*Vector3(trim.x*ARC,-trim.y*ARC,-1.).normalized()

var hit_flash:=0.

func setup(g):
    _game=g
    stock.configure(g.vehicle_id())
    name="ArcadeShots"
    for j in 16:_shots.append(Shot.new())
    for j in 10:_sparks.append(Puff.new())
    _visual.mesh=_ink
    _visual.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    _visual.gi_mode=GeometryInstance3D.GI_MODE_DISABLED
    _visual.physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
    _mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
    _mat.vertex_color_use_as_albedo=true
    _mat.vertex_color_is_srgb=true
    _mat.cull_mode=BaseMaterial3D.CULL_DISABLED
    _mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
    add_child(_visual)
    var sample:=Pop.build()
    for i in 2:
        var channel:=AudioStreamPlayer.new()
        channel.stream=sample
        if is_instance_valid(g.sound) and g.sound._buses.size()>5:channel.bus=g.sound._buses[5]
        channel.volume_linear=.41
        add_child(channel)
        _players.append(channel)
    _visual.hide()
    set_process(false)

func _suspended()->bool:
    return _game.paused or _game.phase!="flight" or not is_visible_in_tree()

func tap():
    # Keep a press that began and ended between two game ticks.
    if not _suspended() and not stock.locked and stock.remaining>0:
        _pending=true
        set_process(true)

func _process(_dt):
    if _suspended():
        relax()
        for voice in _players:voice.stop()
        if _game.phase!="flight":
            for shot in _shots:shot.alive=false
            _puffs.clear()
            _spark=0.
            hit_flash=0.
            _gap=0.
            _visual.hide()
        set_process(false)

func _socket()->Vector3:
    return _game.player.transform*SOCKETS[_game.kind]

func turret_at()->Vector3:
    return _game.player.transform*Vector3(0.,4.56,-5.7)

func turret(axis:Vector3):
    if _suspended() or stock.locked or stock.remaining<=0:return
    _fire(axis)
    set_process(true)

func _fire(extra:=Vector3.ZERO):
    for shot in _shots:
        if shot.alive:continue
        if not stock.take():return
        shot.alive=true
        shot.pos=_socket() if extra==Vector3.ZERO else turret_at()
        shot.axis=direction() if extra==Vector3.ZERO else extra
        shot.show_tracer=belt==1 or (belt==0 and _count%2==0)
        shot.age=0.
        var voice:=_players[_count%2]
        voice.pitch_scale=TONES[_count%TONES.size()]
        voice.play()
        _count+=1
        _spark=.045
        break

func spark(at:Vector3,big:=false,actor:Node3D=null):
    var fx:=_sparks[_next]
    _next=(_next+1)%_sparks.size()
    fx.actor=actor
    fx.point=actor.to_local(at) if actor else at
    fx.big=big
    fx.age=0.
    if fx not in _puffs:_puffs.append(fx)

func _advance(shot:Shot,dt:float):
    var start:=shot.pos
    var finish:=start+shot.axis*GAME_STEP*minf(dt,LIFE-shot.age)
    var wall:=false
    var space:PhysicsDirectSpaceState3D=_game.world.get_world_3d().direct_space_state
    _query.from=start
    _query.to=finish
    var hit:=space.intersect_ray(_query)
    if not hit.is_empty():
        finish=hit.position
        wall=true
    elif finish.y<=_game._ground(finish):
        finish.y=_game._ground(finish)
        wall=true
    var target:Node3D
    var spot:=finish
    var best:=INF
    # Only the match's arcade bots have hitboxes. Scenery aircraft never score.
    if not _game.free_flight and is_instance_valid(_game.traffic):
        for bot:Node3D in _game.traffic.bots:
            if not bot.is_visible_in_tree() or bot.is_queued_for_deletion():continue
            if bot.get_meta("team",1)==0 or bot.get_meta("round_hp",HP)<=0:continue
            var point:=bot.position+bot.basis.y*1.9
            if point.distance_squared_to(start)>6400.:continue
            var at:=Geometry3D.get_closest_point_to_segment(point,start,finish)
            var distance:=start.distance_squared_to(at)
            if distance>=best or at.distance_squared_to(point)>196.:continue
            if wall and (point-finish).dot(shot.axis)>0.:continue
            target=bot
            spot=at
            best=distance
    shot.age+=dt
    shot.pos=finish
    shot.alive=not wall and not target and shot.age<LIFE
    if target:
        hit_flash=.22
        var left:=int(target.get_meta("round_hp",HP))-1
        target.set_meta("round_hp",left)
        target.set_meta("round_health",maxi(0,100-(HP-left)*36))
        spot=_game.air_effects.marks.contact(target,spot,left<=1)
        if _game.traffic.has_method("strike"):_game.traffic.strike(target,spot)
        spark(spot,left<=0,target)
        if left<=0:_game.bot_out(target)
    elif _game.get("sector") and _game.sector.trace(start,finish,false):shot.alive=false
    elif _parked(start,finish):shot.alive=false
    elif wall:spark(finish)

func _parked(a:Vector3,b:Vector3)->bool:
    if minf(a.y,b.y)>5. or not is_instance_valid(_game.region_world):return false
    var ramp=_game.region_world.ramp
    if not is_instance_valid(ramp) or not ramp.destructible:return false
    var i:int=ramp.contact(a,b)
    if not ramp.remove_at(i):return false
    _game.air_effects.burst(ramp.places[i]+Vector3.UP*2.,Vector3.ZERO,i)
    return true

func tick(dt:float,pressed:bool):
    if not _game.paused and _game.phase in ["flight","runway"]:
        stock.advance(dt)
    if _suspended():
        _process(0.)
        return
    held=pressed and not stock.locked and stock.remaining>0
    _gap=maxf(0.,_gap-dt)
    _spark=maxf(0.,_spark-dt)
    hit_flash=maxf(0.,hit_flash-dt)
    trim=trim.lerp(_wanted,1.-exp(-dt*39.))
    if stock.locked or stock.remaining==0:_pending=false
    # Keep one fast tap until the next round is available, even when
    # that tap fell entirely between two simulation ticks.
    if (held or _pending) and _gap<.00001 and not stock.locked and stock.remaining>0:
        _pending=false
        _fire()
        _gap=GAP
        if stock.locked or stock.remaining==0:held=false
    var active:=false
    for shot in _shots:
        if not shot.alive:continue
        _advance(shot,dt)
        if _game.phase=="end":
            _process(0.)
            return
        if shot.alive:active=true
    for i in range(_puffs.size()-1,-1,-1):
        var fx:=_puffs[i]
        fx.age+=dt
        if fx.age>(.52 if fx.big else .18):_puffs.remove_at(i)
    active=active or not _puffs.is_empty() or _spark>0. or _game.rivals!=null and _game.rivals.busy
    set_process(active or held or _gap>0. or hit_flash>0.)
    _visual.visible=active
    if active:_draw_batch()

var _open:=false
func _stroke(a:Vector3,b:Vector3,w:Vector3,col:Color):
    if not _open:
        _ink.surface_begin(Mesh.PRIMITIVE_TRIANGLES,_mat)
        _open=true
    _ink.surface_set_color(col)
    _ink.surface_add_vertex(a-w)
    _ink.surface_add_vertex(b-w)
    _ink.surface_add_vertex(b+w)
    _ink.surface_add_vertex(b+w)
    _ink.surface_add_vertex(a+w)
    _ink.surface_add_vertex(a-w)

func _draw_batch():
    _ink.clear_surfaces()
    _open=false
    var cam:Camera3D=_game.camera
    var x:=cam.basis.x
    var y:=cam.basis.y
    if _game.rivals and _game.rivals.busy:_game.rivals.draw(self,cam.basis)
    for shot in _shots:
        if not shot.alive or not shot.show_tracer:continue
        var p:=shot.pos
        var scale:=maxf(.13,cam.position.distance_to(p)*.0023)
        var side:=shot.axis.cross(p-cam.position).normalized()
        if side.length_squared()<.2:side=x
        var tail:=p-shot.axis*minf(43.,shot.age*GAME_STEP)
        _stroke(tail,p,side*scale*2.7,Color(INK,.34))
        _stroke(tail,p,side*scale,CORE)
        _stroke(p-x*scale,p+x*scale,y*scale,CORE)
    var reduced:bool=_game.up.has("mobile") and _game.up.mobile.prefs.get("reduced",false)
    if _spark>0. and not reduced:
        var p:=_socket()
        var axis:Vector3=direction()
        _stroke(p,p+axis*2.5,y*.2,Color(INK,.83))
        _stroke(p,p+axis*1.6,x*.115,CORE)
    for fx in _puffs:
        var p:=fx.actor.to_global(fx.point) if is_instance_valid(fx.actor) else fx.point
        var age:float=fx.age/(.52 if fx.big else .18)
        var radius:float=(16. if fx.big else 1.7)+.003*cam.position.distance_to(p)
        var fade:float=(1.-age)*(.48 if reduced else 1.)
        for k in (14 if fx.big else 6):
            var ray:=x*cos(2.4*k)+y*sin(2.4*k)
            var w:=y*cos(2.4*k)-x*sin(2.4*k)
            var tip:=ray*radius*(.6+.19*(k%5))*sqrt(age)
            _stroke(p+tip*.22,p+tip,w*radius*.07,Color(INK if k%2 else CORE,fade))
    if _open:_ink.surface_end()
    else:_visual.visible=false
    _open=false

func prime(enabled:bool):
    if enabled:
        _ink.clear_surfaces()
        _open=false
        var c:Camera3D=_game.camera
        var pt:=c.position-c.basis.z*4.
        _stroke(pt,pt+c.basis.x,c.basis.y*.01,Color(CORE,0.))
        _ink.surface_end()
        _open=false
    _visual.visible=enabled
