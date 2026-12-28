extends "res://verification/map_test.gd"
const Airframe=preload("res://planes/aircraft.gd")
const Fleet=preload("res://fleet/catalog.gd")
const Roll=preload("res://planes/tyres.gd")
func _test():
    var craft=Airframe.new()
    root.add_child(craft)
    for i in Fleet.COUNT:
        craft.setup(i)
        var wheel:MeshInstance3D=craft.find_child("WheelR",true,false)
        if not wheel:wheel=craft.find_child("Wheels",true,false)
        check(is_instance_valid(wheel),"wheel on "+Fleet.NAMES[i])
        if not wheel:continue
        var forward:Transform3D=wheel.transform
        var center:Vector3=forward*wheel.get_aabb().get_center()
        craft.wheel_step(1./60.,4.,false,1.)
        check(not wheel.transform.is_equal_approx(forward),"slow")
        craft.wheel_step(1./60.,-4.,false,1.)
        check(wheel.transform.is_equal_approx(forward),"reverse")
        var peak:=0.
        for j in 121:
            var prev:Quaternion=wheel.basis.get_rotation_quaternion()
            craft.wheel_step(1./60.,j*3.,false,1.)
            peak=maxf(peak,(center-wheel.transform*wheel.get_aabb().get_center()).length())
            check(prev.angle_to(wheel.basis.get_rotation_quaternion())<=Roll.MAX_RATE/60.+.001,"no strobe")
        check(peak<.052,"axle drift %f"%peak)
        check(is_equal_approx(craft.tyres.speed,250./3.6),"speed cap")
        var previous:=Roll.MAX_SPEED
        for j in 80:
            craft.wheel_step(1./60.,800.,true,1.)
            check(craft.tyres.speed<=previous,"air coast")
            previous=craft.tyres.speed
        check(previous==0.,"complete stop")
        var stop:Transform3D=wheel.transform
        craft.wheel_step(1.,300.,true,.5)
        craft.wheel_step(1.,300.,false,0.)
        check(wheel.transform.is_equal_approx(stop),"no rotation while stowed")
    craft.free()
    print("[Tyres] ",checks," checks, ",errors," errors")
    quit(int(errors>0))
