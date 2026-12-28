extends SceneTree
# Exercise a legacy profile, update, independent pilots and transfer.
const Profiles=preload("res://career/profiles.gd")
var failed:=0
var checks:=0
func _initialize():call_deferred("run")
func check(v:bool,msg:String):
    checks+=1
    if not v:
        push_error(msg)
        failed+=1
func pilot():
    var g=load("res://main.tscn").instantiate()
    root.add_child(g)
    g.set_physics_process(false)
    return g
func run():
    for idx in 3:
        if FileAccess.file_exists(Profiles.dir(idx)+Profiles.MAIN):
            push_error("Use an isolated, empty user directory")
            quit(1)
            return
    var g=pilot()
    var c:=ConfigFile.new()
    check(Profiles.read(c)==OK,"load")
    g.free()
    await process_frame
    var prev:Dictionary=c.get_value("pilot","service")
    prev.erase("airframes")
    c.set_value("pilot","service",prev)
    c.erase_section_key("pilot","purchases")
    c.erase_section_key("pilot","hangar_id")
    c.set_value("pilot","callsign","Ветер")
    c.set_value("pilot","kind",1)
    c.set_value("pilot","gold",43007)
    c.set_value("pilot","xp",1290)
    check(Profiles.write(c)==OK,"prepare legacy")
    g=pilot()
    check(g.vehicle_id()==1 and g.gold==43007 and g.xp==1290 and g.callsign=="Ветер","legacy")
    check(g.buy_vehicle(3) and g.buy_vehicle(4) and g.gold==3007 and g.vehicle_id()==4,"spend")
    check(g.save_state()==OK and Profiles.transfer_out(Profiles.TRANSFER)==OK,"export")
    g.free()
    await process_frame
    check(Profiles.select(1)==OK,"new pilot")
    g=pilot()
    check(not g.owns_vehicle(4),"no carryover")
    var other:int=g.gold
    g.free()
    await process_frame
    check(Profiles.select(0)==OK,"first pilot")
    g=pilot()
    check(g.gold==3007 and g.vehicle_id()==4 and g.xp==1290 and g.owns_vehicle(3),"resume")
    g.free()
    await process_frame
    check(Profiles.select(2)==OK,"third pilot")
    # Import is invoked from a running, initialized pilot in the app.
    g=pilot()
    g.free()
    await process_frame
    var backup=Profiles.transfer_in(Profiles.TRANSFER)
    check(backup!=null and Profiles.write(backup)==OK,"import")
    g=pilot()
    check(g.gold==3007 and g.vehicle_id()==4 and g.purchases==[3,4],"transfer")
    check(Profiles.peek(1).gold==other,"other pilot preserved")
    g.free()
    await create_timer(.48).timeout
    print("[Upgrade] ",checks," checks, ",failed," failures")
    quit(1 if failed>0 else 0)
