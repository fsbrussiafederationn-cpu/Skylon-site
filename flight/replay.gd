extends "res://flight/hud.gd"
## Local flight replay. Samples contain numeric state only, never scene or media
## references. The viewer drives a second airframe, not the live simulation.
signal closed

const Playback=preload("res://flight/replay_effects.gd")
const Tracks=preload("res://flight/recorded_tracks.gd")
const Film=preload("res://sortie/film.gd")
const Modern=preload("res://sortie/airframe.gd")
const RATES:=[.25,.5,1.,1.5,2.]
const CAMERAS:=["Запись","Слева","Справа","Сверху","Орбита"]

class Frame:
    var t:=0.
    var pose:Transform3D
    var view:Transform3D
    var lens:float
    var speed:float
    var altitude:float
    var stick:Vector2
    var pedal:float
    var gear:float
    var flap:float
    var power:float
    var pitch:float
    var air:bool
    var phase:String
    var stalled:bool
    var acro:bool
    var score:int
    var gates:int
    var marker:=""
    var flags:=PackedInt32Array()
    var traffic:Array[Transform3D]=[]
    var hot:=PackedVector3Array()
    var remote:=PackedVector3Array()
    var objects:=PackedVector3Array()
    var field:=PackedVector3Array()
    var fragments:=PackedVector3Array()
    var legs:=Vector3.ZERO
    # Slot 21 was reserved (integer 1) in the original PZREC2 format.
    # Record phase and speed so stills, reverse seeks and cuts are repeatable.
    var spin:=Vector2.ZERO
    func serialize()->Array:
        return [t,pose,view,lens,speed,altitude,stick,pedal,gear,flap,power,pitch,air,phase,stalled,acro,score,gates,marker,legs,traffic,spin if spin!=Vector2.ZERO else 1]

    static func parse(row:Array)->Frame:
        var f:=Frame.new(null,0.)
        f.t=row[0]
        f.pose=row[1]
        f.view=row[2]
        f.lens=row[3]
        f.speed=row[4]
        f.altitude=row[5]
        f.stick=row[6]
        f.pedal=row[7]
        f.gear=row[8]
        f.flap=row[9]
        f.power=row[10]
        f.pitch=row[11]
        f.air=row[12]
        f.phase=row[13]
        f.stalled=row[14]
        f.acro=row[15]
        f.score=row[16]
        f.gates=row[17]
        f.marker=row[18]
        f.legs=row[19]
        f.traffic.assign(row[20])
        if row[21] is Vector2:f.spin=row[21]
        return f

    func _init(g,time_s:float,record_effects:=true):
        if g==null:return
        var p=g.player
        t=time_s
        pose=p.transform
        view=g.camera.transform
        lens=g.camera.fov
        speed=p.instrument_speed()
        altitude=g.altitude
        stick=g.sticks
        pedal=g.pedals
        gear=p.gear
        flap=p.flap
        power=p.engine
        var craft=g.get("craft")
        if is_instance_valid(craft) and is_instance_valid(craft.get("_fleet_model")):
            var rig=craft._fleet_model
            if Fleet.rotor(craft.model_id):spin=Vector2(rig._rotation,rig._spin)
            elif rig is Modern:
                match rig.frame:
                    13:spin=Vector2(rig.sweep,rig.hook.rotation.x if rig.hook else 0.)
                    14:spin=Vector2(rig.vector,0.)
                    _:spin=Vector2(rig._spin,8.+27.*power)
            else:spin=Vector2(rig._angle,rig.speed)
        pitch=p.pitch
        air=p.airborne
        phase=g.phase
        stalled=p.stalled
        acro=p.acro
        score=g.score
        gates=g.trial.passed if is_instance_valid(g.trial) else 0
        if is_instance_valid(g.get("dynamics")) and g.dynamics.get("legs") is Vector3:legs=g.dynamics.legs
        flags=Film.capture(g)
        if record_effects:Playback.record(g,self)
        if is_instance_valid(g.traffic):
            for bot in g.traffic.bots:traffic.append(bot.transform)
        elif g.get("sortie") and g.sortie.live and g.sortie.live.rescue:
            traffic.append(g.sortie.live.rescue.mate.transform)
        elif is_instance_valid(g.get("formation")) and g.formation._started:
            for wing in g.formation.members:traffic.append(wing.transform)
        elif is_instance_valid(g.trial) and g.trial.has_meta("opponents"):
            for rival in g.trial.get_meta("opponents"):traffic.append(rival.transform)

    func transition(before:Frame) -> String:
        if before==null:return ""
        if gates>before.gates:return "Ворота %d"%gates
        if score>before.score:return "Очко %d"%score
        if before.phase=="taxi" and phase!="taxi":return "На полосе"
        if air!=before.air:return "Взлёт" if air else "Посадка"
        if acro and not before.acro:return "Пилотаж"
        if stalled and not before.stalled:return "Сваливание"
        if gear>=.99 and before.gear<.99:return "Шасси выпущены"
        if gear<.01 and before.gear>=.01:return "Шасси убраны"
        if flap>=.99 and before.flap<.99:return "Закрылки выпущены"
        if flap<.01 and before.flap>=.01:return "Закрылки убраны"
        return ""

