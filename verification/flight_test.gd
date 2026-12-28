extends SceneTree
# Run with a separate XDG_DATA_HOME to isolate this test's local profile.
var game
var failures:=0
var checks:=0

func _initialize(): call_deferred("_start")
func check(v:bool,msg:String):
    checks+=1
    if not v:
        push_error(msg)
        failures+=1
func steps(count:int):
    for i in count:
        game._physics_process(1./60.)
func touch(id:int,at:Vector2,down:bool):
    var e:=InputEventScreenTouch.new()
    e.index=id
    e.position=at
    e.pressed=down
    root.push_input(e,true)

func _start():
    game=load("res://main.tscn").instantiate()
    root.add_child(game)
    game.set_physics_process(false)
    await process_frame
    game.assist=true
    game.invert=false
    game.handling=1.
    game.practice_start=0
    for i in 4:
        var k:=i%3
        game.screen._click("hangar")
        game.screen._click("plane"+str(k))
        game.free_flight=i==3
        game.screen._click("start")
        game.screen._click("launch")
        for j in 4: await process_frame
        check(game.phase=="taxi" and game.kind==k,"menu dispatch")
        check(game.player.position.distance_to(Vector3(221,.12,1380))<.001,"hangar")
        check(game.traffic==null if i==3 else game.traffic.bots.size()==20,"traffic count")
        steps(300)
        game.action("pause")
        var saved:Vector3=game.player.position
        steps(60)
        check(game.player.position==saved,"pause motion")
        game.screen._click("settings")
        game.screen._click("back")
        game.screen._click("back")
        check(not game.paused,"resume")
        if i%2==0: steps(665)
        else: game.action("skip")
        check(game.phase=="runway" and game.player.position.is_equal_approx(Vector3(0,.12,1348)),"runway")
        steps(60)
        check(game.player.speed==0 and not game.player.airborne,"manual rollout")
        game.action("gear")
        check(game.gear_down and game.player.gear==1.,"gear blocked on ground")
        var slider:Rect2=game.hud._buttons.throttle
        var control:=Vector2(slider.get_center().x,slider.position.y+50)
        touch(1,control,true)
        check(game.throttle>.99,"touch throttle")
        steps(400)
        check(game.phase=="runway","no automatic takeoff")
        var pad:Vector2=game.hud._pad+Vector2(0,49)
        touch(2,pad,true)
        steps(108)
        touch(1,control,false)
        touch(2,pad,false)
        check(game.hud.stick==Vector2.ZERO and game.throttle>.99,"touch release")
        steps(60)
        check(game.player.airborne and game.phase=="flight" and game.altitude>1,"manual lift")
        game.action("camera")
        check(game.distance_mode==1,"view")
        if not game.free_flight:
            var other:Node3D=game.traffic.bots[0]
            game.player.air_start(k,Vector3(0,4600,0),0.)
            other.position=Vector3(0,4600,-400)
            other.basis=Basis(Vector3.UP,PI)
            game._closest()
            check(game.nearest==other and game.can_score,"nearest")
            for j in 90: game._round(1./60.)
            game.focus_ring.rest[0]=10.
            game.action("tag")
            for j in 545:
                game._round(1./60.)
                if game.score>0:break
            check(game.score==1,"score")
            other=game.traffic.bots[1]
            game.warning=1.
            game.action("flare")
            check(game.warning==0. and game.flare_cd>0,"flare")
            other.position=Vector3(0,4600,-400)
            other.basis=Basis(Vector3.UP,PI)
            game._closest()
            game.warning=.05
            game.sparks.opponent=other
            for j in 5: game._round(1./60.)
            check(game.lives==2,"challenge")
            game.score=4
            game.tag_cd=0.
            for j in 90: game._round(1./60.)
            game.focus_ring.rest[1]=10.
            game.action("tag")
            for j in 545:
                if game.phase=="end":break
                game._round(1./60.)
            check(game.phase=="end" and game.reward==150,"finish")
        else:
            check(game.nearest==null,"solo marker")
            game.player.air_start(k,Vector3(game.Registry.HALF-10.,4500,0),PI*.5)
            steps(10)
            check(game.returning,"cross border")
            steps(540)
            check(game.phase=="flight" and game.player.position.x<game.Registry.HALF-500. and not game.returning,"smooth boundary return")
        game.to_menu()
        await process_frame
        check(game.phase=="menu" and not game.world,"back to hangar")
    game.queue_free()
    await create_timer(.48).timeout
    print("[TEST] ",checks," checks, ",failures," failures")
    quit(1 if failures>0 else 0)
