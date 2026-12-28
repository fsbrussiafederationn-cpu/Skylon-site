extends SceneTree
# Integrated weather and mixer checks. Use -- screenshots <path> on GLES.
const Climate=preload("res://weather/scenarios.gd")
const Mixer=preload("res://sound/audio.gd")
const ControlPanel=preload("res://next/sonic.gd")
class Pilot:
    extends Node3D
    var airborne:=true
    var velocity:=Vector3(.0,.0,-146.)
    var speed:=146.
    var wind:=Vector3(-4.,.0,1.6)
var game_world=preload("res://valley.tscn")
var world:Node3D
var camera:Camera3D
var player
var climate
var ground_map
var region_world
var phase:="flight"
var mission:=-1
var slalom:=false
var range_mode:=false
var free_flight:=true
var region:=0
var weather:=0
var effective_quality:=2
var volume:=1.
var kind:=0
var sound=Mixer.new()
var panel=ControlPanel.new()
var hud_note:=""
var checks:=0
var errors:=0
var plus:
    get:return self
func message(text):hud_note=text
func _initialize():call_deferred("_start")
func expect(valid:bool,what:String):
    checks+=1
    if not valid:
        push_error(what)
        errors+=1

func launch(zone:int,idx:int):
    region=zone
    weather=idx
    world=game_world.instantiate()
    world.get_node("Terrain").region=region
    world.get_node("Forest").region=region
    root.add_child(world)
    ground_map=world.get_node("Terrain")
    player=Pilot.new()
    world.add_child(player)
    camera=Camera3D.new()
    camera.far=64000.
    camera.fov=65.
    world.add_child(camera)
    camera.position=Vector3(0,7,1380)
    region_world=preload("res://maps/regions.gd").new()
    world.add_child(region_world)
    region_world.setup(self)
    climate=Climate.new()
    world.add_child(climate)
    climate.setup(self)
    climate.set_process(false)
    panel.start()

func capture(label:String):
    var args:=OS.get_cmdline_user_args()
    if args.size()!=2 or args[0]!="screenshots":return
    for i in 3:await RenderingServer.frame_post_draw
    root.get_texture().get_image().save_jpg(args[1]+"/"+label+".jpg",.96)
    print("Frame ",label)

func position(eye:Vector3,target:Vector3,dt:=.16):
    camera.position=eye
    camera.look_at(target)
    player.position=eye
    camera.reset_physics_interpolation()
    climate._process(dt)

func release():
    world.queue_free()
    await process_frame
    await process_frame

func _start():
    RenderingServer.global_shader_parameter_set("flight_quality",2.)
    root.add_child(sound)
    panel.g=self
    panel.ready()
    launch(0,6)
    var fx=climate.weather_fx
    expect(fx._bands.visible and fx._bands.multimesh.instance_count==11,"front and shower batch")
    expect(climate.rain_at(Vector3(-5000,0,0))>.9,"wet zone")
    expect(climate.rain_at(Vector3(8750,0,0))<.1,"dry zone")
    var under:Vector3=fx._positions[3]
    for i in 8:
        var anchor:Vector3=fx._positions[i]
        if anchor.x-.21*anchor.z>fx.front+1200.:
            anchor.y=32.
            under=anchor
            expect(climate.rain_at(under)>.6,"local precipitation under bank %d"%i)
    position(Vector3(3700.,2910.,750.),Vector3(175.,920.,820.))
    expect(not climate._rain.visible,"no rain behind boundary")
    await capture("passing-front")
    position(Vector3(-177.,5.,1210.),Vector3(204.,-7.,1370.))
    expect(climate._rain.visible,"drops in rain")
    var origin:float=fx.front
    player.velocity=Vector3.ZERO
    position(Vector3(130.,4.,1398.),Vector3(172.,.5,1386.),30.)
    expect(absf(origin-fx.front)>100.,"front moves")
    await capture("wet-apron")
    panel.choose("local",1)
    expect(climate.rain_at(Vector3(11120.,120.,0.))>.93,"uniform rain on request")
    panel.choose("local",1)
    weather=0
    climate.select(0)
    climate._process(3.1)
    expect(climate._drying and fx.damp(),"water remains when clouds clear")
    var puddles:=float(climate._taxi.get_shader_parameter("air_cover").x)
    climate._process(15.)
    expect(float(climate._taxi.get_shader_parameter("air_cover").x)<puddles,"progressive drying")
    await capture("drying-apron")
    climate._process(30.)
    expect(not fx.damp() and not climate.is_processing(),"clear idle after drying")
    weather=1
    climate.select(1)
    position(Vector3(-1920.,981.,3378.),Vector3(-100.,200.,-1310.),3.)
    expect(fx.dawn>.95,"morning inversion")
    await capture("mist")
    climate._process(72.)
    expect(fx.dawn<.02,"mist lifts")
    weather=8
    climate.select(8)
    position(Vector3(0,3.8,1290),Vector3(-1,1.7,967),4.)
    expect(fx._drift.visible and fx._drift_dir.x<0.,"spindrift and wind")
    await capture("spindrift")
    position(Vector3(262,418,328),Vector3(0,120,0))
    expect(not fx._drift.visible,"no drift aloft")
    weather=9
    climate.select(9)
    panel.choose("rate",1)
    climate._process(3.5)
    expect(is_equal_approx(climate._cycle,7.),"double daylight clock")
    panel.choose("save",1)
    climate._process(45.)
    panel.choose("load",1)
    expect(is_equal_approx(climate._cycle,7.) and climate._current[1]>.8,"restore clock and display")
    mission=0
    panel.choose("rate",1)
    expect(fx.speed==1.,"fixed clock for scripted missions")
    mission=-1
    panel.choose("night",1)
    expect(sound.night and panel.prefs.night,"night preset")
    panel.choose("test_right",1)
    expect(sound._test.playing and sound._test.stream.stereo,"right channel")
    panel.choose("night",1)
    await release()
    launch(2,4)
    position(Vector3(870.,290.,500.),Vector3(-5020.,404.,0.))
    expect(climate.weather_fx._bands.visible and climate.weather_fx._bands.multimesh.visible_instance_count==3,"sand curtain")
    await capture("dust-boundary")
    var density:float=climate._env.fog_density
    position(Vector3(-8040.,104.,-112.),Vector3(1150.,99.,0.),1.)
    expect(climate._env.fog_density>density*2.,"lower visibility inside sand")
    await capture("dust-inside")
    await release()
    launch(4,1)
    position(Vector3(2920.,427.,-3150.),Vector3(5070.,165.,-2780.),8.)
    await capture("urban")
    await release()
    sound.queue_free()
    await create_timer(.33).timeout
    await process_frame
    print("[Sonic] ",checks," checks, ",errors," failures")
    quit(int(errors>0))
