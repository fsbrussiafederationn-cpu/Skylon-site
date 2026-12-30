extends SceneTree
var checks := 0
var failed := 0
func test(b: bool, label: String):
    checks+=1
    if not b:
        failed+=1
        print("FAIL ",label)
func _initialize():
    var p=load("res://flight/player.gd").new()
    root.add_child(p)
    for k in 3:
        p.reset_runway(k)
        for frame in 120:
            p.tick(1./60.,Vector2.ZERO,0.,1.,true,.12)
        test(p.speed==0. and not p.airborne,"brake")
        p.reset_runway(k)
        for frame in 600:p.tick(1./60.,Vector2.ZERO,0.,1.,false,.12)
        test(p.speed>p.takeoff_speed and not p.airborne,"manual takeoff only")
        p.reset_runway(k)
        for frame in 600:
            p.tick(1./60.,Vector2(0,1),0.,1.,false,.12)
            if p.airborne:
                print("Takeoff ",k," t=",frame/60.," speed=",p.speed," m traveled=",1380.-p.position.z," pitch=",rad_to_deg(p.pitch))
                break
        test(p.airborne and not p.crashed,"takeoff")
        for frame in 130:p.tick(1./60.,Vector2(0,.65),0.,1.,false,.12)
        for frame in 250:p.tick(1./60.,Vector2.ZERO,0.,1.,false,.12)
        print("Climbed k=",k," p=",p.position," speed=",p.speed," pitch=",rad_to_deg(p.pitch)," stalled=",p.stalled)
        test(p.position.y>20. and not p.crashed and not p.stalled,"manual climb")
        for frame in 180:p.tick(1./60.,Vector2(.6,0),0.,1.,false,.12)
        print("Turn k=",k," p=",p.position," speed=",p.speed," pitch=",rad_to_deg(p.pitch)," roll=",rad_to_deg(p.roll)," heading=",rad_to_deg(p.heading))
        test(p.roll>0 and p.position.x>.1 and p.heading>.01,"right bank")
        for frame in 180:p.tick(1./60.,Vector2.ZERO,0.,1.,false,.12)
        test(absf(p.roll)<.01,"wings level")
        var yaw0=p.heading
        for frame in 180:p.tick(1./60.,Vector2(-.65,0),0.,1.,false,.12)
        test(p.roll<0 and angle_difference(yaw0,p.heading)<0,"left bank")
        for frame in 180:p.tick(1./60.,Vector2.ZERO,.25,1.,false,.12)
        test(p.position.is_finite() and p.basis.is_finite(),"finite")
        p.position.y=2500
        var saw_stall=false
        for frame in 3600:
            p.tick(1./60.,Vector2.ZERO,0,0.,true,.12)
            if p.stalled:
                saw_stall=true
                print("Stall ",k," speed=",p.speed," pitch=",rad_to_deg(p.pitch))
                break
        test(saw_stall,"stall")
        for frame in 960:p.tick(1./60.,Vector2(0,.12),0.,1.,false,.12)
        print("Recovery ",k," p=",p.position," speed=",p.speed," pitch=",rad_to_deg(p.pitch)," stalled=",p.stalled," crashed=",p.crashed)
        test(not p.stalled and not p.crashed,"recover")
        p.tick(1./60.,Vector2.ZERO,0.,1.,false,p.position.y+50.)
        test(p.crashed,"impact")
        p.reset_runway(k)
        p.airborne=true
        p.speed=p.takeoff_speed*1.1
        p.position.y=2.
        for f in 400:
            p.tick(1./60.,Vector2(0,-.24 if f<24 else 0.),0.,0.,false,.12)
        print("landed? ",p.position," ",p.velocity," ",p.crashed," ",p.airborne)
        test(not p.crashed and not p.airborne,"landing")
        p.reset_runway(k)
        p.airborne=true
        p.speed=p.takeoff_speed*1.1
        p.position.y=2.
        p.gear=0.
        for f in 400:
            p.tick(1./60.,Vector2(0,-.24 if f<24 else 0.),0.,0.,false,.12)
        test(not p.crashed and not p.airborne and is_equal_approx(p.position.y,.12),"gentle contact settles at runway height")
        if k==2:
            test(p.gear==1. and not p.skidding,"fixed wheels stay down")
        else:
            test(p.gear==0. and p.skidding and p.speed<p.takeoff_speed*.5,"shallow gear-up landing slides and sheds speed")
            for f in 360:p.tick(1./60.,Vector2.ZERO,0.,0.,false,.12)
            test(p.speed==0. and not p.airborne and not p.crashed,"belly slide comes to rest")
            p.air_start(k,Vector3(0.,.20,1000.),0.)
            p.gear=0.
            p.speed=p.takeoff_speed*1.1
            p.velocity=Vector3(0.,-16.,-p.speed)
            p.tick(1./60.,Vector2.ZERO,0.,0.,false,.12)
            test(p.crashed,"hard gear-up impact is still fatal")
        p.reset_runway(k)
        var normal=p.takeoff_speed
        p.flap=1.
        for frame in 600:
            p.tick(1./60.,Vector2.DOWN,0.,1.,false,.12)
            if p.airborne: break
        test(p.airborne and p.speed<normal,"flaps reduced takeoff speed")
        var at=Vector3(4500.,4000.,-2200.)
        p.air_start(k,at,PI*.5)
        test(p.airborne and p.position==at and p.velocity.x>0. and p.velocity.normalized().dot(Vector3.RIGHT)>.9999,"air spawn east")
        p.turn_course(PI*.5)
        test(p.velocity.normalized().dot(Vector3.BACK)>.9999 and -p.basis.z.z>.9999 and absf(p.heading-PI)<.001 and p.position==at,"smooth return rotates both vectors without relocation")
        var speeds=[]
        for j in 3:
            p.air_start(k,at,0.)
            p.gear=1. if j==1 else 0.
            p.flap=1. if j==2 else 0.
            for f in 180: p.tick(1./60.,Vector2.ZERO,0.,.62,false,0.)
            speeds.append(p.speed)
        test(speeds[0]>speeds[2] and (speeds[0]>speeds[1] if k!=2 else speeds[0]==speeds[1]),"drag from extended gear and flaps")
    print(checks," checks, ",failed," failed")
    p.free()
    quit(1 if failed>0 else 0)
