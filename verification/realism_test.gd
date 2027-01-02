extends SceneTree
var g
var checks:=0
var failed:=0
const DT:=1./60.
func _initialize():call_deferred("run")
func check(result:bool,what:String):
    checks+=1
    if not result:
        failed+=1
        push_error(what)

func snap(key:String):
    var dir:=OS.get_environment("PREVIEW_TEST_OUTPUT")
    if dir.is_empty():return
    if is_instance_valid(g.world):g.world.reset_physics_interpolation()
    if is_instance_valid(g.hud):g.hud.queue_redraw()
    for i in 3:await RenderingServer.frame_post_draw
    root.get_texture().get_image().save_jpg(dir+key+".jpg",.96)

const Wake=preload("res://physics/vortices.gd")
const Sensor=preload("res://sortie/awareness.gd")

func path(n:int,origin:Vector3,here:Vector3)->float:
    var obj:=Node3D.new()
    root.add_child(obj)
    var air:=Wake.new()
    air.intensity=Wake.sensitivity(n)
    air.register(obj,1.8)
    for k in 6:
        obj.position=origin+Vector3(0.,0.,k*-26.)
        air.update(.2,here,false,Vector3.ZERO)
    obj.position=origin+Vector3(245.,0.,-945.)
    obj.basis=Basis(Vector3.UP,PI*.49)
    air.update(.1,here,true,Vector3.ZERO)
    var value:=air.strength
    for i in 45:air.update(.1,here,true,Vector3.ZERO)
    check(air.strength==0.,"wake expires")
    obj.free()
    return value

func run():
    var point:=Vector3(0.,1200.,500.)
    var here:=point+Vector3(6.,-1.,-82.)
    var prop:=path(2,point,here)
    var jet:=path(1,point,here)
    var heavy:=path(15,point,here)
    check(prop>jet and jet>heavy and heavy>.26,"sensitivity by airframe")
    check(path(2,point,here+Vector3.RIGHT*250.)==0.,"not everywhere")
    root.size=Vector2i(1280,588)
    g=load("res://main.tscn").instantiate()
    root.add_child(g)
    g.set_physics_process(false)
    g.kind=1
    g.free_flight=false
    g.mission=-1
    g.sortie.data.realism=1
    await g.launch()
    g.action("skip")
    g.phase="flight"
    var p=g.player
    p.air_start(1,Vector3(0.,2600.,-3800.),0.)
    g.gear_down=false
    g.altitude=2580.
    g.last_air=true
    g.throttle=.61
    g.cam_frame=p.basis.get_rotation_quaternion()
    g._mechanisms(2.5,Vector2.ZERO,0.)
    g._follow(.2)
    var live=g.sortie.live
    var d=g.dynamics
    var c=live.crew
    var h=live.health
    var wave=d._wave
    var exposure:=Vector3(0.,0.,648.)
    var start:int=wave.arrived
    wave.crossed(Vector3.ZERO,324.)
    wave.arrival(1.91,exposure,false)
    check(wave.arrived==start,"wave delayed")
    wave.arrival(.1,exposure,false)
    check(wave.arrived==start+1,"arrival at external observer")
    wave.crossed(Vector3.ZERO,324.)
    wave.arrival(2.2,exposure,true)
    check(wave.arrived==start+1 and wave.travel<0.,"not in own cockpit")
    for i in 182:c.exposure(DT,9.,0)
    check(c.events==1 and c.unconscious>0. and c._glass.visible,"sustained positive G")
    for i in 22:c.before(DT)
    check(c._power<.01,"controls during G loss")
    for i in 460:
        c.exposure(DT,1.,0)
        c.before(DT)
    check(c.unconscious==0. and c._power>.98 and c.fatigue<.01,"recovery")
    for n in 121:c.exposure(DT,-5.,0)
    check(c.negative>.86 and c._glass.visible,"negative G")
    c.level=0
    for n in 350:c.exposure(DT,10.,0)
    check(c.events==1 and c.unconscious==0.,"arcade limit")
    c.level=1
    d.fuel=.92
    d.before(DT)
    h.before()
    var full:float=p.mass_ratio
    var dirty:float=p.bolt_drag
    for k in 6:g.craft.wing.pop()
    d.before(DT)
    h.before()
    check(full>p.mass_ratio+.04 and dirty>p.bolt_drag,"stores leave the wing")
    var lean:float=p.mass_ratio
    d.fuel=.21
    d.before(DT)
    h.before()
    check(lean>p.mass_ratio,"lighter at low fuel")
    p.engine=.85
    d._fuel_tick(.5)
    var cruise:float=d.burn_rate
    p.engine=1.
    d._fuel_tick(.5)
    check(d.burn_rate>cruise*1.35,"afterburner")
    var sounds=live.surface_sounds
    p.speed=175.
    g.condition.mark(1,55.,"test")
    c.load_g=1.
    for i in 8:sounds.mix(.06)
    check(sounds.gain>.02 and sounds.whistle.position.x<-1. and sounds.whistle.playing,"port wind")
    var pitch:float=sounds.flutter.pitch_scale
    c.load_g=6.
    for i in 5:sounds.mix(.06)
    check(sounds.flutter.pitch_scale>pitch,"rattle under load")
    g.paused=true
    sounds.mix(.05)
    check(not sounds.whistle.playing and not sounds.flutter.playing,"silence in pause")
    g.paused=false
    g._clear()
    await process_frame
    g.sortie.data.realism=2
    g.free_flight=false
    g.mission=-1
    g.kind=0
    await g.launch()
    live=g.sortie.live
    c=live.crew
    check(c.level==2 and live.eyes.strict and c.step==0 and g.distance_mode==2,"manual and cockpit")
    var start_pos:Vector3=g.player.position
    for i in 6:g._physics_process(DT)
    check(g.player.engine==0. and g.player.position==start_pos,"power off")
    await snap("01-start")
    g.action("power")
    check(c.step==1,"battery")
    g.action("power")
    check(c.step==2,"engine")
    for i in 161:g._physics_process(DT)
    check(c.step==3 and g.player.engine>0. and g.player.position.distance_to(start_pos)>.04,"running")
    g.action("skip")
    g.action("camera")
    check(g.distance_mode==2,"no external view")
    for n in 20:g._physics_process(DT)
    check(not g.player.stability_assist and g.player.assist_blend<.01,"manual stick")
    await snap("02-simulator")
    g._clear()
    await process_frame
    g.queue_free()
    await create_timer(.2).timeout
    print("[realism] ",checks," checks, ",failed," failures")
    quit(int(failed>0))