class Recorder:
    const RATE:=15
    const LIMIT:=RATE*45+1
    var ring:Array[Frame]=[]
    var cursor:=0
    var now:=0.
    var next_sample:=0.
    var _last_stamp:=0
    func begin(g):
        ring.clear()
        _last_stamp=0
        cursor=0
        now=0.
        next_sample=1./RATE
        _push(Frame.new(g,0.))

    func tick(g,dt:float):
        if not is_instance_valid(g.player) or not is_instance_valid(g.camera):return
        now+=maxf(0.,dt)
        if dt>0. and now+.00001<next_sample:return
        next_sample=(floorf(now*RATE+.00001)+1.)/RATE
        var f:=Frame.new(g,now)
        if g.get("sortie") and g.sortie.live:
            var book=g.sortie.live.logbook
            if book._id!=_last_stamp and book.events.size():
                var change:Dictionary=book.events.back()
                f.marker=change.title
                _last_stamp=book._id
        _push(f)

    func _push(f:Frame):
        if not ring.is_empty():
            var previous:Frame=ring[posmod(cursor-1,ring.size())]
            if f.marker=="":f.marker=f.transition(previous)
            if is_equal_approx(previous.t,f.t):
                if f.marker=="":f.marker=previous.marker
                ring[posmod(cursor-1,ring.size())]=f
                return
        if ring.size()<LIMIT:ring.append(f)
        else:ring[cursor]=f
        cursor=(cursor+1)%LIMIT

    func clip(g) -> Array[Frame]:
        var out:Array[Frame]=[]
        var start:=0 if ring.size()<LIMIT else cursor
        for i in ring.size():out.append(ring[(i+start)%LIMIT])
        if out.is_empty() or now>out.back().t+.001:
            var final:=Frame.new(g,now)
            if not out.is_empty():final.marker=final.transition(out.back())
            out.append(final)
        return out

var frames:Array[Frame]=[]
var elapsed:=0.
var duration:=0.
var rate:=2
var playing:=true
var looping:=false
var clean:=false
var view_mode:=0
var orbit:=Vector2(-.65,.24)
var zoom:=1.
var _subject:Node3D
var _model
var _saved:Frame
var _visibility:Dictionary={}
var _climate_on:=false
var _saved_interpolation:Dictionary={}
var _zones:Dictionary={}
var _finger:=-88
var _drag:=""
var _last:=Vector2.ZERO
var _events:Array[Frame]=[]
var _speed:=0.
var _height:=0.
var _power:=0.
var _bank:=0.
var _restored:=true
var _altitude_trace:=PackedVector2Array()

const Library=preload("res://traffic/library.gd")
const Profiles=preload("res://career/profiles.gd")
const Model=preload("res://planes/aircraft.gd")
const Edits:=[["trimA","A"],["trimB","B"],["mark","Закладка"],["actor","Борт"],["cut","Склейка"],["mix","Монтаж"],["photo","Фото"],["inputs","Стики"],["save","Сохранить"]]
var archive:Dictionary={}
var review_region:=0
var review_kind:=0
var _review_cam:Camera3D
var _review_world:Node3D
var _review_surface:SubViewport
var _actors:Array=[]
var _actors_info:Array=[]
var _has_live_traffic:=false
var _focus:=-1
var _film
var _effects:Playback
var _album_start:=-1.
var _cuts:Array=[]
var _in:=0.
var _out:=0.
var _play_cuts:=false
var _tools:=false
var _show_input:=false
var _input_stick:=Vector2.ZERO
var _input_pedal:=0.
var _review_note:=""
var _review_note_t:=0.
var _label:LineEdit
var _at_index:=-1
var _wind:AudioStreamPlayer
var _motor:AudioStreamPlayer
var _stand:=Vector3.ZERO
var _photo_note:=""
var _photo_hold:=0.
var _auto_reel:=false
const Smoke=preload("res://traffic/smoke.gd")
var _ribbon:Smoke
var _colors:Array=[]
var _last_smoke_frame:=-1
var _last_eye:=Vector3.ZERO

func _ready():
    super()
    mouse_filter=Control.MOUSE_FILTER_STOP
    if not archive.is_empty():
        _reopen()
        return
    frames=game.recorder.clip(game)
    _sync_options()
    _saved=Frame.new(game,0.,false)
    _restored=false
    review_kind=game.vehicle_id() if game.has_method("vehicle_id") else game.kind
    review_region=game.get("region") if game.get("region")!=null else 0
    _review_world=game.world
    _review_cam=game.camera
    _review_surface=game.get("surface")
    duration=frames.back().t-frames.front().t
    _out=duration
    for f in frames:
        if f.marker!="":_events.append(f)
    _trace()
    _hide_world_item(game.player)
    _hide_world_item(game.sparks)
    if game.get("sortie") and game.sortie.live:
        _hide_world_item(game.sortie.live)
        _hide_world_item(game.get("sector"))
        _hide_world_item(game.get("pace"))
    # Live gate colours and the ghost pacer refer to the current frame.
    _hide_world_item(game.trial)
    for key in ["formation","director","arena","pulses","scenery","dynamics","air_effects","comet_view"]:
        if is_instance_valid(game.get(key)):_hide_world_item(game.get(key))
    if is_instance_valid(game.traffic) and is_instance_valid(game.traffic.get("civil")):_hide_world_item(game.traffic.civil)
    if is_instance_valid(game.climate):
        _climate_on=game.climate.is_processing()
        game.climate.set_process(false)
        _hide_world_item(game.climate.get("_rain"))
    _disable_interpolation(game.camera)
    if is_instance_valid(game.traffic):
        _has_live_traffic=frames[0].flags.is_empty()
        if not _has_live_traffic:_hide_world_item(game.traffic)
        for bot in game.traffic.bots:
            if _has_live_traffic:
                _disable_interpolation(bot)
                _actors.append(bot)
            _actors_info.append([bot.get_meta("vehicle_id",bot.get_meta("kind",0)),bot.get_meta("callsign",str(_actors.size()))])
    elif game.get("sortie") and game.sortie.live and game.sortie.live.rescue:
        _actors_info.append([11,"Борт 27"])
    elif is_instance_valid(game.get("formation")):
        for bot in game.formation.members:_actors_info.append([game.kind,bot.get_meta("callsign","Борт")])
    elif is_instance_valid(game.trial) and game.trial.has_meta("opponents"):
        for bot in game.trial.get_meta("opponents"):_actors_info.append([game.kind,bot.get_meta("callsign","Гонщик")])
    if not _has_live_traffic:_spawn_actors()
    if game.get("up") and game.up.get("races") and game.up.races.team:
        var prefs:Dictionary=game.up.races.prefs
        if prefs.get("smoke",true):_colors=prefs.colors.duplicate()
    _start_audio()
    _subject=Node3D.new()
    _subject.name="ReplayAircraft"
    _subject.physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
    game.world.add_child(_subject)
    _model=game.craft.get_script().new()
    _subject.add_child(_model)
    _model.setup(review_kind)
    _model.set_quality(game.quality)
    if game.get("career"):game.career.decorate(game,_model)
    _bind_film()
    _layout()
    playing=duration>.01
    seek(0.)

