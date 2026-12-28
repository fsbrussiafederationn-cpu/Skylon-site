extends "res://verification/avionics_test.gd"
## Optional long run in a separate test profile. Alternate four new aircraft
## and enter/leave both the live board and the academy before each comparison.
## Compare like-for-like counts after warming the caches for each vehicle.
func settle():
    for tick in 9:await process_frame
func statline(label:String):
    print(label,"  nodes=",get_node_count(),"  orphans=",Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT),"  refs=",Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT),"  MB=",roundi(Performance.get_monitor(Performance.MEMORY_STATIC)/1048576.))
func run():
    if FileAccess.file_exists(Book.dir()+Book.MAIN):
        push_error("Use an isolated, empty user directory and a trusted build")
        quit(1)
        return
    g=load("res://main.tscn").instantiate()
    root.add_child(g)
    g.set_physics_process(false)
    g.purchases=[11,12,13,14,15,16]
    g.simulation=1
    g.quality=1
    await settle()
    statline("BEFORE")
    var last:={}
    for cycle in 3:
        for id in [13,14,15,16]:
            g.sortie.data.strict=2 if id==15 else 0
            if id==13:await fly(13,Flight.checked({"type":3}))
            elif id==16:await fly(16,Flight.checked({"type":4}))
            else:await fly(id,{},true,true)
            sim(100)
            g.action("systems")
            check(g.paused and g.screen.panel=="ops","live board")
            g.screen._click("ops_done")
            check(not g.paused and g.phase=="flight","resume")
            g.action("optic")
            sim(25)
            g.to_menu()
            p=null
            q=null
            rig=null
            await settle()
            g.screen._select(id)
            g.screen._click("academy")
            g.screen._click("watch_step")
            await settle()
            check(g.screen.academy.example.active,"can watch example")
            g.screen.back()
            g.screen.back()
            await settle()
            check(g.phase=="menu" and not g.screen.academy.example.active,"back from hangar")
            statline("LOOP "+str(cycle)+" / "+str(id))
            check(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)==0.,"orphan after flight "+str(id))
            if last.has(id):
                check(get_node_count()<=last[id]+2,"after match and school "+str(id))
            last[id]=get_node_count()
    g.queue_free()
    await create_timer(.48).timeout
    statline("END")
    print("[Lifecycle] ",ran," checks, ",failed," errors")
    quit(int(failed>0))
