extends "res://verification/map_test.gd"
const Course=preload("res://physics/syllabus.gd")
const Coach=preload("res://physics/coach.gd")
const Fleet=preload("res://fleet/catalog.gd")
const Pilot=preload("res://flight/player.gd")
const DT:=1./60.
var g
var output:=""
func snap(title:String):
    if output.is_empty():return
    g.hud.queue_redraw()
    for i in 4:await RenderingServer.frame_post_draw
    root.get_texture().get_image().save_jpg(output+title+".jpg",.95)

func judge():
    var pilot:=Pilot.new()
    root.add_child(pilot)
    for k in Fleet.COUNT:
        var options:=Course.available(k)
        check(options.size()>=2,"curriculum")
        check(Course.pick(k,-352)==options[0],"old preference")
        check((3 in options)==(k in [1,12]),"advanced rotation")
        for id in options:
            check(id>0 and id<Course.STEPS.size() and Course.STEPS[id].size()==4 and (id>=11)==Fleet.rotor(k),"compatible")
        for ex in [8,9,10,11,12,13,14]:
            if ex not in options:continue
            var c:=Coach.new()
            pilot.airframe=k
            pilot.air_start(Fleet.slot(k),Vector3.UP*3300.,0.)
            pilot.acro=not Fleet.rotor(k)
            pilot.velocity=Vector3.ZERO if Fleet.rotor(k) else Vector3.FORWARD*pilot.speed
            c.begin(ex,pilot)
            for i in 540:
                var t:=minf(i/360.,1.)
                if ex in [8,9]:
                    pilot.basis=Basis(Vector3.RIGHT if ex==8 else Vector3.BACK,t*TAU)
                elif ex==10:
                    pilot.roll=.6 if t<1. else 0.
                    pilot.heading=t*PI
                    pilot.position.y=3300.+t*62.
                    pilot.basis=Basis(Vector3.DOWN,pilot.heading)*Basis(Vector3.FORWARD,pilot.roll)
                elif ex==12:
                    pilot.heading=t*PI
                    pilot.basis=Basis(Vector3.DOWN,pilot.heading)
                elif ex==13:pilot.position.x=t*28.
                elif ex==14:pilot.position.y=3300.+t*38.
                c.tick(pilot,DT,3300.)
                if c.stamp>0:break
            check(c.stars>=2 and c.stamp==1,"grade %d:%d %s"%[k,ex,c.result])
        for exercise in [8,9,10]:
            if exercise not in options:continue
            var trainer:=Coach.new()
            pilot.airframe=k
            pilot.air_start(Fleet.slot(k),Vector3.UP*3300.,0.)
            pilot.speed=minf(pilot.takeoff_speed*2.7,Fleet.TOP_KMH[k]/4.1)
            pilot.engine=.9
            pilot.velocity=Vector3.FORWARD*pilot.speed
            pilot.acro=true
            trainer.begin(exercise,pilot)
            for i in 3000:
                var command:=Vector2.DOWN if exercise==8 else Vector2.RIGHT
                if exercise==10:
                    var bank:=1.1 if pilot.heading<2.86 else 0.
                    command=Vector2(clampf((bank-pilot.roll)*1.8,-1.,1.),clampf(.17+(.14-pilot.pitch)*1.5,-.4,.7))
                pilot.tick(DT,command,0.,1.,false,.12)
                trainer.tick(pilot,DT,pilot.position.y)
                if trainer.stamp>0:break
            check(trainer.stars>=1,"fixed wing controls %d:%d %s"%[k,exercise,trainer.result])
        if not Fleet.rotor(k):continue
        for ex in options:
            var c:=Coach.new()
            pilot.airframe=k
            pilot.air_start(Fleet.slot(k),Vector3.UP*3300.,0.)
            pilot.velocity=Vector3.FORWARD*(9. if ex==11 else 0.)
            pilot.speed=pilot.velocity.length()
            c.begin(ex,pilot)
            for j in 1450:
                var stick:=Vector2.ZERO
                var demand:=.5
                var rudder:=0.
                if ex==12:rudder=1. if pilot.heading<3.12 else 0.
                if ex==13 and pilot.position.x<22.:stick.x=.42
                elif ex==14 and pilot.position.y<3332.:demand=.85
                else:pilot.rotor.hold=true
                pilot.tick(DT,stick,rudder,demand,false,.12)
                c.tick(pilot,DT,pilot.position.y)
                if c.stamp>0:break
            print("[Rotor school] ",k," ",ex," ",c.result," ",pilot.position)
            check(c.stars>=1,"control inputs on rotor %d:%d"%[k,ex])
    pilot.free()

func flight(id:int,ex:int):
    var a=g.up.aero
    check(g.select_vehicle(id),"select")
    a.prefs.exercise=ex
    g.weather=0
    g.region=0
    g.simulation=1
    a.choose("go",1)
    for i in 10:
        await process_frame
        if not g.starting and g.phase!="menu":break
    check(g.phase=="flight" and a.training and a._exercise==ex,"school starts")
    g.notice_time=0.
    g.hint=""
    g._follow(1.)
    g.world.reset_physics_interpolation()
    for j in 6:g._physics_process(DT)
    await snap("lesson%d"%id)
    var entry:=Course.key(id,ex)
    var xp:int=g.xp
    var money:int=g.gold
    var coach=a._coach
    coach._settle("Оценка",43.)
    a._record_result()
    check(g.xp==xp+25 and g.gold==money+50,"first grade")
    a._record_result()
    coach._settle("Оценка",43.)
    a._record_result()
    check(g.xp==xp+25 and g.gold==money+50,"not farmable")
    coach._settle("Оценка",98.)
    a._record_result()
    check(g.xp==xp+75 and g.gold==money+150,"upgrade")
    var cfg:=ConfigFile.new()
    check(preload("res://career/profiles.gd").read(cfg)==OK,"load after award")
    check(cfg.get_value("tablet","preferences").aero.get(entry,0)==98,"persist")
    await snap("stars%d"%id)
    a._reset()
    check(a._coach.score==0 and a._best(ex)==3,"retry keeps best")
    g.to_menu()
    await process_frame

func _test():
    output=OS.get_environment("PREVIEW_TEST_OUTPUT")
    judge()
    g=load("res://main.tscn").instantiate()
    root.add_child(g)
    g.set_physics_process(false)
    g.purchases=[3,4]
    await process_frame
    await flight(1,8)
    await flight(4,12)
    g.queue_free()
    await create_timer(.48).timeout
    print("[School] ",checks," checks, ",errors," errors")
    quit(int(errors>0))
