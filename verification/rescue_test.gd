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

const Mission=preload("res://sortie/scenario.gd")
const Rescue=preload("res://sortie/rescue.gd")
const Dt:=1./30.
func tap(at:Vector2):
    for value in [true,false]:
        var e:=InputEventScreenTouch.new()
        e.position=at
        e.index=5
        e.pressed=value
        root.push_input(e,true)

func fly(region:int,choice:int,timeout:=false):
    g.kind=1
    g.region=region
    g.weather=0
    g.free_flight=true
    g.mission=-1
    g.practice_start=1
    g.sortie.data.realism=1
    g.sortie.scenario=Mission.recovery(region,0)
    await g.launch()
    g.set_physics_process(false)
    var p=g.player
    var live=g.sortie.live
    var r=live.rescue
    var mate=r.mate
    var s=Rescue.Stage
    check(g.phase=="flight" and p.airborne and p.gear==0.,"airborne launch")
    check(r.stage==s.FIND and mate.visible and r.distance>700.,"search phase")
    check(mate.engine_out==1 and live.sections.bodies[mate].lost==2,"damage visible in 3D")
    r.choose(0)
    check(r.destination<0,"cannot bypass inspection")
    if timeout:
        r.clock=r.TIME_LIMIT-.01
        r.tick(.06)
        check(g.phase=="end" and not live.logbook.paired and g.reward==0,"timeout")
        g.to_menu()
        await process_frame
        return
    var before:Vector3=mate.position
    for i in 200:
        p.position+=p.velocity*Dt
        r.tick(Dt)
    check(mate.position.distance_to(before)>600. and r.confidence==0.,"moving encounter")
    p.position=mate.position+mate.basis.z*118.-mate.basis.x*34.+Vector3.UP*18.
    p.velocity=-mate.basis.z*118.
    g._follow(.34)
    for i in 30:
        p.position+=p.velocity*Dt
        live.sections.tick(Dt)
        r.tick(Dt)
    check(r.stage==s.INSPECT and r.confidence>0. and r.confidence<1.,"continuous inspection")
    g._follow(.2)
    if not region and not choice:await snap("01-contact")
    for i in 27:
        p.position+=p.velocity*Dt
        r.tick(Dt)
    check(r.stage==s.DECIDE and r.confidence>=1.,"pilot diagnosis")
    g._follow(.2)
    if not region and not choice:await snap("02-choose")
    var hud=g.hud
    var pick:Rect2=r.choice(hud,choice)
    check(not pick.intersects(r.choice(hud,1-choice)) and hud._hit(pick.get_center())=="rescue/%d"%choice,"touch menu")
    tap(pick.get_center())
    check(r.stage==s.ESCORT and r.destination==r.CHOICES[choice],"choice accepted")
    if r.stage!=s.ESCORT:r.choose(choice)
    var slowest:=INF
    var max_step:=0.
    var valid:=true
    for i in 6300:
        if r.stage>s.ESCORT:break
        var route:Vector3=r.gate-p.position
        var axis:=route.normalized()
        p.basis=Basis.looking_at(axis)
        p.velocity=axis*147.
        p.speed=147.
        p.position+=p.velocity*Dt
        var last:Vector3=mate.position
        r.tick(Dt)
        valid=valid and mate.position.is_finite() and mate.position.y>=g._ground(mate.position)
        max_step=maxf(max_step,last.distance_to(mate.position))
    check(r.stage==s.APPROACH and valid,"gate crossed %s/%s"%[region,choice])
    if r.stage!=s.APPROACH:
        g.to_menu()
        await process_frame
        return
    check(max_step<12.,"continuous escort %.2f m"%max_step)
    var longest:=0.
    for i in 7200:
        if r.stage==s.LANDED:break
        var last:Vector3=mate.position
        r.tick(Dt)
        var step:=last.distance_to(mate.position)
        longest=maxf(longest,step)
        var gap:float=mate.position.y-g._ground(mate.position)
        slowest=minf(slowest,gap)
        if i==620 and region==0 and choice==0:
            g.camera.position=mate.position+Vector3(-19.,6.,20.)
            g.camera.look_at(mate.position+Vector3.UP*1.6)
            await snap("03-approach")
    check(r.stage==s.LANDED and longest<9. and slowest>-.09,"smooth final gap %.2f / hop %.2f"%[slowest,longest])
    check(r.gear>.999 and p.strip_index(mate.position)==r.destination and r.speed<.1,"friend on runway")
    if not region and not choice:
        g.camera.position=mate.position+Vector3(-20.,8.,19.)
        g.camera.look_at(mate.position+Vector3.UP*1.6)
        await snap("04-landed")
    p.airborne=false
    p.position=r._center(1)
    p.speed=0.
    g.throttle=0.
    for i in 60:r.tick(Dt)
    check(g.phase!="end" and not live.logbook.paired,"other airfield is not a win")
    p.position=r.location
    p.speed=16.
    for i in 60:r.tick(Dt)
    check(not live.logbook.paired,"rollout is not a win")
    p.speed=0.
    var gold:int=g.gold
    for i in 60:r.tick(Dt)
    check(live.logbook.paired and g.phase=="end" and g.reward>0 and gold+g.reward==g.gold,"matched pair exactly once")
    g.to_menu()
    await process_frame
    await process_frame

func run():
    root.size=Vector2i(1280,588)
    g=load("res://main.tscn").instantiate()
    root.add_child(g)
    g.set_physics_process(false)
    for region in 5:
        for i in 2:
            await fly(region,i)
    await fly(0,0,true)
    g._clear()
    await process_frame
    g.queue_free()
    await create_timer(.2).timeout
    print("[rescue] ",checks," checks, ",failed," failures")
    quit(int(failed>0))
