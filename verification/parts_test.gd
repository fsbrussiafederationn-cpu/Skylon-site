extends SceneTree
# Run after an import via godot --headless --script res://verification/parts_test.gd
const Aircraft := preload("res://planes/aircraft.gd")
var checks := 0
var failed := 0

func check(condition: bool, label: String) -> void:
    checks += 1
    if not condition:
        failed += 1
        print("FAIL ", label)

func _initialize() -> void:
    var craft := Aircraft.new()
    root.add_child(craft)
    for k in 3:
        craft.setup(k)
        var frame: Node3D = craft.get_node("Airframe")
        var parts: Node3D = frame.get_node("Parts")
        # Splitting the original geometry must neither lose nor duplicate faces.
        # Exclude the propeller and the closed gear covers, both still separate.
        var triangles := 0
        for mesh in frame.find_children("*", "MeshInstance3D", true, false):
            if mesh.name in [&"GearDoors", &"Propeller", &"Exhaust"]:
                continue
            triangles += mesh.mesh.get_faces().size() / 3
        check(triangles == [41690,31553,27704][k], "airframe geometry %d: %s" % [k,triangles])
        for node in parts.get_children():
            check(node.transform.is_equal_approx(Transform3D.IDENTITY), "neutral %s" % node.name)
        craft.controls(Vector2(0.7,0.8), 0.6, 1.0, 0.5)
        check(parts.get_node("AileronR").basis.z.y > 0.05, "right wing up")
        check(parts.get_node("AileronL").basis.z.y < -0.05, "left wing down")
        var elevator: Node3D = parts.get_node("Elevator" if k == 2 else "ElevatorL")
        var rudder: Node3D = parts.get_node("Rudder" if k == 2 else "RudderR")
        check(elevator.basis.z.y > 0.05, "elevator up")
        check(rudder.basis.z.x > 0.05, "rudder right")
        if k != 2:
            var gear: Node3D = frame.get_node("Gear")
            var doors: Node3D = frame.get_node("GearDoors")
            var leg: Node3D = parts.get_node("LegR")
            var wheel: Node3D = parts.get_node("WheelR")
            var midway := leg.transform
            check(parts.get_node("FlapL").basis.z.y < -0.3 and parts.get_node("FlapR").basis.z.y < -0.3, "flaps deployed")
            check(leg.visible and gear.visible and gear.basis.y.z > 0.4, "in transit")
            check(wheel.transform.is_equal_approx(midway), "wheel follows leg")
            craft.set_flying(true)
            check(not leg.visible and not wheel.visible and not gear.visible and doors.visible, "fully retracted")
            craft.controls(Vector2.ZERO, 0, 0, 0.5)
            check(leg.transform.is_equal_approx(midway), "reverse gear")
            craft.set_flying(false)
            check(leg.visible and gear.visible and not doors.visible, "deployed")
            var nose: MeshInstance3D = parts.get_node("WheelN")
            check(absf((nose.transform * nose.get_aabb()).position.y) < 0.002, "nose wheel on ground")
            check(leg.transform.is_equal_approx(Transform3D.IDENTITY), "neutral after unfolding")
            craft.roll_wheels(0.18)
            check(wheel.basis.y.z < -0.2 and parts.get_node("WheelN").basis.y.z < -0.2, "wheels roll")
        else:
            check(not frame.has_node("Gear") and not parts.has_node("FlapL"), "fixed gear")
            var tail_pos: Vector3 = frame.transform * parts.get_node("TailWheel").get_aabb().get_center()
            check(absf(tail_pos.y - 0.1255) < 0.02, "tail on ground")
            craft.roll_wheels(0.12)
            check(parts.get_node("Wheels").basis.y.z < -0.2 and parts.get_node("TailWheel").basis.y.z < -0.2, "fixed wheels roll")
            craft.ground_pose(28.0,false,0.0)
            check(frame.transform.is_equal_approx(Transform3D.IDENTITY), "tail lift")
            craft.set_flying(true)
            check(parts.get_node("Wheels").visible, "fixed wheels in flight")
        craft.setup(k,true)
        craft.controls(Vector2.ONE,1,1,1)
        craft.roll_wheels(1.0)
        check(craft.get_node("Airframe").get_child_count() == 1, "single distant mesh")
    craft.free()
    print("AIRCRAFT PARTS: ", checks, " checks, ", failed, " failures")
    quit(1 if failed else 0)
