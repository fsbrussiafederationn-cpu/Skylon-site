extends SceneTree
## Deterministic fixtures. New slots only in a clean local test profile.
const Book=preload("res://career/profiles.gd")
const Flight=preload("res://sortie/scenario.gd")
const Yard=preload("res://sortie/district.gd")
const Finish=preload("res://sortie/finish.gd")
const Deck=preload("res://sortie/carrier.gd")
var g
var q
var p
var rig
var ran:=0
var failed:=0
func _initialize():call_deferred("run")
func check(v:bool,n:String):
    ran+=1
    if not v:
        push_error(n)
        failed+=1
func fly(id:int,task:Dictionary={},air:=true,combat:=false):
    if g.phase!="menu":
        g.to_menu()
        await process_frame
        await process_frame
    g.select_vehicle(id)
    g.region=task.get("region",3)
    g.weather=0
    g.free_flight=not combat
    g.mission=-1
    g.slalom=false
    g.range_mode=false
    g.practice_start=1 if air else 0
    g.sortie.scenario=task
    await g.launch()
    q=g.sortie.live
    rig=q.rig
    p=g.player
    if combat and air:
        check(g.phase=="taxi","combat must start at home")
        var upgraded:float=p._profile.power
        g.action("skip")
        check(is_equal_approx(p._profile.power,upgraded),"taxi preserves fitted engine")
        p.air_start(g.kind,Vector3(0.,2600.,-3800.),0.)
        g.phase="flight"
        g.altitude=p.position.y-g._ground(p.position)
        g.last_air=true
        g.gear_down=false
        g.throttle=.61
        g.cam_frame=p.basis.get_rotation_quaternion()
        g._follow(.2)
    check(g.vehicle_id()==id and g.craft.model_id==id and p.airframe==id,"same art ID "+str(id))
    check(g.hud.system_tray.has_area(),"systems key "+str(id))
    check(g.craft._visual.get_child_count()>0,"visual")
    g.set_physics_process(false)
func sim(n:int):
    for i in n:
        if g.phase=="end":break
        g._physics_process(1./60.)
