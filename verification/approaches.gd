extends "res://verification/avionics_test.gd"
## Full sorties from the standard mission starts. Supply input through the
## same surface as the HUD. Do not reposition, change velocity or call the
## contact or scoring methods. The rendering tick also drives the hook.
func approach(boat:bool,intensity:int):
    g.simulation=intensity
    await fly(16 if boat else 13,Flight.checked({"type":4 if boat else 3}))
    check(p.airborne and g.phase=="flight","air start")
    check(g.gear_down!=boat,"initial gear position")
    var academy=g.up.aero
    var best:String=academy._runway_key(0)
    var before=academy.prefs.get(best)
    if not boat:g.action("hook")
    g.set_physics_process(true)
    var touched:=false
    var takeoff_prompt:=false
    var taxi_prompt:=false
    var saw_tip:=false
    var ticks:=0
    var label:="PBY" if boat else "F14"
    while ticks<60*90 and g.phase!="end":
        if p.airborne:
            var goal:float=(p.position.z-Deck.PLAN.z-100.)
            var level:float=p.position.y+12. if boat else p.position.y-Deck.PLAN.y
            var descent:float=-3.3 if boat else clampf(-level*absf(p.velocity.z)/maxf(3.,goal),-6.,-.25)
            var aim:float=0. if boat else clampf((Deck.PLAN.x+Deck.STRIP-p.position.x)*.18,-5.,5.)
            g.hud.stick=Vector2(0.,clampf((descent-p.velocity.y)*.038,-.18,.18))
            g.hud.rudder=clampf((aim-p.velocity.x)*.047,-.15,.15)
            var delta_speed:float=(40. if boat else 74.)-p.speed
            g.throttle=clampf(.20+.045*delta_speed,0.,.70)
        else:
            if not touched:
                print("CONTACT ",label," ",intensity," ",p.position," ",p.velocity)
                check(p.afloat if boat else Deck.on_deck(p.position),"expected surface")
                var d=g.dynamics
                check(d.deck_landing!=boat,"separate deck and water surfaces")
                if boat:
                    check(d.roll_map.is_empty() and d.landing_message().begins_with("Приводнение"),"water is not a dirt field")
                    check(not "Грунт" in d.info(),"no off-strip hint on the sea")
                else:
                    check(d.roll_map.size()>0 and absf(d.roll_map[0].x)<5. and absf(d.roll_map[0].y)<Deck.DECK.y,"contact relative to deck stripe")
                    check(d.touchdown_score>=60 and d.landing_message().begins_with("Палуба"),"deck assessment")
                touched=true
            if g.notice_time<=0.:
                saw_tip=saw_tip or not g.hint.is_empty()
                if "до 100%" in g.hint or "для взлёта" in g.hint or "Разгон до" in g.hint:takeoff_prompt=true
            if g.ground_drive.available(g):taxi_prompt=true
            g.hud.clear_input()
            g.throttle=0.
            g.hud.brake=boat
        await physics_frame
        ticks+=1
    g.set_physics_process(false)
    print("FINISH ",label," ",intensity," ",g.phase," ",p.position," ",p.velocity," ",p.crashed," score ",g.score)
    check(g.phase=="end" and not p.crashed and touched,"settled without a crash "+label)
    check(q.dry if boat else (rig.hooked and rig.approach.completed),"registered landing "+label)
    check(g.score==1,"one score")
    check(saw_tip and not takeoff_prompt,"keep landing advice until success")
    check(not taxi_prompt,"no land taxi on sea or carrier")
    check(academy.prefs.get(best)==before,"land runway record unchanged")
    g.to_menu()
    q=null
    p=null
    rig=null
    for _i in 8:await process_frame
func runway():
    # A runway mission can start on the very strip where it ends.
    await fly(13,Flight.checked({"type":2,"place":0,"spawn":0}),false)
    if g.phase=="taxi":g.action("skip")
    g.notice_time=0.
    g.throttle=0.
    g._tips(.016)
    check(g.phase=="runway" and g.ground_drive.available(g) and "100%" in g.hint,"regular departure on mission runway")
    q.scenario._approach=true
    g._tips(.016)
    check("зачёта" in g.hint,"stay still for runway timer")
    g.throttle=.4
    g._tips(.016)
    check("Убери тягу" in g.hint,"stop on target strip")
    q.scenario.cfg.place=1
    g._tips(.016)
    check("ВПП 02" in g.hint,"wrong strip redirects")
    g.to_menu()
    q=null
    p=null
    rig=null
    for _i in 8:await process_frame
func run():
    if FileAccess.file_exists(Book.dir()+Book.MAIN):
        push_error("Use an isolated, empty user directory")
        quit(1)
        return
    g=load("res://main.tscn").instantiate()
    root.add_child(g)
    g.set_physics_process(false)
    g.purchases=[13,16]
    for intensity in [0,1,2]:
        await approach(false,intensity)
        await approach(true,intensity)
    await runway()
    g.queue_free()
    await create_timer(.54).timeout
    print("[Approach] ",ran," checks, ",failed," errors")
    quit(int(failed>0))
