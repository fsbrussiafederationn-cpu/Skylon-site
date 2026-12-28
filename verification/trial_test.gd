extends SceneTree
# Automated quality check only. Fly the time trial through the same bounded
# stick, rudder and throttle interface as a player. Never alter position or
# orientation during the flight. Gate-edge cases use a separate fixture.
const DT := 1./60.
var trial
var p
var terrain
var failures:=0
var checks:=0
var last_signal:=0

func _initialize(): call_deferred("_start")

func expect(condition:bool,what:String):
    checks+=1
    if not condition:
        failures+=1
        push_error(what)

func on_clear(index:int):
    expect(index==last_signal+1 and trial.passed==index,"one-based gate signal")
    last_signal=index
    if index==trial.total: expect(trial.done,"done is true on final signal")
    else: expect(trial.target==trial.centers[index],"target has advanced on signal")

func check_geometry():
    var a:Vector3=trial.start_pos
    var prev:=-Basis(Vector3.DOWN,trial.bearing).z
    var distance:=0.
    var clearance:=INF
    for b in trial.centers:
        var dir:Vector3=(b-a).normalized()
        var right:=dir.cross(Vector3.UP).normalized()
        var worst:=INF
        # The outermost chevrons are 279 m from the centre. Check clearance
        # even along the bottom of a 285 m corridor through each turn.
        for n in 180:
            var sample:Vector3=a.lerp(b,float(n)/179.)
            for i in range(-19,20):
                var shift:float=i*15
                var q:=sample+right*shift
                var agl:=q.y-maxf(-12.,terrain.ground_height(q.x,q.z))
                worst=minf(worst,agl-sqrt(285.*285.-shift*shift))
        if a!=trial.start_pos:distance+=a.distance_to(b)
        expect(worst>80.,"terrain clearance")
        expect(dir.angle_to(prev)<deg_to_rad(35.),"gentle slalom turns")
        expect(absf(asin(dir.y))<deg_to_rad(12.),"slope")
        clearance=minf(clearance,worst)
        prev=dir
        a=b
    print("[Trial] length %.1f m, minimum clearance of 285 m corridor %.1f m"%[distance,clearance])

func check_edges():
    var a:Vector3=trial.target
    var n:Vector3=trial.normals[0]
    var offset:Vector3=Vector3.UP*(trial.RADIUS+1.)
    p.position=a-n*20.+offset
    trial.tick(.25,p)
    p.position=a+n*20.+offset
    trial.tick(.25,p)
    expect(trial.passed==0 and trial.elapsed==0.,"outside rim missed")
    p.position=a+n*5.
    trial.tick(.25,p)
    p.position=a-n*15.
    trial.tick(.25,p)
    expect(trial.passed==1 and is_equal_approx(trial.elapsed,.1875),"reverse retry and timer interpolation")
    p.position=a+n*5.
    trial.tick(.25,p)
    expect(trial.passed==1 and last_signal==1,"old gate does not score twice")
    trial.setup(terrain)
    last_signal=0
    expect(not trial.done and trial.passed==0 and trial.elapsed==0. and trial.get_child_count()==2,"restart keeps two meshes")
    for i in trial.total:
        a=trial.target
        n=trial.normals[i]
        p.position=a-n*10.
        trial.tick(.3,p)
        p.position=a+n*10.
        trial.tick(.1,p)
    expect(is_equal_approx(trial.elapsed,(trial.total-1)*.4),"sub-frame finish time")
    var final_time:float=trial.elapsed
    trial.tick(.1,p)
    expect(trial.done and trial.elapsed==final_time and last_signal==trial.total,"finish freezes result")
    expect(not trial.get_child(0).visible and not trial.get_child(1).visible,"no dangling rings")

func fly(kind:int,power:float):
    trial.setup(terrain)
    last_signal=0
    p.air_start(kind,trial.start_pos,trial.bearing)
    var max_err:=0.
    var min_clear:=INF
    for j in 60*490:
        var gate:int=trial.passed
        var begin:Vector3=trial.centers[gate-1] if gate>0 else trial.start_pos
        var here:Vector3=trial.target
        var next:Vector3=trial.centers[gate+1] if gate+1<trial.total else here+(here-begin)
        var leg:=here-begin
        var len_next:float=p.speed*2.-(here-p.position).dot(leg.normalized())
        var aim:Vector3=here+len_next*((next-here).normalized() if len_next>=0. else leg.normalized())
        var dir:Vector3=(aim-p.position).normalized()
        var yaw_err:float=angle_difference(p.heading,atan2(dir.x,-dir.z))
        var pitch_err:float=asin(dir.y)-p.pitch
        var cmd:=Vector2(clampf(yaw_err*1.6,-.52,.52),clampf(pitch_err*3.5,-.69,.69))
        var rudder:=clampf(yaw_err*3.,-1.,1.)
        var ground:=maxf(-12.,terrain.ground_height(p.position.x,p.position.z))
        min_clear=minf(min_clear,p.position.y-ground)
        p.tick(DT,cmd,rudder,power,false,ground)
        trial.tick(DT,p)
        if trial.passed!=gate:
            max_err=maxf(max_err,here.distance_to(p.position))
        if trial.done or p.crashed or (p.position-here).dot(leg.normalized())>80.: break
    expect(trial.done and last_signal==trial.total and trial.elapsed>10. and not p.crashed,"trial complete through controls")
    expect(min_clear>200. and max_err<100.,"comfortable clearance")
    print("[Trial] aircraft %s throttle %s passed %s max error %.2f minimum AGL %.2f time %.2f"%[kind,power,trial.passed,max_err,min_clear,trial.elapsed])

func _start():
    trial=load("res://flight/trial.gd").new()
    root.add_child(trial)
    p=load("res://flight/player.gd").new()
    root.add_child(p)
    terrain=load("res://terrain/terrain.gd").new()
    root.add_child(terrain)
    trial.setup(terrain)
    trial.cleared.connect(on_clear)
    check_geometry()
    check_edges()
    for k in 3:
        for power in [.5,1.]: fly(k,power)
    print("[Trial] ",checks," checks, ",failures," failures")
    quit(1 if failures>0 else 0)
