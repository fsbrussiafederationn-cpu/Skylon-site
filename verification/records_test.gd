extends SceneTree
# Isolated pilots as flown by player.gd, not hardcoded transforms.
const Logbook=preload("res://flight/records.gd")
const Pilot=preload("res://flight/player.gd")
const DT:=1./60.
var p:=Pilot.new()
var r=Logbook.new()
var checks:=0
var failures:=0
var rewards:=[]
var repeats:=[]

func check(condition:bool,what:String):
    checks+=1
    if not condition:
        failures+=1
        push_error(what)

func begin(k:int, acro:=false):
    r.begin(k)
    p.air_start(k,Vector3(0,6000,0),.81)
    p.acro=acro

func move(stick:Vector2, power:=1., brake:=false) -> Vector3:
    var last:=p.basis
    p.tick(DT,stick,0.,power,brake,0.)
    r.tick(p,p.position.y,DT)
    var q:Quaternion=(last.transposed()*p.basis).get_rotation_quaternion()
    return Vector3(q.x,q.y,q.z)*2.

func rotation(k:int,stick:Vector2,axis:Vector3):
    begin(k)
    var turns:=0.
    var old:float=r.loops if stick.y!=0 else r.rolls
    for t in 60*50:
        turns+=move(stick).dot(axis)
        if absf(turns)>=TAU: break
    var now:float=r.loops if stick.y!=0 else r.rolls
    print("[Turn] ",k," ",stick," angle ",rad_to_deg(turns)," detected ",now-old)
    check(absf(turns)>=TAU and now==old+1,"full rotation")
    r.finish(0,false)

func bell(k:int):
    begin(k,true)
    var old:int=r.bells
    var pull:=true
    for t in 60*40:
        if -p.basis.z.y>.997:pull=false
        move(Vector2.DOWN if pull else Vector2.ZERO,1. if pull else 0.,not pull)
        if p.basis.z.y>.5:break
    check(r.bells==old+1,"bell after tail slide")
    r.finish(0,false)

func negative(k:int):
    begin(k)
    var n:int=r.loops+r.rolls+r.bells
    for t in 60*30:
        var side:=1. if t%78<39 else -1.
        move(Vector2(side,0.))
    check(r.loops+r.rolls+r.bells==n,"back and forth does not count")
    r.finish(0,false)
    begin(k)
    for t in 60*10:
        move(Vector2.DOWN)
        if p.basis.y.y<-.93:break
    for t in 60*8:
        move(Vector2.UP)
        if p.basis.y.y>.99:break
    check(r.loops+r.rolls+r.bells==n,"half loop reversed does not count")
    r.finish(0,false)
    begin(k)
    for t in 60*10:
        move(Vector2.RIGHT)
        if p.basis.y.y<-.99:break
    for t in 60*8: move(Vector2.ZERO)
    check(r.loops+r.rolls+r.bells==n,"assisted half roll does not count")
    r.finish(0,false)

func chained_rolls(k:int):
    begin(k)
    var old:int=r.rolls
    var turns:=0.
    for t in 60*20:
        turns+=move(Vector2.RIGHT).z
        if absf(turns)>=TAU*3: break
    check(r.rolls-old==3,"back-to-back rolls counted once each")
    r.finish(0,false)

func damaged_profile():
    var c:=ConfigFile.new()
    c.set_value("logbook","recent",[{"kind":1,"seconds":45},{"kind":"bad","seconds":"forty"},{"kind":0,"seconds":10,"won":"yes"}])
    c.set_value("logbook","fleet",["n",INF,NAN,2])
    c.set_value("logbook","max_speed","bad")
    var fresh=Logbook.new()
    fresh.read(c)
    check(fresh.recent.size()==2 and not fresh.recent[1].won and fresh.max_speed==0.,"invalid data ignored")

func landing():
    r.begin(0)
    p.reset_runway(0)
    for t in 1200:
        move(Vector2.DOWN if p.speed>=p.takeoff_speed else Vector2.ZERO)
        if p.position.y>50.:break
    check(p.position.y>=50. and rewards.has("Первый взлёт"),"manual takeoff")
    r.finish(0,false)
    # Set up a gentle final approach over the runway. Simulate through actual touchdown.
    p.air_start(1,Vector3(0,25,1200),0.)
    p.gear=1.
    p.speed=78.
    p.basis=Basis(Vector3.RIGHT,deg_to_rad(-3.))
    p.velocity=-p.basis.z*p.speed
    r.begin(1)
    var count:=0
    for t in 900:
        move(Vector2.ZERO,.25)
        count+=1
        if not p.airborne or p.crashed:break
    print("[Touchdown] ",count, " frames  ",p.position," ",p.velocity)
    check(not p.crashed and not p.airborne and r.landings==1,"one landing")
    for t in 5:move(Vector2.ZERO)
    check(r.landings==1,"stationary landing not repeated")
    r.finish(1,false)
    begin(1)
    p.gear=0.
    p.position.y=0.
    p.velocity.y=-70.
    move(Vector2.ZERO)
    check(p.crashed and r.landings==1,"crash isn't a landing")
    r.finish(0,false)

