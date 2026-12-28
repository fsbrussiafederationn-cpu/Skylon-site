extends SceneTree
# Structured tests of configured traffic including civilian circuits.
# The separate traffic_test still exercises the compatibility/default routes.
const Traffic=preload("res://flight/traffic.gd")
const Wing=preload("res://traffic/wing.gd")
const Civil=preload("res://traffic/civil.gd")
const DT:=1./60.
var tests:=0
var failed:=0
var g
var land

func _initialize():call_deferred("_start")
func check(ok:bool,what:String):
    tests+=1
    if not ok:
        failed+=1
        if failed<18:push_error(what)
func _dummy(_kind:int)->Node3D:return Node3D.new()

func _test_controllers():
    var t=Traffic.new()
    root.add_child(t)
    t.setup(land,_dummy,7234)
    t.configure(g)
    check(t.bots.size()==20,"original count")
    var types:={}
    var names:={}
    for plane in t.bots:
        names[t.callsign(plane)]=true
        types[plane.get_meta("duty")]=true
    check(names.size()==20 and not names.has(""),"persistent distinct callsigns")
    check(types.size()==5,"five roles")
    check(not t.bots.has(t.civil.trainer) and not t.bots.has(t.civil.liner),"scenery only")
    for i in [3,11,18,19]:
        var old=t.callsign(t.bots[i])
        t.respawn(i)
        check(t.callsign(t.bots[i])==old,"identity across replacement")
    var ceiling_min:=INF
    var spacing:=INF
    var extent:=0.
    var cells:=16
    var most_at_base:=0
    var met:=false
    var missed:=false
    var patterns:={}
    var old_cloud:=0.
    var max_step:=0.
    var storm:=false
    for j in 60*250:
        if j==60*110:g.weather=7
        if j==60*150:g.weather=4
        if j==60*180:g.weather=0
        if j==60*80:t.respawn(17)
        if j==60*40:
            var test_p=t._pilots[2]
            var try_dir:Vector3=t._separate(test_p,test_p.course,test_p.node.position+test_p.course*120.,Vector3.ZERO,340.)
            check(not try_dir.is_equal_approx(test_p.course),"separation steering")
        t.tick(DT,Vector3(0,2500,1000),Vector3.ZERO)
        max_step=maxf(max_step,absf(t._cloud-old_cloud))
        old_cloud=t._cloud
        if j%15:continue
        var here:={}
        var near:=0
        for i in t.bots.size():
            var pos:Vector3=t.bots[i].position
            extent=maxf(extent,maxf(absf(pos.x),absf(pos.z)))
            ceiling_min=minf(ceiling_min,pos.y-land.ground_height(pos.x,pos.z))
            here[Vector2i((pos.x+30000.)/15000.,(pos.z+30000.)/15000.)]=1
            near+=int(Vector2(pos.x,pos.z).length()<3000.)
            for k in i:spacing=minf(spacing,pos.distance_to(t.bots[k].position))
            var p=t._pilots[i]
            if p.show_since>=0.:patterns[p.figure]=true
            if p.storm_exposure>0.:storm=true
            if p.away:met=true
            if p.trip>0:missed=true
        cells=mini(cells,here.size())
        most_at_base=maxi(most_at_base,near)
    print("[Pilots] extent=",extent," min AGL=",ceiling_min," nearest=",spacing," min cells=",cells," peak local=",most_at_base," figures=",patterns.keys()," visits=",met," completed=",missed," storm=",storm)
    check(extent<30000.,"stays on map")
    check(ceiling_min>143.,"clearance")
    check(spacing>30.,"spacing")
    check(cells>=11,"spread across map")
    check(most_at_base<=6,"no crowding runway")
    check(patterns.size()==4,"all aerobatic figures")
    check(met and missed,"visits and exits airstrip")
    check(storm,"weather detour")
    check(t._crossings>0,"traffic yields when close")
    check(max_step>0. and max_step<=.0051,"weather fades")
    check(t._cloud==0.,"returns to previous condition")
    g.weather=0
    t.free()

