extends SceneTree
var game
func _initialize(): call_deferred("_start")
func _start():
    game=load("res://main.tscn").instantiate()
    root.add_child(game)
    game.set_physics_process(false)
    game.screen._click("plane1")
    game.free_flight=true
    game.practice_start=1
    game.assist=true
    game.handling=1.
    game.invert=false
    game.screen._click("start")
    game.screen._click("launch")
    for j in 3: await process_frame
    game.action("acro")
    game.throttle=.16
    game.hud.brake=true
    for frame in 1100:
        game._physics_process(1./60.)
        if game.player.speed<game.player.takeoff_speed*1.10: break
    var started:=false
    var total:=0.
    var origin:=Vector3.ZERO
    var max_move:=0.
    var end_frame:=-1
    var start_frame:=-1
    for f in 168:
        for j in 4:
            if not started and game.player.speed<game.player.takeoff_speed*.84:
                started=true
                start_frame=f
                game.hud.brake=false
                game.hud.stick=Vector2.DOWN
                game.throttle=1.
                origin=game.player.position
            var prev:Basis=game.player.basis
            game._physics_process(1./60.)
            if started:
                var q:Quaternion=(prev.transposed()*game.player.basis).get_rotation_quaternion()
                total+=rad_to_deg(2.*atan2(q.x,q.w))
                if end_frame<0:
                    max_move=maxf(max_move,origin.distance_to(game.player.position))
                    if total>342.:
                        game.hud.stick=Vector2.ZERO
                        end_frame=f
        if f%10==0:print("MOVIE ",f," ",game.phase," ",game.player.position," rotation ",total)
        await process_frame
        if end_frame>=0 and f>=end_frame+23:break
    print("Final rotation ",total," deg, offset ",max_move," m, ", start_frame," / ",end_frame)
    game.queue_free()
    quit()