func run():
    if FileAccess.file_exists(Book.dir()+Book.MAIN):
        push_error("Use an isolated, empty user directory")
        quit(1)
        return
    g=load("res://main.tscn").instantiate()
    root.add_child(g)
    g.set_physics_process(false)
    g.purchases=[11,12,13,14,15,16]
    g.gold=12000
    g.simulation=1
    var kit=g.sortie.preset(13)
    kit.seek=1
    kit.hardpoints=3
    kit.fuel=1
    kit.tanks=1
    kit.visor=1
    kit.belt=2
    g.sortie.data.mods[13]=[2,1,1,1]
    g.sortie.data.wear=true
    g.sortie.data.steer=1
    g.sortie.data.strict=0
    print("[Avionics] load")
    await fly(13,{},true,true)
    check(q.health.tuned.power>16.,"engine upgrade applied")
    check(g.craft.wing.count==4 and g.craft.wing.capacity==4 and g.pulses.belt==2,"finite selected pairs, hidden belt")
    check(absf(g.dynamics.fuel-.55)<.001 and rig.external!=null,"fuel")
    check(q.guidance()==1,"radar-guided game type")
    g.action("wing")
    g.action("wing")
    rig.model.animate(4.,true,.8,0.,0.,0.)
    check(rig.model.sweep>.99 and rig.model.manual_sweep==1 and rig.model.wing_panels.size()==2,"sweep")
    rig.designate(g.hud.size*Vector2(.6,.44))
    check(rig._point_in>0. and rig.steer(.02,Vector2.ZERO).length()>.02,"follow pointer")
    var bot=g.traffic.bots[0]
    bot.position=p.position+p.basis.x*1200.
    bot.visible=true
    bot.set_meta("team",1)
    bot.set_meta("round_hp",3)
    check(q.radar_show(bot),"omni")
    g.action("radar")
    check(not q.radar_show(bot) and q.radar_range()>6000.,"sector")
    g.action("radar")
    q.tracking=bot
    check(q.radar_show(bot) and not q.radar_show(g.traffic.bots[1]),"track")
    g.action("radar")
    g.action("optic")
    check(q.eyes.glasses==1,"night")
    g.action("optic")
    check(q.eyes.glasses==2,"thermal")
    g.action("drain")
    check(g.dynamics.fuel<.47,"drain")
    g.action("jettison")
    check(not rig.external.visible and q.health.auxiliary==0.,"jettison")
    g.warning=3.5
    q.on_warning(bot)
    q.cfg.counter=1
    g.action("flare")
    check(q.chaff==11 and g.warning>0.,"wrong defence")
    g.flare_cd=0.
    q.cfg.counter=0
    g.action("flare")
    check(q.thermal==11 and g.warning==0.,"heat counter")
    g.warning=3.5
    q.on_warning(bot)
    q.cfg.counter=1
    g.flare_cd=0.
    g.action("flare")
    check(q.chaff==10 and g.warning==0.,"chaff counter")
    g.condition.mark(4,64.)
    q.health.impact(Vector3.BACK,true,true)
    check(q.health.leak>0. and q.health.burning,"fire and leak")
    var reserve:float=g.dynamics.fuel
    q.health.tick(1.)
    check(g.dynamics.fuel<reserve,"lost fuel")
    g.action("extinguish")
    check(not q.health.burning and q.health.extinguishers==0,"extinguisher")
    q.health.tick(21.)
    check(q.health.leak==0.,"seal")
    p.gear=1.
    p.flap=1.
    p.speed=240.
    q.health.tick(3.)
    q.health.tick(.1)
    check(q.health.gear_fault and q.health.flap_fault,"deployed overspeed")
    q.health.before()
    p.position=Vector3(0.,.21,1000.)
    p.basis=Basis.IDENTITY
    p.velocity=Vector3(0.,-1.,-51.)
    p.speed=51.
    p._touchdown(.12)
    check(not p.crashed and not p.airborne and p.skidding,"gear failure gentle touchdown")
    p.speed=0.
    p.velocity=Vector3.ZERO
    g.throttle=0.
    g.phase="runway"
    q.health.tick(7.)
    check(not q.health.gear_fault and not p.skidding and g.gear_down,"ground crew recovers damaged gear")
    g.action("systems")
    check(g.paused and g.screen.panel=="ops","opens flight page")
    g.screen._click("ops_done")
    check(not g.paused,"resume")
    sim(24)
    g.sortie.data.wear=false
    g.sortie.data.strict=1
    print("[Avionics] vector")
    await fly(14,{},false)
    if g.phase=="taxi":g.action("skip")
    g.action("camera")
    check(g.distance_mode==2 and q.eyes.strict,"cockpit only")
    g.action("vector")
    g.throttle=.98
    sim(690)
    check(rig.vector_mode and p.airborne and p.position.y>70. and not p.crashed,"vertical launch y="+str(p.position.y))
    g.action("vector")
    sim(185)
    check(not rig._hovering and p.velocity.length()>41. and p.airborne,"handoff")
    g.sortie.data.strict=2
    print("[Avionics] turret")
    await fly(15,{},true,true)
    sim(4)
    check(q.eyes.twin and q.eyes.second and q.eyes.second.h_offset*g.camera.h_offset<0.,"stereo")
    check(rig.model.propellers.size()==4 and rig.model.turret!=null,"four engines and turret")
    bot=g.traffic.bots[0]
    bot.visible=true
    bot.position=p.position+p.basis.z*130.+p.basis.y*45.
    bot.set_meta("round_hp",3)
    bot.set_meta("team",1)
    rig._assess=0.
    rig._watch=0.
    var old:int=g.pulses.stock.remaining
    g.pulses.stock._delay=0.
    rig.tick(.05)
    check(rig.turret_target!=null and g.pulses.stock.remaining==old-1,"turret uses real magazine")
    g.sortie.data.strict=0
    print("[Avionics] amphibian")
    await fly(16,Flight.checked({"type":4}))
    check(p.position.x< -23000 and g._ground(p.position)== -12.,"sea")
    p.position.y=-11.96
    p.velocity=Vector3(0.,-2.,-36.)
    p.speed=36.
    p.basis=Basis.IDENTITY
    p._touchdown(-12.)
    check(p.afloat and not p.crashed and not p.airborne,"hull contact")
    p.speed=8.
    p.velocity=Vector3.FORWARD*8.
    g.throttle=0.
    sim(210)
    check(g.phase=="end" and q.dry,"landing goal")
    print("[Avionics] deck")
    await fly(13,Flight.checked({"type":3}))
    check(rig.approach and p.deck_mode and p.gear>.9,"deck setup")
    check(g._ground(Deck.PLAN)==Deck.PLAN.y,"deck height")
    p.position=Deck.PLAN+Vector3(Deck.STRIP,.06,110.)
    g.action("hook")
    rig.model.animate(.9,true,.2,0.,0.,0.)
    p.gear=1.
    p.velocity=Vector3(0.,-3.,-69.)
    p.speed=69.
    p.basis=Basis.IDENTITY
    p._touchdown(5.)
    check(not p.crashed and not p.airborne,"wire approach")
    g.throttle=0.
    sim(250)
    print("[Deck] ",g.phase," stop=",rig.approach._stop," s  hook=",rig.hooked)
    check(rig.hooked and rig.approach.completed,"caught and stopped")
    print("[Avionics] district")
    var data=Flight.checked({"type":0,"points":[2,9],"region":2})
    data.cells=Yard.blank()
    data.cells[2]=1
    data.cells[9]=3
    data.cells[11]=4
    data.cells[10]=5
    await fly(11,data)
    check(g.ground_map.edited_land.count>0,"procedural map")
    var at=Yard.at(2)
    check(g._ground(Vector3(at.x,0.,at.y))>510.,"sculpt result")
    for j in 2:
        p.position=q.scenario.target
        q.scenario.tick(.1)
    check(q.scenario.finished and g.phase=="end","custom route")
    await fly(11,{},true)
    check(not p.afloat and not g.ground_map.edited_land and not g.sortie.current.has("deck"),"cleared state")
    p.position=Vector3(0.,.12,1260.)
    p.airborne=false
    p.speed=75.
    g.phase="runway"
    g.throttle=0.
    g.action("chute")
    var was:float=p.speed
    rig.drive_step(.45,Vector2.ZERO,0.,true)
    check(p.speed<was-3. and rig.chute.visible,"parachute")
    var series=Flight.chapter(g.sortie,0)
    g.sortie.current=series
    Flight.record(g,false)
    Flight.record(g,false)
    check(Flight.chapter(g.sortie,0).weather==0,"dynamic difficulty")
    Flight.record(g,true)
    check(Flight.chapter(g.sortie,0).chapter==1,"campaign advances")
    print("[Avionics] ",ran," checks, ",failed," failures")
    g._clear()
    g.queue_free()
    await process_frame
    await process_frame
    # The last in-flight sound can outlive two GPU-less frames on the mixer.
    await create_timer(.18,true,false,true).timeout
    quit(int(failed>0))
