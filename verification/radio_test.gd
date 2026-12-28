extends SceneTree
# Isolated test of legacy instrument profile, mixer and recorded ATC.
const Profiles=preload("res://career/profiles.gd")
const Radio=preload("res://sound/radio.gd")
var g
var failed:=0
var checks:=0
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
func close():
    g._clear()
    g.queue_free()
    for i in 3:await process_frame
func silence():
    g.radio.stop()
    g.radio.current=""
    g.radio._rest=0.
func expect(id:String):
    var radio=g.radio
    radio.tick(g,.1)
    check(radio.current==id,"expected "+id+" heard "+radio.current)
    if id.is_empty():return
    check(radio.playing and radio.stream==Radio.CALLS[id],"voice starts on event")
    radio._offer("report")
    check(radio.current==id,"no overlap")
    silence()
    radio._offer(id)
    check(not radio.playing,"no duplicate")
func run():
    if FileAccess.file_exists("user://pilot.cfg"):
        push_error("Use an isolated user directory")
        quit(1)
        return
    var c:=ConfigFile.new()
    for key in ["kind","xp","gold"]:c.set_value("pilot",key,1)
    c.set_value("pilot","callsign","МИРАЖ")
    c.set_value("pilot","instruments",[true,true,true,true,true,true,true,true,true,true])
    c.set_value("pilot","center_hud",true)
    check(Profiles.write(c)==OK,"legacy save")
    await open()
    check(g.callsign=="МИРАЖ" and g.gold==1 and g.kind==1,"old profile")
    check(not g.instruments[6] and g.instruments.count(true)==9,"old imperial toggle cleared once")
    g.instruments[6]=true
    g.radio_on=false
    g.save_state()
    await close()
    await open()
    check(g.instruments[6] and not g.radio_on,"new settings persist")
    g.free_flight=true
    g.weather=0
    await g.launch()
    var radio=g.radio
    for clip in radio.CALLS.values():
        check(not clip.loop and clip.get_length()>1. and clip.get_length()<13.1,"one-shot ATC duration")
    g.set_process(false)
    radio.tick(g,2.)
    check(not radio.playing and radio.played.is_empty(),"muted")
    g.radio_on=true
    g.mix_values[Radio.PILOT]=0.
    radio.tick(g,2.)
    check(not radio.playing,"mixer off")
    g.mix_values[Radio.PILOT]=1.
    radio.tick(g,2.)
    check(radio.playing and radio.current=="weather","departure")
    g.paused=true
    expect("")
    g.paused=false
    silence()
    expect("")
    g.player.air_start(g.kind,Vector3(0,2000,0),0.)
    g.clock=5.
    g.altitude=1200.
    g.phase="flight"
    g.warning=1.
    expect("")
    g.warning=0.
    expect("contact")
    g.clock=60.
    g.dynamics.fuel=.29
    expect("fuel")
    g.weather=4
    expect("report")
    g.player.airborne=false
    g.player.speed=3.
    g.phase="runway"
    expect("clear")
    g.to_menu()
    await process_frame
    check(not is_instance_valid(radio),"player torn down")
    g.weather=0
    await g.launch(true)
    g.radio.tick(g,1.)
    expect("contact")
    g.escort.metres=4100.
    expect("level")
    g.escort.metres=141000.
    g.player.position.y=4960.
    expect("wind")
    g.escort.metres=146001.
    expect("position")
    g.escort.metres=495004.
    expect("clear")
    g.phase="end"
    expect("")
    await close()
    print("[Radio] ",checks," checks, failures ",failed)
    # Let the dummy mixer drain the final queued audio block before quit.
    await create_timer(.18,true,false,true).timeout
    quit(1 if failed>0 else 0)
