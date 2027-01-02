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

const History=preload("res://sortie/service_history.gd")
const Plan=preload("res://sortie/plan.gd")

func run():
    var legacy=Plan.new()
    legacy.restore({"schema":1,"slot":{1:2},"paint":{3:"ok"},"logbook":{555:true},"patches":"no"})
    check(legacy.data.schema==2 and legacy.data.slot[1]==2 and legacy.data.paint[3]=="ok" and not legacy.data.patches and legacy.data.logbook.is_empty(),"upgrade preserves old fields")
    var malformed:=History.read({0:{"list":[null,97,{"date":"not a date"},{"date":"2019-13-40","landings":1}],"runs":-1},1:"hi",7:[]})
    check(malformed.size()==1 and malformed[0].list.is_empty() and malformed[0].runs==0,"reject bad data")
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
    var h=live.health
    h.strike(h.Panels.TIP,99.,Vector3(-6.,2.,3.))
    h.strike(h.Panels.TIP,99.,Vector3(-6.,2.,3.))
    check(h.spar.detached>0,"wing tip")
    h._was_ground=false
    p.airborne=false
    p.velocity=Vector3.ZERO
    p.position=Vector3(0.,.12,623.)
    h.tick(DT)
    check(live.logbook.emergency_landings==1,"actual landing")
    h.restore()
    check(live.logbook.repairs==1 and h.spar.detached==0 and h.spar.total==0,"actual repair")
    g.clock=440.6
    g._finish("Посадка",true)
    History.commit(g)
    var rec:=History.entry(g,1)
    check(rec.repairs==1 and rec.landings==1 and rec.runs==1 and rec.list.size()==1,"single credit")
    check(rec.list[0].seconds==441 and rec.list[0].mask&1,"time + actual damage")
    g.to_menu()
    await process_frame
    var prev_xp:int=g.xp
    var prev_g:int=g.gold
    var s=g.screen
    s._click("hangar")
    s._click("history")
    check(s.panel=="maintenance" and s.history.record==rec,"in hangar")
    check(not g.sortie.data.patches and s.history.decal.marks.is_empty(),"no tags by default")
    s._click("stamps")
    check(s.history.decal.marks.size()==1 and s.history.decal.marks[0].get_child(0).text==History.local_date(rec.list[0].date),"date stamp")
    await snap("01-service")
    s._click("inspect")
    await snap("02-plate")
    s._click("inspect")
    s._click("back")
    g.queue_free()
    await process_frame
    g=load("res://main.tscn").instantiate()
    root.add_child(g)
    g.set_physics_process(false)
    check(g.gold==prev_g and g.xp==prev_xp and History.entry(g,1)==rec and g.sortie.data.patches,"reload journal")
    check(History.entry(g,0).list.is_empty(),"per aircraft")
    s=g.screen
    s._click("hangar")
    var e=rec.list[0]
    var pages:=[]
    for j in 17:
        var row:Dictionary=e.duplicate()
        row.date="2026-12-%02d"%(31-j)
        row.mask=1<<(j%2)
        row.region=j%5
        row.landings=j%2
        pages.append(row)
    for id in g.Fleet.COUNT:
        if id>2:g.purchases.append(id)
        g.sortie.data.logbook[id]={"runs":34,"list":pages,"repairs":17,"landings":9}
    g.sortie.data.logbook=History.read(g.sortie.data.logbook)
    for id in g.Fleet.COUNT:
        s._select(id)
        s._click("history")
        check(s.history.record.list.size()==History.CAP,"bounded rows")
        check(s.history.decal.marks.size()>0,"attach to actual model %d"%id)
        for tag in s.history.decal.marks.values():
            check(tag.global_position.is_finite() and absf(tag.global_position.x)>.4,"mark inside model")
        s._click("next")
        check(s.history.index==4,"older records")
        s._click("prev")
        if id in [0,1,2,3,4,5,11,13,14,16]:
            await snap("m%02d"%id)
            s._click("inspect")
            await snap("p%02d"%id)
        s.back()
        check(s.panel=="hangar","return to hangar")
    s._click("history")
    s._click("stamps")
    check(not g.sortie.data.patches and s.history.decal.marks.is_empty() and s.history.record.list.size()==History.CAP,"hidden; keeps history")
    s.back()
    await snap("03-hangar")
    g._clear()
    await process_frame
    g.queue_free()
    await create_timer(.2).timeout
    print("[service_history] ",checks," checks, ",failed," failures")
    quit(int(failed>0))
