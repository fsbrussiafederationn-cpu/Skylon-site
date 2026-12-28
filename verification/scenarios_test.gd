extends SceneTree
const Scenarios=preload("res://weather/scenarios.gd")
var world:Node3D
var camera:Camera3D
var player={"velocity":Vector3.ZERO}
var weather:=0
var quality:=2
var phase:="flight"
var passed:=0
var errors:=0

func _initialize():call_deferred("_start")
func check(result:bool,what:String):
    if result:passed+=1
    else:
        errors+=1
        push_error("Weather: "+what)

func _start():
    world=preload("res://valley.tscn").instantiate()
    root.add_child(world)
    camera=Camera3D.new()
    world.add_child(camera)
    camera.position=Vector3(0,7,1380)
    var s=Scenarios.new()
    world.add_child(s)
    var day=world.get_node("Day")
    var original=day.environment
    var land=world.get_node("Terrain").land
    var tile=world.get_node("Terrain/Tile_00_00")
    var cloud=world.get_node("Clouds")
    var vapor=cloud.material_override
    s.setup(self)
    check(day.environment==original and not s.is_processing(),"clear day isolation")
    check(tile.material_override==land and cloud.material_override==vapor,"original materials")
    for option in range(1,10):
        s.select(option)
        s._process(.55)
        check(s._current[option if option!=9 else 1]<.5,"smooth transition")
        s._process(2.6)
        check(day.environment!=original and s._env.sky!=original.sky,"local sky")
        check(tile.material_override!=land and cloud.material_override!=vapor,"local shader materials")
        check(s._current[option if option!=9 else 1]>.95,"option applied")
        check(s._lights.visible and s._lights.multimesh.instance_count>260,"runway LEDs")
        if option in [6,7,8]:
            check(s._rain.visible,"precipitation")
            camera.position.y=4600.
            s._process(.3)
            check(not s._rain.visible,"clear above clouds")
            camera.position.y=8.
            quality=0
            s._process(.3)
            check(s._rain.multimesh.visible_instance_count==1024,"low quality")
            quality=3
            s._process(.3)
            check(s._rain.multimesh.visible_instance_count==4096,"ultra quality")
            check(s._rain.material_override.get_shader_parameter("snow")==float(option==8),"rain vs snow")
        if option==7:
            s._process(maxf(.01,s._next_flash-s._time-.01))
            var before:float=s._sun.light_energy
            s._process(.12)
            check(s._sun.light_energy>before,"storm illumination")
            s._process(.72)
            check(is_equal_approx(s._sun.light_energy,before),"storm decay")
        if option==4:
            var ground:float=s._env.fog_density
            camera.position.y=2300.
            s._process(.5)
            check(s._env.fog_density<ground*.25,"valley fog")
            camera.position.y=7.
    s._process(150.)
    check(s._current[3]>.9,"night in day cycle")
    s.select(6)
    s._process(.3)
    s.select(1)
    s._process(3.)
    check(s._current[1]>.99 and not s._rain.visible,"interrupt transition")
    s.select(0)
    s._process(3.)
    check(day.environment==original and tile.material_override==land and cloud.material_override==vapor,"clear restores all overrides")
    check(not s.is_processing() and not s._lights.visible and not s._rain.visible,"clear cost")
    s.select(8)
    s._process(3.)
    check(s._rain.visible and tile.material_override==s._ground,"cold re-entry")
    s.free()
    check(day.environment==original and tile.material_override==land,"detach restores day")
    weather=3
    var b=Scenarios.new()
    world.add_child(b)
    b.setup(self)
    check(b._current[3]>.99 and b._lights.visible,"initial night")
    world.queue_free()
    await process_frame
    await process_frame
    print("[Weather] ",passed," passed, ",errors," failed")
    quit(1 if errors else 0)
