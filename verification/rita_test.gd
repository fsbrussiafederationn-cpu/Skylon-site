extends SceneTree
# Isolated full-scene test with the real audio, focus, HUD and profile path.
const Voice=preload("res://sound/rita.gd")
const Fleet=preload("res://fleet/catalog.gd")
var g
var p
var r
var live
var checks:=0
var failed:=0
var reached:Dictionary={}
func _initialize():call_deferred("run")
func check(v:bool,msg:String):
    checks+=1
    if not v:
        push_error(msg)
        failed+=1
func open():
    g=load("res://main.tscn").instantiate()
    root.add_child(g)
    g.set_physics_process(false)
    await process_frame
func launch():
    g.free_flight=false
    g.kind=1
    g.hangar_id=-1
    g.practice_start=0
    g.slalom=false
    g.range_mode=false
    g.rita_on=true
    g.radio_on=false
    g.volume=.72
    g.mix_values[4]=1.
    await g.launch()
    g.set_process(false)
    p=g.player
    r=g.radio.rita
    live=g.sortie.live
    check(r.get_parent()==g.radio and r.bus==g.sound._buses[4] and r.max_polyphony==1,"one receiver on the signals bus")
    check(g.traffic and g.traffic.bots.size()>0,"combat instrumentation available")
func close():
    g._clear()
    g.queue_free()
    for i in 4:await process_frame
func tick(seconds:=.101):
    g.radio.tick(g,seconds)
    if r.playing:
        reached[r.current]=true
        check(not g.radio.playing,"no simultaneous ATC and warnings")
        check(r.stream==Voice.Bank.CLIPS[r.current],"preloaded clip "+r.current)
func expect(clip:String,seconds:=.101):
    tick(seconds)
    check(r.current==clip,"wanted "+clip+", got "+r.current)
    check(r.playing==(clip!=""),"playing "+clip)
func reset():
    g.warning=0.
    g.tag_target=-1
    g.tag_cd=0.
    g.radio_on=false
    g.rita_on=true
    g.paused=false
    g.live_preview=false
    g.cabin.offline=0
    g.throttle=.72
    g.phase="flight"
    g.demo_id=-1
    g.kind=1
    g.clock=64.
    g.dynamics.fuel=1.
    g.dynamics._forecast=0.
    p.airframe=1
    p.air_start(1,Vector3(4350.,1100.,3800.),0.)
    p.wind=Vector3.ZERO
    p.basis=Basis.IDENTITY
    p.fuel_power=true
    p.engine_ceiling=1.
    p.gear=0.
    g.altitude=1000.
    g.hud._terrain_ahead=false
    g.condition.integrity.fill(100.)
    g.condition.changed=-1
    g.sparks.response.hide()
    g.sparks.incoming=0.
    g.sparks.opponent=null
    g.focus_ring.ready=false
    g.focus_ring.index=-1
    g.focus_ring.current=null
    live.health.parts.fill(100.)
    live.health.burning=false
    live.health._jammed=false
    live.health.gear_fault=false
    live.health.flap_fault=false
    live.health.auxiliary=0.
    live.eyes.glasses=0
    live.cfg.visor=0
    live.cfg.seek=0
    live.threat_type=0
    live.rwr=0.
    live.rig._hovering=false
    r.silence(g)
    r._air_time=8.
    r._spoken=0
    r._next.fill(0.)
    r._fire_side=-1
    r._optical=false
    g.radio._cut()
    g.radio._rest=0.
    g.radio.played.clear()
func fly(height:float,speed:float,climb:float):
    p.position.y=height+1200.
    g.altitude=height
    p.speed=speed
    p.velocity=Vector3(0.,climb,-speed)
func low_test():
    reset()
    fly(56.,58.,-.6)
    expect("PullUp")
    for s in ["PullUp","Climb","Climb"]:
        r.stop() # Same state as the actual one-shot player after end-of-clip.
        expect(s)
    r.stop()
    expect("")
    expect("",7.5)
    expect("PullUp",5.)
    fly(85.,80.,5.)
    expect("")
    check(not r.busy(),"clear when climbing, no stale command")
    reset()
    fly(720.,63.,2.)
    expect("")
    fly(54.,140.,0.)
    expect("")
    fly(54.,140.,-22.)
    expect("PullUp")
    r.stop()
    expect("Climb")
    reset()
    g.hud._terrain_ahead=true
    expect("PullUp")
    reset()
    g.phase="taxi"
    p.airborne=false
    fly(0.,4.,0.)
    expect("")
    g.phase="runway"
    expect("")
    g.phase="flight"
    p.airborne=true
    r._air_time=0.
    fly(5.,62.,.6)
    expect("")
    fly(82.,62.,4.)
    expect("",6.)
    p.position.x=0.
    p.position.z=340.
    p.gear=1.
    fly(36.,62.,-2.)
    expect("")
    fly(36.,62.,-13.)
    expect("PullUp")
    reset()
    g.demo_id=16
    p.airframe=16
    p.takeoff_speed=34.
    fly(7.,35.,-1.)
    p.position.y=7.+p.WATER_LEVEL
    expect("")
    for airframe in [3,4,14]:
        reset()
        g.demo_id=airframe
        p.airframe=airframe
        live.rig._hovering=airframe==14
        fly(11.,.4,-.01)
        expect("",14.)
        fly(26.,.5,-8.)
        expect("PullUp")
