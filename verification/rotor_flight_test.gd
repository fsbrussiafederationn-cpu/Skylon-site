extends SceneTree
# Deterministic gameplay checks, no aircraft assets or display necessary.
const Fleet=preload("res://fleet/catalog.gd")
const Pilot=preload("res://flight/player.gd")
var checks:=0
var failed:=0
var throttle:=0.
var phase:="runway"
var player=Pilot.new()
var sound=Silent.new()
class Silent:
    func cue(_name):pass
func _say(_message):pass
func check(ok:bool,label:String):
    checks+=1
    if not ok:
        failed+=1
        print("FAIL ",player.airframe," ",label," ",player.position," ",player.velocity)

func _fly(time:float,stick:=Vector2.ZERO,turn:=0.,brake:=false,hz:=60):
    for frame in roundi(time*hz):
        player.tick(1./hz,stick,turn,throttle,brake,.12)

func _rotor(id:int):
    player.airframe=id
    throttle=0.
    phase="runway"
    player.reset_runway(Fleet.slot(id))
    check(player.is_rotor() and player.gear==1.,"rotor & gear")
    _fly(1.)
    check(not player.airborne and not player.crashed,"idle on pad")
    player.rotor_action("gear",self)
    _fly(1.,Vector2.ZERO,0.,true)
    check(not player.airborne,"brake takeoff interlock")
    _fly(3.)
    check(player.airborne and player.position.y>20. and player.position.z==1380.,"vertical lift")
    phase="flight"
    player.rotor_action("gear",self)
    _fly(2.)
    var h:float=player.position.y
    check(throttle==.5 and absf(player.velocity.y)<.2,"climb toggle")
    _fly(2.,Vector2.ZERO,.77)
    check(player.heading>1. and absf(player.position.y-h)<.05 and player.speed<.025,"pivot at hover")
    _fly(5.,Vector2.UP)
    check(player.speed>42. and player.pitch<0 and not player.stalled,"cyclic forward")
    # Half travel is a coordinated turn. Full throw is tested through 360°.
    _fly(2.,Vector2.RIGHT*.52)
    check(player.roll>.01,"bank right")
    player.rotor_action("acro",self)
    _fly(7.)
    check(player.rotor.hold and player.speed<.02,"stop to hover")
    player.environment_gain=1.
    player.wind=Vector3(10.,0.,5.)
    _fly(3.)
    check(player.speed<.02,"hover stabilization")
    player.environment_gain=0.
    player.wind=Vector3.ZERO
    _fly(2.,Vector2.DOWN)
    check(not player.rotor.hold and player.velocity.dot(player.basis.z)>5.,"reverse")
    player.rotor_action("acro",self)
    _fly(4.)
    player.rotor_action("flap",self)
    _fly(15.)
    check(not player.airborne and not player.crashed and absf(player.position.y-.12)<.001,"soft landing")
    player.air_start(Fleet.slot(id),Vector3(0,141.,0),PI*.5)
    check(player.airborne and player.velocity.x>50. and player.gear==1.,"spawn east")
    throttle=.5
    _fly(10.,Vector2.UP)
    check(absf(player.speed*3.6-Fleet.TOP_KMH[id])<.2 and absf(player.position.y-141.)<.03,"top & level")
    throttle=0.
    _fly(16.,Vector2.UP)
    check(player.crashed,"hard impact")
    var res:Array[Vector3]=[]
    for rate in [30,60,120]:
        player.reset_runway(Fleet.slot(id))
        throttle=.89
        _fly(3.,Vector2.ZERO,0.,false,rate)
        throttle=.5
        _fly(4.,Vector2.UP,.26,false,rate)
        res.append(player.position)
    check(res[0].distance_to(res[2])<2.,"time step agreement")
    print("[Rotor] ",id," ",res[1])

# Use the actual HUD dispatch with two fingers; no loaded pilot profile.
var kind:=0
var layout:Dictionary={}
var free_flight:=true
func vehicle_id()->int:return player.airframe
func vehicle_name()->String:return Fleet.NAMES[player.airframe]
func action(key:String):
    player.rotor_action(key,self)
func _tap(h,key:String):
    var at:Vector2=h._buttons[key].get_center()
    for down in [true,false]:
        var e:=InputEventScreenTouch.new()
        e.position=at
        e.index=1
        e.pressed=down
        h._input(e)
func _touch(id:int):
    player.airframe=id
    kind=Fleet.slot(id)
    player.reset_runway(kind)
    throttle=0.
    phase="runway"
    var h=preload("res://flight/hud.gd").new()
    h.game=self
    root.add_child(h)
    check(h._rotor_display(),"rotor HUD")
    _tap(h,"gear")
    _fly(2.)
    check(player.airborne and throttle>.6,"takeoff shortcut")
    phase="flight"
    _tap(h,"acro")
    _fly(2.)
    check(throttle==.5 and player.rotor.hold,"hover shortcut")
    var j:=InputEventScreenTouch.new()
    j.index=2
    j.pressed=true
    j.position=h._buttons.stick.get_center()
    h._input(j)
    var drag:=InputEventScreenDrag.new()
    drag.index=2
    drag.position=j.position+Vector2.UP*80.
    h._input(drag)
    _tap(h,"flap")
    check(h.stick.y<-.9 and throttle<.5,"cyclic and descent simultaneously")
    var r:Rect2=h._buttons.throttle
    var e:=InputEventScreenTouch.new()
    e.index=1
    e.pressed=true
    e.position=Vector2(r.get_center().x,r.end.y-23.-(r.size.y-93.)*.52)
    h._input(e)
    check(throttle==.5 and h.stick.y<-.9,"detent while travelling")
    h.clear_input()
    check(h.stick.is_zero_approx() and h._held.is_empty(),"focus loss")
    h.free()

func _initialize():call_deferred("_main")
func _main():
    root.add_child(player)
    for i in [3,4]:
        _rotor(i)
        _touch(i)
    for i in range(5,Fleet.COUNT):
        if not Fleet.prop(i):continue
        player.airframe=i
        player.reset_runway(2)
        throttle=1.
        _fly(10.,Vector2.DOWN)
        check(player.airborne and not player.crashed,"prop takeoff")
        player.air_start(2,Vector3(0.,700.,0.),0.)
        check(absf(player.speed*3.6-Fleet.CRUISE_KMH[i])<.05,"initial cruise")
        _fly(90.)
        check(absf(player.speed*3.6-Fleet.TOP_KMH[i])<1.,"prop speed")
        print("[Prop] ",i," ",snappedf(player.speed*3.6,.1)," km/h")
    check(Pilot.PROFILES[2].top_kmh==236.,"legacy profiles immutable")
    player.free()
    print("[Fleet] ",checks," checks, ",failed," failed")
    quit(1 if failed>0 else 0)
