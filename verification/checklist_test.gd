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

func press(at:Vector2,value:bool,id:=0):
    var e:=InputEventScreenTouch.new()
    e.position=at
    e.index=id
    e.pressed=value
    root.push_input(e,true)

func tap(at:Vector2):
    press(at,true)
    press(at,false)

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
    var h=g.hud
    var c=live.checklist
    var sys=live.health
    var s=live.support
    var status:Rect2=h._buttons.status
    var center:=status.get_center()
    var right:=center+Vector2.RIGHT*status.size.x*.37
    var left:=center-Vector2.RIGHT*status.size.x*.37
    var before:Transform3D=g.camera.transform
    tap(right)
    check(c.inspect==1 and not g.condition.expanded,"right wing gesture")
    for n in 40:
        c.tick(DT)
        g._follow(DT)
    check(c.blend>.999 and g.camera.position.distance_to(before.origin)>5.,"camera inspection")
    await snap("01-focus")
    tap(right)
    for n in 40:
        c.tick(DT)
        g._follow(DT)
    check(c.inspect==-1 and c.blend==0. and g.camera.position.distance_to(before.origin)<2.,"normal view")
    g.distance_mode=2
    g._follow(DT)
    tap(left)
    for n in 50:
        c.tick(DT)
        g._follow(DT)
    check(g.distance_mode==2 and g.looking.x>1.5,"look left from seat")
    check(g.cabin.exterior.visible and g.cabin.exterior._bound,"section geometry in side view")
    await snap("01-seat")
    live.sections.detach(p,1,p.velocity)
    for i in 45:live.sections.tick(DT)
    g._follow(DT)
    check(not g.cabin.exterior.shells[0].visible and g.cabin.exterior.shells[1].visible,"actual lost section on left only")
    await snap("01-seat-cut")
    live.sections.restore(p)
    tap(center)
    g.distance_mode=0
    for n in 62:
        c.tick(DT)
        g._follow(DT)
    sys.strike(4,51.,Vector3(-3.2,2.,4.))
    g.flap_down=true
    g._mechanisms(2.,Vector2.ZERO,0.)
    sys.mark(0,39.)
    sys.tick(DT)
    tap(center)
    check(g.condition.expanded>0.,"status tap")
    c.layout(h)
    press(h._buttons.stick.get_center(),true,3)
    tap(c.keys.plus.get_center())
    check(sys.manual_trim>.09 and h._held.has(3),"trim while holding stick")
    press(h._buttons.stick.get_center(),false,3)
    tap(c.keys.neutral.get_center())
    check(sys.manual_trim==0.,"trim reset")
    await snap("02-panel")
    tap(c.keys.tab1.get_center())
    c.layout(h)
    check(c.page==1 and "release" in c.keys,"emergency tab")
    sys.mark(1,140.)
    tap(c.keys.release.get_center())
    check(sys.released,"reserve release action")
    g._mechanisms(4.5,Vector2.ZERO,0.)
    sys.strike(10,82.,Vector3(-.6,.6,1.3))
    c.tick(.2)
    await snap("03-reserve")
    tap(c.keys.tab2.get_center())
    c.layout(h)
    tap(c.keys.tower.get_center())
    check(c.page==2 and g.traffic.priority and s.priority and s._lights.visible,"priority")
    check(g.traffic.civil._occupied(Vector3(10000.,4000.,0.),Vector3.ZERO),"instructor defers")
    tap(c.keys.left_check.get_center())
    check(s.side==0 and s.wingman.visible and not g.traffic.bots.has(s.wingman),"friendly inspector")
    var msg:String=s.outside(0)
    check("гидр" not in msg and "бак" not in msg and "течь" not in msg,"outside only")
    for j in 340:
        s.tick(DT)
        c.tick(DT)
    check(s._spoken and s.report==msg,"observed actual side")
    await snap("04-tower")
    tap(c.keys.tower.get_center())
    check(not g.traffic.priority and not s.priority,"priority cleared")
    sys.parts[2]=0.
    s.tick(.5)
    tap(c.keys.right_check.get_center())
    check(s.side==-1 and not s.wingman.visible,"no transmission")
    tap(c.keys.close.get_center())
    check(g.condition.expanded==0.,"close button")
    h.set_anchors_preset(Control.PRESET_TOP_LEFT)
    for w in [960,1080,1280,1560]:
        h.size=Vector2(w,585.)
        h._layout()
        for i in 3:
            c.page=i
            c.layout(h)
            check(h._area.encloses(c.rect),"safe area")
            for key in c.keys:
                check(not c.keys[key].intersects(h._buttons.stick),"stick "+key)
                check(not c.keys[key].intersects(h._buttons.throttle),"throttle "+key)
    g._clear()
    await process_frame
    g.queue_free()
    await create_timer(.2).timeout
    print("[checklist] ",checks," checks, ",failed," failures")
    quit(int(failed>0))
