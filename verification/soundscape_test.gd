extends SceneTree
# Isolated sound staging test. Exercises the real registered buses/voices.
const Mixer=preload("res://sound/audio.gd")
const Scape=preload("res://sound/soundscape.gd")
const Pilot=preload("res://flight/player.gd")
const Navigation=preload("res://flight/navigation.gd")
const Bank=preload("res://sound/field.gd")
class Tracks:
    extends Node3D
    var _lead:=[Transform3D(),Transform3D(),Transform3D(),Transform3D()]

class Stage:
    var player
    var camera
    var world
    var sound
    var nav
    var trial
    var arena
    var director
    var nav_points=[Vector2(70,80),Vector2(-8000,-5000)]
    var phase:="menu"
    var formation
    var kind:=0
    var effective_quality:=2
    var weather:=0
    var region:=0
    var altitude:=.0
    var distance_mode:=0
    var returning:=false
    var paused:=false
    var starting:=false
    var ocean:=false
    var toast:=""
    var toast_left:=0.
    var ridge:=false
    var climate={"_charge":.0}
    var scenery={"flash_origin":Vector3(4300,70,-200)}
    var dynamics={"fuel":1.,"refueling":false,"buffeting":.0,"_wet":.0,"touchdown_rate":.0}
    var ground_map:
        get:return self
    func ground_height(_x:float,z:float)->float:
        if ridge and z<0.:return 300.
        return -10. if ocean else .12
var g:=Stage.new()
var f:=Scape.new()
var p:=Pilot.new()
var m:=Mixer.new()
var checks:=0
var bad:=0

func _initialize():call_deferred("_start")
func expect(ok:bool,msg:String):
    checks+=1
    if not ok:
        bad+=1
        print("FAIL ",msg)

func step(dt:=.2):
    m.mix_state("end" if g.paused else g.phase,g.kind,p.engine,p.speed,p.airborne,dt)
    f.tick(dt)

func audio(id:String)->bool:
    return f._loops.has(id) and f._loops[id].playing

func notice(id:String,dt:=.2):
    g.toast=""
    g.toast_left=0.
    f._message_until=0.
    f._pending=""
    f._pending_rank=-1
    step(dt)
    expect(g.toast==Scape.ADVISORIES[id] and g.toast_left>0.,"text only "+id)
    expect(m._master_duck==1.,"unchanged environmental gain "+id)

func accent(id:String)->bool:
    for node in f._ones:
        if node.playing and node.stream==Bank.CLIPS[id]:return true
    return false

func check_bank():
    var total:=0
    var voiced:=0
    var hashes:=[]
    for id in Bank.CLIPS:
        var w:AudioStreamWAV=Bank.CLIPS[id]
        var raw:=w.data
        var energy:=0.
        var peak:=0
        for offset in range(0,raw.size(),2):
            var x:=raw.decode_s16(offset)
            peak=maxi(peak,absi(x))
            energy+=x*x
        var rms:=sqrt(2.*energy/raw.size())/32768.
        var tap:bool=id.begins_with("key_") or id.begins_with("blast")
        expect(w.mix_rate==(22050 if tap else 12000) and w.stereo==id.begins_with("test_") and w.get_length()>(.04 if tap else .3),"format "+id)
        expect(peak<27000 and rms>.021 and rms<.36,"headroom "+id)
        expect(hash(raw) not in hashes,"distinct content "+id)
        if id.begins_with("radio_"):
            voiced+=1
            expect(false,"unwanted speech asset "+id)
        if w.loop_mode!=AudioStreamWAV.LOOP_DISABLED:
            expect((w.loop_end+1)*2==raw.size() and w.loop_begin==0 and
                raw.decode_s16(w.loop_end*2)==raw.decode_s16(0),"seam with guard frame "+id)
        hashes.append(hash(raw))
        total+=raw.size()
    print("[Field] ",hashes.size(), " sound layers, ",voiced," intercom calls, ",total," bytes PCM")
    expect(total<1900000 and voiced==0,"mobile budget")

