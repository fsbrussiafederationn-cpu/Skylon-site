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
    p.position=Vector3(0.,126.,880.)
    g.altitude=125.
    g._follow(.24)
    var c=live.checklist
    var e=live.escape
    c.press("bail")
    check(g.phase=="flight" and c._confirm>0.,"safety double tap")
    c.press("bail")
    var o=g.observer
    check(g.phase=="end" and is_instance_valid(o) and e.stage==1,"shell first")
    if not o:
        quit(1)
        return
    var shell=live.sections.bodies[p].groups[6]
    check(not e.pilot.visible and shell.visible and not p.is_ancestor_of(shell),"separate canopy")
    for n in 14:g._physics_process(DT)
    check(e.pilot.visible and e.seat.visible and not e.chute.visible,"seat and pilot")
    for n in 22:g._physics_process(DT)
    check(e.pilot.position.distance_to(p.position)>4. and e.seat.position.distance_to(e.pilot.position)<.01,"powered climb")
    await snap("01-seat")
    for n in 116:g._physics_process(DT)
    check(e.stage==3 and e.chute.visible and e.canopy==1. and e.pilot.position.distance_to(e.seat.position)>2.,"chute deployment and free seat")
    check(o.pilot_cam and o.pilot_view.has_area() and o._key(o.pilot_view.get_center())==2,"camera target")
    await snap("02-pilot")
    o._activate(1)
    check(o.watch and not o.pilot_cam,"warrior camera")
    o._activate(2)
    check(o.pilot_cam and not o.watch,"return to canopy")
    o._activate(2)
    check(not o.pilot_cam and not o.watch,"inspect airframe")
    for n in 2100:
        g._physics_process(DT)
        if e.stage==4 and g.air_effects.own_fall.grounded:break
    check(e.stage==4 and g.air_effects.own_fall.grounded and not e.chute.visible,"different landings")
    o._activate(2)
    check(e.cloth.visible and e._feet.size()==2,"landing fabric and independent boots")
    for n in 20:g._physics_process(DT)
    var h1:float=e.pilot.position.y
    await snap("03-recovery")
    for n in 178:g._physics_process(DT)
    check(e.pilot.position.y>h1 and absf(e._thigh[1].rotation.x)<.24,"braces then stands")
    check(e.cloth.material_override.get_shader_parameter("settle")>.99,"canopy collapsed")
    await snap("04-ground")
    o.back()
    await process_frame
    g.free_flight=true
    g.kind=0
    g.mission=-1
    await g.launch()
    g.action("skip")
    g.phase="flight"
    g.player.air_start(0,Vector3(0.,55.,800.),0.)
    g.altitude=55.
    g.action("eject")
    o=g.observer
    check(is_instance_valid(o) and not g.traffic,"manual in solo mode")
    if o:
        for i in 200:g._physics_process(DT)
        o._activate(1)
        check(not o.pilot_cam,"no opponents to spectate")
        o.back()
    await process_frame
    g.queue_free()
    await create_timer(.2).timeout
    print("[escape] ",checks," checks, ",failed," failures")
    quit(int(failed>0))
