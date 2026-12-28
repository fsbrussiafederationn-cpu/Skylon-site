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
        # Check clearance beyond the outermost chevrons (1.192 radii)
        # through all turns, even at the bottom of the swept circle.
        for n in 180:
            var sample:Vector3=a.lerp(b,float(n)/179.)
            for i in range(-20,21):
                var radius:float=trial.radius*1.22
                var shift:float=i*radius/20.
                var q:=sample+right*shift
                var agl:=q.y-maxf(-12.,terrain.ground_height(q.x,q.z))
                worst=minf(worst,agl-sqrt(maxf(0.,radius*radius-shift*shift)))
        if a!=trial.start_pos:distance+=a.distance_to(b)
        expect(worst>25.,"terrain clearance "+str(b)+" "+str(worst))
        expect(dir.angle_to(prev)<deg_to_rad(35.),"gentle slalom turns")
        expect(absf(asin(dir.y))<deg_to_rad(12.),"slope")
        clearance=minf(clearance,worst)
        prev=dir
        a=b
    var label:=("%.1f км"%(distance/1000.)).replace(".",",")
    expect(label in trial.DETAILS[trial.course_id],"distance label")
    expect(("%d ворот"%trial.total) in trial.DETAILS[trial.course_id],"gate count label")
    print("[Trial] length %.1f m, minimum clearance of ring corridor %.1f m"%[distance,clearance])

func check_pace(route:int):
    trial.setup(terrain,route)
    last_signal=0
    var best_time:float=(trial.total-1)*.4
    var saved:=[]
    for i in trial.total: saved.append(i*.4)
    for bad in [[],saved.slice(1),["corrupt"]]:
        trial.set_pace(0,best_time,bad)
        expect(trial._pace.is_empty(),"ignore incomplete times")
    var invalid:=saved.duplicate()
    for bad in [false,"a",INF,0.,null]:
        invalid[1]=bad
        trial.set_pace(0,best_time,invalid)
        expect(trial._pace.is_empty(),"ignore invalid split")
    trial.set_pace(0,best_time,saved)
    expect(trial._pace==saved,"recognize times")
    for i in trial.total:
        var a:Vector3=trial.target
        var n:Vector3=trial.normals[i]
        p.position=a-n*10.
        trial.tick(.3,p)
        if i==1:
            expect(trial._line.visible==(trial._line.position.distance_to(p.position)>105.),"hide pace near player")
            expect(trial._line.position.distance_to(trial.centers[0].lerp(a,.875))<.2,"interpolated sector")
        p.position=a+n*10.
        trial.tick(.1,p)
        expect(is_equal_approx(trial.splits[i],saved[i]),"sub-frame timing")
        if i==1: expect("рекорду" in trial.guidance(),"PB delta")
    expect(trial.done and trial.precise==trial.total and trial.misses==0,"perfect run")
    expect(not trial._line.visible and trial.medal()=="Золото","no ghost after finish")
    expect(trial.summary().length()<=44,"summary fits")
    trial.elapsed=trial._gold*1.1
    expect(trial.medal()=="Серебро","silver")
    trial.elapsed=trial._gold*1.3
    expect(trial.medal()=="Бронза","bronze")
    trial.setup(terrain,route)
    last_signal=0
    expect(trial.splits.is_empty() and not trial._line.visible and trial.get_child_count()==3,"stable reuse")
    var here:Vector3=trial.target
    var axis:Vector3=trial.normals[0]
    var off:Vector3=here+Vector3.UP*(trial.radius+1.)
    p.position=off-axis*10.
    trial.tick(.1,p)
    p.position=off+axis*10.
    trial.tick(.1,p)
    expect(trial.misses==1 and trial.passed==0 and "Пропуск" in trial.guidance(),"miss feedback")
    p.position=here+Vector3.UP*(trial.radius-.5)+axis*5.
    trial.tick(.1,p)
    p.position-=axis*10.
    trial.tick(.1,p)
    expect(trial.misses==1 and trial.precise==0 and trial.passed==1,"rim retry, no centre")

func fly(kind:int,power:float,route:int):
    trial.setup(terrain,route)
    trial.set_pace(kind,0.,[])
    last_signal=0
    p.air_start(kind,trial.start_pos,trial.bearing)
    var max_err:=0.
    var min_clear:=INF
    for j in 60*660:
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
    expect(min_clear>155. and max_err<trial.radius*.9,"comfortable clearance")
    if power==1.: expect(trial.medal()=="Золото","gold possible")
    else: expect(trial.medal()!="Золото","gold earned at pace")
    expect(trial.splits.size()==trial.total and trial.splits[-1]==trial.elapsed,"finish time stored")
    trial.set_pace(kind,trial.elapsed,trial.splits)
    expect(trial._pace==trial.splits,"real splits validated")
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
    for route in trial.COURSES.size():
        trial.setup(terrain,route)
        print("[Route] ",trial.COURSES[route]," ",trial.DETAILS[route])
        check_geometry()
        check_pace(route)
        for k in 3:
            for power in [.5,1.]: fly(k,power,route)
    print("[Trial] ",checks," checks, ",failures," failures")
    quit(1 if failures>0 else 0)