func _bind_film():
    if Playback.has_effects(frames):
        _effects=Playback.new()
        _review_world.add_child(_effects)
        var quiet:bool=game.get("up")!=null and game.up.has("mobile") and game.up.mobile.prefs.get("reduced",false)
        _effects.setup(frames,review_region,quiet)
    if not frames.is_empty() and not frames[0].flags.is_empty() and _model is Model:
        _film=Film.new()
        _film.setup(_model,_actors,frames)

func event_view(when:float,actor:int):
    _focus=actor if actor>=0 and actor<_actors.size() else -1
    view_mode=2
    rate=1
    _album_start=clampf(when-frames[0].t,0.,duration)
    _layout()
    seek(maxf(0.,_album_start-1.6))
    playing=duration>.01

func _hide_world_item(node):
    if is_instance_valid(node) and node is Node3D:
        _visibility[node]=node.visible
        node.hide()

func _disable_interpolation(node:Node3D):
    _saved_interpolation[node]=node.physics_interpolation_mode
    node.physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF

func _physics_process(_dt:float):
    pass

func _process(dt:float):
    if _restored:return
    if _review_note_t>0.:
        _review_note_t-=dt
        if _review_note_t<=0.:queue_redraw()
    _audio_levels()
    if not playing:
        if _photo_note!="":
            _photo_hold+=dt
            if _photo_hold>.9:back()
        return
    var t:float=elapsed+dt*RATES[rate]
    if t>=duration:
        if looping and duration>.01:t=fmod(t,duration)
        else:playing=false
    seek(t)

func _index(t:float) -> int:
    var lo:=0
    var hi:=frames.size()
    var target:float=frames[0].t+t+.000001
    while lo+1<hi:
        var mid:=(lo+hi)>>1
        if frames[mid].t<=target:lo=mid
        else:hi=mid
    return lo

