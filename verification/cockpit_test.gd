extends SceneTree
# Godot --headless --script verification/cockpit_test.gd
const Deck=preload("res://cockpit/cabin.gd")
const Pilot=preload("res://flight/player.gd")
var weather:=0
var kind:=0
var world:Node3D
var camera:Camera3D
var player
var craft:Node3D
var cabin
var effective_quality:=2
var phase:="flight"
var sticks:=Vector2.ZERO
var pedals:=0.
var throttle:=.686
var instruments:=[false,false,false,false,false,false,false,false,false,false]
var altitude:=2467.
var clock:=146.
var dynamics:={"mach":.85,"fuel":.72}
var sound
var checks:=0
var failures:=0
func _initialize():call_deferred("_start")
func check(test:bool,label:String):
    checks+=1
    if not test:
        failures+=1
        push_error("Cockpit %s: %s"%[kind,label])

func view(dt:=.016667,a:=0.,b:=.14):
    camera.basis=player.basis*Basis(Vector3.UP,a)*Basis(Vector3.RIGHT,-b)
    camera.position=player.position+player.basis*cabin.eye()
    cabin.tick(dt)

func _test():
    player.air_start(kind,Vector3(0,3200,0),0.)
    sticks=Vector2.ZERO
    throttle=.25
    pedals=0.
    altitude=2417.
    instruments[6]=false
    dynamics.fuel=.72
    cabin=Deck.new()
    camera.add_child(cabin)
    cabin.setup(self)
    check(not cabin.visible and cabin.display==null,"lazy creation")
    cabin.active(true)
    view()
    check(cabin.visible and not craft.visible,"first person visibility")
    check(cabin._breath.playing,"breathing")
    var loop:AudioStreamWAV=cabin._breath.stream
    var pcm:PackedByteArray=loop.data
    check(loop.loop_begin==0 and loop.loop_end==4*loop.mix_rate and pcm.size()==(loop.loop_end+1)*2 and
        pcm.decode_s16(loop.loop_end*2)==pcm.decode_s16(0),"breathing loop guard frame")
    var batches:=0
    var triangles:=0
    for child in cabin.get_children():
        if child is MeshInstance3D:
            check(child.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,"no shadow pass")
            check(child.mesh.get_surface_count()==1,"single batch")
            batches+=1
            if child.mesh is ArrayMesh:
                var data=child.mesh.surface_get_arrays(0)
                triangles+=data[Mesh.ARRAY_INDEX].size()/3
                check(child.get_aabb().size.is_finite(),"finite mesh")
    check(batches==7,"seven render surfaces")
    check(triangles<25000 and triangles>1000,"reasonable mobile geometry")
    print("Cockpit ",kind," / ",batches," surfaces, ",triangles," mesh triangles plus glazing and panel")
    var n:int=cabin.get_child_count()
    var start:Vector3=cabin.lever.position
    sticks=Vector2(.6,-.8)
    throttle=.99
    pedals=.82
    view(.02,1.3,.32)
    check(cabin.global_basis.is_equal_approx(player.global_basis),"free look keeps cockpit aligned")
    check(cabin.global_position.distance_to(player.position+player.basis*Deck.EYES[kind])<.001,"free look origin")
    check(cabin.stick.rotation.x>.1 and cabin.stick.rotation.z<-.1,"two axis stick")
    check(cabin.lever.position.z<start.z-.05,"throttle")
    check(cabin.feet[0].position.z>cabin.feet[1].position.z,"pedals")
    var g=cabin.gauges
    check(g.data.height==2417 and g.data.speed==roundi(player.speed*3.6),"metric units")
    instruments[6]=true
    g.refresh()
    check(g.data.height==2417 and g.data.speed==roundi(player.speed*3.6) and g.data.climb==roundi(player.velocity.y),"legacy flag must not change units")
    check(g.data.fuel==.72 and g.data.mach==.85,"live dynamics")
    dynamics.refueling=true
    g.refresh()
    check(g.data.status=="ЗАПРАВКА","refueling priority")
    dynamics.refueling=false
    dynamics.fuel=.11
    player.gear=.6
    view(.1)
    check(g.data.status=="ТОПЛИВО","fuel warning")
    check(cabin._shell.get_shader_parameter("status_left").x>.9,"gear transit lamp")
    check(cabin._shell.get_shader_parameter("status_right").y>.5,"low fuel lamp")
    player.velocity.y=-10.
    altitude=30.
    g.refresh()
    check(g.data.low and g.data.status=="ВЫСОТА","descent warning priority")
    altitude=1200.
    player.stalled=true
    g.refresh()
    check(g.data.status=="СРЫВ","stall warning")
    player.stalled=false
    player.velocity.y=0.
    player.heading=-PI*.5
    g.refresh()
    check(absf(g.data.heading-270.)<.01,"heading wrap")
    for tier in 4:
        effective_quality=tier
        var before:int=g.count
        for frame in 120:view(1./120.)
        var rate:int=g.count-before
        check(rate>8 and rate<=31,"panel refresh budget")
        check(cabin.display.size.x==[768,960,1200,1440][tier],"adaptive atlas")
    weather=6
    for frame in 70:view(.05)
    check(cabin._weather.x>.9,"rain fade in")
    weather=8
    for frame in 70:view(.05)
    check(cabin._weather.x<.1 and cabin._weather.y>.9,"rain to snow")
    weather=0
    for frame in 160:
        player.velocity+=player.basis.y*.9
        view()
    check(cabin.load_factor>5.9 and cabin.fatigue>.8,"positive load")
    check(cabin._breath.pitch_scale>1.3,"effort")
    for frame in 240:view()
    check(cabin.fatigue<.04,"gradual recovery")
    for frame in 160:
        player.velocity-=player.basis.y*1.
        view()
    check(cabin.load_factor< -4.8 and cabin.fatigue>.8,"negative load")
    check(cabin._sway.length()<.10,"bounded sway")
    player.airborne=false
    view()
    check(cabin._impact>.01,"touchdown")
    phase="end"
    cabin._process(.01)
    check(cabin._breath.stream_paused,"end silence")
    phase="flight"
    cabin._process(.01)
    cabin.active(false)
    check(not cabin.visible and craft.visible and not cabin._breath.playing,"restored exterior")
    check(cabin.display.render_target_update_mode==SubViewport.UPDATE_DISABLED,"idle atlas")
    cabin.active(true)
    cabin.active(true)
    check(cabin.get_child_count()==n and cabin.fatigue==0.,"reactivation without duplication")
    cabin.active(false)
    cabin.queue_free()

func _start():
    world=Node3D.new()
    root.add_child(world)
    var light:=DirectionalLight3D.new()
    light.name="Sun"
    world.add_child(light)
    player=Pilot.new()
    world.add_child(player)
    craft=Node3D.new()
    player.add_child(craft)
    camera=Camera3D.new()
    camera.near=.12
    camera.fov=70.
    world.add_child(camera)
    for i in 3:
        kind=i
        _test()
        await process_frame
    world.queue_free()
    await create_timer(.48).timeout
    print("Cockpit checks: ",checks," failures: ",failures)
    quit(1 if failures>0 else 0)
