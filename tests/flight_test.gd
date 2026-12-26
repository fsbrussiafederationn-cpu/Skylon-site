extends SceneTree
var body = preload("res://flight.gd").new()
var crashes := 0
var problems := 0

func _initialize():
    call_deferred("_test")

func _ground():
    var plane := StaticBody3D.new()
    var cs := CollisionShape3D.new()
    var geom := BoxShape3D.new()
    geom.size=Vector3(120,1,120)
    cs.shape=geom
    plane.add_child(cs)
    root.add_child(plane)
    plane.position.y=-0.5
    cs = CollisionShape3D.new()
    geom = BoxShape3D.new()
    geom.size=Vector3(.38,.115,.38)
    cs.shape=geom
    body.add_child(cs)
    root.add_child(body)
    body.reset_flight()
    body.crashed.connect(func():crashes+=1)

func steps(t):
    for i in roundi(Engine.physics_ticks_per_second*t):
        await physics_frame

func check(msg,value):
    if not value:
        problems += 1
        printerr("FAIL  ",msg)
    else:
        print("PASS  ",msg)

func _test():
    _ground()
    print(ProjectSettings.get_setting("physics/3d/physics_engine")," ",Engine.physics_ticks_per_second)
    await steps(0.5)
    check("disabled at start",body.freeze and not body.enabled and body.position.is_equal_approx(Vector3(0,.061,0)))
    body.enabled=true
    await steps(1)
    print("position ",body.position," velocity ", body.linear_velocity)
    check("safe on ground",crashes==0 and body.position.y >=.045 and body.position.y < .063)
    body.throttle=.65
    await steps(1)
    print("position ",body.position," velocity ", body.linear_velocity)
    check("takeoff",body.position.y>1.5 and body.position.y<3.5 and body.linear_velocity.y>3)
    body.throttle=.40
    body.linear_velocity=Vector3.ZERO
    await steps(.5)
    body.linear_velocity=Vector3.ZERO
    var y0=body.position.y
    await steps(1)
    print("position ",body.position," velocity ", body.linear_velocity)
    check("hover",abs(body.position.y-y0)<0.02 and body.linear_velocity.length()<.05)
    var all_axes=[Vector3.RIGHT,Vector3.UP,Vector3.BACK]
    var expected=[Vector3.FORWARD,Vector3.LEFT,Vector3.DOWN]
    for i in 3:
        body.reset_flight()
        body.position.y=50
        body.enabled=true
        body.throttle=.4
        body.axes=all_axes[i]
        await steps(.5)
        var spin = body.basis.inverse()*body.angular_velocity
        print("spin ",spin)
        check("axis %d (direction and rates)"%i,(spin-expected[i]*deg_to_rad(body.rates[i])).length()<0.08)
        body.axes=Vector3.ZERO
        await steps(1)
        var before=body.basis.get_rotation_quaternion()
        await steps(.35)
        check("no autolevel %d"%i,before.angle_to(body.basis.get_rotation_quaternion()) < .002 and before.angle_to(Quaternion.IDENTITY)>1)
    body.reset_flight()
    body.position.y=.2
    body.enabled=true
    await steps(.8)
    check("soft landing",body.enabled and crashes==0)
    body.reset_flight()
    body.position.y=3
    body.enabled=true
    await steps(1.4)
    check("crash signal once",not body.enabled and body.freeze and crashes==1)
    print("position ",body.position," velocity ", body.linear_velocity)
    body.reset_flight()
    await steps(.3)
    check("reset",body.freeze and not body.enabled and body.linear_velocity==Vector3.ZERO and body.angular_velocity==Vector3.ZERO and body.position.is_equal_approx(Vector3(0,.061,0)) and body.basis.is_equal_approx(Basis.IDENTITY))
    body.throttle=1
    body.enabled=true
    await steps(3)
    print("climbing ",body.position," velocity ", body.linear_velocity)
    check("takeoff after reset and quadratic drag",body.linear_velocity.y>18 and body.linear_velocity.y<25 and body.position.y>20)
    body.reset_flight()
    body.position.y=0.25
    body.rotation.z=PI
    body.enabled=true
    await steps(1.0)
    check("inverted landing",crashes==2 and body.freeze)
    print("Failures: ",problems)
    quit(0 if problems == 0 else 1)