func missile_test():
    # The urgent warning interrupts a low/slow alert. Recheck the flight
    # state before resuming so a recovered pilot never gets a stale command.
    for recovered in [false,true]:
        reset()
        fly(53.,57.,0.)
        expect("PullUp")
        g.warning=3.
        expect("MissileMissile")
        if recovered:fly(300.,144.,5.)
        g.warning=0.
        expect("")
        expect("" if recovered else "PullUp",1.3)
        fly(300.,144.,5.)
        expect("")
    for yaw in [.0,.41,1.57,-1.7,3.14]:
        reset()
        p.basis=Basis(Vector3.UP,yaw)
        for j in 4:
            for high in [false,true]:
                var v:=Vector3.FORWARD.rotated(Vector3.UP,-j*PI*.5)*830.+Vector3.UP*(130. if high else -130.)
                var source:Vector3=p.position+p.basis*v
                var voice:String=Voice.LOW_HIGH[j][int(high)]
                check(Voice.direction(p,source)==voice,"relative clock "+voice)
                if yaw==0.:
                    g.camera.basis=Basis(Vector3.UP,PI)
                    g.warning=3.5
                    g.sparks.opponent=g.traffic.bots[0]
                    g.sparks.opponent.position=source
                    expect(voice)
                    g.warning=0.
                    expect("")
                    tick(5.)
    reset()
    g.warning=2.
    expect("MissileMissile")
    g.warning=0.
    expect("")
    reset()
    g.cabin.offline=1
    expect("AttitudeIndicationFailure")
    g.warning=3.5
    g.sparks.opponent=g.traffic.bots[0]
    g.sparks.opponent.position=p.position+Vector3(-500,90,0)
    g.sparks.incoming=3.5
    g.sparks.response.position=p.position+Vector3(600,-90,0)
    g.sparks.response.show()
    expect("Missile3OClockLow",.01)
    g.warning=0.
    g.sparks.break_reply()
    expect("")
    reset()
    g.focus_ring.current=g.traffic.bots[0]
    g.focus_ring.index=0
    g.focus_ring.ready=true
    var prev:int=g.craft.wing.count
    for j in prev:g.craft.wing.pop()
    expect("")
    g.craft.wing.reset()
    expect("LaunchAuthorised")
    r.stop()
    expect("",5.)
    expect("",12.)
    g.focus_ring.ready=false
    expect("")
    live.cfg.seek=1
    g.focus_ring.ready=true
    expect("ShootShoot")
    g.tag_target=0
    expect("")
func limits():
    reset()
    fly(700.,45.,0.)
    g.throttle=.4
    expect("MinimumSpeed")
    r.stop()
    expect("")
    expect("Power",.5)
    reset()
    g.throttle=1.
    fly(100.,358.,0.)
    expect("MaximumSpeed")
    r.stop()
    expect("")
    expect("ThrottleBackEngine",.5)
    reset()
    p.basis=Basis(Vector3.RIGHT,deg_to_rad(20.))
    expect("")
    expect("AngleOfAttackOverLimit",.27)
    reset()
    p.basis=Basis(Vector3.RIGHT,deg_to_rad(33.))
    expect("MaximumAngleOfAttack",.35)
    reset()
    r.motion(p,1./60.)
    for j in 24:
        p.velocity.y+=1.3
        r.motion(p,1./60.)
    expect("GOverLimit",.34)
    reset()
    p.basis=Basis(Vector3.RIGHT,deg_to_rad(30.))
    r._specific_g=8.
    expect("MaximumG",.34)
    reset()
    g.dynamics.fuel=.16
    expect("Bingo")
    reset()
    g.dynamics._forecast=40.
    g.dynamics.fuel=.34
    expect("BingoFuel")
    for i in 3:
        reset()
        var at:float=Voice.CROSSED[i]
        g.dynamics.fuel=(at+10.)/Voice.TANK_KG[1]
        tick()
        g.dynamics.fuel=(at-5.)/Voice.TANK_KG[1]
        if r.playing:r.stop()
        tick()
        expect(Voice.FUEL_LINES[i],.42)
    reset()
    g.dynamics.fuel=.024
    expect("")
    g.dynamics.fuel=0.
    expect("MasterWarning")
    reset()
    g.dynamics.fuel=.18
    live.health.auxiliary=.30
    expect("")
