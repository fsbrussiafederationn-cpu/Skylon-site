extends SceneTree
# Exercise the scoring loop with one scripted encounter at a time.
# traffic_test.gd separately validates autonomous traffic without fixtures.
func _initialize(): call_deferred("_start")
func _start():
    var game=load("res://main.tscn").instantiate()
    root.add_child(game)
    game.set_physics_process(false)
    game.assist=true
    game.handling=1.
    game.invert=false
    var ok:=0
    var spectator_checks:=0
    var dt:=1./60.
    for k in 3:
        game.screen._click("hangar")
        game.screen._click("plane"+str(k))
        game.free_flight=false
        game.screen._click("start")
        game.screen._click("launch")
        for j in 4: await process_frame
        var distance:=0.
        var prev:Vector3=game.player.position
        var triggers:=0
        var closest:=INF
        var levelled:=false
        for i in 60*180:
            if game.phase=="runway":
                game.throttle=1.
                game.hud.stick=Vector2(0,.66 if game.player.speed>=game.player.takeoff_speed else 0.)
            if game.phase=="flight":
                game.hud.stick=Vector2.ZERO
                if game.gear_down and k<2: game.action("gear")
                if game.warning>0:
                    triggers+=1
                    game.action("flare")
                if game.clock>1.0:
                    # Keep this scripted fixture clear of ridges while the new
                    # charge and longer score clips run. Focus tests cover RNG.
                    if not levelled:
                        game.player.air_start(k,Vector3(0,4800,0),0.)
                        game.focus_ring.rest.fill(500.)
                        levelled=true
                    var other=game.traffic.bots[game.score]
                    other.position=game.player.position-game.player.basis.z*500.
                    other.basis=game.player.basis
                    game._closest()
                    if game.tag_cd<=0. and game.focus_ring.ready and game.focus_ring.current==other:
                        closest=minf(closest,game.nearest.position.distance_to(game.player.position))
                        if k<2:game.action("watch")
                        game.action("tag")
            game._physics_process(dt)
            if game.comet_view.live:
                if game.comet_view._watched!=game.sparks.token or game.sparks.token.mesh!=game.sparks.Comet.shape(game.sparks.clip.round_id):
                    push_error("Unexpected preview art")
                    quit(1)
                    return
                spectator_checks+=1
            distance+=game.player.position.distance_to(prev)
            prev=game.player.position
            if game.phase=="end": break
        print("Run ",game.NAMES[k]," / ",game.phase," / ",game.reason,"  flight=",game.clock," s  path=",int(distance)," m  score=",game.score,"  warnings=",triggers,"  closest tag=",closest)
        if game.score==5 and game.phase=="end": ok+=1
        game.to_menu()
        await process_frame
    game.queue_free()
    await create_timer(.48).timeout
    print("[Round] ",ok," wins out of 3")
    print("[Spectator] ",spectator_checks," frames")
    quit(0 if ok==3 and spectator_checks>0 else 1)