func _test_civil():
    var civ=Civil.new()
    root.add_child(civ)
    civ.setup(g)
    var S=Civil.Stage
    var states:={}
    var jumps:=0.
    var max_step:=0.
    var low:=INF
    var grade:=0.
    for j in 60*600:
        var w:=0
        var player:=Vector3(2300.,650.,3000.)
        if j<60*56:player=Vector3(0.,2.,-400.)
        elif j<60*60:w=7
        if civ._state==S.FINAL and civ._goarounds==0:player=Vector3(0.,0.,520.)
        var before:Vector3=civ.trainer.position
        var previous:Basis=civ.trainer.basis
        civ.tick(DT,player,Vector3.ZERO,w)
        if j==60*55 or j==60*59:check(civ._state==S.HOLD_SHORT,"must hold")
        states[civ._state]=true
        max_step=maxf(max_step,before.distance_to(civ.trainer.position))
        jumps=maxf(jumps,previous.get_rotation_quaternion().angle_to(civ.trainer.basis.get_rotation_quaternion()))
        var at:Vector3=civ.trainer.position
        low=minf(low,at.y-land.ground_height(at.x,at.z))
        var lv:Vector3=civ.liner.position
        grade=maxf(grade,absf(lv.x))
        if civ._laps>0:break
    print("[Civil] phases=",states.keys()," laps=",civ._laps," go-around=",civ._goarounds," max_step=",max_step, " angle=",jumps," min=",low," airline span=",grade)
    check(states.size()==11,"whole circuit")
    check(max_step<1.6,"no position snapping")
    check(jumps<.1,"no snap turns")
    check(low>-.2,"no terrain strike")
    check(civ._laps==1 and civ._goarounds==1 and civ._touches==1 and civ._departures==1,"departure, blocked landing, go-around, taxi")
    check(grade>9000.,"airliner traverses valley")
    civ.free()

func _test_wings():
    for pattern in [1,2,3]:
        g.wing=pattern
        g.kind=pattern-1
        var p=load("res://flight/player.gd").new()
        root.add_child(p)
        g.player=p
        p.reset_runway(g.kind)
        var w=Wing.new()
        root.add_child(w)
        w.setup(g)
        check(not w.members.front().visible,"no runway clutter")
        check(w.members.size()==(4 if pattern==1 else 3),"group size")
        w.tick(DT)
        p.air_start(g.kind,Vector3(100,3000.,3900.),0.)
        g.altitude=3000.
        p.velocity=Vector3.FORWARD*(130. if pattern!=3 else 73.)
        var closest:=INF
        for j in range(60*34):
            if j>=60*10 and j<60*18:
                p.transform.basis=Basis(Vector3.FORWARD,TAU*(j-600)/480.)
            elif j==60*18:p.basis=Basis.IDENTITY
            if j==60*19:g.weather=7
            p.position+=p.velocity*DT
            w.tick(DT)
            for i in w.members.size():
                var node=w.members[i]
                if j==60*9:
                    var delta:Vector3=node.position-p.position
                    check(delta.distance_to(Wing.SLOTS[pattern-1][i]*(.82 if pattern==3 else 1.))<13.,"wing joins")
                closest=minf(closest,node.position.distance_to(p.position))
                for k in i:closest=minf(closest,node.position.distance_to(w.members[k].position))
        print("[Wing] pattern ",pattern," min separation ",closest)
        check(w._open>.62,"storm separation")
        check(closest>18.,"formation separation")
        p.airborne=false
        p.position.y=.12
        g.altitude=0.
        p.velocity=Vector3.ZERO
        for j in 60*18:w.tick(DT)
        for node in w.members:
            check(node.position.y>150.,"overhead holding")
        g.weather=0
        w.free()
        p.free()

func _start():
    land=load("res://terrain/terrain.gd").new()
    root.add_child(land)
    g={"ground_map":land,"weather":0,"kind":0,"wing":0,"region":0,"region_world":{"strips":[Vector2(-4080,540),Vector2(8220,9060)]}}
    _test_controllers()
    _test_civil()
    _test_wings()
    land.free()
    print("[Bots] ",tests," checks, ",failed," failures")
    quit(int(failed!=0))
