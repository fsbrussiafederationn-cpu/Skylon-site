extends SceneTree
# Exercise all flight profiles with the in-game receiver in an isolated profile.
const Fleet=preload("res://fleet/catalog.gd")
var g
var p
var r
var checks:=0
var failed:=0
var looped:=0
func _initialize():call_deferred("run")
func check(test:bool,what:String):
    checks+=1
    if not test:
        failed+=1
        push_error(str(g.vehicle_name())+" "+what)
func move_to(h:float,speed:float,vy:float,landing:=false):
    p.position=Vector3(0.,h+.12,1330.) if landing else Vector3(7300.,1900.+h,8320.)
    g.altitude=h
    p.velocity=Vector3(0.,vy,-speed)
    p.wind=Vector3.ZERO
    p.speed=speed
    p.stalled=false
    p.roll=0.
    p.basis=Basis.IDENTITY
    p.gear=1. if p._fixed_gear or landing else 0.
    g.hud._terrain_ahead=false
    g.hud._terrain_alert=false
    g.warning=0.
func expect(what:String,dt:=.11):
    g.radio.tick(g,dt)
    check(r.current==what,"expected [%s] heard [%s]"%[what,r.current])
    check(r.playing==(what!=""),"incorrect playing state for "+what)
    if what!="":check(not r.stream.loop and r.stream.get_length()>0.,"one-shot "+what)
func aircraft(id:int):
    check(g.select_vehicle(id),"vehicle select")
    g.free_flight=true
    g.practice_start=1
    g.mission=-1
    g.range_mode=false
    g.slalom=false
    g.rita_on=true
    g.radio_on=false
    g.quality=0
    g.simulation=0
    g.region=0
    g.weather=0
    await g.launch()
    g.set_process(false)
    p=g.player
    r=g.radio.rita
    check(g.phase=="flight" and p.airframe==id,"real vehicle ready")
    p.air_start(g.kind,Vector3(7300.,3200.,8320.),0.)
    g.clock=30.
    g.dynamics.fuel=1.
    g.dynamics._forecast=0.
    g.throttle=.6
    g.paused=false
    r._air_time=8.
    var rotate:float=p.takeoff_speed
    var heli:bool=p.is_rotor()
    check(rotate>0. and r._weight(g)>200.,"vehicle config")
    move_to(35.,rotate*1.08,-1.7,true)
    expect("")
    if heli:
        move_to(9.,0.,0.)
        expect("",18.)
        move_to(18.,.1,-8.5)
        expect("PullUp")
        r.stop()
        expect("Climb")
    else:
        move_to(33.,rotate*1.49,0.)
        expect("")
        move_to(38.,rotate*.97,-.4)
        expect("PullUp")
        for next in ["PullUp","Climb","Climb"]:
            r.stop()
            expect(next)
    move_to(220.,rotate*1.28,5.1)
    expect("")
    check(not r.busy(),"no stale command")
    move_to(650.,rotate*1.47,0.)
    g.dynamics.fuel=.18
    g.radio.tick(g,.11)
    check(r.current in ["Bingo","Fuel1500","Fuel800","Fuel500"],"fuel alert "+r.current)
    g.rita_on=false
    expect("")
    g.rita_on=true
    p.airborne=false
    expect("")
    check(not r.busy(),"ground silence")
    looped+=1
    print("[Fleet-RI] ",g.vehicle_name()," rotate ",snappedf(rotate,.01)," m/s, ",("hover and sink" if heli else "low and slow"),", landing, fuel, silence. Failures so far ",failed)
    g.to_menu()
    await process_frame
    check(not is_instance_valid(r),"receiver not freed")
func run():
    if FileAccess.file_exists("user://pilot.cfg"):
        push_error("Use an isolated test directory")
        quit(1)
        return
    g=load("res://main.tscn").instantiate()
    root.add_child(g)
    g.set_physics_process(false)
    await process_frame
    g.purchases=range(3,Fleet.COUNT)
    for k in Fleet.COUNT:await aircraft(k)
    g._clear()
    g.queue_free()
    for i in 6:await process_frame
    await create_timer(.3,true,false,true).timeout
    print("[Fleet-RI] ",checks," checks, ",looped," aircraft, ",failed," failures")
    quit(1 if failed>0 else 0)
