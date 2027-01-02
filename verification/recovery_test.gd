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

const Book=preload("res://career/profiles.gd")
const Rescue=preload("res://sortie/scenario.gd")
const Chance=preload("res://sortie/second_chance.gd")
func run():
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
    current_scene=g
    var buffer=live.samples
    var health=live.health
    g.gold=9751
    g.xp=12345
    var bolt=health.Panels
    health.strike(bolt.TIP,99.,Vector3(-6.,2.,3.))
    health.strike(bolt.TIP,99.,Vector3(-6.,2.,3.))
    health.strike(bolt.TANK,92.,Vector3(.4,2.,-.8))
    health.leak=.0009
    health.extinguishers=0
    health.damaged_leg=1
    health.spar.stuck[1]=.15
    health.panels=Vector2(.6,.15)
    g.flap_down=true
    g.condition.integrity[4]=0.
    health.before()
    live.thermal=3
    live.chaff=5
    g.pulses.stock.remaining=97
    g.pulses.stock.heat=84.
    g.pulses.stock.locked=true
    g.dynamics.fuel=.294
    g.sortie.active.radar=1
    for i in 101:
        p.position.x=i*2.
        p.pitch=.002*i
        p.basis=Basis(Vector3.RIGHT,p.pitch)
        g.recorder.tick(g,.25)
        buffer.tick(g)
    check(buffer._ring.size()==65,"fixed ring")
    check(buffer.select(g.recorder.now).t==17.25,"exact time")
    var stored:int=g.craft.wing.count
    var lost:int=health.spar.detached
    var limit:float=health.spar.wear[0]
    var before:Vector3=p.velocity
    g.condition.integrity[4]=100.
    g.pulses.stock.remaining=0
    g.dynamics.fuel=.01
    health.parts[0]=0.
    health.spar.wear[0]=0.
    g.player.crashed=true
    g._finish("Проверка тренировки")
    var original_g:int=g.gold
    var original_xp:int=g.xp
    var attempts:int=g.runs
    var main:=FileAccess.get_file_as_bytes(Book.dir()+Book.MAIN)
    var backup:=FileAccess.get_file_as_bytes(Book.dir()+Book.BACKUP)
    check(buffer.start(g),"scene launch")
    await scene_changed
    g=current_scene
    g.set_physics_process(false)
    for i in 300:
        if g.phase=="flight" and not g.starting:break
        await process_frame
    check(g.phase=="flight" and g.recovery and g.free_flight and not g.traffic,"independent training")
    if not g.sortie.live:
        push_error("training not loaded")
        quit(1)
        return
    live=g.sortie.live
    p=g.player
    check(g.recovery.stretch==8. and p.position.x==136. and is_equal_approx(p.pitch,.136) and p.velocity==before,"flight pose and velocity at -8s")
    check(g.gold==original_g and g.xp==original_xp and g.runs==attempts,"original score")
    check(live.health.parts[0]>0. and live.health.leak==.0009 and live.health.damaged_leg==1,"independent subsystem state")
    check(live.health.spar.detached==lost and lost!=0 and live.health.spar.wear[0]==limit and int(p.get_meta("detached",0))==lost,"panels restored")
    check(g.condition.integrity[4]==0. and g.craft.engine_out==1,"failed engine")
    check(g.craft.wing.count==stored and g.pulses.stock.remaining==97 and g.pulses.stock.locked and g.pulses.stock.heat==84.,"gun and stores")
    check(g.dynamics.fuel==.294 and live.thermal==3 and live.chaff==5,"fuel and decoys")
    check(live.cfg.radar==1 and live.cfg.realism==1,"flight setup")
    check(not has_meta(Chance.META),"consumed token")
    for i in 45:g._physics_process(DT)
    check(p.position.x!=136. or p.position.z< -3800.,"pilot regained control")
    g._award("Недействительно",400,500)
    g._finish("Проверка победы",true)
    g.save_state()
    check(g.gold==original_g and g.xp==original_xp and g.reward==0 and g.runs==attempts,"zero rewards")
    check(main==FileAccess.get_file_as_bytes(Book.dir()+Book.MAIN) and backup==FileAccess.get_file_as_bytes(Book.dir()+Book.BACKUP),"both profile files unchanged byte-for-byte")
    var original_ticket=g.recovery
    g.screen._click("again")
    await scene_changed
    g=current_scene
    g.set_physics_process(false)
    for i in 300:
        if g.phase=="flight" and not g.starting:break
        await process_frame
    check(g.phase=="flight" and g.recovery==original_ticket and not g.traffic,"restart repeats the same flight snapshot")
    check(g.player.velocity==before and g.sortie.live.health.spar.detached==lost,"restart resets every previous practice change")
    check(main==FileAccess.get_file_as_bytes(Book.dir()+Book.MAIN) and backup==FileAccess.get_file_as_bytes(Book.dir()+Book.BACKUP),"restart keeps the two original files")
    g.to_menu()
    await scene_changed
    g=current_scene
    g.set_physics_process(false)
    check(g.phase=="menu" and not g.recovery and g.gold==original_g and g.runs==attempts,"normal menu restored")
    g._clear()
    await process_frame
    g.queue_free()
    await create_timer(.2).timeout
    print("[recovery] ",checks," checks, ",failed," failures")
    quit(int(failed>0))