func save_reload():
    var config:=ConfigFile.new()
    config.set_value("pilot","gold",4321)
    r.write(config)
    var c:=ConfigFile.new()
    check(c.parse(config.encode_to_text())==OK,"saved profile parses")
    check(c.get_value("pilot","gold")==4321,"preexisting fields preserved")
    var fresh=Logbook.new()
    fresh.read(c)
    check(fresh.recent.size()==8 and fresh.recent[0].score==5,"last eight")
    check(fresh.medals()==r.medals() and rewards.size()==8,"all unique medals persisted")
    check(absf(fresh.distance-r.distance)<1. and fresh.loops==r.loops and fresh.rolls==r.rolls and fresh.bells==r.bells,"saved metrics")
    check(fresh.recent[0].distance>10000 and fresh.recent[0].max_speed>0. and fresh.recent[0].max_altitude>0. and fresh.recent[0].won,"newest leg statistics")
    r=fresh
    r.award.connect(_awarded)
    r.figure.connect(_repeated)
    rotation(1,Vector2.DOWN,Vector3.RIGHT)
    check(rewards.size()==8 and repeats.back()=="Петля","repeat no extra reward")
    var old:=Logbook.new()
    old.read(ConfigFile.new())
    check(old.distance==0. and old.recent.is_empty(),"old profiles get empty history")

func _awarded(title:String,xp:int,gold:int):
    check(not rewards.has(title) and xp>0 and gold>0,"positive unique reward")
    rewards.append(title)

func _repeated(title:String):
    repeats.append(title)

func fleet_statistics():
    const Fleet=preload("res://fleet/catalog.gd")
    var book:=Logbook.new()
    var service:={}
    var game:={"records":book,"service":service,"region":0,"weather":0,"player":p}
    var career=preload("res://career/pilot.gd").new()
    career.setup(game)
    p.air_start(0,Vector3(0,500,0),0.)
    p.speed=60.
    for id in range(3,Fleet.COUNT):
        book.begin(Fleet.slot(id))
        book._flight.airframe=id
        book.tick(p,500.,20.+id)
        book.finish(1,true)
        career.finish(game,true)
        check(service.airframes[id].n==1 and service.airframes[id].s==20+id,"independent "+Fleet.NAMES[id])
    check(book._fleet==[0.,0.,0.] and not book._earned.has("fleet"),"no legacy medal via shared physics")
    check(service.fleet.size()==3 and service.fleet.all(func(i):return i.n==0),"legacy counters unchanged")
    var cfg:=ConfigFile.new()
    book.write(cfg)
    cfg.set_value("pilot","service",service)
    var restored:=ConfigFile.new()
    check(restored.parse(cfg.encode_to_text())==OK,"airframe profile parses")
    book.read(restored)
    game.service=restored.get_value("pilot","service")
    career.setup(game)
    var latest:=Fleet.COUNT-1
    check(book.recent[0].airframe==latest and game.service.airframes[latest].n==1 and game.service.airframes[10].n==1,"airframe survives save")
    var tab=preload("res://next/pilot.gd").new()
    tab.g=game
    tab._month=tab._today()
    tab._day=tab._month
    var rows:Array=tab._month_list()
    check(rows.size()==Fleet.COUNT+3 and rows[-2][2]==Fleet.NAMES[latest],"full monthly leaderboard")
    check(tab._daily_list()[-1][2].begins_with(Fleet.NAMES[latest]),"daily latest airframe")
    game.service.board[0]=7
    game.service.progress[0]=(1<<7)|(1<<10)
    check(career.amount(0)==2.,"distinct models across all ids")

func _initialize():
    root.add_child(p)
    r.award.connect(_awarded)
    r.figure.connect(_repeated)
    r.begin(0)
    r.finish(0,false)
    check(r.recent.is_empty(),"no taxi-only records")
    for k in 3:
        for stick in [Vector2.LEFT,Vector2.RIGHT]: rotation(k,stick,Vector3.BACK)
        for stick in [Vector2.DOWN,Vector2.UP]: rotation(k,stick,Vector3.RIGHT)
        bell(k)
        negative(k)
        chained_rolls(k)
    landing()
    begin(1)
    for t in 60*80:move(Vector2.ZERO)
    r.finish(5,true)
    r.finish(0,false)
    print("[Medals] ",rewards," / ",repeats)
    save_reload()
    damaged_profile()
    fleet_statistics()
    print("[Records] ",checks," checks, ",failures," failures")
    p.free()
    quit(1 if failures>0 else 0)
