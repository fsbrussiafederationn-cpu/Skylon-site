extends SceneTree
var g
var bad:=0
var checks:=0
var output:=""
const DT:=1./60.
func _initialize():call_deferred("run")
func check(ok:bool,msg:String):
    checks+=1
    if not ok:
        bad+=1
        push_error(msg)

func run():
    output=OS.get_environment("PREVIEW_TEST_OUTPUT")
    root.size=Vector2i(1280,720)
    g=load("res://main.tscn").instantiate()
    root.add_child(g)
    g.set_physics_process(false)
    g.free_flight=false
    g.kind=0
    g.quality=1
    g.mission=-1
    g.screen._click("start")
    g.screen._click("mode_0")
    g.screen._click("bot_grade")
    check(g.service.get("rival_grade",0)==2,"setup screen grade")
    await g.launch()
    g.phase="flight"
    g.alert_time=600.
    g.altitude=3890.
    g.clock=30.
    g.player.air_start(0,Vector3(0,4100,1030),0.)
    g.cam_frame=Quaternion.IDENTITY
    g.gear_down=false
    g._mechanisms(2.5,Vector2.ZERO,0.)
    g._follow(1.)
    var r=g.rivals
    var pilots=g.traffic._pilots
    var p=pilots[0]
    var origin:Vector3=g.player.position
    for j in pilots.size():pilots[j].node.position=origin+Vector3(12000+j*90,80,0)
    check(r.grade==2,"difficulty applied")
    p.node.position=origin+Vector3(-38,5,490)
    p.node.basis=Basis.IDENTITY
    r._random.seed=1
    r._assign()
    check(p.chasing and r._following[0]==0 and r._following[1]<0,"limited chase")
    check(r._eligible(p),"near")
    p.node.rotate_y(PI)
    check(not r._eligible(p),"looking elsewhere")
    p.node.basis=Basis.IDENTITY
    p.node.position.z+=1200
    check(not r._eligible(p),"too far")
    p.node.position.z-=1200
    var previous:int=p.stock.remaining
    for t in 36:
        p.stock.advance(DT)
        r.tick(DT)
        if t==0:r._cues[0].hit=true
        g.pulses.tick(DT,false)
    check(previous-p.stock.remaining==g.Rules.RIVAL_TAPS[2],"finite burst")
    check(r.lost_pips==1 and g.lives==3 and r.side.x<0. and r.side.y>0. and r.impact_left>0.,"damage from rear left")
    check(p.break_left>0. and g.pulses._visual.visible,"break and visible cues")
    r.hit(p.node)
    var a:Basis=g.camera.basis
    g.up.mobile.prefs.reduced=true
    r.shake()
    check(a.is_equal_approx(g.camera.basis),"reduced flash mode")
    g.up.mobile.prefs.reduced=false
    r.shake()
    check(not a.is_equal_approx(g.camera.basis),"short feedback")
    g.player.airborne=false
    r.tick(DT)
    check(not r.busy and not p.chasing,"no pressure on runway")
    g.player.airborne=true
    p.stock.refill()
    p.break_left=0.
    for t in 90:
        p.stock.take()
        if p.stock.locked:break
        p.stock.advance(.1)
    previous=p.stock.remaining
    r._play(p)
    check(previous==p.stock.remaining and p.stock.locked,"bot heat lock")
    p.stock.advance(10.)
    r._play(p)
    check(p.stock.remaining==previous-1,"bot heat reset")
    p.stock.remaining=0
    p.break_left=0.
    r._play(p)
    check(p.stock.remaining==0,"empty")
    g.traffic.respawn(0)
    check(p.stock.remaining==p.stock.capacity and not p.stock.locked and not p.chasing,"new life")
    g.to_menu()
    await process_frame
    g.queue_free()
    await create_timer(.48).timeout
    print("[Rivals] ",checks," checks, ",bad," failures")
    quit(int(bad>0))