func damage():
    for j in 2:
        reset()
        live.health.burning=true
        g.condition.integrity[4+j]=38.
        expect("LeftEngineFire" if j==0 else "RightEngineFire")
        r.stop()
        expect("")
        expect("ThrottleBackLeftEngine" if j==0 else "ThrottleBackRightEngine",.45)
        live.health.burning=false
        expect("")
    reset()
    g.cabin.offline=2
    expect("WarningWarning")
    reset()
    live.health.parts[1]=62.
    expect("FlightControls")
    reset()
    live.health.parts[1]=19.
    expect("HydrolicsFailure")
    reset()
    live.health.parts[4]=30.
    expect("SystemsFailure")
    reset()
    live.health._jammed=true
    expect("RadarFailure")
    reset()
    live.eyes.glasses=2
    expect("")
    live.health._jammed=true
    expect("EOSFailure")
    reset()
    live.health._jammed=true
    live.cfg.visor=1
    live.cfg.seek=1
    expect("NCSFailure")
    reset()
    live.health._jammed=true
    live.health.parts[2]=0.
    expect("ECMFailure")
    for i in 2:
        reset()
        live.health._jammed=true
        live.threat_type=i
        g.warning=2.
        expect("MLWSFailure" if i==0 else "TWSFailure")
    reset()
    p.airframe=4
    g.demo_id=4
    fly(125.,0.,0.)
    p.rotor.hold=true
    expect("")
    p.rotor.hold=false
    expect("")
    p.rotor.hold=true
    expect("")
    p.rotor.hold=false
    p.fuel_power=false
    expect("ACSFailure")
func audio_routes():
    reset()
    g.radio_on=true
    g.radio._offer("contact")
    check(g.radio.playing and g.radio.squelch.playing,"open radio")
    reached["MessageBegin"]=true
    g.radio.stop()
    g.radio._release()
    check(g.radio.squelch.stream==Voice.Bank.CLIPS.MessageEnd,"close radio")
    reached["MessageEnd"]=true
    g.radio._rest=0.
    g.radio._offer("report")
    fly(35.,50.,-.3)
    expect("PullUp")
    check(not g.radio.squelch.playing,"speech cuts radio clicks")
    g.paused=true
    expect("")
    g.paused=false
    expect("PullUp")
    g.rita_on=false
    expect("")
    g.rita_on=true
    g.radio_on=false
    expect("PullUp")
    g.mix_values[4]=0.
    expect("")
    g.mix_values[4]=1.
    g.volume=0.
    expect("")
    g.volume=1.
    expect("PullUp")
    g.live_preview=true
    expect("")
    g.live_preview=false
    expect("PullUp")
    p.crashed=true
    expect("")
    p.crashed=false
    g.phase="end"
    expect("")
    check(Voice.TANK_KG.size()==Fleet.COUNT,"fuel capacity for every vehicle")
    check(reached.size()==Voice.Bank.CLIPS.size(),"every callout exercised")
    for clip in Voice.Bank.CLIPS:
        var audio=Voice.Bank.CLIPS[clip]
        check(not audio.loop and audio.get_length()>.04 and audio.get_length()<=4.,"non-loop sample "+clip)
        check(clip in reached,"intent "+clip)
func run():
    if FileAccess.file_exists("user://pilot.cfg"):
        push_error("Use an isolated user directory")
        quit(1)
        return
    await open()
    check(g.rita_on,"new user")
    g.screen.panel="mix"
    g.screen._option("rita_toggle")
    check(not g.rita_on,"settings toggle")
    g.callsign="ТЕСТ"
    g.save_state()
    await close()
    await open()
    check(not g.rita_on and g.callsign=="ТЕСТ","isolated preference and profile")
    g.screen.panel="mix"
    g.screen._option("reset_extra")
    check(g.rita_on and g.radio_on,"mixer reset")
    g.screen.panel=""
    await launch()
    low_test()
    missile_test()
    limits()
    damage()
    audio_routes()
    g.to_menu()
    await process_frame
    check(not is_instance_valid(r),"flight disposal")
    await close()
    print("[RI-65] ",checks," checks, ",reached.size()," recordings, failures ",failed)
    await create_timer(.2,true,false,true).timeout
    quit(1 if failed>0 else 0)
