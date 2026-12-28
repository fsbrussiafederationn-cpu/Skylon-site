extends SceneTree
# End-to-end flight planner, pilot save and continuous civil route.
var g
var checks:=0
var failed:=0
func _initialize():call_deferred("run")
func check(v:bool,msg:String):
    checks+=1
    if not v:
        push_error(msg)
        failed+=1
func open_game():
    g=load("res://main.tscn").instantiate()
    root.add_child(g)
    g.set_physics_process(false)
    await process_frame
func close_game():
    g._clear()
    g.queue_free()
    for i in 3:await process_frame
func tap_station():
    for down in [true,false]:
        var e:=InputEventScreenTouch.new()
        e.index=1
        e.position=g.hud._buttons.pulse.get_center()
        e.pressed=down
        root.push_input(e,true)
func enter(continuing:=false):
    g.screen._click("start")
    check(g.screen.panel=="plan" and not g.starting,"start must show mode / region first")
    g.screen._click("mode_5")
    if not continuing:g.screen._click("map_3")
    g.screen._click("resume_leg" if continuing else "launch")
    for frame in 15:
        await process_frame
        if not g.starting:break
    check(g.phase=="flight" and is_instance_valid(g.escort),"launched civil route")
    check(g.region==3 and g.weather==9 and g.vehicle_id()==1,"selected map / aircraft / weather")
    check(g.traffic==null and not g.arena and not g.trial and not g.formation and not g.director,"independent mode")
    check(g.escort.land.tiles.size()<=9 and g.ground_map.triangles==0,"stream budget")
    check(g.escort.liner.get_child_count()>0 and g.escort.liner.visible,"airliner")
    check(not g.hud._mini_rect.has_area(),"hide valley-only map")
    check(g.escort.distance>50. and g.escort.distance<230.,"safe start")
func run():
    if FileAccess.file_exists("user://pilot.cfg"):
        push_error("Use an isolated user directory")
        quit(1)
        return
    await open_game()
    g.select_vehicle(1)
    g.weather=9
    g.simulation=2
    g.map_scale=2
    g.wing=2
    await enter()
    tap_station()
    check(g.escort.following,"formation touch")
    for i in 240:g._physics_process(1./60.)
    g.hud.stick=Vector2(.6,.0)
    for i in 5:g._physics_process(1./60.)
    check(not g.escort.following,"pilot input overrides hold")
    g.hud.stick=Vector2.ZERO
    for i in 60:g._physics_process(1./60.)
    tap_station()
    check(g.escort.following,"re-engage hold")
    var before:float=g.escort.metres
    g.action("chart")
    check(g.paused and g.map_visible,"route chart pauses")
    g._physics_process(.3)
    check(g.escort.metres==before,"no background progress")
    g.screen.back()
    check(not g.paused and g.screen==null,"close chart")
    for i in 2660:g._physics_process(1./60.)
    check(g.escort.origin==10000. and g.escort.distance<170.,"first floating-origin crossing")
    check(g.can_resume_leg() and g.escort_save.metres==10000.,"first automatic checkpoint")
    var fuel:float=g.escort_save.fuel
    g.to_menu()
    await process_frame
    g.select_vehicle(0)
    g.region=1
    g.weather=4
    g.save_state()
    await close_game()
    await open_game()
    check(g.can_resume_leg() and g.escort_save.metres==10000.,"profile reload")
    g.screen._click("route_card")
    for frame in 15:
        await process_frame
        if not g.starting:break
    check(g.phase=="flight" and g.region==3 and g.vehicle_id()==1,"home resume card")
    check(g.escort.metres==10000. and absf(g.dynamics.fuel-fuel)<.00001,"resume progress / fuel")
    var gold:int=g.gold
    g.player.position.x+=4400.
    g.escort.advance(29.)
    check(g.escort.lost>28. and g.phase=="flight","return window")
    g.escort.advance(1.02)
    check(g.phase=="end" and g.reward==0 and g.gold==gold and g.can_resume_leg(),"lost contact leaves save intact")
    g.screen._click("again")
    for frame in 15:
        await process_frame
        if not g.starting:break
    check(g.phase=="flight" and g.escort.metres==10000.,"retry checkpoint")
    tap_station()
    # Full 500 km path, all origin shifts, final approach and reward.
    var e=g.escort
    var prev:=1
    var clearance:=INF
    var xp:int=g.xp
    for step in 23000:
        if g.phase=="end":break
        g.clock+=.1
        e.guide(.1,Vector2.ZERO,0.,false)
        e.advance(.1)
        clearance=minf(clearance,g.player.position.y-e.floor_at(g.player.position))
        var idx:=floori(e.metres/e.STEP)
        if idx!=prev:
            check(idx==prev+1 and e.land.tiles.size()==9 and e.distance<160.,"continuous route %d"%idx)
            check(e.origin==idx*e.STEP and absf(g.player.position.z)<200.,"rebase %d"%idx)
            if idx<50:check(g.escort_save.metres==idx*e.STEP,"save %d"%idx)
            prev=idx
            await process_frame
    check(e.land.prepared==49,"prefetched every following strip")
    check(clearance>500. and not g.player.crashed,"terrain clearance")
    check(g.phase=="end" and e.metres==500000. and g.reward==500,"arrive")
    check(g.gold==gold+500 and g.xp==xp+200 and not g.can_resume_leg(),"reward / consume save")
    g._finish("duplicate",true)
    check(g.gold==gold+500 and g.xp==xp+200,"single credit")
    g.to_menu()
    check(g.escort==null and not g.can_resume_leg(),"reset escort")
    g.practice_start=0
    g.wing=0
    await g.launch()
    check(g.escort==null and g.phase=="taxi" and g.ground_map.triangles>0,"normal map restored")
    await close_game()
    print("[Airbridge] ",checks," checks, failures ",failed)
    # Let the dummy mixer drain the final queued audio block before quit.
    await create_timer(.18,true,false,true).timeout
    quit(1 if failed>0 else 0)
