extends SceneTree
# Fixed-step regression and tuning harness. Run with a private XDG_DATA_HOME.
const Pilot=preload("res://flight/player.gd")
const Dynamics=preload("res://physics/dynamics.gd")
const Model=preload("res://planes/aircraft.gd")
const Controls=preload("res://flight/controls.gd")
const DT:=1./60.
var good:=0
var failures:=0
class World:
    var player
    var craft
    var simulation:=2
    var free_flight:=true
    var mission:=-1
    var slalom:=false
    var region:=0
    var weather:=0
    var kind:=0
    var phase:="runway"
    var mix_values:=[1.,1.,1.,1.,1.,.0,1.,1.]
    var altitude:=.0
    var gear_down:=true
    var flap_down:=false
    var throttle:=.0
    var effective_quality:=1
    var terrain_pitch:=.0
    var comments:Array=[]
    var region_world={"strips":[Vector2(-4080,540),Vector2(8220,9060)]}
    func _say(text:String):comments.append(text)
    func ground_height(x:float,z:float)->float:return (x+z)*terrain_pitch+.12
    var ground_map:
        get:return self
var g:=World.new()
var d
var p
func _initialize():call_deferred("_start")
func check(v:bool,msg:String):
    if v:good+=1
    else:
        failures+=1
        print("FAIL ",msg)
func build(k:int,m:int,w:int=0,region:int=0):
    if d:
        d.free()
        g.craft.transform=Transform3D.IDENTITY
        g.craft.roll_wheels(0.)
    g.simulation=m
    g.kind=k
    g.weather=w
    g.region=region
    g.comments.clear()
    g.altitude=0.
    g.throttle=0.
    p.reset_runway(k)
    if g.craft._kind!=k or g.craft._parts.is_empty():g.craft.setup(k)
    d=Dynamics.new()
    root.add_child(d)
    d.setup(g)
func fly(control:=Vector2.ZERO,thrust:=.0,brake:=false,ground:=.12,rudder:=.0):
    g.throttle=thrust
    g.altitude=maxf(0.,p.position.y-ground)
    d.before(DT)
    p.tick(DT,control,rudder,thrust,brake,ground)
    d.after(DT)
func _start():
    p=Pilot.new()
    g.player=p
    g.craft=Model.new()
    root.add_child(p)
    p.add_child(g.craft)
    _interfaces()
    _landings()
    _weather()
    _mass_and_fuel()
    _speeds()
    _stress()
    print("[Dynamics] ",good+failures," checks, ",failures," failures")
    d.free()
    p.free()
    quit(int(failures!=0))
func _interfaces():
    g.mission=1
    build(0,2,7)
    check(d.mode==0,"mission integrity")
    g.mission=-1
    g.slalom=true
    build(0,2,7)
    check(d.mode==0,"slalom integrity")
    g.slalom=false
    g.free_flight=false
    build(0,2,7)
    check(d.mode==0,"match integrity")
    g.free_flight=true
    for m in 3:
        build(0,m,7)
        check(d.mode==m and d.info().is_empty()==(m==0),"mode")
        p.air_start(0,Vector3(0,1800.,0),.0)
        for i in 180:fly(Vector2.ZERO,.73)
        check(not p.crashed and d.info().length()<=30,"HUD")
        if m==0:
            check(d.wind==Vector3.ZERO and p.mass_ratio==1. and d.fuel==1. and p.position.x==0.,"classic")
        else:
            check(d.wind.length()>1. and d.fuel<1.,"new dynamics")
    for start in [Vector3(-4080,100,540),Vector3(8220,100,9060)]:
        var c=Controls.new()
        var values:=Controls.DEFAULT.duplicate()
        values[8]=1
        values[9]=1
        c.reset(values)
        p.air_start(1,start,0.)
        g.gear_down=false
        g.flap_down=false
        g.altitude=100.
        p.speed=70.
        p.velocity=Vector3.DOWN*4.+Vector3.FORWARD*70.
        c.assist(g)
        check(g.gear_down and g.flap_down,"auto approach secondary")
func _landings():
    for k in 3:
        for mode in 3:
            for index in 3:
                build(k,mode)
                var base:Vector2=Vector2.ZERO if index==0 else p.strips[index-1]
                var center:=Vector3(base.x,.12,base.y)
                check(p.strip_index(center)==index and p.strip_index(center+Vector3.RIGHT*33.)==-1 and p.strip_index(center+Vector3.BACK*1531.)==-1,"strip bounds")
                p.air_start(k,center+Vector3.UP*.021,0.)
                p.gear=1.
                p.speed=p.takeoff_speed*1.1
                p.velocity=Vector3.FORWARD*p.speed+Vector3.DOWN*3.1
                d.fuel=.58
                fly()
                check(not p.airborne and not p.crashed and d.last_strip==index,"land %d,%d,%d"%[k,mode,index])
                check(d.compression>.0 and d.touchdown_rate>3. and d.touchdown_score>=80 and not d.landing_message().is_empty(),"sink and touchdown damping")
                check(d._wave._mist and d._wave._mist.multimesh.visible_instance_count>0,"tyre smoke")
                for i in 300:fly(Vector2.ZERO,.0,true)
                check(absf(d.compression)<.001 and p.speed<.1 and not d._wave._mist.visible,"settle")
                for i in 43:fly()
                check(d.refueling and d.fuel>.58 and d.info().begins_with("Заправка"),"fuel active")
                var reserve:float=d.fuel
                fly(Vector2.ZERO,.4,true)
                check(not d.refueling and d.fuel<=reserve,"interrupt")
                for i in 420:fly()
                check(d.fuel==1. and not d.refueling,"full tank")
                for i in 600:
                    fly(Vector2.DOWN,1.)
                    if p.airborne:break
                check(p.airborne and not p.crashed and d._wave._mist.multimesh.visible_instance_count==0,"depart secondary")
    for m in 3:
        build(1,m)
        p.air_start(1,Vector3(-4080.0,.13,540.),0.)
        p.velocity=Vector3(0.,-13.,-68.)
        p.speed=68.
        p.gear=1.
        fly()
        check(p.crashed and not d.landed,"impact hard")