func check_alerts():
    g.phase="taxi"
    p.position=Vector3(235,0,1380)
    g.camera.position=p.position
    g.weather=6
    step(.37)
    expect(audio("metal_rain") and f._bay>.91,"metal roof")
    expect(not f.has_node("Intercom") and g.toast.is_empty(),"no spoken introduction")
    g.phase="runway"
    p.position=Vector3(0,0,1200)
    step(1.)
    expect(not audio("metal_rain") and f._bay<.01,"outside hangar")
    g.distance_mode=2
    step(.9)
    var closed:float=m.air_gain
    m.canopy=1.
    step(.9)
    expect(m.air_gain>closed+.32,"open canopy sound")
    m.canopy=0.
    g.distance_mode=0
    step(.9)
    p.air_start(0,Vector3(0,120,0),0.)
    g.altitude=120.
    g.phase="flight"
    step()
    expect(audio("bearings"),"wheel spin")
    step(4.5)
    expect(not audio("bearings"),"wheel spin decays")
    g.weather=7
    notice("storm",2.4)
    g.weather=4
    notice("fog")
    g.dynamics.buffeting=.88
    notice("bump")
    g.dynamics.fuel=.18
    notice("low")
    g.dynamics.fuel=.07
    notice("reserve")
    g.dynamics.fuel=0.
    notice("empty")
    g.returning=true
    notice("edge")
    p.velocity=Vector3(0,-8,-80)
    g.altitude=52.
    notice("gear")
    p.position.x=1250.
    p.position.z=0.
    g.ridge=true
    notice("ground")
    g.ridge=false
    p.reset_runway(0)
    g.phase="runway"
    g.altitude=.0
    g.dynamics.refueling=true
    step()
    expect(audio("fuel") and accent("couple"),"fuel pump and coupling")
    g.dynamics.fuel=1.
    g.dynamics.refueling=false
    notice("fuel")
    g.phase="flight"
    step()
    g.dynamics.touchdown_rate=6.
    g.phase="runway"
    step()
    expect(accent("thump"),"hard contact body")
    f.reset()
    p.air_start(0,Vector3(0,120,0),0.)
    g.phase="flight"
    g.altitude=120.
    g.weather=0
    g.dynamics.buffeting=0.
    g.returning=false
    step(.4)
    f._offer("bump")
    f._offer("gear",5)
    expect(f._pending=="gear","priority over passage")
    f._show_notice()
    expect(f._pending=="","discard stale warning")
    f._offer("storm")
    f._clock+=5.
    f._show_notice()
    expect(f._pending=="","discard expired")
    var members:=[]
    for i in 4:
        var n:=Node3D.new()
        g.world.add_child(n)
        n.position=g.camera.position+Vector3(i*35,5,-30)
        members.append(n)
    g.formation={"_started":true,"members":members,"civil":{"trainer":members[2],"liner":members[3]}}
    step()
    for id in ["port","starboard","trainer","airway"]:
        expect(f._space[id].playing and f._space[id].bus==m._buses[3],"positioned "+id)
    g.effective_quality=0
    members[3].position+=Vector3(3800,0,0)
    step()
    expect(not f._space.starboard.playing and not f._space.airway.playing,"mobile cap and range")
    g.formation=null
    var way:=Tracks.new()
    var ship:=Node3D.new()
    g.world.add_child(way)
    g.world.add_child(ship)
    g.scenery._way=way
    ship.add_to_group("sonic_ferry")
    g.region=3
    f._ferry_check=0.
    g.camera.position=Vector3(10.,1.,1.)
    for i in [35.,-50.]:
        ship.position=Vector3(-i,.0,1.)
        way._lead[3]=Transform3D(Basis.IDENTITY,Vector3(i,.0,.0))
        step()
        expect(f._space.propeller.playing and f._space.propeller.position==ship.position,"ferry tracks ship")
        expect(f._space.rails.playing and f._space.rails.position==way._lead[3].origin,"train tracks locomotive")
    expect(f._space.horn.playing,"ferry horn")
    g.camera.position.x=3400.
    step()
    expect(not f._space.propeller.playing and not f._space.rails.playing,"outside audible range")
    g.region=0
    g.scenery.erase("_way")
    ship.queue_free()
    way.queue_free()
    f.reset()

