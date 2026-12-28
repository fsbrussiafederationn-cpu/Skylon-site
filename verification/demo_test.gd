extends SceneTree

var checks:=0
var failed:=0
func _initialize():call_deferred("run")
func check(v:bool,msg:String):
    checks+=1
    if not v:
        push_error(msg)
        failed+=1

func run():
    var path:=preload("res://career/profiles.gd").dir()+"pilot.cfg"
    if FileAccess.file_exists(path):
        push_error("Use an isolated, empty user directory")
        quit(1)
        return
    var g=load("res://main.tscn").instantiate()
    root.add_child(g)
    current_scene=g
    g.set_physics_process(false)
    g.gold=1465
    g.kind=1
    g.region=4
    g.quality=0
    g.save_state()
    for id in [3,4,5,10]:
        var xp:int=g.xp
        var flown:int=g.runs
        g.screen.open_shop(id)
        g.screen._click("test")
        for f in 30:
            await process_frame
            if not g.starting:break
        check(not g.starting and g.demo_id==id and g.vehicle_id()==id,"demo starts")
        check(g.craft.model_id==id and g.player.airframe==id,"display and handling IDs")
        check(g.free_flight and not g.slalom and not g.range_mode,"free flight")
        check(g.gold==1465 and g.purchases.is_empty(),"no charge")
        if id<5:
            check(g.phase=="runway" and absf(g.player.position.x-520.)<1.,"helipad")
            g.action("gear")
            for f in 330:g._physics_process(1./60.)
            check(g.player.airborne and g.player.position.y>10.,"takeoff")
            g.action("acro")
            for f in 260:g._physics_process(1./60.)
            check(absf(g.player.velocity.y)<1.,"hold")
        else:
            check(g.phase=="taxi","fixed wing start")
            g.action("skip")
            g.throttle=1.
            for f in 85:g._physics_process(1./60.)
            check(g.phase=="runway" and g.player.speed>0.,"rolling")
        g.gold=77000
        g.save_state()
        g.to_menu()
        for f in 7:await process_frame
        g=current_scene
        g.set_physics_process(false)
        check(g.phase=="menu" and g.screen.panel=="shop" and g.screen.shop.preview==id,"restore shop")
        check(g.demo_id==-1 and g.gold==1465 and g.vehicle_id()==1 and g.purchases.is_empty(),"restore original pilot")
        check(g.runs==flown and g.xp==xp,"preserve profile")
    g.queue_free()
    for f in 5:await process_frame
    print("[Demo] ",checks," checks, ",failed," failures")
    quit(1 if failed>0 else 0)