func seek(t:float):
    if _restored:return
    elapsed=clampf(t,0.,duration)
    var i:=_index(elapsed)
    var a:=frames[i]
    var b:=frames[mini(i+1,frames.size()-1)]
    var w:=clampf((elapsed+frames[0].t-a.t)/maxf(.000001,b.t-a.t),0.,1.)
    # Do not glide through terrain on a discontinuity such as Skip taxi.
    if a.pose.origin.distance_squared_to(b.pose.origin)>6400.:w=0.
    if _play_cuts:_apply_cut()
    _input_stick=a.stick.lerp(b.stick,w)
    _input_pedal=lerpf(a.pedal,b.pedal,w)
    var body:=a.pose.interpolate_with(b.pose,w)
    _subject.transform=body
    _speed=lerpf(a.speed,b.speed,w)
    _height=lerpf(a.altitude,b.altitude,w)
    _power=lerpf(a.power,b.power,w)
    _bank=rad_to_deg(atan2(-body.basis.x.y,body.basis.y.y))
    _model.controls(a.stick.lerp(b.stick,w),lerpf(a.pedal,b.pedal,w),lerpf(a.flap,b.flap,w),lerpf(a.gear,b.gear,w))
    if _model is Model:preload("res://physics/suspension.gd").pose(_model,a.legs.lerp(b.legs,w))
    _model.ground_pose(_speed,a.air,lerpf(a.pitch,b.pitch,w))
    if review_kind>=3 and is_instance_valid(_model.get("_fleet_model")):
        var rig=_model._fleet_model
        var shaft:=lerpf(a.spin.y,b.spin.y,w)
        if Fleet.rotor(review_kind):
            # The tail and main rotor phases coincide once every four turns.
            rig._rotation=4.*lerp_angle(a.spin.x*.25,b.spin.x*.25,w)
            rig._spin=shaft
        elif rig is Modern:
            match rig.frame:
                13:
                    rig.sweep=clampf(lerpf(a.spin.x,b.spin.x,w),0.,1.)
                    if rig.hook:rig.hook.rotation.x=clampf(shaft,0.,.721)
                14:rig.vector=clampf(lerpf(a.spin.x,b.spin.x,w),0.,1.)
                _:
                    var phase:=a.spin.x+(b.t-a.t)*.5*(a.spin.y+b.spin.y)
                    rig._spin=lerpf(a.spin.x,phase+angle_difference(phase,b.spin.x),w)
        else:
            # At 15 samples/s the fastest prop can exceed half a turn.
            # Resolve wrapping by comparing to expected signed travel.
            var expected:float=a.spin.x-(b.t-a.t)*.5*(a.spin.y+b.spin.y)
            rig._angle=lerpf(a.spin.x,expected+angle_difference(expected,b.spin.x),w)
            rig.speed=shaft
    _model.animate(0.,_power)
    if is_instance_valid(_model.get("_prop")):_model._prop.rotation.z=elapsed*(4.+_power*33.)
    for j in _actors.size():
        if j>=a.traffic.size():
            _actors[j].hide()
            continue
        if not _has_live_traffic and not _film:_actors[j].show()
        var ta:=a.traffic[j]
        var tb:=b.traffic[j] if j<b.traffic.size() else ta
        _actors[j].transform=ta.interpolate_with(tb,w) if ta.origin.distance_squared_to(tb.origin)<6400. else ta
    if _film:_film.seek(a.flags)
    var cam:Camera3D=_review_cam
    if _focus>=0 and _focus<_actors.size() and _actors[_focus].visible:
        body=_actors[_focus].transform
    if _photo_note!="":
        var distance:=_stand.distance_to(body.origin)
        cam.look_at_from_position(_stand,body.origin,Vector3.UP)
        cam.fov=clampf(5100./maxf(1.,distance),4.,52.)
    elif view_mode==0 and _focus<0:
        cam.transform=a.view.interpolate_with(b.view,w)
        cam.fov=lerpf(a.lens,b.lens,w)
    else:
        var size_factor:=.75 if review_kind==2 else 1.
        if review_kind>=3 and _focus<0:size_factor=clampf(maxf(Fleet.SPAN[review_kind],Fleet.LENGTH[review_kind])/17.,.62,1.14)
        var target:=body.origin+body.basis.y*1.95
        var offset:=Vector3(26.,5.,8.)
        if view_mode==0:offset=Vector3(0.,6.,31.)
        if view_mode==1:offset.x*=-1.
        if view_mode==3:offset=Vector3(0.,48.,.25)
        if view_mode==4:
            offset=Vector3(0,0,31.).rotated(Vector3.RIGHT,-orbit.y).rotated(Vector3.UP,orbit.x)
        var eye:=target+body.basis*offset*size_factor*zoom
        var floor_level:float=game._ground(eye) if archive.is_empty() else _review_world.get_node("Terrain").ground_height(eye.x,eye.z)
        eye.y=maxf(eye.y,floor_level+1.2)
        var up:Vector3=-body.basis.z if view_mode==3 else body.basis.y
        var line:=target-eye
        if absf(line.normalized().dot(up))>.997:up=body.basis.x
        if line.length_squared()>.01:
            cam.look_at_from_position(eye,target,up)
        cam.fov=54.
    if _effects:_effects.seek(frames,i,w,cam,_film)
    if not _colors.is_empty():_trails(i,cam.position)
    queue_redraw()

func _trails(index:int,eye:Vector3):
    if index==_last_smoke_frame and eye.distance_squared_to(_last_eye)<1.:return
    _last_smoke_frame=index
    _last_eye=eye
    if not _ribbon:
        _ribbon=Smoke.new()
        _review_world.add_child(_ribbon)
    var tails:=[]
    for j in 5:
        var path:=PackedVector3Array()
        for k in range(maxi(0,index-37),index+1):
            var sample:=frames[k]
            if j>sample.traffic.size():continue
            var t:=sample.pose if j==0 else sample.traffic[j-1]
            var base:Vector3=t*Vector3(0.,1.7,6.)
            if not path.is_empty() and path[-1].distance_squared_to(base)>6400.:path.clear()
            path.append(base)
        tails.append(path)
    _ribbon.paint(tails,_colors,eye)

func _restore():
    if _restored:return
    _restored=true
    for stream in [_motor,_wind]:
        if is_instance_valid(stream):stream.stop()
    if is_instance_valid(_ribbon):_ribbon.queue_free()
    if is_instance_valid(_effects):
        _effects.hide()
        _effects.queue_free()
    if is_instance_valid(_subject):
        _subject.hide()
        _subject.queue_free()
    for actor in _actors:
        if is_instance_valid(actor) and not _has_live_traffic:actor.queue_free()
    if not archive.is_empty():return
    if is_instance_valid(game.camera):
        game.camera.transform=_saved.view
        game.camera.fov=_saved.lens
    if is_instance_valid(game.traffic):
        for i in mini(_saved.traffic.size(),game.traffic.bots.size()):
            game.traffic.bots[i].transform=_saved.traffic[i]
    if is_instance_valid(game.climate):game.climate.set_process(_climate_on)
    for node in _visibility:
        if is_instance_valid(node):node.visible=_visibility[node]
    for node in _saved_interpolation:
        if is_instance_valid(node):
            node.physics_interpolation_mode=_saved_interpolation[node]
            node.reset_physics_interpolation()

func _exit_tree():
    _restore()

