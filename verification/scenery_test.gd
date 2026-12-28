extends SceneTree
# Run with "-- screenshots" on GLES for optical and route inspection.
const Ambience=preload("res://scenery/ambience.gd")
const Scenarios=preload("res://weather/scenarios.gd")
class Flyer:
    extends Node3D
    var airborne:=true
    var velocity:=Vector3(0.,0.,-220.)
    var speed:=220.

class Neighbors:
    extends Node3D
    var bots:=[]
var world:Node3D
var camera:Camera3D
var player:=Flyer.new()
var weather:=0
var quality:=2
var effective_quality:=2
var detail_clouds:=-1
var phase:="flight"
var passed:=0
var errors:=0
var climate
var scenery
var region:=0
var distance_mode:=0
var traffic
var performance={"level":0}
var ground_map
var kind:=1

func _initialize():call_deferred("_start")
func check(result:bool,what:String):
    if result:passed+=1
    else:
        errors+=1
        push_error("Environment: "+what)

func aim(point:Vector3,target:Vector3):
    camera.position=point
    player.position=point-Vector3(0,6,25)
    camera.look_at(target)
    camera.reset_physics_interpolation()
    scenery.tick(.17)

func snap(tag:String):
    if not "screenshots" in OS.get_cmdline_user_args():return
    for i in 2:await RenderingServer.frame_post_draw
    root.get_texture().get_image().save_jpg("/dev/shm/p5/atm-"+tag+".jpg",.96)
    print("SAVED ",tag)

func _weather(idx:int):
    weather=idx
    climate.select(idx)
    climate._process(3.2)
    scenery.tick(.2)

func _start():
    RenderingServer.global_shader_parameter_set("flight_quality",2.)
    world=preload("res://valley.tscn").instantiate()
    world.get_node("Terrain").region=region
    world.get_node("Forest").region=region
    root.add_child(world)
    ground_map=world.get_node("Terrain")
    world.add_child(player)
    camera=Camera3D.new()
    camera.far=64000.
    camera.fov=65.
    world.add_child(camera)
    camera.position=Vector3(0,15,1440)
    climate=Scenarios.new()
    world.add_child(climate)
    climate.setup(self)
    climate.set_process(false)
    scenery=Ambience.new()
    world.add_child(scenery)
    scenery.setup(self)
    var way=scenery._way
    check(scenery._rapids.mouth.y < -12.,"stream reaches alpine lake")
    check(scenery._rapids._stones.multimesh.instance_count>130,"rocky banks")
    aim(Vector3(-2520,374,-3060),Vector3(-2690,297,-3355))
    await snap("cascade")
    check(way._stations==3 and way._body.size()==4,"rail and road batches")
    for x in [way.TRACK,way.ROAD]:
        var clearance:=INF
        var grade:=0.
        for j in 1690:
            var z:float=-4200.+4.965*j
            clearance=minf(clearance,way.at(z)-ground_map.ground_height(x,z))
            grade=maxf(grade,absf(way.at(z)-way.at(z-1.)))
        check(clearance>0. and grade<.095,"viaduct fits terrain %.2f %.2f"%[clearance,grade])
    for m in way._body.size():
        var tf:Transform3D=way._lead[m]
        scenery.tick(.31)
        var moved:Transform3D=way._lead[m]
        check(tf.origin.distance_to(moved.origin)>2.,"vehicle advances")
        check(is_equal_approx(way.at(moved.origin.z),moved.origin.y),"vehicle follows roadway")
    var z:float=way._lead[3].origin.z
    aim(Vector3(782.,118.,z+145),Vector3(669.,12.,z))
    await snap("traffic")
    var solar:Vector3=world.get_node("Sun").basis.z
    aim(Vector3(0,2100,0),solar*4500.+Vector3(0,2100,0))
    check(scenery._rays.visible,"sky rays")
    await snap("rays")
    var stack=scenery._cloud
    check(stack.BANKS.size()==40 and stack._centers.size()==200,"cloud cells")
    for i in stack.BANKS.size():
        var point:Vector3=stack.center_at(i*5)
        check(stack.extinction(point)>.65,"volume %d"%i)
        check(stack.extinction(Vector3(point.x,6400.,point.z))==0.,"upper gap")
    var bank:Vector3=stack.center_at(40)
    camera.position=bank
    for j in 24:scenery.tick(1./60.)
    check(scenery._fog.visible and scenery._depth>.8,"in cloud")
    await snap("within")
    aim(Vector3(0.,5800.,0.),Vector3(0.,1900.,-6400.))
    for j in 36:scenery.tick(1./60.)
    check(not scenery._fog.visible and scenery._depth<.01,"clear of cloud")
    for j in 120:
        player.position+=player.velocity/60.
        scenery.tick(1./60.)
    check(scenery._ribbon.tracks==2,"two engine trails")
    camera.position=player.position+Vector3(140.,96.,-110.)
    camera.look_at(player.position+Vector3(0.,.0,95.))
    camera.reset_physics_interpolation()
    await snap("wakes")
    traffic=Neighbors.new()
    world.add_child(traffic)
    for k in 3:
        var bot:=Node3D.new()
        bot.set_meta("kind",k)
        bot.position=player.position+Vector3(140.*k,0.,0.)
        traffic.bots.append(bot)
        traffic.add_child(bot)
    for i in 4:
        for bot in traffic.bots:bot.position.z-=20.
        scenery.tick(.115)
    check(scenery._ribbon.tracks==4,"two distant jet trails, no propeller trail")
    for bot in traffic.bots:bot.visible=false
    player.position=Vector3(0,7,1250)
    player.airborne=false
    player.speed=0.
    aim(Vector3(0.,17.,1450.),Vector3(0.,567.,-900.))
    for j in 80:scenery.tick(.105)
    check(scenery._ribbon._history.is_empty(),"wake fades after landing")
    region=1
    _weather(3)
    check(scenery._curtain.visible and not scenery._rays.visible,"arctic night sky")
    await snap("arctic")
    _weather(7)
    for i in 120:
        climate._process(.016667)
        scenery.tick(.016667)
        if scenery._arc and scenery._arc.visible:
            await snap("storm")
            break
    check(scenery._arc and scenery._arc.visible,"visible fork")
    check(scenery._glass.visible,"lens droplets")
    distance_mode=2
    scenery.tick(.2)
    check(not scenery._glass.visible,"cockpit owns lens")
    distance_mode=0
    aim(Vector3(0,9,1470),Vector3(0,10,0))
    await snap("rain")
    _weather(0)
    aim(Vector3(0,2340.,0),Vector3(3000,2395.,300.))
    check(scenery._bow.visible,"rain rainbow")
    await snap("bow")
    for i in 4:
        effective_quality=i
        detail_clouds=-1
        scenery.tick(.1)
        check(stack._tier==i,"cloud detail")
        check(way._quality==i,"road detail")
    detail_clouds=1
    scenery.tick(.1)
    check(stack._tier==1,"cloud detail override")
    performance.level=2
    scenery.tick(.1)
    check(stack._tier==0 and not scenery._ribbon.visible,"thermal fallback")
    world.queue_free()
    await process_frame
    await process_frame
    print("[Scenery] ",passed," passed, ",errors," failed")
    quit(int(errors>0))
