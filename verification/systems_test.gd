extends SceneTree
# Integration on the real main scene, with isolated save and synthetic multi-touch.
var g
var passed:=0
var failed:=0
func _initialize():call_deferred("_start")
func check(result:bool,label:String):
    if result:passed+=1
    else:
        failed+=1
        push_error(label)
func touch(p:Vector2,value:bool,id:=0):
    var e:=InputEventScreenTouch.new()
    e.position=p
    e.index=id
    e.pressed=value
    root.push_input(e,true)
func press(key:String,value:bool,id:=0):
    touch(g.hud._buttons[key].get_center(),value,id)
func tap(key:String):
    press(key,true)
    press(key,false)
func load_scene():
    g=load("res://main.tscn").instantiate()
    root.add_child(g)
    g.set_physics_process(false)
    g.quality=0
    await process_frame
func launch():
    g.screen._click("start")
    g.screen._click("launch")
    for frame in 5:await process_frame
func _start():
    var save:="user://pilot.cfg"
    var temp:=save+".systems_backup"
    if FileAccess.file_exists(temp):
        push_error("Use isolated test data")
        quit(1)
        return
    var folder:=DirAccess.open("user://")
    var stored:=FileAccess.file_exists(save)
    if stored:folder.rename(save,temp)
    await load_scene()
    var s=g.screen
    s._click("events")
    s._click("dot3")
    s._click("maps")
    s._click("region3")
    s._click("sim1")
    s._click("done")
    s._click("plane1")
    s._click("settings")
    s._click("advanced")
    await process_frame
    await process_frame
    s._click("adv_tab1")
    s._click("adv_map+")
    s._click("adv_tab2")
    s._click("adv_slot2")
    s._click("adv_key1")
    s._click("adv_scale+")
    s._click("adv_opacity-")
    s._click("done")
    s._click("done")
    check(g.hud_scales.get("status",0)==105 and g.layout_slot==2 and g.map_scale==1,"advanced menu")
    g.switch_layout(0)
    check(g.hud_scales.is_empty(),"independent layouts")
    g.switch_layout(2)
    check(g.hud_opacity.get("status",0)==95,"restored opacity")
    check(g.kind==1 and g.range_mode and g.region==3,"selected mode, type and region")
    g.sortie.preset(1).fab=2
    await launch()
    check(g.arena!=null and g.phase=="taxi" and g.pulses!=null,"taxi from front end")
    tap("skip")
    check(g.phase=="runway","taxi skip")
    var h=g.hud
    for width in [1280,1440,1600,1784]:
        h.size=Vector2(width,720)
        h._layout()
        check(h._buttons.status.size.x>h._defaults.status.size.x and h._area.encloses(h._buttons.status),"state size")
        for key in h._buttons:
            if key!="skip":check(h._valid(key,h._buttons[key]),"valid layout %d %s"%[width,key])
        check(h._mini_rect.has_area(),"map at "+str(width))
    h.size=Vector2(1280,720)
    h._layout()
    check(h._hit(h._buttons.tag.get_center())=="drop","drop binding")
    tap("status")
    check(g.condition.expanded>0,"state table")
    tap("status")
    check(g.condition.expanded==0,"close table")
    g.condition.impact(-1.,2)
    check(g.condition.integrity[1]<100. and g.condition.integrity[2]==100.,"left side")
    g.action("pause")
    g.screen._click("clean")
    check(not g.paused and g.hidden_ui,"hide buttons")
    touch(Vector2(650,300),true)
    touch(Vector2(650,300),false)
    check(not g.hidden_ui,"touch restores")
    var a=g.arena
    g.player.air_start(g.kind,a.centers[0]+Vector3.UP*380.,0.)
    g.phase="flight"
    press("stick",true)
    press("pulse",true,1)
    g._physics_process(.016)
    check(g.pulses.held and h._held.size()==2,"independent touches")
    press("pulse",false,1)
    press("stick",false)
    g._physics_process(.016)
    check(not g.pulses.held,"released")
    check(a.stock==2 and a.TOTAL==20,"heavy set")
    for j in a.TOTAL:
        if j>0 and j%2==0:
            check(a.stock==0,"empty rack")
            g.phase="runway"
            g.player.reset_runway(g.kind)
            g.throttle=0.
            a.tick(5.1)
            check(a.stock==2,"returned to hangar")
            g.phase="flight"
            g.player.air_start(g.kind,Vector3(0.,900.,0.),0.)
        g.player.position=a.centers[j]+Vector3.UP*380.
        a.tick(1.1)
        var shift:Vector3=a.centers[j]-a.preview_point
        shift.y=0.
        g.player.position+=shift
        a.tick(.02)
        tap("tag")
        tap("tag")
        check(a.cleared==j and a.stock==1-j%2,"debounced and pending")
        var duration:float=a._falls.back().duration
        for frame in ceili(duration/.05)+1:a.tick(.05)
        check(a.cleared==j+1 and g.score==(j+1)*2,"one score per base")
    for frame in 125:a.tick(.05)
    check(g.phase=="end" and g.range_best==40 and g.reward>0,"end and reward")
    var amount:int=g.gold
    g.to_menu()
    check(g.gold==amount,"no repeat reward")
    await process_frame
    g.queue_free()
    await create_timer(.3).timeout
    await load_scene()
    check(g.range_best==40 and g.region==3 and g.gold==amount and g.layout_slot==2,"persist after restart")
    g.screen._click("plane2")
    check(not g.range_mode,"incompatible arcade cancelled")
    g.screen._click("dot1")
    g.practice_start=2
    await launch()
    check(g.pulses!=null and g.arena==null and g.condition.kind==2 and g.condition.integrity[1]==100.,"fresh biplane")
    press("pulse",true)
    g._physics_process(.016)
    check(g.pulses.held,"biplane action")
    g.action("pause")
    await process_frame
    g.resume()
    g._physics_process(.016)
    check(not g.pulses.held,"no stuck effect after pause")
    g.to_menu()
    await process_frame
    g.queue_free()
    await create_timer(.4).timeout
    folder.remove(save)
    if stored:folder.rename(temp,save)
    print("[Systems] ",passed," passed, ",failed," failed")
    quit(1 if failed>0 else 0)
