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

var s
func render():
    s.queue_redraw()
    if DisplayServer.get_name()=="headless":await process_frame
    else:await RenderingServer.frame_post_draw

func touch(key:String):
    await render()
    check(s.buttons.has(key),"visible "+key+" / "+s.panel)
    if not s.buttons.has(key):return
    var where:Vector2=s.buttons[key].get_center()
    check(s._key_at(where)==key,"clear button "+key)
    for pressed in [true,false]:
        var event=InputEventScreenTouch.new()
        event.pressed=pressed
        event.index=3
        event.position=where
        s._input(event)
    await render()

func run():
    root.size=Vector2i(1280,588)
    g=load("res://main.tscn").instantiate()
    root.add_child(g)
    g.set_physics_process(false)
    g.kind=1
    g.free_flight=false
    g.mission=-1
    s=g.screen
    s._click("start")
    s._click("mode_0")
    await render()
    var enabled:=DisplayServer.get_name()!="headless"
    await snap("01-conditions")
    if enabled:
        await touch("bot_grade")
        await touch("realism")
        await touch("mixed_fab")
        check(g.sortie.data.realism==1,"visible grade selection")
        await snap("02-realism")
        var state:Dictionary=g.sortie.data.duplicate(true)
        await touch("handbook")
        check(s.panel=="handbook","opened from plan")
        for i in 6:
            await touch("page_"+str(i))
            var v=s.handbook
            check(v.chapter==i,"chapter")
            for part in v._rows:
                check(part.size()<=3,"no cutoff "+str(i))
                for line in part:
                    check(v._face.get_string_size(line,0,-1,v.pixels).x<=v._limit,"measured")
            if i in [0,2,3]:await snap("03-chapter"+str(i))
        await touch("back")
        check(g.sortie.data==state and s.panel=="plan" and s.deck.choice==0,"pending mission retained")
    else:
        s._click("handbook")
        for width in [516.,650.,780.,970.]:
            for i in 6:
                var h=s.handbook
                h.action(s,"page_"+str(i))
                h._face=s._font(520)
                h._wrap(width)
                for row in h._rows:
                    check(row.size()<=3,"lines chapter %d width %d"%[i,width])
        s.back()
        check(s.panel=="plan" and s.deck.choice==0,"return to plan")
    await g.launch()
    g.action("skip")
    g.phase="flight"
    g.action("pause")
    s=g.screen
    await snap("04-paused")
    if enabled:await touch("handbook")
    else:s._click("handbook")
    check(g.paused and s.panel=="handbook" and s.handbook.chapter==3,"pause shortcut")
    s.back()
    check(g.paused and s.panel=="pause","return to pause")
    g.resume()
    check(not g.paused and g.phase=="flight","resume")
    g._clear()
    await process_frame
    g.queue_free()
    await create_timer(.2).timeout
    print("[handbook] ",checks," checks, ",failed," failures")
    quit(int(failed>0))