func back():
    if is_queued_for_deletion():return
    _restore()
    queue_free()
    closed.emit()

func _layout():
    _build_defaults()
    var a:=_area.position
    var b:=_area.end
    _zones={"close":Rect2(b.x-152.,a.y,152.,58.),"seek":Rect2(a.x+14.,b.y-118.,_area.size.x-28.,52.)}
    var row:=[["previous",68],["play",128],["next",68],["speed",106],["loop",125],["event",154],["view",180],["zoom",92],["clean",106]]
    var scale_x:=minf(1.,_area.size.x/1091.)
    var x:=_area.get_center().x-545.5*scale_x
    for item in row:
        _zones[item[0]]=Rect2(x,b.y-59.,item[1]*scale_x,59.)
        x+=(item[1]+8.)*scale_x
    _zones.edit=Rect2(b.x-152.,a.y+68.,152.,50.)
    if not _actors.is_empty() or not _actors_info.is_empty():_zones.pilot=Rect2(a.x,a.y+68.,218.,50.)
    if _album_start>=0.:_zones.incident=Rect2(a.x+226.,a.y+68.,159.,50.)
    if _tools:
        var w:=minf(125.,(_area.size.x-8.*8)/9.)
        var p:=_area.get_center().x-(9.*w+64.)*.5
        for opt in Edits:
            _zones[opt[0]]=Rect2(p,b.y-220.,w,55.)
            p+=w+8.
    _trace()
    queue_redraw()

func _trace():
    _altitude_trace.clear()
    if frames.size()<3 or duration<.01:return
    var lo:=INF
    var hi:=-INF
    for f in frames:
        lo=minf(lo,f.altitude)
        hi=maxf(hi,f.altitude)
    if hi-lo<3.:return
    var r:Rect2=_zones.seek
    for f in frames:
        var x:float=r.position.x+r.size.x*(f.t-frames.front().t)/duration
        var y:=r.get_center().y-4.-19.*(f.altitude-lo)/(hi-lo)
        _altitude_trace.append(Vector2(x,y))

func _notification(what:int):
    if what==NOTIFICATION_APPLICATION_FOCUS_OUT:
        _finger=-88
        _drag=""
        playing=false
        queue_redraw()

func _jump_event():
    for event in _events:
        var at:float=event.t-frames.front().t
        if at>elapsed+.05:
            seek(at)
            return
    seek(0.)

func _act(key:String):
    if key in ["actor","view","zoom"]:
        _play_cuts=false
        _auto_reel=false
    match key:
        "edit":
            _tools=not _tools
            _layout()
        "trimA":
            _in=frames[_index(elapsed)].t-frames.front().t
            if _in>=_out:_out=duration
            _notify("A    "+_clock(_in))
        "trimB":
            _out=frames[_index(elapsed)].t-frames.front().t
            if _out<=_in:_in=0.
            _notify("B    "+_clock(_out))
        "incident":
            seek(maxf(0.,_album_start-1.6))
            playing=true
            return
        "actor","pilot":
            _focus+=1
            if _focus>=_actors.size():_focus=-1
            _notify("Свой борт" if _focus<0 else "Камера   /   "+str(_actors_info[_focus][1]))
        "mark":_name_mark()
        "cut":_cut()
        "mix":
            if _cuts.is_empty():_notify("Сначала добавь склейку")
            else:
                _play_cuts=not _play_cuts
                if _play_cuts:
                    elapsed=_in
                    playing=true
        "photo":
            playing=false
            _photo()
        "inputs":_show_input=not _show_input
        "save":save_clip()
        "close":back()
        "play":
            if elapsed>=duration:seek(0.)
            playing=not playing
        "previous","next":
            playing=false
            var i:=_index(elapsed)
            if key=="previous" and absf(frames[i].t-frames[0].t-elapsed)<.001:i-=1
            if key=="next":i+=1
            seek(frames[clampi(i,0,frames.size()-1)].t-frames[0].t)
        "speed":rate=(rate+1)%RATES.size()
        "event":_jump_event()
        "loop":looping=not looping
        "view":view_mode=(view_mode+1)%CAMERAS.size()
        "zoom":
            if view_mode==0:view_mode=4
            zoom=1.35 if zoom==1. else 1.8 if zoom==1.35 else .8 if zoom==1.8 else 1.
        "clean":clean=not clean
    seek(elapsed)

