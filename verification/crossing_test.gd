extends SceneTree
# Long uninterrupted air starts. No repositioning the player to reach an edge.
func _initialize(): call_deferred("_start")
func _start():
    var g=load("res://main.tscn").instantiate()
    root.add_child(g)
    g.set_physics_process(false)
    g.assist=true
    g.invert=false
    g.handling=1.
    g.free_flight=true
    var failures:=0
    for s in range(1,5):
        g.screen._click("plane"+str(s%3))
        g.practice_start=s
        g.screen._click("start")
        g.screen._click("launch")
        for frame in 4: await process_frame
        var start:Vector3=g.player.position
        var prev:=start
        var trip:=0.
        var max_step:=0.
        var min_height:=INF
        var reached_middle:=false
        var reached_edge:=false
        var returned:=false
        g.throttle=1.
        for f in 1350*60:
            g._physics_process(1./60.)
            var p:Vector3=g.player.position
            var delta:=prev.distance_to(p)
            prev=p
            max_step=maxf(max_step,delta)
            min_height=minf(min_height,g.altitude)
            trip+=delta
            if g.phase!="flight":break
            if Vector2(p.x,p.z).length()<250.: reached_middle=true
            if g.returning and start.x*p.x<0 and start.z*p.z<0: reached_edge=true
            if reached_edge and not g.returning:
                returned=true
                break
        print("[Traverse] ",g.NAMES[g.kind]," start=",s," distance=",roundi(trip)," m  max displacement/frame=",max_step," m  min AGL=",min_height," m  center=",reached_middle," border=",reached_edge," back=",returned)
        if not (reached_middle and reached_edge and returned and max_step<13. and trip>53000. and min_height>0.):
            failures+=1
        g.to_menu()
        await process_frame
    g.queue_free()
    await create_timer(.48).timeout
    print("[Traverse] failures=",failures)
    quit(1 if failures>0 else 0)
