extends SceneTree
# Run with a fresh XDG_DATA_HOME. Tests purchase safety, data, selection, and touch.
var g
var s
var checks:=0
var failures:=0
var shots=OS.get_environment("FLEET_SHOTS")
var gl:=DisplayServer.get_name()!="headless"
func _initialize():call_deferred("run")
func check(v:bool,msg:String):
    checks+=1
    if not v:
        push_error(msg)
        failures+=1
func show_page(key:String):
    for i in 3:await process_frame
    if not gl:return
    await RenderingServer.frame_post_draw
    if not shots.is_empty():
        check(root.get_texture().get_image().save_jpg(shots+"/"+key+".jpg",.96)==OK,"shot "+key)
    var buttons:Array=s.buttons.keys()
    for i in buttons.size():
        var r:Rect2=s.buttons[buttons[i]]
        check(r.position.x>=0 and r.position.y>=0 and r.end.x<=s.size.x+.1 and r.end.y<=s.size.y+.1,"visible "+buttons[i])
        if s.panel in ["shop","hangar"]:
            for j in i:check(not s.buttons[buttons[j]].intersects(r),"Overlap "+buttons[i]+" vs "+buttons[j])
func tap(k:String):
    if not gl:
        s._click(k)
        return
    check(s.buttons.has(k),"registered "+k)
    if not s.buttons.has(k):return
    for press in [true,false]:
        var event=InputEventScreenTouch.new()
        event.pressed=press
        event.index=3
        event.position=s.buttons[k].get_center()
        root.push_input(event,true)
func load_pilot():
    g=load("res://main.tscn").instantiate()
    root.add_child(g)
    g.set_physics_process(false)
    s=g.screen
func run():
    if FileAccess.file_exists(preload("res://career/profiles.gd").dir()+"pilot.cfg"):
        push_error("Use an isolated, empty user directory")
        quit(1)
        return
    load_pilot()
    if g.purchases.size()!=0:
        push_error("Provide a fresh test profile")
        quit(1)
        return
    var prev:int=g.vehicle_id()
    g.gold=1465
    await show_page("home")
    tap("shop")
    await show_page("rotor")
    check(s.panel=="shop" and s.display_plane.model_id==3,"Shop brings up AH")
    check(not g.select_vehicle(3) and not g.buy_vehicle(3) and g.gold==1465,"Cannot overspend")
    tap("lot4")
    await show_page("mil")
    check(g.vehicle_id()==prev and s.display_plane.model_id==4,"Preview never equips")
    tap("props")
    await show_page("props")
    tap("lot10")
    await show_page("sapsan")
    tap("back")
    await show_page("return")
    check(g.vehicle_id()==prev and s.display_plane.model_id==prev,"Cancel preview")
    g.gold=20000
    tap("hangar")
    await show_page("hangar")
    tap("shop")
    await show_page("buy")
    tap("purchase")
    await show_page("confirm")
    tap("cancel")
    await show_page("cancel")
    check(not g.owns_vehicle(3) and g.gold==20000,"Cancel purchase")
    tap("purchase")
    await show_page("confirm2")
    tap("buy")
    await show_page("equipped")
    check(g.gold==0 and g.vehicle_id()==3 and s.panel=="hangar","Equip on purchase")
    check(not g.buy_vehicle(3) and not g.buy_vehicle(120),"No double purchase")
    tap("shelf_left")
    await show_page("shelf")
    tap("plane0")
    await show_page("original")
    check(g.vehicle_id()==0,"Return to original")
    g.gold=140000
    for id in range(4,11):
        check(g.buy_vehicle(id),"Purchase "+str(id))
        check(g.vehicle_id()==id and g.gold==(10-id)*20000,"Atomic spend "+str(id))
        check(not g.buy_vehicle(id),"Owned "+str(id))
        s._select(id)
        check(s.display_plane.model_id==id and s.display_plane._fleet_model.get_child_count()>0,"Rendered model "+str(id))
        s.display_plane.animate(.25,.55)
    check(g.save_state()==OK,"save")
    g.free()
    await process_frame
    load_pilot()
    check(g.vehicle_id()==10 and g.purchases.size()==8 and g.gold==0,"Persistent profile")
    check(g.service.ledger.size()==8,"Ledger")
    tap_after_reload()
    await show_page("last")
    g.queue_free()
    for i in 4:await process_frame
    print("[Fleet] ",checks," checks, ",failures," failures")
    quit(1 if failures>0 else 0)
func tap_after_reload():
    s._click("hangar")
    s._click("plane10")
    check(s.panel=="aircraft_info","Re-open details")
    s.back()