func _input(e:InputEvent):
    if _restored or not is_visible_in_tree():return
    if _photo_note!="":
        get_viewport().set_input_as_handled()
        if e is InputEventScreenTouch or e is InputEventMouseButton or e is InputEventKey:back()
        return
    if is_instance_valid(_label):
        if e is InputEventKey and e.pressed and e.keycode==KEY_ESCAPE:
            _cancel_name()
            get_viewport().set_input_as_handled()
        return
    get_viewport().set_input_as_handled()
    if e is InputEventKey and e.pressed and not e.echo:
        var keys:={KEY_ESCAPE:"close",KEY_SPACE:"play",KEY_LEFT:"previous",KEY_RIGHT:"next",KEY_C:"view",KEY_H:"clean",KEY_L:"loop",KEY_UP:"speed",KEY_E:"event"}
        if keys.has(e.keycode):_act(keys[e.keycode])
        return
    var down:=false
    var release:=false
    var finger:=-1
    if e is InputEventScreenTouch:
        finger=e.index
        if e.canceled:
            if _finger==finger:_finger=-88
            return
        down=e.pressed
        release=not down
    elif e is InputEventScreenDrag:finger=e.index
    elif e is InputEventMouseButton and e.button_index==MOUSE_BUTTON_LEFT:
        down=e.pressed
        release=not down
    elif not e is InputEventMouseMotion:return
    var p:Vector2=get_global_transform_with_canvas().affine_inverse()*e.position
    if down and _finger==-88:
        _finger=finger
        _last=p
        _drag="orbit"
        if clean:_drag="clean"
        else:
            for key in _zones:
                if _zones[key].has_point(p):
                    _drag=key
                    break
    if _finger!=finger:return
    if _drag=="seek":
        var r:Rect2=_zones.seek
        playing=false
        seek((p.x-r.position.x)/r.size.x*duration)
    elif _drag=="orbit" and p.distance_to(_last)>2.:
        _play_cuts=false
        view_mode=4
        orbit.x-=(p.x-_last.x)*.008
        orbit.y=clampf(orbit.y+(p.y-_last.y)*.006,-1.34,1.34)
        _last=p
        seek(elapsed)
    if release:
        _finger=-88
        if clean:_act("clean")
        elif _drag not in ["orbit","seek"] and _zones[_drag].has_point(p):_act(_drag)

func _clock(t:float) -> String:
    var tenths:=roundi(t*10.)
    return "%02d:%02d.%d"%[floori(tenths/600.),floori(tenths/10.)%60,tenths%10]

func _draw():
    if _restored:return
    if not archive.is_empty() and _review_surface:
        draw_texture_rect(_review_surface.get_texture(),Rect2(Vector2.ZERO,size),false)
    if _photo_note!="":
        var anchor:=Vector2(_area.get_center().x,_area.end.y-47.)
        _plate(Rect2(anchor-Vector2(192.,32.),Vector2(384.,64.)),GOLD,true)
        _text(_photo_note,anchor,22,GOLD)
        return
    if clean:return
    var a:=_area.position
    var b:=_area.end
    var middle:=_area.get_center()
    var title:=Rect2(a,Vector2(268.,58.))
    _plate(title,GOLD,true)
    draw_circle(a+Vector2(24,29),6.,HOT)
    _text("ПОВТОР",a+Vector2(85,29),20,GOLD)
    _text(_clock(elapsed),a+Vector2(199,29),22,WHITE)
    var data:=Rect2(middle.x-237.,a.y,474.,58.)
    _plate(data)
    var units:="%d км/ч  /  %d м"%[roundi(_speed*3.6),roundi(_height)]
    var values:="%s  /  Крен %+d°  /  Тяга %d%%"%[units,roundi(_bank),roundi(_power*100.)]
    _text(values,data.get_center(),17 if _width(values,19)>450 else 19)
    _plate(_zones.close)
    _text("Закрыть",_zones.close.get_center(),20)
    if _zones.has("pilot"):
        _plate(_zones.pilot,GOLD if _focus>=0 else EDGE)
        var pilot:String=str(_actors_info[_focus][1]) if _focus>=0 else "Свой борт"
        _caption(pilot+"    ›",_zones.pilot.get_center(),18.,WHITE,195.)
    if _zones.has("incident"):
        _plate(_zones.incident,GOLD)
        _text("К событию",_zones.incident.get_center(),17,GOLD)
    var strip:=Rect2(a.x,b.y-157.,_area.size.x,90.)
    _plate(strip)
    var r:Rect2=_zones.seek
    var end:=r.end.x
    var x:=r.position.x+r.size.x*elapsed/maxf(.001,duration)
    var y:=r.get_center().y
    if _altitude_trace.size()>1:draw_polyline(_altitude_trace,Color("79c8e585"),1.7,true)
    draw_line(Vector2(r.position.x,y),Vector2(end,y),EDGE,5.)
    draw_line(Vector2(r.position.x,y),Vector2(x,y),GOLD,5.)
    var current:="Веди по экрану для обзора" if _altitude_trace.is_empty() else "Профиль высоты     /     Веди по экрану для обзора"
    for event in _events:
        var at:float=event.t-frames.front().t
        var px:=r.position.x+r.size.x*at/maxf(.001,duration)
        draw_line(Vector2(px,y-10.),Vector2(px,y+10.),WHITE,2.)
        if at<=elapsed+.001:current=event.marker
    if _tools:
        var x0:float=r.position.x+r.size.x*_in/maxf(.001,duration)
        var x1:float=r.position.x+r.size.x*_out/maxf(.001,duration)
        draw_line(Vector2(x0,y+14.),Vector2(x1,y+14.),Color("74e2dc"),3.)
        for t in _cuts:
            var at:float=r.position.x+r.size.x*t[0]/maxf(.001,duration)
            draw_line(Vector2(at,y+6.),Vector2(at,y+18.),HOT,4.)
    draw_circle(Vector2(x,y),10.,GOLD)
    draw_circle(Vector2(x,y),5.,Color("392715"))
    _text(current,Vector2(middle.x,strip.position.y+18.),18,GOLD)
    _text(_clock(0.),Vector2(a.x+65.,strip.position.y+18.),18,DIM)
    _text(_clock(duration),Vector2(b.x-65.,strip.position.y+18.),18,DIM)
    if _review_note_t>0.:
        var mid:=Vector2(middle.x,a.y+94.)
        _plate(Rect2(mid-Vector2(242.,21.),Vector2(484.,42.)))
        _text(_review_note,mid,18,GOLD)
    if _show_input:
        var center:=a+Vector2(75.,151.)
        _plate(Rect2(center-Vector2(69.,77.),Vector2(138.,160.)))
        draw_arc(center,43.,0,TAU,32,DIM,1.8,true)
        draw_circle(center+_input_stick*43.,8.,GOLD)
        draw_line(center+Vector2(-55.,61.),center+Vector2(55.,61.),EDGE,4.)
        draw_circle(center+Vector2(55.*_input_pedal,61.),6.,WHITE)
    for key in _zones:
        if key in ["seek","close","pilot","incident"]:continue
        var box:Rect2=_zones[key]
        var active:bool=key=="play" or (key=="loop" and looping)
        active=active or (key=="edit" and _tools) or (key=="inputs" and _show_input) or (key=="mix" and _play_cuts)
        _plate(box,GOLD if active else EDGE,active)
        if key in ["previous","next"]:
            _icon("left" if key=="previous" else "right",box.get_center(),29)
            continue
        var text:String
        match key:
            "play":text="Пауза" if playing else "Старт"
            "speed":text=str(RATES[rate])+"×"
            "loop":text="Цикл"
            "event":text="К метке" if not _events.is_empty() else "В начало"
            "view":text=CAMERAS[view_mode]
            "zoom":text="Зум" if view_mode==0 else "%d%%"%roundi(100./zoom)
            "clean":text="Скрыть"
            "edit":text="Инструменты"
            _:
                for opt in Edits:
                    if opt[0]==key:text=opt[1]
                if key=="actor":text="Борт %d"%(_focus+1) if _focus>=0 else "Свой борт"
        _text(text,box.get_center(),17 if _width(text,19)>box.size.x-15. else 19,GOLD if active else WHITE)

