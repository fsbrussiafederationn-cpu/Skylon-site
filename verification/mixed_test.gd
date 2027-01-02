extends SceneTree
## A short match shares the scenery with the campaign but not its score or save.
var g
var checks:=0
var failed:=0
const UP:=Vector3.UP
func _initialize():call_deferred("run")
func check(result:bool,what:String):
    checks+=1
    if not result:
        failed+=1
        push_error(what)

func snap(key:String):
    var dir:=OS.get_environment("PREVIEW_TEST_OUTPUT")
    if dir.is_empty():return
    g.world.reset_physics_interpolation()
    g.hud.queue_redraw()
    for i in 3:await RenderingServer.frame_post_draw
    root.get_texture().get_image().save_jpg(dir+key+".jpg",.96)

func run():
    root.size=Vector2i(1280,588)
    g=load("res://main.tscn").instantiate()
    root.add_child(g)
    g.set_physics_process(false)
    g.free_flight=false
    g.mission=-1
    g.kind=1
    g.sortie.data.arena[0]=PackedInt32Array([0,2,1])
    var progress:Dictionary=g.sortie.data.arena.duplicate(true)
    for region in 5:
        g.region=region
        g.sortie.preset(1).fab=region%3
        await g.launch()
        var s=g.sector
        check(s!=null and not g.arena and g.traffic.bots.size()==20,"mixed match, 20 aircraft")
        if not s:
            quit(1)
            return
        check(s.hp.size()==4 and s._health.size()==16 and s._health.count(4)==4,"4 outposts and 4 defenses")
        for p:Vector3 in s.centers:
            for off in [Vector3.ZERO,Vector3(235.,0.,169.),Vector3(-229.,0.,-163.)]:
                check(absf(g._ground(p+off)-p.y)<.2,"region %d / %s height %.2f"%[region,p+off,g._ground(p+off)])
        check(s.title(0).begins_with("ППД") and s.title(3).begins_with("ПВД"),"distinct sites")
        g.phase="flight"
        g.player.air_start(1,s.centers[0]+Vector3(0.,151.,590.),0.)
        g.gear_down=false
        g.cam_frame=Quaternion.IDENTITY
        g._mechanisms(2.5,Vector2.ZERO,0.)
        g._follow(1.)
        s.tick(.02)
        check(s._count[0]>=2 and s._count[1]>=1 and s._count[2]>=1,"grouped draws")
        check(not s.ground_mode and g.hud._hit(g.hud._ammo_rect.get_center())=="domain","air by default and ammunition touch")
        g.action("domain")
        check(s.ground_mode and s.preview_point.is_finite() and s.nearest==0,"switch to ground")
        if not region:
            await snap("01_preflight")
            g.action("chart")
            var chart=g.screen
            await process_frame
            var p:Vector3=s.centers[1]
            check(chart._area(chart._point(Vector2(p.x,p.z)))=="site_1","chart target hitbox")
            await snap("02_chart")
            chart.back()
            await process_frame
        var here:Vector3=s._positions[0]
        var chassis:float=s._angles[2]
        var antenna_yaw:float=s._clock
        s._move(.4)
        check(s._angles[2]==chassis and s._clock>antenna_yaw and s._count[4]>0 and s._count[5]>0,"antenna and turret independent from parked chassis")
        var saved_clock:float=s._clock
        var big_step:=0.
        var closest:=INF
        var prev:Vector3=s._positions[0]
        for frame in 1120:
            s._clock+=.1
            s._patrol(0,0,0)
            s._patrol(1,0,1)
            big_step=maxf(big_step,prev.distance_to(s._positions[0]))
            closest=minf(closest,s._positions[0].distance_to(s._positions[1]))
            prev=s._positions[0]
        check(big_step<1.1 and closest>11.5,"tank path continuous through both turns")
        s._clock=saved_clock
        s._move(0.)
        check(here.distance_to(s._positions[0])>.1,"patrol moves")
        var saved:int=g.rivals.lost_pips
        for t in 140:
            g.player.position+=g.player.velocity/60.
            s._defense(1./60.)
        check(g.rivals.lost_pips==saved+1,"defense warns and responds")
        if not region:
            g.camera.position=s.centers[0]+Vector3(194.,173.,300.)
            g.camera.look_at(s.centers[0],UP)
            await snap("03_garrison")
            g.camera.position=s._positions[2]+Vector3(10.,6.,14.)
            g.camera.look_at(s._positions[2]+UP*3.,UP)
            await snap("04_vehicle")
            g.camera.position=s._positions[0]+Vector3(10.,6.,14.)
            g.camera.look_at(s._positions[0]+UP*2.,UP)
            await snap("06_tank")
            g.camera.position=s.centers[1]+Vector3(182.,166.,315.)
            g.camera.look_at(s.centers[1],UP)
            await snap("05_camp")
            g._follow(1.)
        var p:Vector3=s._positions[2]+UP*2.
        for shot in 4:check(s.trace(p+UP*17.,p,false),"gun event")
        check(not s.trace(p+UP*17.,p,false) and s.kills==1 and not g.score,"destroyed gun cannot score twice")
        saved=g.rivals.lost_pips
        for t in 382:s._defense(1./60.)
        check(saved==g.rivals.lost_pips,"disabled threat")
        for n in 2:
            var a:Vector3=s._positions[n]
            check(s.trace(a+UP*14,a,true),"independent vehicle hit")
        check(s.kills==3 and g.score==1,"one point per three")
        var base_hp:int=s.hp[0]
        var base_stock:int=s.stock
        g.action("tag")
        check(s._falls.size()==1 and s.stock==base_stock-1 and not g.sparks.clip.active,"button selects ground load")
        if s._falls.size():
            s._falls[0].end=s.centers[0]
            s.tick(20.)
            check(s.hp[0]==base_hp-s.Plan.DAMAGE[s.fab],"footprint event")
        g.player.airborne=false
        g.player.position=Vector3(0.,.12,0.)
        g.player.speed=0.
        g.throttle=0.
        g.phase="runway"
        s._service(6.)
        check(s.stock==base_stock,"home service and reattach")
        check(g.sortie.data.arena==progress,"campaign save unchanged")
        if region in [0,4]:
            g.phase="flight"
            g.player.air_start(1,s.centers[0]+Vector3(0.,570.,1421.),0.)
            var old:int=g.wins
            var wallet:int=g.gold
            var book=g.sortie.live.logbook
            if region==0:
                for i in 4:s._damage(i,4,s.centers[i])
                check(s.cleared==4 and not s._remaining.has(1),"all four bases independently destroyed")
            else:
                g.score=4
                s._strike(4,5)
                s._strike(6,5)
                s._strike(5,5)
            check(g.phase=="end" and g.wins==old+1 and g.gold==wallet+150 and g.score==5,"last ground point wins instantly and pays once")
            check(s._win_time>0. and g._victory_fire and book.events.size()>=4,"wreck phase and flight evidence")
            s._point("Копия")
            g._finish("Опоздавшее попадание")
            check(g.wins==old+1 and g.score==5 and g.gold==wallet+150,"late damage and score events ignored")
            for t in 150:g._physics_process(1./60.)
            check(g.screen!=null and g.screen.panel=="end" and s._win_time<=0.,"end screen after final effects")
            check(g.sortie.data.arena==progress,"win does not touch campaign")
            if region==0:await snap("07_result")
        g._clear()
        await process_frame
    g.queue_free()
    await create_timer(.2).timeout
    print("[Mixed] ",checks," checks, ",failed," failures")
    quit(int(failed>0))