func check_layers():
    g.phase="flight"
    for k in 3:
        f.reset()
        g.kind=k
        p.air_start(k,Vector3(0,42,0),0.)
        g.altitude=42.
        g.camera.position=p.position+Vector3.BACK*29.
        step()
        p.engine=.95
        step()
        expect(audio("core%d"%k),"aircraft harmonic %d"%k)
        expect(audio("jet")==(k<2),"jet only")
        expect(accent("rise")==(k<2),"rise")
        g.distance_mode=2
        step(.8)
        expect(audio("cabin") and m.motor_gain<.58 and m.air_gain<.8,"cabin filter")
        m.canopy=1.
        step(.8)
        expect(not audio("cabin") and m.air_gain>.94 and m.motor_gain>.77,"open canopy "+str(k))
        m.canopy=0.
        step(.8)
        p.velocity.x=21.
        p.roll=1.
        step()
        expect(audio("bracing") and audio("whistle"),"load and slip")
        g.distance_mode=3
        g.camera.position=p.position+Vector3.FORWARD*720.
        step(.8)
        expect(m.motor_gain<.08 and m.motor_ratio>1.,"remote approach")
        g.camera.position=p.position+Vector3.BACK*720.
        step(.8)
        expect(m.motor_ratio<1.,"remote recede")
        g.distance_mode=0
        p.engine=.05
        step()
        expect(accent("vent")==(k<2),"purge")
    g.weather=6
    step()
    expect(audio("drops") and audio("gust"),"rain and gust")
    g.weather=8
    step()
    expect(audio("snow"),"snow")
    p.position.y=5100.
    g.camera.position.y=5100.
    step(1.)
    expect(not audio("snow") and not audio("drops"),"above precipitation")
    g.weather=7
    g.climate._charge=.92
    step()
    expect(f._thunder_delay>.1 and not f._space.has("thunder"),"delay after flash")
    g.camera.position=Vector3.ZERO
    step(2.6)
    expect(f._space.thunder.position==g.scenery.flash_origin and f._space.thunder.playing,"localized thunder")
    g.ocean=true
    step()
    expect(audio("surf"),"water")
    g.region=4
    g.ocean=false
    step()
    expect(audio("town"),"city")
    g.phase="runway"
    p.reset_runway(2)
    p.speed=40.
    p._tyre_slip=2.
    p.position.x=49.
    g.dynamics._wet=.35
    step()
    expect(audio("dust") and audio("skid") and audio("spray"),"wheel surfaces")
    g.paused=true
    step()
    for node in f._loops.values():expect(not node.playing,"pause "+node.name)
    expect(not f._space.thunder.playing,"pause thunder")
    g.paused=false
    f.reset()
    expect(f._space.is_empty() and m.motor_ratio==1.,"reset")
    g.phase="menu"
    step()
    var track=m._layers.hangar
    expect(track.playing and track.stream is AudioStreamMP3 and track.stream.loop,"looped menu soundtrack")
    expect(absf(track.stream.get_length()-64.)<.2,"full track duration")
    expect(not audio("pad") and not accent("keys") and not accent("drum"),"no second soundtrack")
    step(12.)
    expect(track.playing and not audio("pad"),"menu track still playing")
    for node in f._ones:node.stop()
    g.kind=1
    step()
    expect(not accent("keys"),"no added note on selection")

func capture():
    await create_timer(.14).timeout
    var c:=AudioEffectCapture.new()
    var slot:=AudioServer.get_bus_effect_count(0)
    c.buffer_length=.5
    AudioServer.add_bus_effect(0,c)
    m.apply_mix([])
    f.reset()
    step()
    await create_timer(.11).timeout
    c.clear_buffer()
    await create_timer(.15).timeout
    var hi:=0.
    for sample in c.get_buffer(c.get_frames_available()):hi=maxf(hi,sample.length())
    m.apply_mix([0.,0.,0.,0.,0.,0.,0.,0.])
    await create_timer(.11).timeout
    c.clear_buffer()
    await create_timer(.15).timeout
    var lo:=0.
    var n:=c.get_frames_available()
    for sample in c.get_buffer(n):lo=maxf(lo,sample.length())
    expect(n>0 and hi>.002 and hi<1. and lo<=.00001,"real post-bus signal")
    print("[Field] active peak ",hi,", muted ",lo)
    AudioServer.remove_bus_effect(0,slot)

func _start():
    check_bank()
    var before:=AudioServer.bus_count
    g.world=Node3D.new()
    root.add_child(g.world)
    g.camera=Camera3D.new()
    g.world.add_child(g.camera)
    g.player=p
    g.world.add_child(p)
    g.sound=m
    g.nav=Navigation.new()
    root.add_child(m)
    root.add_child(f)
    f.setup(g)
    check_alerts()
    check_layers()
    await capture()
    f.reset()
    f.queue_free()
    m.queue_free()
    g.world.queue_free()
    await create_timer(.25).timeout
    expect(AudioServer.bus_count==before,"no dangling buses")
    print("[Field] ",checks," checks, ",bad," failures")
    quit(1 if bad>0 else 0)
