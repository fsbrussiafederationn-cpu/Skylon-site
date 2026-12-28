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
    game.throttle=1.
    game.action("gear")
    game.action("flap")
    game.action("acro")
    game.hud.looking=true
    game.hud.look=Vector2(1.0,-.20)
    var total:=0.
    var done:=-1
    for f in 380:
        if f==39:
            game.action("gear")
            game.action("flap")
        if f==72:
            game.hud.looking=false
            game.hud.look=Vector2.ZERO
        if f==84:
            game.action("acro")
            game.hud.stick=Vector2.DOWN
        for j in 4:
            var prev:Basis=game.player.basis
            game._physics_process(1./60.)
            var q:Quaternion=(prev.transposed()*game.player.basis).get_rotation_quaternion()
            total+=rad_to_deg(2.*atan2(q.x,q.w))
            if total>356. and done<0:
                done=f
                game.hud.stick=Vector2.ZERO
        if f%15==0:print("MOVIE ",f," ",game.phase," ",game.player.position," rotation ",total)
        await process_frame
        if done>=0 and f>=done+19:break
    print("Final rotation ",total," deg")
    game.queue_free()
    quit()
