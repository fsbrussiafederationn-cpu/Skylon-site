extends SceneTree
# Simulated 90 s at 60 physics ticks. Discrete and interpolated positions are
# known in advance, so no renderer, GUI automation or game saves are required.
const Library=preload("res://traffic/library.gd")
const Catalog=preload("res://fleet/catalog.gd")
const Aircraft=preload("res://planes/aircraft.gd")
const Sound=preload("res://sound/audio.gd")
const Replay=preload("res://flight/replay.gd")
const Player=preload("res://flight/player.gd")

class Model extends Node3D:
    var command:=Vector2.ZERO
    var engine:=0.
    var gear_position:=0.
    func setup(_kind):pass
    func set_quality(_tier):pass
    func controls(v,_pedals,_flap,gear):
        command=v
        gear_position=gear
    func ground_pose(_s,_air,_pitch):pass
    func animate(_dt,p):engine=p

class Climate extends Node:
    var _rain=Node3D.new()
    func _ready():add_child(_rain)
    func _process(_delta):pass

class Fleet extends Node3D:
    var bots:Array[Node3D]=[]
    func _ready():
        for i in 20:
            var other:=Node3D.new()
            add_child(other)
            bots.append(other)

class Game extends RefCounted:
    var recorder=Replay.Recorder.new()
    var player=Player.new()
    var craft=Model.new()
    var sound
    var effective_quality=0
    var vehicle=0
    func vehicle_id():return vehicle
    var world=Node3D.new()
    var camera=Camera3D.new()
    var traffic=Fleet.new()
    var sparks=Node3D.new()
    var climate=Climate.new()
    var trial
    var phase="flight"
    var kind=0
    var quality=1
    var altitude=100.
    var sticks=Vector2.ZERO
    var pedals=0.
    var score=0
    func _ground(_pos):return 0.
    func setup():
        for item in [player,camera,traffic,sparks,climate]:world.add_child(item)
        player.add_child(craft)
        player.reset_runway(0)
        player.airborne=true
        player.speed=60.
        player.position=Vector3(0,100,0)
        camera.position=Vector3(0,111,30)
        recorder.begin(self)

var g=Game.new()
var checks:=0
var failures:=0
var canvas:=Control.new()
var view
var closed_count:=0
func _initialize():call_deferred("_start")

func expect(ok:bool,label:String):
    checks+=1
    if not ok:
        failures+=1
        push_error(label)

func contact(p:Vector2,down:bool,id:=0):
    var e=InputEventScreenTouch.new()
    e.position=p
    e.index=id
    e.pressed=down
    root.push_input(e,true)

func drag(p:Vector2):
    var e=InputEventScreenDrag.new()
    e.index=0
    e.position=p
    root.push_input(e,true)

func click(k:String):
    var p:Vector2=view._zones[k].get_center()
    contact(p,true)
    contact(p,false)

func record():
    for tick in range(1,5401):
        g.player.position.z=-float(tick)
        g.altitude=100.+sin(tick*.004)*10.
        g.player.engine=.8
        g.player.gear=.25
        g.sticks=Vector2(.6,.4)
        g.camera.position.z=-float(tick)+30.
        for i in g.traffic.bots.size():
            g.traffic.bots[i].position=Vector3(100+i,100,float(tick)*.5)
        if tick==3600:g.player.acro=true
        if tick==4800:g.score=1
        g.recorder.tick(g,1./60.)
    g.recorder.tick(g,0.)

func open():
    view=Replay.new()
    view.game=g
    view.closed.connect(func():closed_count+=1)
    canvas.add_child(view)
    view.set_process(false)

