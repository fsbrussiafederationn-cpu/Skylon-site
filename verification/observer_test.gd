extends SceneTree
## Exercise the same absolute touch coordinates as on Android, with a
## distinct prior finger held across the loss of the aircraft.
const DT:=1./60.
var g
var failed:=0
var checks:=0
func _initialize():call_deferred("run")
func check(ok:bool,label:String):
    checks+=1
    if not ok:
        push_error(label)
        failed+=1

func touch(pos:Vector2,down:bool,id:=3):
    var e:=InputEventScreenTouch.new()
    e.position=pos
    e.index=id
    e.pressed=down
    g.observer._input(e)

func tap(pos:Vector2):
    touch(pos,true)
    touch(pos,false)

func snap(name_:String):
    var folder:=OS.get_environment("PREVIEW_TEST_OUTPUT")
    if folder.is_empty():return
    g.world.reset_physics_interpolation()
    for i in 3:await RenderingServer.frame_post_draw
    root.get_texture().get_image().save_jpg(folder+name_+".jpg",.96)

func run():
    root.size=Vector2i(1280,588)
    g=load("res://main.tscn").instantiate()
    root.add_child(g)
    g.set_physics_process(false)
    g.free_flight=false
    g.mission=-1
    g.kind=1
    await g.launch()
    g.phase="flight"
    g.player.air_start(1,Vector3(10.,975.,1320.),0.)
    g.gear_down=false
    g.cam_frame=Quaternion.IDENTITY
    g._mechanisms(2.5,Vector2.ZERO,0.)
    g._follow(1.)
    g.cabin.active(true)
    g.score=2
    g.lives=1
    var killer:Node3D=g.traffic.bots[7]
    killer.position=g.player.position+Vector3(86.,40.,170.)
    var first:Vector3=g.player.position
    var balance:int=g.gold
    g.hud._held[5]="pulse"
    g.rivals.hit(killer,true)
    var o=g.observer
    check(g.phase=="end" and is_instance_valid(o) and g.screen.panel=="observer","two buttons replace the end sheet")
    if not o:
        quit(1)
        return
    check(not g.hud.visible and g.hud._held.is_empty() and not g.cabin.enabled and g.craft.visible,"no stuck controls or cockpit")
    check(o.target==killer and not o.watch and g.gold==balance+40,"prioritize the real attacker and credit once")
    check(not o.home.intersects(o.view) and g.hud._area.encloses(o.home) and g.hud._area.encloses(o.view),"touch areas")
    g.performance.sync(g,true)
    check(g.live_preview and g.surface.render_target_update_mode==SubViewport.UPDATE_ALWAYS,"end screen does not freeze 3D flight")
    tap(o.home.get_center())
    for i in 135:g._physics_process(DT)
    touch(o.home.get_center(),false,5)
    check(g.observer==o and g.player.position.distance_to(first)>20. and not g.air_effects.own_fall.grounded,"old touch suppressed with visible fall")
    await snap("observer")
    tap(o.view.get_center())
    var prev:Vector3=g.camera.position
    for i in 150:g._physics_process(DT)
    check(o.watch and o.target==killer and g.camera.position.distance_to(killer.position)<58.,"actual attacker's view")
    check(g.camera.position.distance_to(prev)>100. and g.gold==balance+40,"live motion after loss")
    await snap("attacker")
    tap(o.view.get_center())
    check(o.watch and o.target!=killer,"cycle opponent")
    var other:Node3D=o.target
    other.set_meta("round_hp",0)
    g._physics_process(DT)
    check(o.target!=other and o.watch,"skip wreck")
    for j in 2200:
        if g.air_effects.own_fall.grounded:break
        g._physics_process(DT)
    check(g.air_effects.own_fall.grounded and g.air_effects.impacts==1,"own fall keeps running during spectator view")
    tap(o.size*.5)
    for i in 250:g._physics_process(DT)
    check(not o.watch and g.air_effects.clouds.visible_instance_count>2 and g.player.visible,"return to burning wreck")
    await snap("observer_rest")
    tap(o.home.get_center())
    check(g.phase=="menu" and g.screen.panel=="hangar" and g.observer==null,"return to hangar")
    check(g.gold==balance+40,"no duplicate reward")
    await process_frame
    g.queue_free()
    await create_timer(.3).timeout
    print("[Observer] ",checks," checks, ",failed," failures")
    quit(int(failed>0))