func _notify(message:String):
    _review_note=message
    _review_note_t=2.7
    queue_redraw()

func _spawn_actors():
    for info in _actors_info:
        var node:=Model.new()
        _review_world.add_child(node)
        node.setup(info[0] if info[0] in Fleet.JETS else clampi(info[0],0,2),true)
        node.physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
        _actors.append(node)

func _start_audio():
    if not game.get("sound"):return
    var bank=game.sound
    for i in 2:
        var p:=AudioStreamPlayer.new()
        var track:="rotor%d"%review_kind if Fleet.rotor(review_kind) else "motor%d"%Fleet.slot(review_kind)
        p.stream=bank.TRACKS[track if i==0 else "wind"]
        p.volume_db=-65.
        p.bus=bank._buses[i]
        add_child(p)
        if i==0:_motor=p
        else:_wind=p
        p.play()

func _audio_levels():
    if not _motor:return
    _motor.stream_paused=not playing
    _wind.stream_paused=not playing
    if not playing:return
    _motor.volume_db=linear_to_db(.04+.17*_power)
    var pitch:=.66+.63*_power
    if Fleet.rotor(review_kind):
        pitch=.66+.36*smoothstep(0.,.71,_power)+.06*smoothstep(5.,103.,_speed)
    elif Fleet.flanker(review_kind):
        pitch*=.91+.047*_power if review_kind==11 else 1.07
    elif review_kind>=5:
        pitch=(.64+.77*_power)*[.84,.94,1.12,1.02,.91,1.08][review_kind-5]
    _motor.pitch_scale=pitch*sqrt(RATES[rate])
    _wind.volume_db=linear_to_db(.002+.105*smoothstep(12.,225.,_speed))
    _wind.pitch_scale=(.73+.54*clampf(_speed/280.,0.,1.))*sqrt(RATES[rate])

func _name_mark():
    if is_instance_valid(_label):return
    playing=false
    _at_index=_index(elapsed)
    _label=LineEdit.new()
    _label.size=Vector2(370.,58.)
    _label.position=_area.get_center()-_label.size*.5
    _label.placeholder_text="Название метки   /   Enter"
    _label.text=frames[_at_index].marker
    _label.max_length=28
    _label.add_theme_font_size_override("font_size",22)
    _label.add_theme_font_override("font",FONT)
    add_child(_label)
    _label.text_submitted.connect(_mark)
    _label.focus_exited.connect(_cancel_name)
    _label.grab_focus()
    _label.select_all()
    if DisplayServer.has_feature(DisplayServer.FEATURE_VIRTUAL_KEYBOARD):
        DisplayServer.virtual_keyboard_show(_label.text,_label.get_global_rect(),DisplayServer.KEYBOARD_TYPE_DEFAULT,28)

func _cancel_name():
    if not is_instance_valid(_label):return
    _label.queue_free()
    _label=null
    if DisplayServer.has_feature(DisplayServer.FEATURE_VIRTUAL_KEYBOARD):DisplayServer.virtual_keyboard_hide()

func _mark(value:String):
    frames[_at_index].marker=value.strip_edges().left(28)
    _events.clear()
    for f in frames:
        if not f.marker.is_empty():_events.append(f)
    _cancel_name()
    seek(frames[_at_index].t-frames.front().t)
    _notify("Метка изменена  /  сохрани фрагмент")

func _cut():
    var mark:=[elapsed,view_mode,orbit,zoom,_focus]
    for i in range(_cuts.size()-1,-1,-1):
        if absf(_cuts[i][0]-elapsed)<.1:_cuts.remove_at(i)
    if _cuts.size()>=128:
        _notify("Лимит смен камеры")
        return
    _cuts.append(mark)
    _cuts.sort_custom(func(a,b):return a[0]<b[0])
    _notify("Ракурс №%d    /    %s"%[_cuts.find(mark)+1,_clock(elapsed)])

