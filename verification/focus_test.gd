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
func advance(n:int):
    for j in n:
        g._closest()
        g._round(DT)
func snap(key:String):
    if output.is_empty():return
    g.hud._physics_process(DT)
    g.world.reset_physics_interpolation()
    for j in 3:
        g.hud.queue_redraw()
        await RenderingServer.frame_post_draw
    root.get_texture().get_image().save_jpg(output+key+".jpg",.96)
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
    await g.launch()
    g.phase="flight"
    g.notice_time=0.
    g.hint=""
    g.altitude=2190.
    g.clock=30.
    g.alert_time=600.
    g.player.air_start(0,Vector3(0,2340,1030),0.)
    g.cam_frame=Quaternion.IDENTITY
    g.gear_down=false
    g._mechanisms(2.5,Vector2.ZERO,0.)
    g._follow(1.)
    var ring=g.focus_ring
    var bots=g.traffic.bots
    var a:Node3D=bots[0]
    var b:Node3D=bots[1]
    var origin:Vector3=g.player.position
    for j in bots.size():bots[j].position=origin+Vector3(4040+j*90,80,0)
    var cycle_pos:Vector2=g.hud._buttons.cycle.get_center()
    advance(1)
    check(g.hud._hit(cycle_pos)=="orbit","no invisible hit zone")
    g.action("tag")
    advance(1)
    check(g.sparks.token.visible and g.tag_target==-1 and g.sparks.other==null,"empty space still plays")
    advance(539)
    check(g.score==0,"no point")
    a.position=origin+Vector3(-37,14,-210)
    b.position=origin+Vector3(65,35,-395)
    bots[2].position=origin+Vector3(80,0,-140)
    advance(89)
    check(not ring.ready and ring.index==0 and ring.count==2,"no early credit, closer off-axis ignored")
    check(g.hud._hit(cycle_pos)=="cycle","button accepts touch")
    advance(1)
    check(ring.ready,"1.5 s")
    g.action("cycle")
    check(ring.index==1 and not ring.ready and ring.time==0.,"cycle resets")
    advance(53)
    var before:float=ring.time
    g.paused=true
    g._physics_process(3.)
    g.paused=false
    check(ring.time==before,"no charge during pause")
    await snap("charge")
    advance(37)
    check(ring.ready,"second contact ready")
    await snap("locked")
    g.hud.look=Vector2(PI,0.)
    g.hud.looking=true
    g._follow(1.)
    advance(1)
    check(ring.ready and ring.index==1,"look around")
    g.action("tag")
    ring._reply=.05
    advance(5)
    check(g.missed and ring.flash>0. and ring.rest[1]>0.,"counter event")
    advance(550)
    check(g.score==0,"lost contact stays lost")
    b.position=origin+Vector3(0,0,-3001)
    advance(1)
    check(ring.index==0,"range")
    advance(91)
    a.position=origin+Vector3(80,0,-140)
    advance(1)
    check(not ring.ready and ring.count==0,"leave focus")
    a.position=origin+Vector3(0,0,-390)
    advance(90)
    ring.rest[0]=20.
    g.action("tag")
    advance(10)
    a.position=origin+Vector3(50,0,300)
    advance(1)
    check(g.missed and g.sparks.other==null,"cannot redirect to another contact")
    # The fixture advances many ticks manually, between two rendered frames.
    g.camera.physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
    g.hud.look=Vector2.ZERO
    g.hud.looking=false
    g._follow(1.)
    g.world.reset_physics_interpolation()
    for j in bots.size():bots[j].position=origin+Vector3(5800+j*90,80,0)
    var dot=g.hud.motion_dot
    a.position=origin+Vector3(0,0,-580)
    for i in 12:
        a.position.x+=1.2
        advance(1)
        dot.update(g.hud,DT)
    check(dot.active and dot.offset.x>1.,"moving arcade dot")
    await snap("motion")
    for i in 50:
        a.position.x+=1.2
        g.player.position.x+=1.2
        g._follow(DT)
        advance(1)
        dot.update(g.hud,DT)
    check(dot.offset.length()<1.,"no false lead in parallel flight")
    a.position=g.player.position+Vector3(0,0,-g.Rules.PULSE_RANGE-.01)
    advance(1)
    dot.update(g.hud,DT)
    check(not dot.active,"hide immediately beyond range")
    g.to_menu()
    await process_frame
    g.queue_free()
    await create_timer(.48).timeout
    print("[Focus] ",checks," checks, ",bad," failures")
    quit(int(bad>0))
