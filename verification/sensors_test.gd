extends SceneTree
const Sensor=preload("res://sortie/awareness.gd")
const Patrol=preload("res://systems/patrol.gd")
const DT:=1./60.
var good:=0
var bad:=0
var g
class Relief:
    extends Node
    var ridge:=false
    var altitude:=580.
    func ground_height(_x:float,z:float)->float:
        return altitude+(410. if ridge and absf(z)<45. else 0.)

func _initialize():call_deferred("run")
func check(value:bool,text:String):
    if not value:
        bad+=1
        push_error(text)
    else:good+=1

func run():
    var terrain:=Relief.new()
    var dummy:=Node3D.new()
    root.add_child(dummy)
    root.add_child(terrain)
    var a:=Vector3(0.,590.,-500.)
    var b:=Vector3(0.,590.,500.)
    check(Sensor.surface_open(terrain,a,b),"clear valley")
    terrain.ridge=true
    check(not Sensor.surface_open(terrain,a,b),"hidden by ridge")
    dummy.position=Vector3(2.,582.,160.)
    var radar:=Sensor.interference(terrain,dummy,2)
    check(radar>.16 and radar<.95,"local height, no immunity")
    check(Sensor.interference(terrain,dummy,301)==0.,"no radio effect for heat")
    check(Sensor.interference(terrain,dummy,503)!=radar,"different game types")
    dummy.position.y=785.
    check(Sensor.interference(terrain,dummy,2)==0.,"clear above slopes")
    var clean:=Sensor.silhouette(dummy,1,dummy.position+Vector3.FORWARD*800.,0)
    check(clean<Sensor.silhouette(dummy,1,dummy.position+Vector3.LEFT*800.,0),"aspect")
    check(clean<Sensor.silhouette(dummy,1,dummy.position+Vector3.FORWARD*800.,5),"external load")
    check(clean<Sensor.silhouette(dummy,0,dummy.position+Vector3.FORWARD*800.,0),"different airframes")
    terrain.free()
    dummy.free()
    root.size=Vector2i(1280,588)
    g=load("res://main.tscn").instantiate()
    root.add_child(g)
    g.set_physics_process(false)
    g.free_flight=false
    g.mission=-1
    g.kind=1
    g.service.rival_grade=3
    g.sortie.data.realism=1
    await g.launch()
    g.phase="flight"
    g.player.air_start(1,Vector3(0.,3150.,900.),0.)
    g.clock=30.
    g.alert_time=6.
    g.gear_down=false
    g._mechanisms(2.5,Vector2.ZERO,0.)
    g._follow(1.)
    var origin:Vector3=g.player.position
    var ops=g.sortie.live
    var s=ops.sensors
    var crew=g.traffic._pilots
    for i in crew.size():
        crew[i].node.position=Vector3(17900.,2460.,i*450.)
    # First two transit lanes are guaranteed jets; local slots are random
    # and a biplane in slot zero has no surviving radar load.
    var bot:Node3D=crew[16].node
    bot.set_meta("vehicle_id",11)
    bot.position=origin+Vector3.FORWARD*580.
    bot.basis=Basis(Vector3.UP,PI)
    s.scan()
    check(s.stage==1 and s.read(bot)!=null,"search pulse")
    g.alert_time=1.
    crew[16].chasing=true
    s.scan()
    check(s.stage==2,"track pulse")
    g.sparks.opponent=bot
    g.warning=2.
    ops.on_warning(bot,2)
    s.scan()
    check(s.stage==3 and ops.threat_type==1,"identified incoming")
    g.warning=0.
    g.sparks.opponent=null
    var remembered:Vector3=bot.position
    bot.position=origin+Vector3.LEFT*18000.
    s.scan()
    check(s.read(bot)!=null and s.read(bot).at==remembered and s.read(bot).stale,"last confirmed point")
    g.hud.contacts.refresh(g.hud,.25)
    check(g.hud.contacts.cards[16].age>0. and g.hud.contacts.cards[16].sample==remembered,"card age")
    for j in 35:s.scan()
    check(s.read(bot)==null,"expired")
    ops.vehicle=2
    check(not s.equipment() and not ops.radar_show(bot) and not s.warning_available(),"unfitted")
    ops.vehicle=1
    g.weather=4
    check(s.sight_range(Vector3.ZERO,Vector3.FORWARD)<s.sight_range(origin,origin+Vector3.FORWARD),"fog coverage")
    g.weather=0
    var r=g.rivals
    check(r.grade==3 and r.Rules.GRADES.size()==4,"ace level")
    bot.position=origin+Vector3.BACK*512.
    bot.basis=Basis.IDENTITY
    var mate=crew[17]
    mate.node.position=origin+Vector3(120.,0.,770.)
    mate.node.basis=Basis(Vector3.UP,PI)
    r._assign()
    check(crew[16].patrol.seen and crew[16].chasing,"leader visual contact")
    check(mate.patrol.shared and mate.chasing and mate.patrol.last==origin and not mate.patrol.seen,"received fix")
    mate.patrol.link=false
    g.player.position.x+=47.
    r._assign()
    check(mate.patrol.last==origin and not mate.patrol.seen,"lost link")
    bot.basis=Basis(Vector3.UP,PI)
    g.player.position+=Vector3.FORWARD*1120.
    var fix:Vector3=crew[16].patrol.last
    r._assign()
    check(crew[16].chasing and crew[16].patrol.last==fix and not r.can_reply(bot),"search after losing contact")
    for j in 72:r._assign()
    check(not crew[16].chasing and not mate.chasing,"abandon search")
    var mem=crew[16].patrol
    for j in 6:check(mem.consume(301) and mem.consume(2),"limited protection")
    check(not mem.consume(2) and not mem.consume(301),"exhausted")
    var t=g.traffic
    t._homes=[Vector3.ZERO]
    var p=crew[16]
    p.stock.remaining=0
    p.node.position=Vector3(0.,540.,2875.)
    p.node.basis=Basis.IDENTITY
    p.course=Vector3.FORWARD
    t._eye=origin
    t.priority=true
    mem.service(t,p,.5)
    check(mem.stage==Patrol.Stage.HOLD and p.stock.remaining==0,"priority closes circuit")
    t.priority=false
    var max_step:=0.
    var grounded:=false
    var returned:=false
    var replenished:=false
    for i in 5600:
        var start:Vector3=bot.position
        mem.service(t,p,DT)
        max_step=maxf(max_step,start.distance_to(bot.position))
        if mem.stage==Patrol.Stage.WAIT:
            grounded=bot.position.y<1.
            if p.stock.remaining:replenished=true
        if mem.stage==Patrol.Stage.PATROL:
            returned=true
            break
    check(max_step<9. and grounded and returned,"continuous arrival, taxi and departure")
    check(not replenished and mem.fuel==1. and p.stock.remaining==p.stock.capacity and mem.chaff==6,"completed service restores stores")
    g.to_menu()
    await process_frame
    g.queue_free()
    await create_timer(.2).timeout
    print("[Sensors] ",good," checks, ",bad," failures")
    quit(int(bad>0))