func _start():
    canvas.size=Vector2(1280,720)
    root.add_child(canvas)
    root.add_child(g.world)
    g.setup()
    record()
    expect(g.recorder.ring.size()==676,"limited circular storage")
    var original=g.camera.transform
    var original_bot=g.traffic.bots[19].transform
    var original_player=g.player.transform
    open()
    await process_frame
    expect(absf(view.duration-45.)<.002,"45 seconds")
    expect(view._events.size()==2,"two markers")
    expect(view._altitude_trace.size()==676,"altitude sparkline")
    expect(view._clock(view.duration)=="00:45.0","timer rounding")
    expect(not g.player.visible and not g.sparks.visible and not g.climate._rain.visible,"temporary hide")
    expect(not g.climate.is_processing(),"frozen climate")
    for key in view._zones:
        var r:Rect2=view._zones[key]
        expect(view._area.encloses(r),"inside safe frame "+key)
        for k in view._zones:
            if key!=k:expect(not r.intersects(view._zones[k]),"overlap "+key+" "+k)
    view.seek(2.025)
    expect(absf(view._subject.position.z+2821.5)<.01,"continuous interpolation")
    expect(absf(g.camera.position.z+2791.5)<.01,"camera interpolation")
    expect(absf(g.traffic.bots[19].position.z-1410.75)<.01,"bot interpolation")
    expect(view._model.command==g.sticks and absf(view._model.gear_position-.25)<.001,"airframe deflections")
    expect(g.player.transform==original_player,"real simulation untouched")
    click("event")
    expect(absf(view.elapsed-15.)<.005,"first marker")
    click("event")
    expect(absf(view.elapsed-35.)<.005,"second marker")
    click("event")
    expect(view.elapsed==0.,"event wraps")
    click("next")
    expect(not view.playing and absf(view.elapsed-1./15.)<.001,"advance by one sample")
    click("previous")
    expect(view.elapsed==0.,"step backward")
    click("play")
    click("speed")
    view._process(.5)
    expect(absf(view.elapsed-.75)<.001,"1.5x")
    click("loop")
    view.seek(44.9)
    view._process(.2)
    expect(absf(view.elapsed-.2)<.001 and view.playing,"loop")
    click("loop")
    view.seek(44.9)
    view._process(.2)
    expect(not view.playing and is_equal_approx(view.elapsed,view.duration),"stop at end")
    var r:Rect2=view._zones.seek
    contact(r.position,true)
    drag(r.get_center())
    contact(r.get_center(),false)
    expect(absf(view.elapsed-22.5)<.01,"scrub timeline")
    for i in 5:
        click("view")
        expect(view.view_mode==(i+1)%5 and g.camera.transform.is_finite(),"switch camera")
        await process_frame
    contact(Vector2(640.,330.),true)
    drag(Vector2(800.,380.))
    contact(Vector2(800.,380.),false)
    expect(view.view_mode==4 and view.orbit.x<-.8,"manual camera")
    click("zoom")
    expect(view.zoom>1.,"zoom tool")
    click("clean")
    expect(view.clean,"clean frame")
    contact(Vector2(420.,200.),true)
    contact(Vector2(420.,200.),false)
    expect(not view.clean,"tap restores tools")
    click("close")
    await process_frame
    expect(closed_count==1 and not is_instance_valid(view),"closed exactly once")
    expect(g.camera.transform==original and g.camera.fov==75.,"camera fully restored")
    expect(g.player.transform==original_player and g.player.visible,"player restored")
    expect(g.traffic.bots[19].transform==original_bot,"traffic restored")
    expect(g.sparks.visible and g.climate.is_processing() and g.climate._rain.visible,"effects restored")
    expect(g.world.get_node_or_null("ReplayAircraft")==null,"viewer released")
    g.phase="end"
    g.recorder.begin(g)
    g.sparks.hide()
    open()
    expect(view.duration==0. and not view.playing,"immediate pause")
    view.free()
    await process_frame
    expect(not g.sparks.visible and g.player.visible and g.camera.transform==original,"forced close retains initial state")
    await check_fleet()
    g.world.free()
    canvas.free()
    # Allow the dummy audio driver to retire stopped Vorbis voices.
    await create_timer(.25).timeout
    print("[Replay] ",checks," checks, ",failures," failures")
    quit(1 if failures>0 else 0)

func check_fleet():
    # Keep any existing pilot recordings completely untouched.
    if not Library.list_clips().is_empty():return
    g.phase="flight"
    g.craft.free()
    g.craft=Aircraft.new()
    g.player.add_child(g.craft)
    g.sound=Sound.new()
    g.world.add_child(g.sound)
    for id in Catalog.COUNT:
        g.vehicle=id
        g.kind=Catalog.slot(id)
        g.craft.setup(id)
        g.recorder.begin(g)
        for sample in 5:
            if id==13:g.craft._fleet_model.manual_sweep=1
            if id==14:g.craft._fleet_model.vector=sample*.2
            g.craft.animate(1./15.,.8)
            g.recorder.tick(g,1./15.)
        open()
        var track:="rotor%d"%id if Catalog.rotor(id) else "motor%d"%g.kind
        expect(view.review_kind==id and view._model.model_id==id,"live model %d"%id)
        expect(view._motor.stream==g.sound.TRACKS[track],"engine %d"%id)
        var file:String=view.save_clip()
        var clip:=Library.read_clip(file)
        expect(clip.get("kind")==id and file.ends_with("-%d.fly"%id),"archive id %d"%id)
        if id>=3 and not Catalog.flanker(id):
            view.seek(.173)
            var rig=view._model._fleet_model
            var spin:float=pose_value(rig,id)
            view.seek(0.)
            expect(not is_equal_approx(spin,pose_value(rig,id)),"turns %d"%id)
            view.seek(.173)
            expect(is_equal_approx(spin,pose_value(rig,id)),"repeatable seek %d"%id)
        else:
            expect(clip.rows[0][21]==1,"legacy row %d"%id)
        view.free()
        if id in [3,10,11,12]:
            g.vehicle=1
            g.kind=1
            view=Replay.new()
            view.game=g
            view.archive=clip
            canvas.add_child(view)
            view.seek(.173)
            expect(view._model.model_id==id and view._motor.stream==g.sound.TRACKS[track],"standalone %d"%id)
            if Catalog.flanker(id):expect(view._model._parts.has("LegN") and view.frames[2].spin==Vector2.ZERO,"jet rig %d"%id)
            else:expect(view.frames[2].spin==clip.rows[2][21],"shaft saved %d"%id)
            view.free()
        if not file.is_empty():DirAccess.remove_absolute(Library.folder()+file)
        await process_frame

func pose_value(rig,id:int)->float:
    if id==13:return rig.sweep
    if id==14:return rig.vector
    if id>=15:return rig._spin
    if Catalog.rotor(id):return rig._rotation
    return rig._angle
