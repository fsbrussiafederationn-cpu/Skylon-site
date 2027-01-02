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

const Library=preload("res://traffic/library.gd")
const Frames=preload("res://flight/replay.gd")
const Panels=preload("res://sortie/spars.gd")
func touch(p:Vector2,value:bool):
    var e=InputEventScreenTouch.new()
    e.position=p
    e.index=7
    e.pressed=value
    root.push_input(e,true)

func tap(p:Vector2):
    touch(p,true)
    touch(p,false)

func act(screen,k:String):
    if not screen.zones.has(k):
        check(false,"missing "+k)
        return
    tap(screen._off+screen.zones[k].get_center()*screen._scale)

func advance(n:int):
    for i in n:
        g.recorder.tick(g,.1)
        g.sortie.live.samples.tick(g)
        g.player.position.z-=10.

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
    var o=g.traffic.bots[0]
    var wing:=Vector3(-6.3,2.4,3.8)
    live.health.strike(Panels.TIP,21.,wing)
    advance(18)
    var pos:Vector3=o.to_global(wing)
    g.traffic.strike(o,pos,true)
    advance(39)
    live.health.strike(Panels.TIP,28.,wing)
    advance(11)
    live.health.strike(Panels.TIP,52.,wing)
    advance(18)
    live.health.strike(Panels.TANK,63.,Vector3(-.5,2.,0.))
    advance(18)
    check(int(p.get_meta("detached",0))==2,"precondition")
    var score:int=g.gold
    g.lives=0
    g._finish("Борт потерян",false,o)
    var viewer=g.observer
    check(viewer!=null and int(g.gold)>=score,"observer")
    if not viewer:
        quit(1)
        return
    viewer.tick(.7)
    for i in 12:viewer.tick(DT)
    var initial:Transform3D=o.transform
    var prior_visibility:bool=o.visible
    tap(viewer.breakdown.get_center())
    var screen=viewer.editor
    check(is_instance_valid(screen),"touch open")
    if not screen:
        quit(1)
        return
    var report=live.logbook
    check(report.events.size()>=7 and screen.zones.has("cause") and screen.zones.has("practice"),"timeline and branch")
    var latest:int=screen.index
    await snap("01-study")
    act(screen,"cause")
    check(screen.index<latest,"step to cause")
    var t:=0
    var loss:=0
    var enemy:=-1
    for i in report.events.size():
        var e:Dictionary=report.events[i]
        if e.actor==-1 and e.section==Panels.TIP and e.category==report.LOSS:loss=i
        if e.actor==0 and e.category==report.HIT:enemy=i
        if e.actor==-1 and e.section==Panels.TANK:t=i
    check(enemy>=0 and loss<latest and loss>0 and t>0,"player and foe damage")
    screen.select(loss)
    check(screen.view.highlight==0 and screen._why and screen._why.t<=screen._mark.t,"wing chain")
    var angle:Vector2=screen.view.angle
    var down:Vector2=screen._off+screen._view.get_center()*screen._scale
    touch(down,true)
    var drag:=InputEventScreenDrag.new()
    drag.position=down+Vector2(63.,14.)
    drag.index=7
    root.push_input(drag,true)
    touch(drag.position,false)
    check(screen.view.angle!=angle,"drag model")
    await snap("02-wing")
    act(screen,"play")
    var review=screen.editor
    check(is_instance_valid(review) and review.rate==1,"selected event at half speed")
    if not review:
        quit(1)
        return
    review.set_process(false)
    check(review._zones.has("pilot") and review._zones.has("incident"),"camera keys")
    review.seek(.01)
    check(int(review._film.previous[0])&126==0,"whole before separation")
    review.seek(7.6)
    check(int(review._film.previous[0])&126==2,"missing left tip after hit")
    check(not review._film.shapes.bodies[review._model].pieces[1].visible,"actual mesh hidden")
    review._act("pilot")
    check(review._focus==0 and review._actors.size()==g.traffic.bots.size(),"switch other pilot")
    review._act("incident")
    check(review.elapsed<7. and review.playing,"jump to incident")
    await snap("03-replay")
    var file:String=review.save_clip()
    var parsed:=Library.read_clip(file)
    check(not parsed.is_empty() and parsed.rows[0].size()==22 and parsed.parts.size()==parsed.rows.size(),"extended PZREC2")
    check(parsed.parts[-1][0]&126==2,"cut mask preserved")
    check(o.transform==initial and o.visible==prior_visibility,"no gameplay state borrowed")
    review.back()
    await process_frame
    check(not screen.editor and g.traffic.visible and g.sortie.live.visible and o.transform==initial,"restore live world")
    screen.select(enemy)
    check(screen.view.vehicle==o.get_meta("vehicle_id",0),"correct foe type")
    act(screen,"play")
    check(screen.editor._focus==0,"foe incident auto focus")
    screen.editor.back()
    await process_frame
    act(screen,"close")
    await process_frame
    check(not viewer.editor and g.observer==viewer,"return to observer")
    for n in 72:report.add("Событие %d"%n,report.HIT,n%16)
    check(report.events.size()==report.LIMIT,"bounded report")
    g.to_menu()
    await process_frame
    g.free_flight=true
    g.practice_start=1
    g.mission=-1
    await g.launch()
    advance(15)
    g._finish("Задание выполнено",true)
    await snap("04-end")
    check(g.screen.panel=="end","ordinary result")
    g.screen._click("debrief")
    check(is_instance_valid(g.screen.editor),"debrief from win")
    g.screen.editor.back()
    await process_frame
    g._clear()
    await process_frame
    g.queue_free()
    await create_timer(.2).timeout
    print("[debrief] ",checks," checks, ",failed," failures")
    quit(int(failed>0))
