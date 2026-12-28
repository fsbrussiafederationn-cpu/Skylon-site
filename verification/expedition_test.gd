extends SceneTree
# Standard controller, map heights, logbook. Flight starts are seeded to
# isolate each exercise. After seeding, only stick/pedals/throttle/brake.
const Pilot=preload("res://flight/player.gd")
const Book=preload("res://flight/records.gd")
const Mission=preload("res://flight/expedition.gd")
const DT:=1./60.
var player=Pilot.new()
var records=Book.new()
var goal=Mission.new()
var contract:=-1
var throttle:=0.
var free_flight:=true
var slalom:=false
var altitude:=0.
var terrain
var checks:=0
var failed:=0
var kind:=0
var longest:=0

func check(ok:bool,what:String):
    checks+=1
    if not ok:
        failed+=1
        print("FAIL ",what)

func start(id:int,at:=Vector3(-10000,3950,-10000),bearing:=PI*.75):
    contract=id
    throttle=.72
    player.air_start(kind,at,bearing)
    if id==0: player.reset_runway(kind)
    records.begin(kind)
    goal.start(self)
    check(not goal.won,"fresh mission")
    longest=maxi(longest,goal.progress().length())

func move(stick:=Vector2.ZERO,gas:=.72,turn:=0.,brake:=false):
    throttle=gas
    var prev:Vector3=player.position
    player.tick(DT,stick,turn,gas,brake,ground(prev))
    altitude=maxf(0.,player.position.y-ground(player.position))
    records.tick(player,altitude,DT)
    goal.tick(self,DT)
    longest=maxi(longest,goal.progress().length())

func ground(at:Vector3) -> float:
    if absf(at.x)<=32.5 and absf(at.z)<=1530.: return .12
    return maxf(-12.,terrain.ground_height(at.x,at.z))

func end():
    if not goal.won:
        print("kind ",kind," id ",contract," pos ",player.position," velocity ",player.velocity," dir ",-player.basis.z," roll ",player.roll," pitch ",player.pitch," step ",goal._stage," value ",goal._value," progress ",goal.progress()," crashed ",player.crashed)
    check(goal.won and not player.crashed,"completion "+str(contract))
    goal.tick(self,DT)
    check(goal.won,"completion latches")
    records.finish(0,false)

func takeoff():
    start(0)
    for t in 60*20:
        move(Vector2.DOWN,1.)
        if goal.won: break
    end()

func glide():
    start(1)
    # With the slower air start the biplane must trade height for speed.
    for t in 60*30:
        var elevator:=clampf((-.28-player.pitch)*3.,-1.,1.) if kind==2 else 0.
        move(Vector2(0,elevator),0.)
        if goal.won: break
    end()

func inverted():
    start(2)
    var pushing:=true
    for t in 60*12:
        if player.basis.y.y<-.93: pushing=false
        move(Vector2.RIGHT if pushing else Vector2.ZERO)
        if goal.won: break
    end()

func lake():
    # Entire track must be over genuinely submerged polygons in the terrain.
    start(3,Vector3(-2230,120,-1000),0.)
    for t in 60*20:
        move()
        if goal.won: break
    end()

func combo():
    start(4,Vector3(0,3950,0),0.)
    var first:int=records.rolls
    var right:=true
    var coast:=0.
    for t in 60*45:
        if right and records.rolls>first: right=false
        if not right: coast+=DT
        move(Vector2.RIGHT if right else Vector2.ZERO if coast<1.6 else Vector2.DOWN,1.)
        if goal.won: break
    end()

func dive():
    start(5,Vector3(0,3950,0),0.)
    # Both profiles must descend the full 600 m and recover within 14 s.
    var descent:=-1.32 if kind==2 else -1.05
    var recovery:=3410. if kind==2 else 3480.
    for t in 60*24:
        var target:=descent if player.position.y>recovery else 0.
        var pitch:float=player.pitch
        move(Vector2(0,clampf((target-pitch)*4.,-1.,1.)),1.)
        if goal.won: break
    end()

func circuit(id:int):
    start(id,Vector3(5300,3950,0),0.)
    # A 33 km lap at biplane cruise speed would exceed this harness timeout.
    var power:=1. if kind==2 else .72
    for t in 60*550:
        var pos:=Vector2(player.position.x,player.position.z)
        var bearing:=pos.angle()+clampf((5300.-pos.length())*.001,-1.,1.)
        var correction:=angle_difference(player.heading,bearing)
        move(Vector2.ZERO,power,clampf(correction*4.,-1.,1.))
        if goal.won or player.crashed: break
    end()

func landing(id:int,offset:=0.,expect:=true):
    start(id,Vector3(offset,24.,1420.),0.)
    player.gear=1.
    player.speed=player.takeoff_speed*1.28
    player.engine=.15
    player.velocity=Vector3(0,-4.,-player.speed)
    player.basis=Basis(Vector3.RIGHT,-4./player.speed)
    var landed:=false
    for t in 60*22:
        if not player.airborne: landed=true
        var go:=landed and id==8
        move(Vector2.DOWN if go else Vector2.ZERO,1. if go else .15,0.,landed and not go)
        if goal.won or player.crashed or (landed and player.speed<.5): break
    if expect: end()
    else:
        check(landed and not player.crashed and not goal.won,"off-axis touchdown rejected")
        records.finish(0,false)

func negative():
    for invalid in [-1,10]:
        start(invalid)
        check(goal.progress().is_empty(),"invalid IDs")
    free_flight=false
    start(3)
    check(goal.progress().is_empty(),"excluded from normal game")
    free_flight=true
    slalom=true
    start(3)
    check(goal.progress().is_empty(),"excluded from time trials")
    slalom=false
    start(0)
    player.air_start(kind,Vector3(0.,4000.,0.),0.)
    goal.start(self)
    move()
    check(not goal.won,"air start cannot count as takeoff")
    start(1)
    for t in 90:move(Vector2.ZERO,0.)
    move()
    check(goal._value==0.,"throttle interrupts glide")
    start(2)
    for t in 60*10:move()
    check(not goal.won,"upright flight")
    start(3,Vector3(0,120,1250),0.)
    for t in 60*11:move()
    check(not goal.won and goal._value==0.,"no lake points above runway")
    start(4)
    for t in 60*24:move(Vector2.DOWN,1.)
    check(not goal.won,"loop alone")
    start(5)
    for t in 60*15:move()
    check(not goal.won,"level flight with varying ground")
    start(6,Vector3(-500,3950,-500),0.)
    for t in 60*5:move()
    check(goal._stage==0,"no corner points at base")
    start(7,Vector3(0,3950,2200),0.)
    for t in 60*10:move()
    check(not goal.won and absf(goal._value)<.001,"straight route is not a circle")
    landing(9,20.,false)

func _initialize():
    call_deferred("_test")

func _test():
    terrain=preload("res://terrain/terrain.tscn").instantiate()
    root.add_child(terrain)
    check(Mission.LIST.size()==10,"contract count")
    for entry in Mission.LIST:
        check(entry[0].length()<=22 and entry[1].length()<=52 and entry[2]>0 and entry[3]>0,"valid mission "+entry[0])
    negative()
    for k in 3:
        kind=k
        takeoff()
        glide()
        inverted()
        lake()
        combo()
        dive()
        circuit(6)
        circuit(7)
        landing(8)
        landing(9)
        print("[Contracts] aircraft=",k," cumulative failures=",failed)
    check(longest<=30,"progress fits")
    print("[Contracts] ",checks," checks, ",failed," failed, max label ",longest)
    player.free()
    terrain.queue_free()
    quit(1 if failed>0 else 0)
