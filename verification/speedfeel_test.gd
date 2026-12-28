extends SceneTree
## Can run headless, or with GL to compile the canvas passes as well.
const Pace:=preload("res://scenery/velocity/pace.gd")
const Fleet:=preload("res://fleet/catalog.gd")
const Mixer:=preload("res://sound/audio.gd")
const Pilot:=preload("res://flight/player.gd")
class Game extends Node:
    var player=Pilot.new()
    var camera:=Camera3D.new()
    var flight_view:=TextureRect.new()
    var phase:="flight"
    var paused:=false
    var live_preview:=false
    var starting:=false
    var altitude:=0.
    var distance_mode:=0
    var effective_quality:=2
    var weather:=0
    var up:={"mobile":{"prefs":{}}}
    var controls:={"profile":[0,0,0,0,0,0,0,56]}
    var id:=0
    var kind:=0
    func vehicle_id():return id
var g:=Game.new()
var checks:=0
var fails:=0
func expect(ok:bool,what:String):
    checks+=1
    if not ok:
        push_error(what)
        fails+=1

func _initialize():call_deferred("run")
func lens(pace,speed:float,height:float,hz:int)->float:
    g.altitude=height
    g.player.speed=speed
    g.player.velocity=Vector3.FORWARD*speed
    g.camera.fov=56.
    pace._last_speed=-1.
    pace._surge=0.
    var step:=1./hz
    for i in hz*2:
        pace.chase(step)
        pace._process(step)
    return g.camera.fov

func run():
    root.add_child(g)
    g.add_child(g.player)
    g.add_child(g.camera)
    g.add_child(g.flight_view)
    g.flight_view.size=Vector2(1280,720)
    g.flight_view.texture=preload("res://terrain/grain.png")
    var sound:=Mixer.new()
    g.add_child(sound)
    for id in Fleet.COUNT:
        g.kind=Fleet.slot(id)
        g.player.airframe=id
        g.id=id
        sound.airframe=id
        var pace=Pace.new()
        g.flight_view.add_child(pace)
        pace.setup(g)
        var jet:=Fleet.jet(id)
        var high:=690. if jet else 63.
        var cruise:=lens(pace,230. if jet else 34.,500.,60)
        var fast:=lens(pace,high,500.,60)
        var low:=lens(pace,330. if jet else high,6.,30)
        var stable:=lens(pace,330. if jet else high,6.,120)
        var raised:=lens(pace,330. if jet else high,500.,60)
        expect(cruise>56. and fast>cruise+3. and fast<90.,"lens range")
        expect(absf(low-stable)<.002 and low>raised+1.,"speed and clearance independent of screen refresh")
        expect(pace.visible and g.flight_view.material!=null,"peripheral flow")
        if id==0:
            await process_frame
            await process_frame
        for key in ["live_preview","paused"]:
            g.set(key,true)
            pace._process(.02)
            expect(not pace.visible and not g.flight_view.material,"no speed layer "+key)
            g.set(key,false)
        g.effective_quality=0
        lens(pace,high,8.,60)
        expect(not g.flight_view.material,"no peripheral sampling on HD")
        g.effective_quality=2
        g.up.mobile.prefs.reduced=true
        var reduced:=lens(pace,high,500.,60)
        expect(not g.flight_view.material and not pace.visible and reduced<fast,"accessibility")
        g.up.mobile.prefs.reduced=false
        var parked:=lens(pace,0.,0.,60)
        expect(absf(parked-56.)<.01 and not g.flight_view.material,"reset at rest")
        for t in 60:sound.mix_state("flight",g.kind,.84,high,true,1./60.)
        if id in [3,4]:
            var rotor=sound._layers["rotor"+str(id)]
            expect(rotor.playing and rotor.stream.loop and rotor.volume_linear>.20,"rotor audio")
            for key in ["roar","motor0","motor1","motor2"]:
                expect(sound._layers[key].volume_linear<.003 or not sound._layers[key].playing,"isolate "+key)
            g.player.stalled=true
            g.player.airborne=true
            sound.monitor(g.player,.016,100.)
            expect(sound._buffet==0. and sound._pump==0.,"no fixed-wing effects")
        elif jet:
            var top:float=sound._layers.wind.pitch_scale
            for t in 80:sound.mix_state("flight",g.kind,.84,240.,true,1./60.)
            expect(sound._layers.wind.pitch_scale<top-.14,"high speed air")
        for i in 100:sound.mix_state("end",g.kind,0.,0.,false,1./60.)
        expect(not sound._layers.rotor3.playing and not sound._layers.rotor4.playing,"silence")
        pace.free()
    g.free()
    # The audio thread may still hold the previous mix when --headless
    # reaches quit in the very same frame. Give it time to release voices.
    await create_timer(.25).timeout
    print("[Speedfeel] ",checks," checks, ",fails," failures")
    quit(1 if fails else 0)
