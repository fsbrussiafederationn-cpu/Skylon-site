extends SceneTree
var g
var failed:=0
var checks:=0
func _initialize():call_deferred("go")
func check(v:bool,msg:String):
    checks+=1
    if not v:
        push_error(msg)
        failed+=1
func press(id:int,at:Vector2,down:bool):
    var e=InputEventScreenTouch.new()
    e.position=at
    e.index=id
    e.pressed=down
    g.hud._input(e)
func drag(id:int,at:Vector2):
    var e=InputEventScreenDrag.new()
    e.position=at
    e.index=id
    g.hud._input(e)
func go():
    g=load("res://main.gd").new()
    root.add_child(g)
    await process_frame
    g.set_physics_process(false)
    check(g.up.size()==7,"modules")
    for phase in ["menu","pause"]:
        g.screen._click("plus")
        check(g.screen.panel=="plus","open")
        for topic in g.up:
            g.screen._click("plus_"+topic)
            var pages:Dictionary=g.up[topic].pages()
            check(pages.size()>0,"empty module "+topic)
            for title in pages:
                for r in pages[title]:
                    check(r.size()>=3,"sheet "+title)
                g.screen._click("plus_next")
            print("Panel ",topic," ",pages.size()," ",phase)
        g.screen._click("plus_mobile")
        g.screen._click("plus_row0")
        check(g.up.mobile.prefs.float==(phase=="menu"),"float switch")
        g.screen.back()
        if phase=="menu":
            g.free_flight=true
            g.range_mode=true
            g.practice_start=1
            g.kind=0
            g.region=0
            g.mission=-1
            await g.launch()
            var h=g.hud
            var opts:Dictionary=g.up.mobile.prefs
            opts.curve=40
            opts.fixed=true
            opts.slide=true
            var a:Vector2=h._pad+Vector2(7,4)
            press(0,a,true)
            check(h.stick==Vector2.ZERO,"neutral")
            drag(0,a+Vector2(49,0))
            check(h.stick.x>0. and h.stick.x<.6,"curve")
            var b:Vector2=h._buttons.throttle.get_center()
            press(1,b,true)
            var t:float=g.throttle
            drag(1,b-Vector2(180,23))
            check(h.stick.x>0. and g.throttle>t and g.throttle-t<.1,"precise")
            var c:Vector2=h._buttons.left.get_center()
            press(2,c,true)
            check(h.rudder<0,"pedal")
            drag(2,h._buttons.right.get_center())
            check(h.rudder>0,"cross pedal")
            press(0,a,false)
            press(1,b,false)
            press(2,c,false)
            check(h.stick==Vector2.ZERO and h.rudder==0,"neutral")
            var cc:Vector2=h.size*.5
            press(3,cc,true)
            drag(3,cc+Vector2(100,20))
            press(3,cc+Vector2(100,20),false)
            check(h.look.length()>.1,"lock")
            for j in 2:
                press(3,cc,true)
                press(3,cc,false)
            check(h.look==Vector2.ZERO,"reset")
            g.action("pause")
    g.resume()
    g.to_menu()
    var start_runs:int=g.runs
    var old_gold:int=g.gold
    g.up.mobile.choose("run",1)
    for i in 12:await process_frame
    check(g.up.mobile.benchmark,"benchmark")
    for i in 15:g._physics_process(.016)
    g.up.mobile._durations=PackedFloat32Array([14,11,8,83])
    g.up.mobile.finish_test()
    check(g.phase=="menu" and g.up.mobile.prefs.stalls==1 and g.gold==old_gold and g.runs==start_runs,"benchmark restoration")
    g.plus.close_panel()
    g.queue_free()
    await create_timer(.4).timeout
    print("Tablet and gestures checks: ",checks," failures: ",failed)
    quit(1 if failed>0 else 0)