func _apply_cut():
    var active:=[0.,0,Vector2.ZERO,1.,-1]
    for cut in _cuts:
        if cut[0]>elapsed+.0001:break
        active=cut
    view_mode=active[1]
    orbit=active[2]
    zoom=active[3]
    _focus=active[4]

func save_clip()->String:
    if _out-_in<.04:
        _notify("Выбери более длинный фрагмент")
        return ""
    var rows:=[]
    var flags:=[]
    var tracks:={}
    for f in frames:
        var t:float=f.t-frames.front().t
        if t>=_in-.0001 and t<=_out+.0001:
            Tracks.append(tracks,rows.size(),f)
            rows.append(f.serialize())
            if not f.flags.is_empty():flags.append(f.flags)
    var cuts:=[]
    for mark in _cuts:
        if mark[0]>_out+.0001:break
        var item:Array=mark.duplicate()
        item[0]=maxf(0.,item[0]-_in)
        if item[0]==0.:cuts.clear()
        cuts.append(item)
    var cap:=16
    if game.get("up") and game.up.has("races"):cap=game.up.races.cap()
    var file:=Library.store({"kind":review_kind,"region":review_region,"actors":_actors_info,"colors":_colors,"rows":rows,"cuts":cuts,"parts":flags,"fx":tracks},cap)
    _notify("В медиатеке   /   "+_clock(_out-_in) if file!="" else "Нет места. Проверь лимит и избранное.")
    return file

func _photo():
    await RenderingServer.frame_post_draw
    if _restored or not is_instance_valid(_review_surface):return
    var dir:=Profiles.dir()+"photos/"
    DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
    var im:Image=_review_surface.get_texture().get_image()
    var name_tag:="flight-%d-%d.jpg"%[int(Time.get_unix_time_from_system()),Time.get_ticks_msec()]
    if im and im.save_jpg(dir+name_tag,.95)==OK:
        _notify("Кадр сохранён в альбом")
        game.sound.cue("click")
    else:_notify("Не удалось сохранить кадр")

func _reopen():
    review_kind=archive.kind
    review_region=archive.region
    for row in archive.rows:
        var f:=Frame.parse(row)
        if archive.get("parts",[]).size()==archive.rows.size():f.flags=archive.parts[frames.size()]
        frames.append(f)
        if f.marker!="":_events.append(f)
    Tracks.apply(archive.get("fx",{}),frames)
    duration=frames.back().t-frames.front().t
    _out=duration
    _cuts=archive.cuts
    _actors_info=archive.actors
    _colors=archive.get("colors",[])
    _play_cuts=not _cuts.is_empty()
    _trace()
    # Dedicated viewport. Opening an archive never starts a sortie,
    # changes a mission or credits any pilot progression.
    _review_surface=SubViewport.new()
    _review_surface.world_3d=World3D.new()
    _review_surface.size=Vector2i((size*minf(1.,1280./maxf(1.,size.x))).round())
    _review_surface.render_target_update_mode=SubViewport.UPDATE_ALWAYS
    add_child(_review_surface)
    _review_world=preload("res://valley.tscn").instantiate()
    _review_world.get_node("Terrain").region=review_region
    _review_world.get_node("Forest").region=review_region
    _review_surface.add_child(_review_world)
    _review_world.get_node("Sun").shadow_enabled=game.effective_quality>0 and preload("res://systems/governor.gd").can_shadow()
    var region=preload("res://maps/regions.gd").new()
    _review_world.add_child(region)
    region.setup({"region":review_region,"world":_review_world,"ground_map":_review_world.get_node("Terrain")})
    _review_cam=Camera3D.new()
    _review_cam.near=.48
    _review_cam.far=64000.
    _review_world.add_child(_review_cam)
    _review_cam.make_current()
    _disable_interpolation(_review_cam)
    _subject=Node3D.new()
    _review_world.add_child(_subject)
    _subject.physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
    _model=Model.new()
    _subject.add_child(_model)
    _model.setup(review_kind)
    _model.set_quality(game.effective_quality)
    _spawn_actors()
    _bind_film()
    _layout()
    _start_audio()
    _restored=false
    seek(0.)

func freeze_frame(stand:Vector3,margin:float):
    _stand=stand
    _photo_note="ФОТОФИНИШ    /    %+.2f с"%(-margin)
    rate=1
    seek(maxf(0.,duration-1.6))

func highlights(best_time:float):
    if frames.size()<2:return
    var start:=maxf(0.,duration-21.)
    var best:=clampf(best_time-frames[0].t,start,duration)
    var span:=duration-start
    _cuts=[[start,3,Vector2.ZERO,4.8,-1],
        [start+span*.23,4,Vector2(-1.25,.25),6.,0],
        [start+span*.48,4,Vector2(.6,.24),7.2,-1],
        [start+span*.75,1,Vector2.ZERO,4.8,1]]
    _auto_reel=true
    _play_cuts=true
    _in=start
    var target:=_index(best)
    if best_time>0. and frames[target].marker=="":
        frames[target].marker="Группа   /   лучший строй"
        _events.append(frames[target])
        _events.sort_custom(func(a,b):return a.t<b.t)
    _notify("Авиашоу   /   лучшие ракурсы")
    seek(start)