func _weather():
    var vector=[]
    for w in 10:
        build(0,2,w)
        p.air_start(0,Vector3(0.,1800.,0.),0.)
        g.altitude=1800.
        for i in 240:fly(Vector2.ZERO,.7)
        check(p.basis.is_finite() and p.position.is_finite() and d.wind.is_finite(),"finite air")
        check(d.wind.length()>0. and d.wind.length()<31.,"wind range")
        check(d.info().length()<=30,"weather readability")
        vector.append(d.wind)
    check(vector[7].length()>vector[3].length(),"storm > night")
    build(2,2,7)
    p.air_start(2,Vector3(0.,2020.,0.),0.)
    var top:=.0
    for i in 150:
        fly(Vector2.ZERO,.68)
        top=maxf(top,d.buffeting)
    check(top>.39,"cloud buffeting")
    var was:Vector3=d.wind
    g.weather=0
    fly()
    check(was.distance_to(d.wind)<1.,"smooth new wind")
    for i in 240:fly(Vector2.ZERO,.68)
    check(d.wind.length()<6.,"weather fades")
    build(1,2,6)
    p.speed=69.
    fly(Vector2.ZERO,.0,true)
    check(d._wave._mist and d._wave._mist.visible,"wet runway spray")
    check(p.grip<.9,"poor wet grip")
    var old_grip:float=p.grip
    g.weather=0
    fly()
    check(absf(p.grip-old_grip)<.01,"gradual drying")
    var wet_distance:=.0
    for i in 90: fly(Vector2.ZERO,.0,true)
    wet_distance=1380.-p.position.z
    build(1,2)
    p.speed=69.
    for i in 92:fly(Vector2.ZERO,.0,true)
    check(wet_distance>1380.-p.position.z,"braking distance")
    build(0,2,6)
    p.speed=30.
    for i in 120:fly(Vector2.ZERO,.62)
    check(absf(p.position.x)>.01 and absf(angle_difference(0.,p.heading))>.0005,"weathervane")
    build(0,2,1)
    p.air_start(0,Vector3(0,300,0),0.)
    g.terrain_pitch=.33
    for i in 100:fly(Vector2.ZERO,.58)
    check(d._slope.length()>.1,"windward")
    g.terrain_pitch=0.
    build(1,2,0,1)
    var cold:float=p.atmosphere
    var sonic:float=d.sound_speed
    build(1,2,0,2)
    check(p.atmosphere<cold and d.sound_speed>sonic,"region temperature")
    p.position.y=8200.
    fly()
    check(d.sound_speed<sonic,"sound vs altitude")
func _mass_and_fuel():
    for k in 3:
        build(k,2)
        for i in 120:fly(Vector2.ZERO,.25,true)
        var idle_rate:float=d.burn_rate
        for i in 120:fly(Vector2.ZERO,1.,true)
        check(d.burn_rate>idle_rate*2.,"power costs")
        var mass:float=p.mass_ratio
        d.fuel=.2
        fly(Vector2.ZERO,1.,true)
        check(d._reserve==1 and p.mass_ratio<mass,"reserve and reduced mass")
        d.fuel=.08
        fly(Vector2.ZERO,1.,true)
        check(d._reserve==2,"second alert")
        p.air_start(k,Vector3(0.,2100.,0.),0.)
        d.fuel=.000001
        for i in 420:fly(Vector2.ZERO,1.)
        check(p.airborne and d._reserve==3 and not p.fuel_power and d.fuel==0. and p.engine<.01 and not p.crashed,"glide")
        check(g.comments.size()==3,"reserve single trigger")
        var rotate=[]
        for level in [1.,.12]:
            build(k,2)
            d.fuel=level
            for i in 730:
                fly(Vector2.DOWN,1.)
                if p.airborne:
                    rotate.append(i)
                    break
        check(rotate.size()==2 and rotate[0]>rotate[1],"light tank short roll")
func _speeds():
    for k in 2:
        build(k,2)
        p.air_start(k,Vector3(0.,3100.,0.),.0)
        for i in 3600:
            fly(Vector2.ZERO,1.)
            if d.supersonic:break
        print("[Dynamics] jet ",k," speed ",p.speed," mach ",d.mach," height ",p.position.y)
        check(d.supersonic and d._wave._cone and d._wave._cone.visible,"supersonic")
        check(g.comments.has("Звуковой барьер"),"supersonic alert")
        for i in 240:fly(Vector2.ZERO,1.)
        check(d._wave._cone!=null and not d._wave._cone.visible,"condensation dissipates")
        check(g.comments.count("Звуковой барьер")==1,"no repeat")
        check(d._wave._impulse().data.size()==19200,"boom data")
func _stress():
    for k in 3:
        for m in [1,2]:
            build(k,m,7)
            p.air_start(k,Vector3(-100.,4700.,0.),0.)
            p.acro=true
            var max_tilt:=.0
            var finite:=true
            for i in 60*100:
                var cmd:=Vector2.RIGHT if i<360 else Vector2(cos(i*.016),sin(i*.028))
                fly(cmd,.87,i%740<20,-64000.)
                if not p.velocity.is_finite() or not p.basis.is_finite() or p.crashed or absf(p.basis.determinant()-1.)>.0001:finite=false
                max_tilt=maxf(max_tilt,absf(p.roll))
            check(finite and max_tilt>2.9,"acrobatic storm stress")
